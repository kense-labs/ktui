// Translate native input records and read status into domain events.
namespace ktui;

// Standard input has a single consumer. Raw callers without a managed
// terminal keep the full event stream. Memory terminals never publish here.
var input_capture = InputCapture { .. };

fn publish_capture(t: const Terminal&) {
    if !t.testing {
        input_capture = InputCapture {
            alternate: t.previous_capture.alternate || t.is_fullscreen(),
            visible:   t.cursor_visible, cursor: t.cursor_position,
            managed:   true, mouse: t.mouse_capture, motion: t.mouse_motion,
            focus:     t.focus_capture, paste: t.paste_capture,
        };
    }
}

fn key_code_from_native(code: u32, value: u32) -> KeyCode {
    match code {
        0 => KeyCode.Backspace,
        1 => KeyCode.Enter,
        2 => KeyCode.Left,
        3 => KeyCode.Right,
        4 => KeyCode.Up,
        5 => KeyCode.Down,
        6 => KeyCode.Home,
        7 => KeyCode.End,
        8 => KeyCode.PageUp,
        9 => KeyCode.PageDown,
        10 => KeyCode.Tab,
        11 => KeyCode.BackTab,
        12 => KeyCode.Delete,
        13 => KeyCode.Insert,
        14 => KeyCode.F { number: value as u8 },
        15 => KeyCode.Null,
        16 => KeyCode.Esc,
        17 => KeyCode.CapsLock,
        18 => KeyCode.ScrollLock,
        19 => KeyCode.NumLock,
        20 => KeyCode.PrintScreen,
        21 => KeyCode.Pause,
        22 => KeyCode.Menu,
        23 => KeyCode.KeypadBegin,
        24 => KeyCode.Char { ch: value },
        25 => {
            let keys = [
                MediaKeyCode.Play, MediaKeyCode.Pause,
                MediaKeyCode.PlayPause, MediaKeyCode.Reverse,
                MediaKeyCode.Stop, MediaKeyCode.FastForward,
                MediaKeyCode.Rewind, MediaKeyCode.TrackNext,
                MediaKeyCode.TrackPrevious, MediaKeyCode.Record,
                MediaKeyCode.LowerVolume, MediaKeyCode.RaiseVolume,
                MediaKeyCode.MuteVolume,
            ];
            if value >= keys.len { return KeyCode.Null; }
            KeyCode.Media { code: keys[value] }
        },
        26 => {
            let keys = [
                ModifierKeyCode.LeftShift, ModifierKeyCode.LeftControl,
                ModifierKeyCode.LeftAlt, ModifierKeyCode.LeftSuper,
                ModifierKeyCode.LeftHyper, ModifierKeyCode.LeftMeta,
                ModifierKeyCode.RightShift, ModifierKeyCode.RightControl,
                ModifierKeyCode.RightAlt, ModifierKeyCode.RightSuper,
                ModifierKeyCode.RightHyper, ModifierKeyCode.RightMeta,
                ModifierKeyCode.IsoLevel3Shift, ModifierKeyCode.IsoLevel5Shift,
            ];
            if value >= keys.len { return KeyCode.Null; }
            KeyCode.Modifier { code: keys[value] }
        },
        _ => KeyCode.Null,
    }
}

fn key_kind_from_native(detail: u8) -> KeyEventKind {
    if (detail & 3) == 1 { return KeyEventKind.Repeat; }
    if (detail & 3) == 2 { return KeyEventKind.Release; }
    return KeyEventKind.Press;
}

fn mouse_kind_from_native(detail: u8) -> MouseEventKind {
    match detail {
        0 => MouseEventKind.Down,
        1 => MouseEventKind.Up,
        2 => MouseEventKind.Drag,
        3 => MouseEventKind.Moved,
        4 => MouseEventKind.ScrollDown,
        5 => MouseEventKind.ScrollUp,
        6 => MouseEventKind.ScrollLeft,
        _ => MouseEventKind.ScrollRight,
    }
}

fn mouse_button_from_native(value: u32) -> MouseButton {
    match value {
        0 => MouseButton.Left,
        1 => MouseButton.Right,
        2 => MouseButton.Middle,
        _ => MouseButton.None,
    }
}

fn event_from_outcome(outcome: PosixOutcome, width: u16, height: u16, paste: const u8[>..]&) -> Event.., ReadStatus {
    match outcome.kind {
        0 => {
            let out = Event.Key { key: KeyEvent {
                code: key_code_from_native(outcome.code, outcome.value), modifiers: outcome.modifiers,
                kind: key_kind_from_native(outcome.detail), state: outcome.detail >> 2,
            } };
            return out, ReadStatus.Received;
        },
        1 => {
            let out = Event.Mouse { kind: mouse_kind_from_native(outcome.detail),
                button: mouse_button_from_native(outcome.value),
                x: outcome.x, y: outcome.y, modifiers: outcome.modifiers };
            return out, ReadStatus.Received;
        },
        2 => {
            let out = Event.Resize { width: width, height: height };
            return out, ReadStatus.Received;
        },
        3 => { return Event.FocusGained, ReadStatus.Received; },
        4 => { return Event.FocusLost, ReadStatus.Received; },
        5 => {
            let out = Event.Paste { text: copy(paste) };
            return out, ReadStatus.Received;
        },
        _ => { return Event.FocusLost, ReadStatus.InputError; },
    }
}

fn poll_event_checked_with(uses_vt: bool, timeout_ms: i64) -> Event.., ReadStatus {
    var paste: u8[>..] = [];
    if uses_vt {
        posix_sync_raw(posix_input);
        let outcome, rw, rh, status = posix_poll_raw_with(posix_input, timeout_ms,
            input_capture.mouse, input_capture.motion, input_capture.focus, paste,
            native_read_raw, terminal_size, posix_monotonic_ms);
        if status != ReadStatus.Received { return Event.FocusLost, status; }
        return event_from_outcome(outcome, rw, rh, paste);
    }
    win_sync_raw(win_input);
    let outcome, rw, rh, status = win_poll_raw_with(win_input, timeout_ms,
        input_capture.mouse, input_capture.motion, input_capture.focus,
        win_native_read_record, terminal_size, posix_monotonic_ms);
    if status != ReadStatus.Received { return Event.FocusLost, status; }
    return event_from_outcome(outcome, rw, rh, paste);
}

fn poll_event_checked(timeout_ms: i64 = -1) -> Event.., ReadStatus {
    return poll_event_checked_with(native_uses_vt_input() != 0, timeout_ms);
}

fn poll_event(timeout_ms: i64 = -1) -> Event.., bool {
    let event, status = poll_event_checked(timeout_ms);
    return event, status == ReadStatus.Received;
}

fn read_event() -> Event.., bool { return poll_event(-1); }
