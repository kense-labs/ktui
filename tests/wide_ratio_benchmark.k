// k build tests/wide_ratio_benchmark.k -O3 -o /tmp/wide-ratio-bench
// Exercise the overflowing scale * prefix case without the layout cache.
import ktui from "..";
import os;

fn main() {
    for n in [2000, 20000, 65535] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::fill(1));
        cs[0] = ktui::ratio(536870913, 4294967291);
        let layout = ktui::horizontal(cs);
        let area = ktui::rect(0, 0, 65535, 1);
        let runs = 500000 / n;
        var start = clock_ns();
        var total = 0;
        for i in runs + 2 {
            if i == 2 { start = clock_ns(); }
            let panes = layout.solve_layout(area);
            total += panes[n - 1].right();
        }
        let avg = (clock_ns() - start) / runs;
        assert(total == (runs + 2) * 65535);
        print(n, " ", avg);
    }
}
