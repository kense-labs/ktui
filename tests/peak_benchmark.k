// Measure the public split path when the full matrix exceeds 8 MiB.
import ktui from "..";
import os;

fn main() {
    ktui::init_layout_cache(0);
    for n in [128, 144, 192, 256, 512, 1024] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::length(1));
        cs[0] = ktui::constraint_min(6);
        cs[1] = ktui::length(9);
        cs[2] = ktui::constraint_min(2);
        cs[3] = ktui::constraint_min(1);
        cs[n - 1] = ktui::length(9);
        let spec = ktui::horizontal(cs).with_flex(ktui::Flex.SpaceEvenly);
        let area = ktui::rect(0, 0, n + 13, 1);
        let panes = spec.split(area);
        assert(panes[1].width == 6 && panes[n - 1].width == 3);
        let runs = 500;
        let started = clock_ns();
        var sum = 0;
        for i in runs { sum += spec.split(area)[1].width; }
        let elapsed = clock_ns() - started;
        assert(sum == runs * panes[1].width);
        print("panes=", n, " widths=", panes[1].width, ",", panes[n - 1].width, " ns/split=", elapsed / runs);
    }
    for n in [512, 1024, 2048, 4096] { benchmark_plateaus(n); }
    for n in [96, 192, 384, 768, 1536, 3072, 6144] { benchmark_anchored(n); }
}

fn benchmark_plateaus(n: i64) {
    var cs: ktui::Constraint[>..] = [];
    cs.resize(n, ktui::length(1));
    cs[0] = ktui::constraint_min(1);
    for i in [1, 2, 4] { cs[i] = ktui::length(9); }
    let spec = ktui::horizontal(cs).with_flex(ktui::Flex.Start);
    let area = ktui::rect(0, 0, n + 13, 1);
    let panes = spec.split(area);
    assert(panes[1].width == 8 && panes[2].width == 7 && panes[4].width == 1);
    let runs = 500;
    let started = clock_ns();
    var sum = 0;
    for i in runs { sum += spec.split(area)[1].width; }
    let elapsed = clock_ns() - started;
    assert(sum == runs * panes[1].width);
    print("plateau panes=", n, " widths=8,7,1 ns/split=", elapsed / runs);
}

fn benchmark_anchored(n: i64) {
    var cs: ktui::Constraint[>..] = [];
    for i in n {
        let j = i % 6;
        cs.push(if j == 0 || j == 3 || j == 5 { ktui::constraint_min(6) } else { ktui::length(9) });
    }
    let spec = ktui::horizontal(cs).with_flex(ktui::Flex.Start);
    let area = ktui::rect(0, 0, 4 * n, 1);
    let panes = spec.split(area);
    for i in n {
        let j = i % 6;
        assert(panes[i].width == (if j == 1 || j == 2 { 0 } else { 6 }));
    }
    let runs = 500;
    let started = clock_ns();
    var sum = 0;
    for i in runs { sum += spec.split(area)[4].width; }
    let elapsed = clock_ns() - started;
    assert(sum == runs * 6);
    print("mixed panes=", n, " ns/split=", elapsed / runs);
}
