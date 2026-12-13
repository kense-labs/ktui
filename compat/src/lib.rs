#![cfg_attr(feature = "macros", doc = include_str!("../README.md"))]
pub mod backend;
pub mod buffer;
pub mod layout;
pub mod style;
pub mod symbols;
pub mod terminal;
pub mod text;
pub mod widgets;

pub use terminal::{CompletedFrame, Frame, Terminal, TerminalOptions, Viewport};

// All K exports share a single thread-owned runtime initialized once on a
// dedicated worker thread, eliminating per-call k_init/k_exit churn.
struct RuntimeJob {
    run: unsafe fn(*mut ()),
    ctx: *mut (),
    done: bool,
}
unsafe impl Send for RuntimeJob {}

struct RuntimeWorker {
    call_lock: std::sync::Mutex<()>,
    state: std::sync::Mutex<Option<RuntimeJob>>,
    ready: std::sync::Condvar,
    finished: std::sync::Condvar,
}

static WORKER: std::sync::OnceLock<&'static RuntimeWorker> = std::sync::OnceLock::new();

pub(crate) fn with_runtime<R: Send, F: FnOnce() -> R + Send>(f: F) -> R {
    let worker = *WORKER.get_or_init(|| {
        let w: &'static RuntimeWorker = Box::leak(Box::new(RuntimeWorker {
            call_lock: std::sync::Mutex::new(()),
            state: std::sync::Mutex::new(None),
            ready: std::sync::Condvar::new(),
            finished: std::sync::Condvar::new(),
        }));
        std::thread::Builder::new()
            .name("ktui-runtime".into())
            .spawn(move || {
                let mut slot = w.state.lock().unwrap();
                loop {
                    while slot.as_ref().is_none_or(|j| j.done) {
                        slot = w.ready.wait(slot).unwrap();
                    }
                    let job = slot.as_mut().unwrap();
                    // SAFETY: caller blocks on `finished` until `job.done` is true.
                    unsafe { (job.run)(job.ctx) };
                    job.done = true;
                    w.finished.notify_one();
                }
            })
            .expect("failed to spawn ktui runtime worker thread");
        w
    });

    struct Frame<R, F> {
        func: Option<F>,
        result: Option<std::thread::Result<R>>,
    }
    unsafe fn invoke<R, F: FnOnce() -> R>(ptr: *mut ()) {
        let frame = unsafe { &mut *(ptr as *mut Frame<R, F>) };
        let f = frame.func.take().unwrap();
        frame.result = Some(std::panic::catch_unwind(std::panic::AssertUnwindSafe(f)));
    }

    let _serial = worker.call_lock.lock().unwrap();
    let mut frame = Frame {
        func: Some(f),
        result: None,
    };
    let mut slot = worker.state.lock().unwrap();
    *slot = Some(RuntimeJob {
        run: invoke::<R, F>,
        ctx: (&raw mut frame).cast(),
        done: false,
    });
    worker.ready.notify_one();
    while !slot.as_ref().unwrap().done {
        slot = worker.finished.wait(slot).unwrap();
    }
    *slot = None;
    drop(slot);
    match frame.result.unwrap() {
        Ok(v) => v,
        Err(payload) => std::panic::resume_unwind(payload),
    }
}
pub mod prelude {
    pub use crate::backend::{self, Backend};
    pub use crate::buffer::{self, Buffer};
    pub use crate::layout::{
        self, Alignment, Constraint, Direction, HorizontalAlignment, Layout, Margin, Position,
        Rect, Size, VerticalAlignment,
    };
    pub use crate::style::{self, Color, Modifier, Style, Styled, Stylize};
    pub use crate::symbols;
    pub use crate::terminal::{Frame, Terminal};
    pub use crate::text::{self, Line, Masked, Span, Text, ToLine, ToSpan, ToText};
    pub use crate::widgets::{BlockExt, StatefulWidget, Widget};
}

#[cfg(feature = "macros")]
pub mod macros;
