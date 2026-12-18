// Run with k build tests/layout_benchmark.k -O3 -o /tmp/layout-bench.
// Measure the contested path directly so neither the LRU nor a fallback
// allocator can mask a solver regression.
import ktui from "..";
import os;

fn main() {
    for n in [17, 32, 64, 128] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::length(1));
        cs[0] = ktui::constraint_min(6);
        cs[1] = ktui::length(9);
        cs[n - 1] = ktui::length(9);
        let spec = ktui::horizontal(cs);
        let area = ktui::rect(0, 0, n + 12, 1);
        let runs = if n < 64 { 50 } else { 10 };
        var started = clock_ns();
        for i in runs + 2 {
            if i == 2 { started = clock_ns(); }
            let panes = ktui::solve_conflict(spec, area, n + 12, 0);
            assert(panes.len == n && panes[1].width == 6 && panes[n - 1].width == 3);
        }
        print("panes=", n, " ns/split=", (clock_ns() - started) / runs);
    }
    // The equal-gap and weighted objectives each have O(n²) pairs.
    // Verify the exact branch succeeds before reporting its runtime.
    for n in [24, 32, 48, 64, 96] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::constraint_min(2));
        cs[1] = ktui::length(8);
        let spec = ktui::horizontal(cs).with_flex(ktui::Flex.SpaceEvenly);
        let area = ktui::rect(0, 0, 20, 1);
        let runs = 10;
        var started = clock_ns();
        for i in runs + 2 {
            if i == 2 { started = clock_ns(); }
            let panes = ktui::solve_conflict(spec, area, 20, 0);
            assert(panes.len == n && panes[1].width == 0 && panes[n - 1].right() == 20);
        }
        let tableau_ns = (clock_ns() - started) / runs;
        let expected = ktui::solve_conflict(spec, area, 20, 0);
        assert(spec.solve_layout(area) == expected);
        let iterations = 5000;
        started = clock_ns();
        for i in iterations {
            let panes = spec.solve_layout(area);
            assert(panes.len == n && panes[1].width == 0 && panes[n - 1].right() == 20);
        }
        print("dense panes=", n, " tableau ns/split=", tableau_ns,
            " direct ns/split=", (clock_ns() - started) / iterations);
    }
}
