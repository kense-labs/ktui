// Construct exact half-hundredth starts for every reachable integral
// target position. One other pane absorbs the remainder as a ratio.
import ktui from "../..";

fn main() {
    var checked = 0;
    var shifted = 0;
    for n in 2..13 {
        for mode in [ktui::Flex.SpaceBetween, ktui::Flex.SpaceEvenly, ktui::Flex.SpaceAround] {
            let between = mode == ktui::Flex.SpaceBetween;
            let around = mode == ktui::Flex.SpaceAround;
            let total = if between { n - 1 } else if around { 2 * n } else { n + 1 };
            for i in n {
                // The first and last Between edges are pinned to cells.
                let last = i == n - 1;
                if between && (i == 0 || last) { continue; }
                let prefix = if between { i } else if around { 2 * i + 1 } else { i + 1 };
                // Work from the opposite edge for the last target.
                let steps = if last { total - prefix } else { prefix };
                let den = 200 * steps;
                let share = 2 * den + (if last { 101 } else { 99 });
                for gap in [-1, 0, 1] {
                    let extent = 200 + (n - 1) * gap;
                    let area = ktui::rect(5, 7, extent, extent);
                    for length in [0, 2] {
                        let room = (extent - length) * den - total * share;
                        assert(room > 0 && room < 200 * den);
                        let cell = if last { extent - length - 2 * steps } else { 2 * steps + 1 };
                        var cs: ktui::Constraint[>..] = [];
                        cs.resize(n, ktui::length(0));
                        cs[if last { 0 } else { n - 1 }] = ktui::ratio(room, 200 * den);
                        for c in [ktui::length(length), ktui::constraint_max(length),
                                  ktui::percentage(length / 2), ktui::ratio(length, 200)] {
                            cs[i] = c;
                            let spec = ktui::horizontal(cs).with_flex(mode).with_spacing(gap);
                            let exact = spec.with_ties(ktui::LayoutTies.Rational).solve_layout(area);
                            let actual = spec.solve_layout(area);
                            assert(exact[i] == ktui::rect(5 + cell, 7, length, extent));
                            assert(actual[i].width == length);
                            if actual[i] != exact[i] {
                                assert((length > 0 || !last) && actual[i] == ktui::rect(4 + cell, 7, length, extent));
                                shifted++;
                            }
                            checked++;
                        }
                    }
                }
            }
        }
    }
    assert(checked == 5016 && shifted > 0);
    print(checked, " integral targets verified, ", shifted, " joint shifts");
}
