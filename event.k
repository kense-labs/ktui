// Keyboard, mouse, resize, focus and paste events decoded by the native TTY shim.
namespace ktui;

let SHIFT:   u8 = 1;
let CONTROL: u8 = 2;
let ALT:     u8 = 4;
let SUPER:   u8 = 8;
let HYPER:   u8 = 16;
let META:    u8 = 32;

enum KeyCode {
    Backspace, Enter, Left, Right, Up, Down, Home, End, PageUp, PageDown,
    Tab, BackTab, Delete, Insert, F { number: u8 }, Null, Esc, CapsLock,
    ScrollLock, NumLock, PrintScreen, Pause, Menu, KeypadBegin, Char { ch: u32 },
}
enum KeyEventKind { Press, Repeat, Release }
struct KeyEvent {
    code:      KeyCode      = KeyCode.Null,
    modifiers: u8           = 0,
    kind:      KeyEventKind = KeyEventKind.Press,
}

enum MouseButton { Left, Right, Middle, None }
enum MouseEventKind { Down, Up, Drag, Moved, ScrollDown, ScrollUp, ScrollLeft, ScrollRight }

enum Event {
    Key { key: KeyEvent },
    Mouse { kind: MouseEventKind, button: MouseButton, x: u16, y: u16, modifiers: u8 },
    Resize { width: u16, height: u16 },
    FocusGained,
    FocusLost,
    Paste { text: u8[] },
}

extern fn native_read_event(kind: i32&, code: u32&, value: u32&, modifiers: u8&, detail: u8&,
    x: u16&, y: u16&, width: u16&, height: u16&, text: u8[>..]&, timeout_ms: i32) -> i32 = "ktui_native_read_event";

fn key(code: KeyCode, modifiers: u8 = 0) -> Event.. {
    let out = Event.Key { key: KeyEvent { code: code, modifiers: modifiers, .. } };
    return out;
}
fn char_key(ch: u32, modifiers: u8 = 0) -> Event.. { key(KeyCode.Char { ch: ch }, modifiers) }
fn is_char(code: KeyCode, ch: u32) -> bool {
    match code {
        Char c => c.ch == ch,
        _ => false,
    }
}

fn is_key(event: const Event..&, code: KeyCode) -> bool {
    match event {
        Key k => k.key.code == code,
        _ => false,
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
        _ => KeyCode.Null,
    }
}

fn key_kind_from_native(detail: u8) -> KeyEventKind {
    if detail == 1 { return KeyEventKind.Repeat; }
    if detail == 2 { return KeyEventKind.Release; }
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

// The bool is false on timeout or input error; use a negative timeout to block.
fn poll_event(timeout_ms: i64 = -1) -> Event.., bool {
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
    let status = native_read_event(native_kind, code, value, modifiers, detail, x, y, width, height, paste, timeout);
    if status != 1 { return Event.FocusLost, false; }
    match native_kind {
        0 => {
            let out = Event.Key { key: KeyEvent {
                code: key_code_from_native(code, value), modifiers: modifiers, kind: key_kind_from_native(detail),
            } };
            return out, true;
        },
        1 => {
            let out = Event.Mouse { kind: mouse_kind_from_native(detail), button: mouse_button_from_native(value),
                x: x, y: y, modifiers: modifiers };
            return out, true;
        },
        2 => {
            let out = Event.Resize { width: width, height: height };
            return out, true;
        },
        3 => { return Event.FocusGained, true; },
        4 => { return Event.FocusLost, true; },
        5 => {
            let out = Event.Paste { text: copy(paste) };
            return out, true;
        },
        _ => { return Event.FocusLost, false; },
    }
}

fn read_event() -> Event.., bool { return poll_event(-1); }
