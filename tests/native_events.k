import ktui from "..";

fn main() {
    var terminal = ktui::Terminal { .. };
    if !ktui::init(terminal) { return; }
    defer ktui::restore(terminal);
    assert(terminal.set_mouse_motion(true));
    assert(terminal.set_extended_keyboard(true));
    assert(terminal.set_extended_keyboard(true));
    assert(terminal.draw() { frame => frame.render_widget("❤️bc👩‍👩‍👩‍👩‍👩‍❤️de"); });
    let cpos, cok = ktui::cursor_position();
    assert(cok && cpos.x == 0 && cpos.y == 19);
    var pre_cpr_char = false;
    var pre_cpr_up = false;
    var mouse_middle = false;
    var mouse_right = false;
    var alt_o_count = 0;
    var alt_lb_count = 0;
    var fast_right = false;
    var fast_left = false;
    var interrupted_down = false;
    var kitty_ctrl_a = false;
    var xterm_ctrl_x = false;
    var ctrl_up_repeat = false;
    var wheel_up = false;
    var wheel_left = false;
    var moved = false;
    var released = false;
    var before_reply = false;
    var pasted = false;
    var utf8 = false;
    var f6 = false;
    var f12 = false;
    var alt_enter = false;
    var alt_bs = false;
    var alt_ctrl_a = false;
    var ctrl_space = false;
    var kitty_slash_shift_press = false;
    var x10_up = false;
    var advanced = 0;
    var running = true;
    while running {
        let event, ok = ktui::poll_event(2000);
        assert(ok);
        match event {
            Key key_event => {
                let code = key_event.key.code;
                let k = key_event.key;
                let expected_f: ktui::KeyCode = ktui::KeyCode.F { number: 35 };
                if code == expected_f {
                    assert(advanced == 0 && k.state == ktui::CAPS_LOCK && k.kind == ktui::KeyEventKind.Repeat);
                    advanced++;
                }
                if code.is_char('4') {
                    assert(advanced == 1 && k.state == (ktui::KEYPAD | ktui::NUM_LOCK) && k.modifiers == 0);
                    advanced++;
                }
                let expected_media: ktui::KeyCode = ktui::KeyCode.Media { code: ktui::MediaKeyCode.RaiseVolume };
                if code == expected_media {
                    assert(advanced == 2 && k.kind == ktui::KeyEventKind.Release && k.state == 0);
                    advanced++;
                }
                let expected_modifier: ktui::KeyCode = ktui::KeyCode.Modifier { code: ktui::ModifierKeyCode.RightControl };
                if code == expected_modifier {
                    assert(advanced == 3 && k.modifiers == ktui::CONTROL && k.kind == ktui::KeyEventKind.Release);
                    advanced++;
                }
                assert(code != ktui::KeyCode.Null && code != ktui::KeyCode.Esc);
                if ktui::is_char(code, 'p') { pre_cpr_char = true; }
                if code == ktui::KeyCode.Up && key_event.key.modifiers == 0 &&
                    key_event.key.kind == ktui::KeyEventKind.Press { pre_cpr_up = true; }
                if code == ktui::KeyCode.Down && key_event.key.modifiers == 0 { interrupted_down = true; }
                if code == ktui::KeyCode.Right && key_event.key.modifiers == 0 { fast_right = true; }
                if code == ktui::KeyCode.Left && key_event.key.modifiers == 0 { fast_left = true; }
                if ktui::is_char(code, 'O') && key_event.key.modifiers == ktui::ALT { alt_o_count++; }
                if ktui::is_char(code, '[') && key_event.key.modifiers == ktui::ALT { alt_lb_count++; }
                if ktui::is_char(code, 'a') && key_event.key.modifiers == ktui::CONTROL { kitty_ctrl_a = true; }
                if ktui::is_char(code, 'a') && key_event.key.modifiers == (ktui::CONTROL | ktui::ALT) { alt_ctrl_a = true; }
                if ktui::is_char(code, ' ') && key_event.key.modifiers == ktui::CONTROL { ctrl_space = true; }
                if code == ktui::KeyCode.Enter && key_event.key.modifiers == ktui::ALT { alt_enter = true; }
                if code == ktui::KeyCode.Backspace && key_event.key.modifiers == ktui::ALT { alt_bs = true; }
                if ktui::is_char(code, '/') && key_event.key.modifiers == ktui::SHIFT &&
                    key_event.key.kind == ktui::KeyEventKind.Press { kitty_slash_shift_press = true; }
                if ktui::is_char(code, 'x') && key_event.key.modifiers == ktui::CONTROL { xterm_ctrl_x = true; }
                if code == ktui::KeyCode.Up && key_event.key.modifiers == ktui::CONTROL &&
                    key_event.key.kind == ktui::KeyEventKind.Repeat { ctrl_up_repeat = true; }
                match code {
                    F f => {
                        assert(f.number != 3);
                        if f.number == 6 { f6 = true; }
                        if f.number == 12 { f12 = true; }
                    },
                    _ => {},
                }
                if ktui::is_char(code, 0x754C) { utf8 = true; }
                if ktui::is_char(code, 'q') { running = false; }
            },
            Mouse mouse => {
                if mouse.kind == ktui::MouseEventKind.ScrollUp && mouse.x == 2 && mouse.y == 3 &&
                    mouse.button == ktui::MouseButton.None { wheel_up = true; }
                if mouse.kind == ktui::MouseEventKind.ScrollLeft { wheel_left = true; }
                if mouse.kind == ktui::MouseEventKind.Moved { moved = true; }
                if mouse.kind == ktui::MouseEventKind.Up && mouse.button == ktui::MouseButton.Left { released = true; }
                if mouse.kind == ktui::MouseEventKind.Down && mouse.button == ktui::MouseButton.Middle &&
                    mouse.x == 2 && mouse.y == 3 { mouse_middle = true; }
                if mouse.kind == ktui::MouseEventKind.Down && mouse.button == ktui::MouseButton.Right &&
                    mouse.x == 2 && mouse.y == 3 { mouse_right = true; }
                if mouse.kind == ktui::MouseEventKind.Up && mouse.button == ktui::MouseButton.None &&
                    mouse.x == 0 && mouse.y == 0 { x10_up = true; }
            },
            Paste paste => {
                if paste.text == "a\x1b[2;3Rb" { before_reply = true; }
                if paste.text == "hello\n" { pasted = true; } },
            _ => {},
        }
    }
    assert(advanced == 4);
    assert(pre_cpr_char && pre_cpr_up && mouse_middle && mouse_right && alt_o_count >= 2 && alt_lb_count >= 2 &&
        fast_right && fast_left && interrupted_down && kitty_ctrl_a && xterm_ctrl_x && ctrl_up_repeat &&
        wheel_up && wheel_left && moved && released && before_reply && pasted && utf8 && f6 && f12 && alt_enter &&
        alt_bs && alt_ctrl_a && ctrl_space && kitty_slash_shift_press && x10_up);
    ktui::restore(terminal);
    print("native event probe passed");
}
