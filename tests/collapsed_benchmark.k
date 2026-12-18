// k build tests/collapsed_benchmark.k -O3 -o /tmp/collapsed-bench
// Call the solver directly. A cache hit would conceal constraint allocation.
import ktui from "..";
import os;

fn main() {
    var cs: ktui::Constraint[>..] = [];
    for i in 65535 {
        if i % 3 == 0 { cs.push(ktui::constraint_min(1)); }
        else if i % 3 == 1 { cs.push(ktui::length(7)); }
        else { cs.push(ktui::fill(2)); }
    }
    let layout = ktui::horizontal(cs).with_spacing(1);
    let area = ktui::rect(30, 4, 0, 3);
    let runs = 128;
    var started = clock_ns();
    for i in runs + 2 {
        if i == 2 { started = clock_ns(); }
        let panes = layout.solve_layout(area);
        assert(panes.len == cs.len && panes[i] == area && panes[65534] == area);
    }
    print("ns/split=", (clock_ns() - started) / runs);
}
