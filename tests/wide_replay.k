// A frame reconstructed from updates must equal the current visible screen.
import ktui from "..";

fn main() {
    check_boundaries();
    check_ascii_runs();
    let strings = ["        ", "abcdefgh", "界界界界", "辑重重x", "a界b界cd",
        "❤️bc❤️de", "1️⃣2️⃣3️⃣4️⃣", "x❤️y❤️ab", " ❤️❤️❤️ ", "❤️❤️❤️❤️",
        "界 ❤️ab ", "👩‍💻a👋🏽bc ", "a界́́́́́́́́́́́́́́́́́́́́́́́́界abc", "👩‍👩‍👩‍👩‍👩‍❤️ab👩‍👩‍👩‍👩‍👩‍❤️cd"];
    let styles = [ktui::style(), ktui::style().on(ktui::Color.Blue), ktui::style().underlined()];
    let area = ktui::rect(0, 0, 8, 2);
    var backend = ktui::TestBackend { .. };
    backend.test_backend(8, 2);
    var count = 0;
    for before in strings {
        for old_style in styles {
            var a = ktui::buffer(area);
            a.set_string(0, 0, before, old_style);
            a.set_string(0, 1, "x❤️界ab ", old_style);
            for after in strings {
                for style in styles {
                    var b = ktui::buffer(area);
                    b.set_string(0, 0, after, style);
                    b.set_string(0, 1, "❤️界abcd", style);
                    backend.screen.copy_buffer(a);
                    assert(backend.draw_updates(a.diff(b)));
                    if backend.screen.render_to_string() != b.render_to_string() || backend.screen.diff(b).len > 0 {
                        print("before=", before, " after=", after, " got=", backend.screen.render_to_string(),
                            " expected=", b.render_to_string(), " diff=", backend.screen.diff(b).len);
                        assert(false);
                    }
                    backend.assert_buffer(b);
                    var t = ktui::Terminal { .. };
                    t.terminal(8, 2);
                    t.previous.copy_buffer(a);
                    t.current.copy_buffer(b);
                    var expected: u8[>..] = [];
                    ktui::encode_ansi(expected, t.frame_plan(), a.diff(b));
                    assert(t.flush() && t.output == expected);
                    t.restore();
                    count++;
                }
            }
        }
    }
    print(count, " wide frame replays passed");
}

fn check_boundaries() {
    let area = ktui::rect(0, 0, 3, 2);
    var previous = ktui::buffer(area);
    previous.set_string(0, 0, "abc", ktui::style());
    previous.content[0].set_diff_option(ktui::CellDiffOption.ForcedWidth { width: 65535 });
    previous.set_string(0, 1, "def", ktui::style());
    var next = ktui::buffer(area);
    next.set_string(0, 0, "x", ktui::style());
    let updates = previous.diff(next);
    assert(updates.len == 4 && updates[0].x == 0 && updates[0].y == 0);
    for i in 3 { assert(updates[i + 1].x == i && updates[i + 1].y == 1); }

    var backend = ktui::TestBackend { .. };
    backend.test_backend(3, 2);
    let malformed = [
        ktui::CellUpdate { x: 0, y: 0, cell: ktui::Cell { symbol: "a", .. }, .. },
        ktui::CellUpdate { x: 1, y: 0, cell: ktui::Cell { symbol: "b", chunks: 1, .. }, .. },
    ];
    assert(!backend.draw_updates(malformed));
    assert(backend.screen.render_to_string() == "   \n   ");
}

fn check_ascii_runs() {
    let area = ktui::rect(3, 5, 95, 2);
    var old = ktui::buffer(area);
    var next = ktui::buffer(area);
    for i in 95 {
        let byte = [(32 + i) as u8];
        old.set_string(3 + i, 5, byte, ktui::style());
        next.set_string(3 + i, 5, byte, ktui::style());
        old.set_string(3 + i, 6, byte, ktui::style());
        next.set_string(3 + i, 6, byte, ktui::style());
    }
    assert(old.diff(next).len == 0);
    // Distinct style descriptions can paint the same terminal attributes.
    next.content[1].style = ktui::reset_style();
    next.content[2].style = ktui::Style { add_modifier: ktui::BOLD, sub_modifier: ktui::BOLD, .. };
    next.content[3].style = ktui::underline_color(ktui::style(), ktui::Color.Green);
    next.content[94].symbol = "!";
    next.content[95].symbol = "~";
    next.content[96].set_diff_option(ktui::CellDiffOption.AlwaysUpdate);
    next.content[97].symbol = "z";
    next.content[97].set_diff_option(ktui::CellDiffOption.Skip);
    next.content[189].style = ktui::style().bold();
    let positions = [3, 94, 95, 96, 189];
    let delta = old.diff(next);
    assert(delta.len == positions.len);
    for i in positions.len {
        let p = next.pos_of(positions[i]);
        assert(delta[i].x == p.x && delta[i].y == p.y);
    }
    // Every prefix must stop at the rejected update, even over row edges.
    for limit in positions.len {
        var calls = 0;
        assert(!old.try_each_diff(next) { update =>
            assert(update.x == delta[calls].x && update.y == delta[calls].y);
            calls++;
            calls <= limit
        });
        assert(calls == limit + 1);
    }
    let all = next.all_updates();
    assert(all.len == 189 && all[97].x == 6 && all[97].y == 6);
}
