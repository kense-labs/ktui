// Native session lifecycle, terminal controls and drawing.
namespace ktui;

fn init(t: Terminal&) -> bool { t.init_with_options(fullscreen_options()) }

fn init_with_options(t: Terminal&, options: TerminalOptions) -> bool {
    t.init_native(options, Position { .. }, false)
}

fn init_with_cursor_position(t: Terminal&, options: TerminalOptions, position: Position) -> bool {
    t.init_native(options, position, true)
}

fn init_native_with<ReadSize, ReadCursor, RawOn, RawOff, Write>(t: Terminal&, options: TerminalOptions,
    position: Position, supplied: bool) -> bool {
    if t.active { return false; }
    let screen, ok = ReadSize();
    if !ok { return false; }
    if RawOn() != 1 { return false; }
    t.options = options;
    var target = Rect { .. };
    var reserve_lines = 0;
    match options.viewport {
        Fullscreen => { target = Rect { width: screen.width, height: screen.height, .. }; },
        Inline inline => {
            var cursor = position;
            if !supplied {
                let current, found = ReadCursor();
                if !found {
                    RawOff();
                    return false;
                }
                cursor = current;
            }
            // Inline begins at column zero of the cursor row, even if a
            // previous writer left the cursor in the middle of the line.
            let area, _, missing = inline_reservation(screen, cursor, inline.height, 0);
            target = area;
            reserve_lines = missing;
        },
        Fixed fixed => { target = fixed.area; },
    }
    t.reset_buffers(target);
    t.last_known_size = screen;
    t.testing = false;
    t.active = true;
    t.previous_capture = input_capture;
    t.mouse_motion = false;
    t.mouse_capture = true;
    t.paste_capture = true;
    t.focus_capture = true;
    t.extended_keyboard = false;
    t.output.clear();
    if t.is_fullscreen() {
        if !t.previous_capture.alternate { t.output.enter_alternate_screen(); }
        t.output.clear_all();
    } else if reserve_lines > 0 {
        t.output.move_to(0, screen.height as i64 - 1);
        for i in reserve_lines { t.output.push('\n'); }
    }
    if t.previous_capture.managed && t.previous_capture.motion { t.output.append("\x1b[?1003l"); }
    t.output.enable_mouse();
    t.output.enable_paste();
    t.output.enable_focus();
    t.output.hide_cursor();
    if Write(t.output) != 1 {
        t.restore();
        return false;
    }
    if t.is_fullscreen() { native_set_alt_screen(1); }
    t.publish_capture();
    return true;
}

fn init_native(t: Terminal&, options: TerminalOptions, position: Position, supplied: bool) -> bool {
    return init_native_with(t, options, position, supplied,
        terminal_size, cursor_position, native_enable_raw, native_disable_raw, native_write);
}

fn try_restore(t: Terminal&) -> bool {
    if !t.active { return true; }
    if t.testing {
        if t.extended_keyboard { t.set_extended_keyboard(false); }
        t.reset_capture();
        t.active = false;
        return true;
    }
    t.output.clear();
    if t.extended_keyboard {
        t.output.append("\x1b[<1u");
        t.extended_keyboard = false;
    }
    t.output.disable_focus();
    t.output.disable_paste();
    if t.mouse_motion { t.output.append("\x1b[?1003l"); }
    t.output.disable_mouse();
    t.output.append("\x1b[0m");
    let parent = t.previous_capture;
    if !parent.managed { t.output.show_cursor(); }
    if t.is_fullscreen() {
        if !parent.alternate { t.output.leave_alternate_screen(); }
    } else if t.is_inline() && t.current.area.height > 0 {
        t.output.move_to(0, t.current.area.bottom() - 1);
        t.output.push('\n');
    }
    if parent.managed {
        if parent.mouse { t.output.enable_mouse(); }
        if parent.motion { t.output.append("\x1b[?1003h"); }
        if parent.focus { t.output.enable_focus(); }
        if parent.paste { t.output.enable_paste(); }
        if parent.visible {
            t.output.move_to(parent.cursor.x, parent.cursor.y);
            t.output.show_cursor();
        } else { t.output.hide_cursor(); }
    }
    let wrote = write_terminal_output(t.output, parent.cursor, parent.managed && parent.visible);
    if t.is_fullscreen() && !parent.alternate { native_set_alt_screen(0); }
    input_capture = parent;
    resume_repaint = parent.managed;
    t.reset_capture();
    let restored = native_disable_raw() == 1;
    t.active = false;
    return wrote && restored;
}

fn restore(t: Terminal&) { t.try_restore(); }

// K aborts skip deferred calls. Unwind the callback first, including
// its own defers, then restore the terminal before the fatal diagnostic.
enum SessionOutcome { Returned { ok: bool }, Panicked { message: u8[] } }

fn session_body<F>(t: Terminal&) -> SessionOutcome.. {
    return SessionOutcome.Returned { ok: F(t) };
}

fn panic(message: const u8[:]) {
    return SessionOutcome.Panicked { message: message } from session_body;
}

fn finish_session_outcome(outcome: const SessionOutcome..&, restored: bool) -> bool, bool, u8[>..] {
    var msg: u8[>..] = [];
    match outcome {
        Returned r => { return r.ok && restored, false, msg; },
        Panicked p => { msg.append(p.message); return false, true, msg; },
    }
}

fn run_with_options<F>(options: TerminalOptions) -> bool {
    var t = Terminal { .. };
    if !t.init_with_options(options) { return false; }
    defer t.restore();
    let outcome = session_body(t, F);
    let restored = t.try_restore();
    let ok, panicked, msg = finish_session_outcome(outcome, restored);
    if panicked { abort(msg); }
    return ok;
}

fn run<F>() -> bool { run_with_options(fullscreen_options(), F) }

fn autoresize(t: Terminal&) {
    if t.testing || t.is_fixed() { return; }
    let screen, ok = terminal_size();
    if !ok { return; }
    t.resize_for_screen(screen);
}

fn set_mouse_capture(t: Terminal&, enabled: bool) -> bool {
    if !t.active { return false; }
    if t.mouse_capture == enabled { return true; }
    t.output.clear();
    if enabled { t.output.enable_mouse(); }
    else {
        if t.mouse_motion { t.output.append("\x1b[?1003l"); }
        t.output.disable_mouse();
    }
    if !t.testing && native_write(t.output) != 1 { return false; }
    t.mouse_capture = enabled;
    if !enabled { t.mouse_motion = false; }
    t.publish_capture();
    return true;
}
// All-motion reporting is opt-in. Switching it off restores drag tracking.
fn set_mouse_motion(t: Terminal&, enabled: bool) -> bool {
    if !t.active { return false; }
    if t.mouse_motion == enabled { return true; }
    t.output.clear();
    if enabled && !t.mouse_capture { t.output.enable_mouse(); }
    if enabled { t.output.append("\x1b[?1003h"); }
    else { t.output.append("\x1b[?1003l\x1b[?1002h"); }
    if !t.testing && native_write(t.output) != 1 { return false; }
    if enabled { t.mouse_capture = true; }
    t.mouse_motion = enabled;
    t.publish_capture();
    return true;
}
// Push kitty disambiguation, event types and all-keys-as-escapes.
// A successful write only confirms delivery to the terminal device.
fn set_extended_keyboard(t: Terminal&, enabled: bool) -> bool {
    if !t.active { return false; }
    if t.extended_keyboard == enabled { return true; }
    if !t.testing && native_uses_vt_input() == 0 { return false; }
    t.output.clear();
    if enabled { t.output.append("\x1b[>11u"); }
    else { t.output.append("\x1b[<1u"); }
    if !t.testing && native_write(t.output) != 1 { return false; }
    t.extended_keyboard = enabled;
    return true;
}

fn set_paste_capture(t: Terminal&, enabled: bool) -> bool {
    if !t.active { return false; }
    if t.paste_capture == enabled { return true; }
    t.output.clear();
    if enabled { t.output.enable_paste(); } else { t.output.disable_paste(); }
    if !t.testing && native_write(t.output) != 1 { return false; }
    t.paste_capture = enabled;
    t.publish_capture();
    return true;
}
fn set_focus_capture(t: Terminal&, enabled: bool) -> bool {
    if !t.active { return false; }
    if t.focus_capture == enabled { return true; }
    t.output.clear();
    if enabled { t.output.enable_focus(); } else { t.output.disable_focus(); }
    if !t.testing && native_write(t.output) != 1 { return false; }
    t.focus_capture = enabled;
    t.publish_capture();
    return true;
}
fn show_terminal_cursor(t: Terminal&) -> bool {
    t.output.clear();
    t.output.show_cursor();
    if !t.testing && native_write(t.output) != 1 { t.cursor_known = false; return false; }
    t.cursor_visible = true;
    t.cursor_known = true;
    t.last_visible = t.cursor_visible;
    if t.active { t.publish_capture(); }
    return true;
}
fn hide_terminal_cursor(t: Terminal&) -> bool {
    t.output.clear();
    t.output.hide_cursor();
    if !t.testing && native_write(t.output) != 1 { t.cursor_known = false; return false; }
    t.cursor_visible = false;
    t.cursor_known = true;
    t.last_visible = t.cursor_visible;
    if t.active { t.publish_capture(); }
    return true;
}
fn set_terminal_cursor_position(t: Terminal&, position: Position) -> bool {
    t.output.clear();
    t.output.move_to(position.x, position.y);
    t.output.show_cursor();
    if !t.testing && native_write_cursor(t.output, position.x, position.y) != 1 { t.cursor_known = false; return false; }
    t.cursor_position = position;
    t.cursor_visible = true;
    t.cursor_known = true;
    t.last_visible = t.cursor_visible;
    if t.active { t.publish_capture(); }
    return true;
}

fn clear_with<Write>(t: Terminal&) -> bool {
    if !t.active { return false; }
    t.previous.valid = false;
    t.output.clear();
    if !t.is_fullscreen() { t.output.save_cursor(); }
    if t.is_fullscreen() {
        t.output.clear_all();
    } else if t.is_inline() {
        let clear_y = if t.clear_requested && t.old_viewport_area.y < t.current.area.y {
            t.old_viewport_area.y
        } else {
            t.current.area.y
        };
        if t.last_known_size.height > 0 && clear_y < t.last_known_size.height {
            t.output.move_to(0, clear_y);
            t.output.append("\x1b[0m\x1b[J");
        }
    } else {
        let bounds = Rect { width: t.last_known_size.width, height: t.last_known_size.height, .. };
        if t.clear_requested { t.output.clear_area(t.old_viewport_area.intersection(bounds)); }
        t.output.clear_area(t.current.area.intersection(bounds));
    }
    if !t.is_fullscreen() { t.output.restore_cursor(); }
    if !t.testing && Write(t.output) != 1 {
        if !t.clear_requested { t.old_viewport_area = t.current.area; }
        t.clear_requested = true;
        t.cursor_known = false;
        return false;
    }
    t.clear_requested = false;
    return true;
}

fn clear(t: Terminal&) -> bool { return clear_with(t, native_write); }

fn write_terminal_output(bytes: const u8[:], position: Position, visible: bool) -> bool {
    if bytes.len == 0 { return true; }
    if visible { return native_write_cursor(bytes, position.x, position.y) == 1; }
    return native_write(bytes) == 1;
}

// A child can overwrite cells on the same screen. Discard the native
// diff baseline on the first submission after returning to its parent.
// The previous frame remains available to callers until the next commit.
var resume_repaint: bool = false;

fn prepare_native_frame(t: Terminal&) {
    if t.active && !t.testing && resume_repaint {
        t.previous.valid = false;
        t.cursor_known = false;
        resume_repaint = false;
    }
}

fn flush_native(t: Terminal&, commit: bool = false) -> bool {
    let testing = t.testing;
    return t.submit_stream(commit) { out, plan, stream =>
        out.encode_ansi_stream(plan, stream) &&
            (testing || write_terminal_output(out[..], plan.cursor, plan.visible))
    };
}

fn flush(t: Terminal&) -> bool {
    t.prepare_native_frame();
    let ok = t.flush_native();
    if ok { t.publish_capture(); }
    return ok;
}

fn apply_buffer_with_cursor(t: Terminal&, position: Position, visible: bool = true) -> bool {
    t.prepare_native_frame();
    let ok = t.apply_with_cursor(position, visible) { session => session.flush_native(true) };
    if ok { t.publish_capture(); }
    return ok;
}

fn apply_buffer(t: Terminal&) -> bool {
    return t.apply_buffer_with_cursor(t.cursor_position, false);
}

fn try_draw<F>(t: Terminal&) -> bool {
    if !t.active { return false; }
    t.autoresize();
    var frame = t.get_frame();
    frame.cursor_visible = false;
    if !F(frame) { return false; }
    return t.apply_buffer_with_cursor(frame.cursor_position, frame.cursor_visible);
}

fn draw<F>(t: Terminal&) -> bool {
    return t.try_draw() { frame =>
        F(frame);
        true
    };
}
