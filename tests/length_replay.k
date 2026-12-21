// Emit every pane for deterministic comparisons across solver versions.
// Run from tests so the package entry resolves the same way on all hosts.
import ktui from "..";
fn main() {
    var seed = 112233;
    let modes = [ktui::Flex.Start, ktui::Flex.Center, ktui::Flex.End, ktui::Flex.SpaceAround,
        ktui::Flex.SpaceEvenly, ktui::Flex.SpaceBetween];
    for sample in 12000 {
        let n = [3, 4, 9, 11, 16, 17, 22, 37, 92, 513][sample % 10];
        var cs: ktui::Constraint[>..] = [];
        var total = 0;
        var minimum = 0;
        for i in 0..n {
            seed = (seed * 48271) % 2147483647;
            let value = seed % 19;
            if seed % 5 == 1 && sample % 3 != 1 {
                cs.push(ktui::constraint_min(value));
                minimum += value;
            } else {
                cs.push(ktui::length(value));
                total += value;
            }
        }
        let mode = modes[seed % 6];
        let gap = seed % 4;
        let space = if mode == ktui::Flex.SpaceAround { n * (if n < 11 { 2 } else { 1 }) }
            else if mode == ktui::Flex.SpaceEvenly { n + 1 } else { n - 1 };
        let width = minimum + space * gap + (if total > 0 { seed % total } else { 0 });
        let spec = ktui::horizontal(cs).with_flex(mode).with_spacing(gap);
        let area = ktui::rect(2, 4, width, 2);
        let panes = spec.solve_layout(area);
        var out: u8[>..] = [];
        for rect in panes { format(out, rect.x, ",", rect.width, "|"); }
        print(out);
    }
}
