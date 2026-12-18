// Exercise both the cursor-query and the caller-supplied inline origins.
import ktui from "..";
import os;

fn main() {
    var t = ktui::Terminal { .. };
    var known = false;
    var burst = false;
    for arg in args() {
        if arg == "--known" { known = true; }
        if arg == "--burst" { burst = true; }
    }
    let options = ktui::inline_options(2);
    if known { assert(t.init_with_cursor_position(options, ktui::Position { 7, 2 })); }
    else { assert(t.init_with_options(options)); }
    defer t.restore();
    assert(t.viewport_area() == ktui::rect(0, 2, 20, 2));
    if burst {
        let first, ready = ktui::poll_event(2000);
        assert(ready);
        match first {
            Paste p => {
                assert(p.text.len == 32774);
                for byte in p.text[..16384] { assert(byte == 'x'); }
                assert(p.text[16384..16390] == "\x1b[1;1R");
                for byte in p.text[16390..] { assert(byte == 'y'); }
            },
            _ => { assert(false); },
        }
        for cp in ['a', 'b'] {
            let next, ok = ktui::poll_event(2000);
            assert(ok);
            match next {
                Key k => { assert(k.key.code.is_char(cp as u32)); },
                _ => { assert(false); },
            }
        }
    }
    assert(t.draw() { f =>
        f.render_widget("first frame");
        f.set_cursor_position(ktui::Position { 5, 2 });
    });
    assert(t.clear());
    assert(t.completed_frame().buffer.cell(0, 2).symbol == "f");
    assert(t.draw() { f => f.render_widget("second frame"); });
    assert(t.completed_frame().area == ktui::rect(0, 0, 20, 6));
    assert(t.completed_frame().buffer.area == ktui::rect(0, 2, 20, 2));
    assert(t.insert_before(2) { rows =>
        rows.set_symbol(0, 0, "界");
        rows.set_symbol(1, 0, "!");
        rows.set_symbol(2, 0, "a");
        rows.set_symbol(19, 0, "界");
        rows.set_symbol(0, 1, "b");
    });
    assert(t.viewport_area() == ktui::rect(0, 4, 20, 2));
    assert(t.try_restore());
    print("inline cursor restored");
}
