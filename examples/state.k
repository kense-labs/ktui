// Eleven counter patterns from ratatui/examples/concepts/state.
// K expresses shared mutation with a scoped reference instead of RefCell.
import ktui from "..";
import os;

let PATTERNS = ["immutable-function", "immutable-consuming", "immutable-shared-ref",
    "mutable-function", "mutable-widget", "nested-mutable-widget", "stateful-widget",
    "nested-stateful-widget", "component-trait", "widget-with-mutable-ref", "refcell"];

struct Counter { count: i64 = 0 }
struct Parent { child: Counter = Counter { .. } }
struct Description { label: const u8[:] = "Counter: " }
struct Container { child: Description = Description { .. } }
struct Borrowed { count: i64& }

fn show(buf: ktui::Buffer&, area: ktui::Rect, count: i64, label: const u8[:] = "Counter: ") {
    var text: u8[>..] = [];
    format(text, label, count);
    buf.set_stringn(area.x, area.y, text, area.width, ktui::style());
}

fn immutable(frame: ktui::Frame&, state: const Counter&) {
    show(frame.buffer, frame.area(), state.count);
}

fn consume(frame: ktui::Frame&, state: Counter) {
    show(frame.buffer, frame.area(), state.count);
}

fn shared(state: const Counter&, area: ktui::Rect, buf: ktui::Buffer&) {
    show(buf, area, state.count);
}

fn mutate(frame: ktui::Frame&, count: i64&) {
    count++;
    show(frame.buffer, frame.area(), count);
}

fn paint(counter: Counter&, frame: ktui::Frame&) {
    counter.count++;
    show(frame.buffer, frame.area(), counter.count);
}

fn paint(parent: Parent&, frame: ktui::Frame&) { parent.child.paint(frame); }

fn stateful(widget: const Description&, area: ktui::Rect, buf: ktui::Buffer&, count: i64&) {
    count++;
    show(buf, area, count, widget.label);
}

fn nested(widget: const Container&, area: ktui::Rect, buf: ktui::Buffer&, count: i64&) {
    stateful(widget.child, area, buf, count);
}

fn component<T, F>(frame: ktui::Frame&, state: T&) { F(state, frame); }

fn borrowed(widget: Borrowed, frame: ktui::Frame&) {
    widget.count++;
    show(frame.buffer, frame.area(), widget.count);
}

fn step(t: ktui::Terminal&, mode: i64, state: Parent&) -> bool {
    let ok = t.draw() { frame =>
        let area = frame.area();
        let widget_tree = Container { .. };
        match mode {
            0 => immutable(frame, state.child),
            1 => consume(frame, state.child),
            2 => frame.render_widget_ref(state.child, area, shared),
            3 => mutate(frame, state.child.count),
            4 => state.child.paint(frame),
            5 => state.paint(frame),
            6 => frame.render_stateful_widget_ref(widget_tree.child, state.child.count, area, stateful),
            7 => frame.render_stateful_widget_ref(widget_tree, state.child.count, area, nested),
            8 => component(frame, state.child) { child, f => child.paint(f); },
            9 => borrowed(Borrowed { state.child.count }, frame),
            _ => {
                let widget = Borrowed { state.child.count };
                frame.render_widget_ref(widget, area) { ref, target, buf =>
                    ref.count++;
                    show(buf, target, ref.count);
                };
            },
        }
    };
    if ok && mode < 3 { state.child.count++; }
    return ok;
}

fn main() {
    var mode = 0;
    for arg in args() {
        if arg == "--snapshot" {
            for name, i in PATTERNS {
                var t = ktui::Terminal { .. };
                ktui::terminal(t, 10, 1);
                defer t.restore();
                var state = Parent { .. };
                assert(step(t, i, state) && t.current.render_to_string() == (if i < 3 { "Counter: 0" } else { "Counter: 1" }));
                assert(step(t, i, state) && t.current.render_to_string() == (if i < 3 { "Counter: 1" } else { "Counter: 2" }));
                assert(state.child.count == 2);
            }
            print("11 counter patterns passed");
            return;
        }
        for name, i in PATTERNS { if arg == name { mode = i; } }
    }
    var state = Parent { .. };
    let ok = ktui::run() { t =>
        var success = true;
        loop {
            if !step(t, mode, state) { success = false; break; }
            let event, received = ktui::read_event();
            if !received { success = false; break; }
            match event {
                Key k => { if k.key.code.is_char('q') || k.key.code == ktui::KeyCode.Esc { break; } },
                _ => {},
            }
        }
        success
    };
    if !ok { print("terminal unavailable"); }
}
