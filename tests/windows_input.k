// Pure-K Windows Console record decoder tests (runs on macOS, Linux and Windows).
import ktui from "..";

var queue: ktui::WinRawRecord[64] = [ktui::WinRawRecord { .. }; 64];
var front: i64                    = 0;
var back:  i64                    = 0;
var screen_available = false;
var fake_ms: i64 = 0;

fn test_now() -> i64 { return fake_ms; }

fn test_size() -> ktui::Size, bool {
    if !screen_available { return ktui::Size { .. }, false; }
    return ktui::Size { width: 80, height: 24 }, true;
}

fn test_read(rec: ktui::WinRawRecord&, timeout_ms: i32) -> i32 {
    assert(timeout_ms == 0);
    if front >= back { return 0; }
    rec = queue[front];
    front++;
    return 1;
}

fn push_key(vk: i32, ch: u32, flags: u32, down: bool = true, repeats: i32 = 1, scan: i32 = 0) {
    queue[back] = ktui::WinRawRecord {
        event_type: ktui::WIN_KEY_EVENT,
        a:          if down { 1 } else { 0 },
        b:          repeats,
        c:          vk,
        d:          scan,
        e:          ch,
        f:          flags,
    };
    back++;
}

fn push_mouse(buttons: u32, flags: i32, mx: i32 = 0, my: i32 = 0, ctrl: u32 = 0) {
    let wl: i32 = if screen_available { 5 } else { 0 };
    let wt: i32 = if screen_available { 10 } else { 0 };
    queue[back] = ktui::WinRawRecord {
        event_type: ktui::WIN_MOUSE_EVENT,
        a:          mx,
        b:          my,
        c:          flags,
        e:          buttons,
        f:          ctrl,
        win_left:   wl,
        win_top:    wt,
    };
    back++;
}

fn push_focus(gained: bool) {
    queue[back] = ktui::WinRawRecord {
        event_type: ktui::WIN_FOCUS_EVENT,
        a:          if gained { 1 } else { 0 },
    };
    back++;
}

fn push_resize(w: i32, h: i32) {
    queue[back] = ktui::WinRawRecord {
        event_type: ktui::WIN_WINDOW_BUFFER_SIZE_EVENT,
        a:          w,
        b:          h,
    };
    back++;
}

fn push_menu() {
    queue[back] = ktui::WinRawRecord { event_type: 8 };
    back++;
}

fn poll(s: ktui::WinInput&, mouse: bool = true, motion: bool = true, focus: bool = true) -> ktui::PosixOutcome, u16, u16, ktui::ReadStatus {
    return ktui::win_poll_raw_with(s, 0, mouse, motion, focus, test_read, test_size, test_now);
}

fn test_capture_filters() {
    var s = ktui::WinInput { .. };
    front = 0; back = 0;
    screen_available = false;
    push_key(0, 0xD83D, 0);
    push_focus(false);
    push_mouse(ktui::WIN_BTN_RIGHT, 0);
    push_mouse(0, ktui::WIN_MOUSE_MOVED);
    let _, _, _, st0 = poll(s, false, false, false);
    assert(st0 == ktui::ReadStatus.Timeout);
    push_key(0, 0xDE00, 0);
    let o1, _, _, st1 = poll(s, false, false, false);
    assert(st1 == ktui::ReadStatus.Received && o1.kind == 0 && o1.value == 0x1F600);
    push_mouse(0, ktui::WIN_MOUSE_MOVED);
    push_mouse(ktui::WIN_BTN_LEFT, ktui::WIN_MOUSE_MOVED);
    push_mouse(0, 0);
    let o2, _, _, st2 = poll(s, true, false, false);
    assert(st2 == ktui::ReadStatus.Received && o2.kind == 1 && o2.detail == 2 && o2.value == 0);
    let o3, _, _, st3 = poll(s, true, false, false);
    assert(st3 == ktui::ReadStatus.Received && o3.kind == 1 && o3.detail == 1 && o3.value == 0);
    push_mouse(0, ktui::WIN_MOUSE_MOVED);
    let o4, _, _, st4 = poll(s, true, true, false);
    assert(st4 == ktui::ReadStatus.Received && o4.kind == 1 && o4.detail == 3);
    push_mouse(120 << 16, ktui::WIN_MOUSE_WHEELED);
    push_focus(true);
    let o5, _, _, st5 = poll(s, false, false, true);
    assert(st5 == ktui::ReadStatus.Received && o5.kind == 3);
    push_mouse(120 << 16, ktui::WIN_MOUSE_WHEELED);
    let o6, _, _, st6 = poll(s, true, false, false);
    assert(st6 == ktui::ReadStatus.Received && o6.kind == 1 && o6.detail == 5);
    let _, _, _, st7 = poll(s, true, true, true);
    assert(st7 == ktui::ReadStatus.Timeout);
}

fn main() {
    var s = ktui::WinInput { .. };
    front = 0; back = 0;
    screen_available = false;

    push_key(0x43, 3, ktui::WIN_LEFT_CTRL_PRESSED);
    let o0, _, _, st0 = poll(s);
    assert(st0 == ktui::ReadStatus.Received && o0.kind == 0 && o0.code == 24 && o0.value == 'c' && o0.modifiers == 2);

    push_key(0x41, 'a', ktui::WIN_RIGHT_ALT_PRESSED);
    let o1, _, _, st1 = poll(s);
    assert(st1 == ktui::ReadStatus.Received && o1.code == 24 && o1.value == 'a' && o1.modifiers == 4);

    push_key(0x09, 9, ktui::WIN_SHIFT_PRESSED);
    let o2, _, _, st2 = poll(s);
    assert(st2 == ktui::ReadStatus.Received && o2.code == 11 && o2.modifiers == 1);

    // Surrogate pair split across polls.
    push_key(0, 0xD83D, 0);
    let _, _, _, st3 = poll(s);
    assert(st3 == ktui::ReadStatus.Timeout);
    push_key(0, 0xDE00, 0);
    let o4, _, _, st4 = poll(s);
    assert(st4 == ktui::ReadStatus.Received && o4.code == 24 && o4.value == 0x1F600);

    // Unpaired high surrogate followed by unrelated key preserves both.
    push_key(0, 0xD83D, 0);
    push_key(0x25, 0, 0);
    let o5, _, _, st5 = poll(s);
    assert(st5 == ktui::ReadStatus.Received && o5.code == 24 && o5.value == 0xFFFD);
    let o6, _, _, st6 = poll(s);
    assert(st6 == ktui::ReadStatus.Received && o6.code == 2);

    // Lone low surrogate -> U+FFFD.
    push_key(0, 0xDE00, 0);
    let o7, _, _, st7 = poll(s);
    assert(st7 == ktui::ReadStatus.Received && o7.value == 0xFFFD);

    // Mouse down, drag, up.
    push_mouse(ktui::WIN_BTN_RIGHT, 0);
    push_mouse(ktui::WIN_BTN_RIGHT, ktui::WIN_MOUSE_MOVED);
    push_mouse(0, 0);
    let o8, _, _, st8 = poll(s);
    assert(st8 == ktui::ReadStatus.Received && o8.kind == 1 && o8.value == 1 && o8.detail == 0);
    let o9, _, _, st9 = poll(s);
    assert(st9 == ktui::ReadStatus.Received && o9.kind == 1 && o9.value == 1 && o9.detail == 2);
    let o10, _, _, st10 = poll(s);
    assert(st10 == ktui::ReadStatus.Received && o10.kind == 1 && o10.value == 1 && o10.detail == 1);
    let _, _, _, st11 = poll(s);
    assert(st11 == ktui::ReadStatus.Timeout);

    // Visible-window offset subtraction and negative clamping.
    screen_available = true;
    push_mouse(0, ktui::WIN_MOUSE_MOVED, 12, 13);
    let o12, _, _, st12 = poll(s);
    assert(st12 == ktui::ReadStatus.Received && o12.kind == 1 && o12.x == 7 && o12.y == 3 && o12.detail == 3);
    push_mouse(0, ktui::WIN_MOUSE_MOVED, 0, 0);
    let o13, _, _, st13 = poll(s);
    assert(st13 == ktui::ReadStatus.Received && o13.x == 0 && o13.y == 0);

    // Vertical & horizontal scroll wheels (signed 16-bit HIWORD).
    push_mouse(120 << 16, ktui::WIN_MOUSE_WHEELED);
    let o14, _, _, st14 = poll(s);
    assert(st14 == ktui::ReadStatus.Received && o14.detail == 5);
    let neg_wheel: u32 = ((65536 - 120) as u32) << 16;
    push_mouse(neg_wheel, ktui::WIN_MOUSE_HWHEELED);
    let o15, _, _, st15 = poll(s);
    assert(st15 == ktui::ReadStatus.Received && o15.detail == 6);

    // Window buffer size and focus events.
    push_resize(100, 40);
    let o16, rw16, rh16, st16 = poll(s);
    assert(st16 == ktui::ReadStatus.Received && o16.kind == 2 && rw16 == 80 && rh16 == 24);
    push_focus(true);
    let o17, _, _, st17 = poll(s);
    assert(st17 == ktui::ReadStatus.Received && o17.kind == 3);
    push_focus(false);
    let o18, _, _, st18 = poll(s);
    assert(st18 == ktui::ReadStatus.Received && o18.kind == 4);

    // Repeat batching & key release.
    push_key(0x51, 'q', 0, true, 2);
    let o19, _, _, st19 = poll(s);
    assert(st19 == ktui::ReadStatus.Received && o19.code == 24 && o19.value == 'q' && o19.detail == 1);
    let o20, _, _, st20 = poll(s);
    assert(st20 == ktui::ReadStatus.Received && o20.code == 24 && o20.value == 'q' && o20.detail == 1);
    push_key(0x51, 'q', 0, false, 1);
    let o21, _, _, st21 = poll(s);
    assert(st21 == ktui::ReadStatus.Received && o21.code == 24 && o21.value == 'q' && o21.detail == 2);

    // Ignore MENU_EVENT + max 65,535 repeat batch without reading next record.
    push_menu();
    push_key(0x7B, 0, ktui::WIN_SHIFT_PRESSED | ktui::WIN_LEFT_ALT_PRESSED, true, 65535);
    push_key(0x5A, 'z', 0);
    let pending = back - 1;
    for i in 65535 {
        let or, _, _, str = poll(s);
        assert(str == ktui::ReadStatus.Received && or.kind == 0 && or.code == 14 && or.value == 12);
        assert(or.detail == 1 && or.modifiers == 5 && front == pending);
    }
    let oz, _, _, stz = poll(s);
    assert(stz == ktui::ReadStatus.Received && oz.value == 'z' && oz.detail == 0 && oz.modifiers == 0);

    // Repeated surrogate pair.
    push_key(0, 0xD83D, ktui::WIN_SHIFT_PRESSED, true, 3);
    push_key(0, 0xDE00, ktui::WIN_SHIFT_PRESSED, true, 3);
    for i in 3 {
        let os, _, _, sts = poll(s);
        assert(sts == ktui::ReadStatus.Received && os.value == 0x1F600 && os.detail == 1 && os.modifiers == 1);
    }

    // Mismatched keyDown between high & low surrogate -> two U+FFFD events.
    push_key(0, 0xD83D, ktui::WIN_LEFT_ALT_PRESSED, true, 1);
    push_key(0, 0xDE00, 0, false, 1);
    let om1, _, _, stm1 = poll(s);
    assert(stm1 == ktui::ReadStatus.Received && om1.value == 0xFFFD && om1.modifiers == 4 && om1.detail == 0);
    let om2, _, _, stm2 = poll(s);
    assert(stm2 == ktui::ReadStatus.Received && om2.value == 0xFFFD && om2.modifiers == 0 && om2.detail == 2);
    let _, _, _, stm3 = poll(s);
    assert(stm3 == ktui::ReadStatus.Timeout);

    // Numpad, CapsLock, NumLock, Enhanced key, Media, Modifiers, Alt-numpad.
    push_key(0x64, '4', ktui::WIN_NUMLOCK_ON | ktui::WIN_CAPSLOCK_ON, true, 3);
    for i in 3 {
        let on, _, _, stn = poll(s);
        assert(stn == ktui::ReadStatus.Received && on.code == 24 && on.value == '4' && on.modifiers == 0);
        assert(on.detail == (1 | ktui::WIN_KEY_PAD | ktui::WIN_KEY_NUM | ktui::WIN_KEY_CAPS));
    }
    push_key(0x0D, 13, ktui::WIN_ENHANCED_KEY);
    let oe1, _, _, ste1 = poll(s);
    assert(ste1 == ktui::ReadStatus.Received && oe1.code == 1 && oe1.detail == ktui::WIN_KEY_PAD);
    push_key(0x25, 0, ktui::WIN_ENHANCED_KEY);
    let oe2, _, _, ste2 = poll(s);
    assert(ste2 == ktui::ReadStatus.Received && oe2.code == 2 && oe2.detail == 0);
    push_key(0x25, 0, 0);
    let oe3, _, _, ste3 = poll(s);
    assert(ste3 == ktui::ReadStatus.Received && oe3.code == 2 && oe3.detail == ktui::WIN_KEY_PAD);
    push_key(0xAF, 0, 0);
    let omv, _, _, stmv = poll(s);
    assert(stmv == ktui::ReadStatus.Received && omv.code == 25 && omv.value == 11 && omv.detail == 0);
    push_key(0xB3, 0, 0);
    let omp, _, _, stmp = poll(s);
    assert(stmp == ktui::ReadStatus.Received && omp.code == 25 && omp.value == 2);
    push_key(0x11, 0, ktui::WIN_ENHANCED_KEY, false, 1);
    let orc, _, _, strc = poll(s);
    assert(strc == ktui::ReadStatus.Received && orc.code == 26 && orc.value == 7 && orc.modifiers == 2 && orc.detail == 2);
    push_key(0x12, 0x00E9, 0, false, 1);
    let oan, _, _, stan = poll(s);
    assert(stan == ktui::ReadStatus.Received && oan.code == 24 && oan.value == 0x00E9 && oan.detail == 2);
    push_key(0x10, 0, 0, true, 1, 0x36);
    let ors, _, _, strs = poll(s);
    assert(strs == ktui::ReadStatus.Received && ors.code == 26 && ors.value == 6 && ors.modifiers == 1 && ors.detail == 0);
    let _, _, _, stend = poll(s);
    assert(stend == ktui::ReadStatus.Timeout);

    test_capture_filters();

    // Dynamic viewport resize detection via get_size() and fallback when get_size() fails.
    var sr = ktui::WinInput { last_width: 40, last_height: 12, .. };
    front = 0; back = 0;
    screen_available = true;
    let or1, rrw1, rrh1, rst1 = poll(sr);
    assert(rst1 == ktui::ReadStatus.Received && or1.kind == 2 && rrw1 == 80 && rrh1 == 24);
    screen_available = false;
    push_resize(64, 20);
    let or2, rrw2, rrh2, rst2 = poll(sr);
    assert(rst2 == ktui::ReadStatus.Received && or2.kind == 2 && rrw2 == 64 && rrh2 == 20);

    print("Pure-K Windows console record tests passed\n");
}
