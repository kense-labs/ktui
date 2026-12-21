// Isolate circle rasterization on a 120 by 40 Braille canvas.
import ktui from "..";
import os;

fn measure(x: f64, radius: f64, runs: i64) {
    var buf = ktui::buffer(ktui::rect(0, 0, 120, 40));
    let plot = ktui::canvas(0.0, 120.0, 0.0, 40.0).with_canvas_marker(ktui::Marker.Braille);
    let pen = ktui::styled(ktui::Color.Cyan);
    var start = clock_ns();
    for i in (runs + 3) {
        if i == 3 { start = clock_ns(); }
        ktui::render_canvas(buf, buf.area, plot) { ctx =>
            ctx.draw_circle(ktui::DataPoint { x, 20.0 }, radius, pen);
        }
    }
    print(radius, " ", (clock_ns() - start) / runs);
}

fn main() {
    measure(60.0, 2.0, 1000);
    measure(60.0, 18.0, 300);
    measure(-9999.0, 10000.0, 5);
}
