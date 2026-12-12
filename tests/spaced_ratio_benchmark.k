// Build with -O3. Width 9 hits a rounding boundary, width 10 misses it.
import ktui from "..";
import os;

fn main() {
    let cs = [ktui::ratio(108,200),ktui::ratio(49,200),ktui::ratio(43,200)];
    let layout = ktui::horizontal(cs).with_spacing(1);
    for width in [10,9] {
        let area = ktui::rect(0,0,width,1);
        let expected = layout.solve_layout(area)[2].width;
        for cached in [false,true] {
            ktui::init_layout_cache(8);
            let runs = 50000;
            var total = 0;
            var started = clock_ns();
            for i in runs+100 {
                if i == 100 { started = clock_ns(); }
                if cached { total += layout.split(area)[2].width; }
                else { total += layout.solve_layout(area)[2].width; }
            }
            let elapsed = clock_ns()-started;
            assert(total == (runs+100)*expected);
            print(width," ",cached," ",elapsed/runs," ",total);
        }
    }
}
