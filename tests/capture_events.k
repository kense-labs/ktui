// The host sends both disabled and enabled reports in the same burst.
import ktui from "..";

fn expect_char(ch: u32) {
    let event, status = ktui::poll_event_checked(2000);
    assert(status == ktui::ReadStatus.Received);
    match event {
        Key k => { assert(k.key.code.is_char(ch) && k.key.modifiers == 0); },
        _ => { assert(false); },
    }
}

fn expect_mouse(kind: ktui::MouseEventKind) {
    let event, status = ktui::poll_event_checked(2000);
    assert(status == ktui::ReadStatus.Received);
    match event {
        Mouse m => { assert(m.kind == kind && m.x == 2 && m.y == 3); },
        _ => { assert(false); },
    }
}

fn main() {
    var t = ktui::Terminal { .. };
    assert(t.init());
    defer t.restore();
    assert(ktui::native_write("READY") == 1);
    expect_mouse(ktui::MouseEventKind.Drag);
    assert(t.set_mouse_motion(true));
    expect_mouse(ktui::MouseEventKind.Moved);
    assert(t.set_mouse_capture(false) && t.set_focus_capture(false));
    expect_char('a');
    var nested = ktui::Terminal { .. };
    assert(nested.init_with_options(ktui::fixed_options(ktui::rect(0,0,5,1))));
    expect_mouse(ktui::MouseEventKind.Down);
    let focus,ok = ktui::poll_event(2000);
    assert(ok);
    match focus { FocusGained => {}, _ => { assert(false); }, }
    assert(nested.try_restore());
    expect_char('b');
    assert(t.set_mouse_motion(true) && t.set_focus_capture(true));
    expect_mouse(ktui::MouseEventKind.Moved);
    let lost,received = ktui::poll_event(2000);
    assert(received);
    match lost { FocusLost => {}, _ => { assert(false); }, }
    assert(t.set_mouse_motion(false));
    expect_mouse(ktui::MouseEventKind.ScrollUp);
    assert(t.set_mouse_capture(false) && t.set_focus_capture(false));
    assert(ktui::native_write("DRAIN") == 1);
    let _,status = ktui::poll_event_checked(100);
    assert(status == ktui::ReadStatus.Timeout);
    assert(ktui::native_write("TIMEOUT") == 1);
    expect_char('q');
    assert(t.try_restore());
    assert(!t.set_mouse_capture(true) && !t.set_focus_capture(true));
    assert(ktui::native_write("DONE") == 1);
}
