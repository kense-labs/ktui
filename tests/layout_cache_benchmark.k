// Compare uncached splits, repeated hits, and misses after warmup.
import ktui from "..";
import os;

fn main() {
    let cs = [ktui::length(3), ktui::fill(), ktui::length(5)];
    let spec = ktui::horizontal(cs);
    for capacity in [0, 500] {
        for working_set in [1, 500, 501] {
            ktui::init_layout_cache(capacity);
            var started = clock_ns();
            let runs = 50000;
            var sum = 0;
            for i in runs + 1000 {
                if i == 1000 { started = clock_ns(); }
                let extent = 10 + i % working_set;
                let panes = spec.split(ktui::rect(0, 0, extent, 1));
                assert(panes[1].width == extent - 8);
                sum += panes[1].width;
            }
            let elapsed = clock_ns() - started;
            let expected = if capacity >= working_set { runs + 1000 - working_set } else { 0 };
            assert(ktui::layout_hits == expected && sum > 0);
            print("capacity=", capacity, " set=", working_set, " ns/split=", elapsed / runs);
        }
    }
}
