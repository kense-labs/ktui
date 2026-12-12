// Input events and key semantics independent of terminal encoding.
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

enum ReadStatus { Received, Timeout, InputError }
