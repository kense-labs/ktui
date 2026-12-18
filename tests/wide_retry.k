// Fail after every possible prefix of a delta, then resubmit the same frame.
import ktui from "..";

fn main() {
    let rows = ["        ", "abcdefgh", "界界界界", "x❤️界ab ", "❤️界abcd",
        "👩‍👩‍👩‍👩‍👩‍❤️ab👩‍👩‍👩‍👩‍👩‍❤️cd", "1️⃣2️⃣3️⃣4️⃣", "👩‍💻a👋🏽bc "];
    let area = ktui::rect(0, 0, 8, 1);
    var cases = 0;
    for before in rows {
        var a = ktui::buffer(area);
        a.set_string(0, 0, before, ktui::style().on(ktui::Color.Blue));
        for after in rows {
            var b = ktui::buffer(area);
            b.set_string(0, 0, after, ktui::style().underlined());
            let size = a.diff(b).len;
            for limit in (size + 1) {
                var t = ktui::Terminal { .. };
                var device = ktui::TestBackend { .. };
                device.test_backend(8, 1);
                t.terminal_for(device);
                defer t.restore();
                t.current.copy_buffer(a);
                assert(t.apply_buffer_to(device));
                device.assert_buffer(a);
                t.current.copy_buffer(b);
                assert(!t.apply_buffer_with() { updates, bytes =>
                    assert(updates.len == size);
                    assert(device.draw_updates(updates[..limit]));
                    false
                });
                assert(!t.previous.valid && !t.cursor_known && t.frame_count == 1);
                assert(t.completed_frame().buffer.render_to_string() == a.render_to_string());
                assert(t.apply_buffer_to(device));
                device.assert_buffer(b);
                assert(t.previous.valid && t.cursor_known && t.frame_count == 2);
                // Exercise streaming rejection at the same boundary, including
                // the final device flush after the last successful cell.
                t.current.copy_buffer(a);
                assert(t.apply_cells_to(device));
                t.current.copy_buffer(b);
                var visits = 0;
                assert(!t.apply_cells_to(device) { screen, plan, stream =>
                    let ok = stream.try_each_update() { update =>
                        visits++;
                        visits <= limit && screen.draw_updates([update])
                    };
                    assert(ok == (limit == size));
                    // Even a backend that mistakenly accepts an incomplete
                    // stream must not advance the committed frame.
                    !ok
                });
                assert(visits == (if limit == size { size } else { limit + 1 }));
                assert(t.frame_count == 3 && !t.previous.valid && !t.cursor_known);
                assert(t.completed_frame().buffer.render_to_string() == a.render_to_string());
                assert(t.apply_cells_to(device));
                device.assert_buffer(b);
                assert(t.frame_count == 4 && t.previous.valid && t.cursor_known && t.output.len == 0);
                cases++;
            }
        }
    }
    print(cases, " partial wide frame retries passed");
}
