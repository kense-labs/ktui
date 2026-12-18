// k build tests/weighted_benchmark.k -O3 -o /tmp/weighted-bench
// Bypass the layout cache and consume the final coordinate of each split.
import ktui from "..";
import os;

fn main() {
    for n in [2, 20, 200, 2000, 20000] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::fill());
        let layout = ktui::horizontal(cs);
        let area = ktui::rect(0, 0, 41, 1);
        let runs = 1000000 / n;
        var start = clock_ns();
        var total = 0;
        for i in runs + 2 {
            if i == 2 { start = clock_ns(); }
            let panes = layout.solve_layout(area);
            total += panes[n - 1].right();
        }
        let average = (clock_ns() - start) / runs;
        assert(total == (runs + 2) * 41);
        print(n, " ", average);
    }
}
