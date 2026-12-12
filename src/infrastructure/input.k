// Translate native input records and read status into domain events.
namespace ktui;

extern fn native_read_event(kind: i32&, code: u32&, value: u32&, modifiers: u8&, detail: u8&,
    x: u16&, y: u16&, width: u16&, height: u16&, text: u8[>..]&, timeout_ms: i32) -> i32 = "ktui_native_read_event";

// Standard input has a single consumer. Raw callers without a managed
// terminal keep the full event stream. Memory terminals never publish here.
var input_capture = InputCapture { .. };

extern fn native_read_captured(kind: i32&, code: u32&, value: u32&, modifiers: u8&, detail: u8&,
    x: u16&, y: u16&, width: u16&, height: u16&, text: u8[>..]&, timeout_ms: i32,
    mouse: i32, motion: i32, focus: i32) -> i32 = "ktui_native_read_captured";

fn publish_capture(t: const Terminal&) {
    if !t.testing {
        input_capture = InputCapture {
            alternate: t.previous_capture.alternate || t.is_fullscreen(),
            visible: t.cursor_visible, cursor: t.cursor_position,
            managed: true, mouse: t.mouse_capture, motion: t.mouse_motion,
            focus: t.focus_capture, paste: t.paste_capture,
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

fn poll_event_checked(timeout_ms: i64 = -1) -> Event.., ReadStatus {
    var native_kind: i32     = 0;
    var code:        u32     = 0;
    var value:       u32     = 0;
    var modifiers:   u8      = 0;
    var detail:      u8      = 0;
    var x:           u16     = 0;
    var y:           u16     = 0;
    var width:       u16     = 0;
    var height:      u16     = 0;
    var paste:       u8[>..] = [];
    let timeout: i32 = if timeout_ms < 0 { -1 } else if timeout_ms > 2147483647 { 2147483647 } else { timeout_ms as i32 };
    let status = native_read_captured(native_kind,code,value,modifiers,detail,x,y,width,height,paste,timeout,
        if input_capture.mouse { 1 } else { 0 }, if input_capture.motion { 1 } else { 0 },
        if input_capture.focus { 1 } else { 0 });
    if status == 0 { return Event.FocusLost, ReadStatus.Timeout; }
    if status < 0 { return Event.FocusLost, ReadStatus.InputError; }
    match native_kind {
        0 => {
            let out = Event.Key { key: KeyEvent {
                code: key_code_from_native(code, value), modifiers: modifiers, kind: key_kind_from_native(detail),
                state: detail >> 2,
            } };
            return out, ReadStatus.Received;
        },
        1 => {
            let out = Event.Mouse { kind: mouse_kind_from_native(detail), button: mouse_button_from_native(value),
                x: x, y: y, modifiers: modifiers };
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

fn poll_event(timeout_ms: i64 = -1) -> Event.., bool {
    let event, status = poll_event_checked(timeout_ms);
    return event, status == ReadStatus.Received;
}

fn read_event() -> Event.., bool { return poll_event(-1); }
