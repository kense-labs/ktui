// Build with -O3. Each layout runs once off the threshold and once on it.
import ktui from "..";
import os;

fn main() {
    let cs = [ktui::ratio(108,200),ktui::ratio(49,200),ktui::ratio(43,200)];
    let right = [ktui::ratio(144,200),ktui::ratio(27,200),ktui::constraint_max(2)];
    let centered = [ktui::ratio(118,200),ktui::ratio(56,200),ktui::constraint_max(2)];
    let shares = [ktui::ratio(27,200),ktui::ratio(161,200),ktui::constraint_max(0)];
    measure(ktui::horizontal(shares).with_flex(ktui::Flex.SpaceBetween),3,"SpaceBetween");
    measure(ktui::horizontal(shares).with_flex(ktui::Flex.SpaceEvenly),3,"SpaceEvenly");
    measure(ktui::horizontal(shares).with_flex(ktui::Flex.SpaceAround),3,"SpaceAround");
    measure(ktui::horizontal(cs).with_spacing(1),9,"Start");
    measure(ktui::horizontal(right).with_flex(ktui::Flex.End).with_spacing(1),33,"End");
    measure(ktui::horizontal(centered).with_flex(ktui::Flex.Center).with_spacing(1),25,"Center");
}

fn measure(layout: ktui::Layout, boundary: i64, label: const u8[:]) {
    for width in [boundary+1,boundary] {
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
            print(label," ",width," ",cached," ",elapsed/runs," ",total);
        }
    }
}
