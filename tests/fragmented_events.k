// The PTY host sends the next fragment only after a poll has timed out.
import ktui from "..";

fn mark(tag: const u8[:]) { assert(ktui::native_write(tag) == 1); }

fn timeout(tag: const u8[:]) {
    let _, status = ktui::poll_event_checked(100);
    assert(status == ktui::ReadStatus.Timeout);
    mark(tag);
}

fn character(cp: u32, mods: u8 = 0) {
    let event, status = ktui::poll_event_checked(2000);
    assert(status == ktui::ReadStatus.Received);
    match event {
        Key k => { assert(k.key.code.is_char(cp) && k.key.modifiers == mods); },
        _ => { assert(false); },
    }
}

fn main() {
    assert(ktui::native_enable_raw() == 1);
    defer ktui::native_disable_raw();
    mark("READY");
    character('s');
    timeout("UTF8");
    character(0x754C);
    timeout("ALT");
    character(0x1F600, ktui::ALT);
    timeout("CSI");
    let key, ok = ktui::poll_event(2000);
    assert(ok);
    match key {
        Key k => { assert(k.key.code == ktui::KeyCode.Up && k.key.modifiers == ktui::CONTROL); },
        _ => { assert(false); },
    }
    timeout("MOUSE");
    let mouse, received = ktui::poll_event(2000);
    assert(received);
    match mouse {
        Mouse m => { assert(m.x == 2 && m.y == 3 && m.kind == ktui::MouseEventKind.Down); },
        _ => { assert(false); },
    }
    timeout("PASTE");
    timeout("TAIL");
    let paste, got = ktui::poll_event(2000);
    assert(got);
    match paste {
        Paste p => { assert(p.text == "hello\x1b[201!\x1b[20\x1b世界"); },
        _ => { assert(false); },
    }
    character('z');
    character(0xFFFD);
    character('a');
    timeout("CANCEL");
    assert(ktui::native_disable_raw() == 1 && ktui::native_enable_raw() == 1);
    mark("RESET");
    character('q');
    let _, partial = ktui::poll_event_checked(0);
    assert(partial == ktui::ReadStatus.Timeout);
    mark("PARTIAL");
    let resized, changed = ktui::poll_event(2000);
    assert(changed);
    match resized {
        Resize r => { assert(r.width == 42 && r.height == 11); },
        _ => { assert(false); },
    }
    mark("RESIZED");
    let long, complete = ktui::poll_event(3000);
    assert(complete);
    match long {
        Paste p => {
            assert(p.text.len == 16384);
            for byte, i in p.text { assert(byte == (if i % 2 == 0 { 'a' } else { 'b' })); }
        },
        _ => { assert(false); },
    }
    let empty, next = ktui::poll_event(2000);
    assert(next);
    match empty {
        Paste p => { assert(p.text.len == 0); },
        _ => { assert(false); },
    }
    character('x');
    mark("DONE");
}
