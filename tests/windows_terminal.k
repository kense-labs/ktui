// Run in a separate console via tests/windows.py.
import ktui from "..";

import os;

fn await_input(key: u32) {
    for i in 100 {
        let event, status = ktui::poll_event_checked(100);
        assert(status != ktui::ReadStatus.InputError);
        if status == ktui::ReadStatus.Received {
            match event {
                Key k => {
                    if k.key.kind != ktui::KeyEventKind.Release && k.key.code.is_char(key) { return; }
                },
                _ => {},
            }
        }
    }
    assert(false);
}

fn mirror_frame(t: const ktui::Terminal&, enabled: bool) {
    if enabled {
        write_stderr(t.output_bytes());
        flush_stderr();
    }
}

// The viewport host queues one grouped key-down followed by a release.
// Require exactly three decoded repeats before accepting the release.
fn await_repeats() {
    var seen = 0;
    for i in 100 {
        let event, status = ktui::poll_event_checked(100);
        assert(status != ktui::ReadStatus.InputError);
        if status != ktui::ReadStatus.Received { continue; }
        match event {
            Key k => {
                assert(k.key.code.is_char('k'));
                assert(k.key.state == (ktui::CAPS_LOCK | ktui::NUM_LOCK) && k.key.modifiers == 0);
                if k.key.kind == ktui::KeyEventKind.Release {
                    assert(seen == 3);
                    return;
                }
                assert(k.key.kind == ktui::KeyEventKind.Repeat && seen < 3);
                seen++;
            },
            Resize => {},
            _ => { assert(false); },
        }
    }
    assert(false);
}

fn await_capture() {
    var focused = false;
    for i in 100 {
        let event, status = ktui::poll_event_checked(100);
        assert(status != ktui::ReadStatus.InputError);
        if status != ktui::ReadStatus.Received { continue; }
        match event {
            FocusGained => { focused = true; },
            Mouse m => {
                if focused && m.kind == ktui::MouseEventKind.Moved { return; }
            },
            _ => {},
        }
    }
    assert(false);
}

fn interactive_console(trace: bool) {
    var t = ktui::Terminal { .. };
    // SetConsoleWindowInfo can succeed without resizing an alternate
    // buffer. Exercise the main buffer here and fullscreen via ConPTY.
    if trace { assert(t.init_with_options(ktui::inline_options(16))); }
    else { assert(t.init()); }
    defer t.restore();
    assert(!t.set_extended_keyboard(true) && !t.extended_keyboard);
    if trace { assert(t.set_mouse_capture(false) && t.set_focus_capture(false)); }
    assert(t.draw() { frame =>
        assert(frame.area() == ktui::rect(0, 0, 60, 16));
        frame.render_widget("READY");
    });
    mirror_frame(t, trace);
    if trace {
        await_repeats();
        assert(t.set_focus_capture(true) && t.set_mouse_motion(true));
        await_capture();
    } else { await_input('k'); }
    assert(t.draw() { frame => frame.render_widget("INPUT-OK"); });
    mirror_frame(t, trace);
    var resized = false;
    for i in 100 {
        let event, status = ktui::poll_event_checked(100);
        assert(status != ktui::ReadStatus.InputError);
        match event {
            Resize r => { if r.width == 37 && r.height == 9 { resized = true; } },
            _ => {},
        }
        if resized { break; }
    }
    assert(resized);
    assert(t.draw() { frame =>
        assert(frame.area() == ktui::rect(0, 0, 37, 9));
        frame.render_widget("RESIZED");
    });
    mirror_frame(t, trace);
    await_input('q');
    assert(t.try_restore());
}

fn main() {
    for arg in args() {
        if arg == "--conpty" || arg == "--viewport" {
            interactive_console(arg == "--viewport");
            return;
        }
    }
    var t = ktui::Terminal { .. };
    assert(t.init());
    defer t.restore();
    let size, ok = ktui::terminal_size();
    assert(ok && size.width >= 12 && size.height >= 3);
    assert(t.draw() { frame =>
        frame.render_widget("ktui 界");
        frame.set_cursor_position(ktui::Position { 8, 1 });
    });
    let pos, known = ktui::cursor_position();
    assert(known && pos == ktui::Position { 8, 1 });
    var child = ktui::Terminal { .. };
    assert(child.init());
    assert(child.draw() { frame => frame.render_widget("CHILD"); });
    assert(child.try_restore());
    let resumed, valid = ktui::cursor_position();
    assert(valid && resumed == ktui::Position { 8, 1 });
    assert(t.draw() { frame => frame.render_widget("ktui 界"); });
    assert(t.output.len > 0);
    assert(!t.cursor_visible && t.frame_count == 2);
    assert(t.draw() { frame => frame.render_widget("ktui 界"); });
    assert(t.output.len == 0);
    assert(t.try_restore());
    assert(t.try_restore());
    print("Windows terminal frames passed");
}
