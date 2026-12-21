// Append one screen row per scroll, including the cost of growing history.
import ktui from "..";
import os;

fn measure(rows: i64) {
    var device = ktui::TestBackend { .. };
    device.test_backend(80, 2);
    let start = clock_ns();
    for i in rows {
        device.screen.set_string(0, 0, "entry", ktui::style());
        device.scroll_region_up(0, 2, 1);
    }
    let elapsed = clock_ns() - start;
    assert(device.scrollback.area.height == rows);
    for i in rows { assert(device.scrollback.cell(0, i).symbol == "e"); }
    print(rows, " lines ns/line=", elapsed / rows);
}

fn main() {
    measure(100);
    measure(500);
    measure(1000);
}
