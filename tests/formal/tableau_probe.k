import ktui from "../..";
import binary;
fn probe(cs: const ktui::Constraint[:], mode: ktui::Flex, gap: i64, width: i64, weighted: bool) {
    let layout = ktui::horizontal(cs).with_flex(mode).with_spacing(gap);
    let n = cs.len;
    let points = 2 * n + 2;
    var t = ktui::BetweenTableau { .. };
    t.init_between(n, width, mode, weighted);
    let m = t.stride;
    let ok = t.between_constraints(layout, gap);
    var out: u8[>..] = [];
    format(out, ok, " ", t.pivots, " ");
    for i in points { format(out, binary::bits_of_f64(t.data[(i + 1) * m]), " "); }
    print(out);
}
fn main() {
    for n in 2..13 {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::constraint_max(0));
        for w in [1, 3, 9, 23, 41, 47, 97, 99, 199, 4096, 65535] {
            for gap in [-2, -1, 0, 1, 2] {
                for i in n { cs[i] = ktui::constraint_max(i % 3); }
                cs[0] = ktui::ratio(27, 200);
                cs[1] = ktui::ratio(161, 200);
                for mode in [ktui::Flex.Start, ktui::Flex.End, ktui::Flex.Center, ktui::Flex.SpaceBetween, ktui::Flex.SpaceEvenly, ktui::Flex.SpaceAround] {
                    probe(cs, mode, gap, w, false);
                }
                for i in n { cs[i] = ktui::fill(i % 5 + 1); }
                probe(cs, ktui::Flex.SpaceBetween, gap, w, true);
            }
        }
    }
}
