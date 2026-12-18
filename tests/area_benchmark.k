// Steep filled segments in a narrow Braille chart. Excludes terminal I/O.
import ktui from "..";
import os;

fn measure(height: i64, steps: i64) {
    let area = ktui::rect(0, 0, 4, height);
    var b = ktui::buffer(area);
    let c = ktui::canvas(0.0, 3.0, 0.0, 1.0);
    let start_point = ktui::DataPoint { 0.0, 1.0 };
    let end_point = ktui::DataPoint { 3.0, 0.0 };
    var start = clock_ns();
    for i in (steps + 2) {
        if i == 2 { start = clock_ns(); }
        ktui::render_canvas(b, area, c) { ctx =>
            ctx.draw_filled_line(start_point, end_point, 0.0, ktui::styled(ktui::Color.Red));
        };
    }
    let elapsed = clock_ns() - start;
    assert(b.cell(0, 0).style.fg == ktui::Color.Red);
    assert(b.cell(3, height - 1).style.fg == ktui::Color.Red);
    print(height, " rows ns/frame=", elapsed / steps);
}
fn main() {
    measure(16, 100);
    measure(64, 12);
    measure(256, 3);
}
