// Compare identical cold-cache layouts with competing priorities.
import ktui from "..";
import os;

fn main() {
    ktui::init_layout_cache(0);
    let area = ktui::rect(0, 0, 16, 1);
    for n in [8, 32, 64, 128] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::length(0));
        cs[0] = ktui::constraint_min(6);
        cs[1] = ktui::length(9);
        cs[2] = ktui::constraint_min(2);
        cs[3] = ktui::length(9);
        cs[4] = ktui::fill(65535);
        cs[5] = ktui::constraint_max(5);
        cs[6] = ktui::ratio(1, 3);
        cs[7] = ktui::percentage(50);
        measure("fixed", cs, area, [6, 6, 2, 2]);
        cs[0] = ktui::percentage(75);
        cs[1] = ktui::constraint_min(1);
        cs[2] = ktui::percentage(75);
        cs[3] = ktui::length(1);
        for i in 4..8 { cs[i] = ktui::length(0); }
        measure("percentage", cs, ktui::rect(0, 0, 17, 1), [13, 1, 2, 1]);
        for j in 3 {
            cs[2 * j] = ktui::fill(0);
            cs[2 * j + 1] = ktui::length(1);
        }
        measure("zero-fill", cs, ktui::rect(0, 0, 20, 1), [15, 1, 1, 1, 1, 1]);
        for j in 6..n { cs[j] = ktui::length(1); }
        measure("overlap", cs, ktui::rect(0, 0, 20, 1), [20, 1, 1, 1, 1, 1], -1, 1);
    }
}

fn measure(name: const u8[:], cs: const ktui::Constraint[:], area: ktui::Rect, expected: const i64[:], spacing: i64 = 0, tail: i64 = 0) {
    let spec = ktui::horizontal(cs).with_spacing(spacing);
    let panes = spec.split(area);
    for pane, i in panes {
        assert(pane.width == (if i < expected.len { expected[i] } else { tail }));
    }
    var runs = 1;
    var elapsed = 0;
    while elapsed < 50000000 && runs < 1048576 {
        runs *= 2;
        var sum = 0;
        let started = clock_ns();
        for i in runs { sum += spec.split(area)[1].width; }
        elapsed = clock_ns() - started;
        assert(sum == expected[1] * runs);
    }
    print(name, " panes=", cs.len, " ns/split=", elapsed / runs);
}
