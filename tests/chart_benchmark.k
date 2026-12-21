// Plot one diagonal with progressively denser samples on the same grid.
import ktui from "..";
import os;

fn measure(count: i64) {
    var data: ktui::DataPoint[>..] = [];
    for i in count {
        let v = (i as f64) / (count - 1);
        data.push(ktui::DataPoint { v, v });
    }
    let lines = [ktui::line_dataset(data, ktui::styled(ktui::Color.Cyan))];
    let chart = ktui::chart(lines).with_axes(ktui::axis(0.0, 1.0), ktui::axis(0.0, 1.0));
    var buf = ktui::buffer(ktui::rect(0, 0, 120, 40));
    let runs = if count > 1000 { 100 } else { 500 };
    var start = clock_ns();
    for i in (runs + 3) {
        if i == 3 { start = clock_ns(); }
        ktui::render_chart(buf, buf.area, chart);
    }
    let elapsed = clock_ns() - start;
    assert(buf.cell(0, 39).symbol == "•" && buf.cell(119, 0).symbol == "•");
    print(count, " samples ns/frame=", elapsed / runs);
}

fn main() { for count in [16, 256, 4096] { measure(count); } }
