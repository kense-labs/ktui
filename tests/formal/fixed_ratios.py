"""Certify fixed Ratio layouts, including flex space and overlap."""
import argparse
from fractions import Fraction
from pathlib import Path
import subprocess
import tempfile
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import parity


def check_prefixes():
    program = """import ktui from "../..";
fn main() {
    var cs: ktui::Constraint[>..] = [];
    cs.resize(65535,ktui::ratio(1,4294967291));
    for mode in [ktui::Flex.SpaceBetween,ktui::Flex.SpaceAround,ktui::Flex.SpaceEvenly] {
        let spec = ktui::vertical(cs).with_flex(mode);
        let area = ktui::rect(2,7,3,65528);
        let panes = spec.solve_layout(area);
        assert(panes.len == 65535 && panes == spec.solve_fitting_fills(area,65528,0));
        var out: u8[>..] = [];
        for p in panes {format(out,p.y,",",p.height,"|");}
        print(out);
    }
}
"""
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        (Path(tmp) / "fixed.k").write_text(program)
        rows = subprocess.check_output(["k","run","fixed.k","--debug"], cwd=tmp, text=True).splitlines()
    if len(rows) != 3:
        raise ValueError("incomplete large fixed layouts")
    n = 65535
    size = Fraction(65528,4294967291)
    space = 65528-n*size

    def cell(point):
        return ((point*100 + Fraction(1,2))//1 + 50)//100

    for row, mode in zip(rows, ("SpaceBetween", "SpaceAround", "SpaceEvenly")):
        cells = row.rstrip("|").split("|")
        if len(cells) != n:
            raise ValueError(f"wrong pane count for {mode}")
        # Advance by the exact rational size and gap independently of
        # the solver's scaled prefix, without feeding back rounded cells.
        if mode == "SpaceBetween":
            gap, cursor = space/(n-1), Fraction(7)
        elif mode == "SpaceAround":
            gap, cursor = space/n, 7+space/(2*n)
        else:
            gap, cursor = space/(n+1), 7+space/(n+1)
        for i, rect in enumerate(cells):
            start = cell(cursor)
            if rect != f"{start},{cell(cursor+size)-start}":
                raise ValueError(f"{mode} pane {i}: {rect}")
            cursor += size+gap
    print(f"verified {n*len(rows)} fixed panes with exact rational gaps")


def main():
    import dense
    import differences
    import ties
    from z3 import sat, unsat

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    upstream = dense.pinned_upstream(parser.parse_args().upstream)
    check_prefixes()
    cases, groups, frames = differences.capture_current(upstream, "fixed_ratios")
    expected = [(len(cs), mode, gap, width) for cs, mode, gap, width in parity.fixed_ratio_inputs()]
    if cases != expected or len(cases) != 756:
        raise ValueError("fixed ratio case order or count changed")
    ties.certify(cases, groups, frames)
    print(f"certified {len(cases)} fixed ratio layouts")

    labels, _, _ = parity.fixed_ratios()
    directory = parity.TESTS / "audits/f711172-fixed-ratios"
    failures = []
    rows = differences.read_audit(directory, "fixed_ratios", labels, failures=failures)
    if len(rows) != 48 or failures != [f"fixed_ratios: no matching full replay at {i}" for i in range(676,680)]:
        raise ValueError("fixed ratio audit changed")
    for entry in rows:
        i = entry["index"]
        n, mode, _, width = cases[i]
        problem = ties.prepare(groups[i].splitlines()[1:], n)
        reference = ties.check(problem, width, entry["upstream"])
        if entry["ktui"] != frames[i] or reference != (sat if mode == "Legacy" else unsat):
            raise ValueError(f"unexpected fixed ratio audit result at {i}: {reference}")
    print("recorded reference: 40 alternative optima, 8 non-optimal first frames, 4 failed replays")


if __name__ == "__main__":
    main()
