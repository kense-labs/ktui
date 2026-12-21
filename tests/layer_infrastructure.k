import ktui from "..";

fn main() {
    var t = ktui::Terminal { .. };
    var screen = ktui::TestBackend { .. };
    screen.test_backend(3, 1);
    t.terminal_for(screen);
    assert(t.draw_to(screen) { frame =>
        frame.buffer.set_string(0, 0, "abc", ktui::Style { .. });
    });
    assert(screen.screen.render_to_string() == "abc");
    assert(t.output_bytes().len > 0 && t.frame_count == 1);
    for ok in [true, false] {
        let normal = ktui::session_body(t) { session => ok };
        match normal {
            Returned r => { assert(r.ok == ok); },
            Panicked => { assert(false); },
        }
    }
    var unwound = false;
    let failure = ktui::session_body(t) { session =>
        defer { unwound = true; }
        var message: u8[>..] = [];
        format(message, "failed frame ", session.frame_count);
        if session.active { ktui::panic(message); }
        false
    };
    assert(unwound);
    match failure {
        Returned => { assert(false); },
        Panicked p => { assert(p.message == "failed frame 1"); },
    }
}
