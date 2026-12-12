"""Certify wide dyadic Ratio targets against the pinned upstream constraints."""
import argparse
from fractions import Fraction
import subprocess
import tempfile
from pathlib import Path

from z3 import sat, unsat
import dense
import decimal_witnesses
import differences
import between_projection
import parity
import ties
from weighted_projection import binary_rules


def check_prefixes():
    # Ratios share a large denominator. Including Fill(0) pushes the
    # product of a scaled pool and a prefix beyond signed 64 bits.
    program = """import ktui from "../..";
fn main() {
    for i in 4096 {
        let d = 4294967295-i;
        let a = 123456789+i*100003;
        let b = 987654321-i*200003;
        let w = 65535-i*151%65000;
        let gap = i%7-3;
        let cs = [ktui::fill(65535-i),ktui::ratio(a,d),ktui::fill(0),
                  ktui::ratio(b,d),ktui::fill(32768+i)];
        let spec = ktui::vertical(cs).with_spacing(gap);
        let area = ktui::rect(4,65535-w,2,w);
        let parts = spec.solve_layout(area);
        assert(parts.len==5 && parts==spec.solve_fitting_fills(area,w,gap));
        var out: u8[>..] = [];
        for pane in parts {format(out,pane.y,",",pane.height,"|");}
        print(out);
    }
    var many: ktui::Constraint[>..] = [];
    many.resize(65535, ktui::fill());
    many[0] = ktui::ratio(536870913,4294967291);
    let area = ktui::rect(0,0,65535,1);
    let spec = ktui::horizontal(many);
    let panes = spec.solve_layout(area);
    assert(panes.len == 65535 && panes == spec.solve_fitting_fills(area,65535,0));
    var ends: u8[>..] = [];
    for pane in panes {format(ends,pane.right(),",");}
    print(ends);
}
"""
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        (Path(tmp) / "prefix.k").write_text(program)
        rows = subprocess.check_output(["k", "run", "prefix.k", "--debug"], cwd=tmp, text=True).splitlines()
    ends = list(map(int, rows.pop().rstrip(",").split(",")))
    if len(rows) != 4096 or len(ends) != 65535:
        raise ValueError("missing large denominator layouts")

    def cell(x):
        return ((x*100 + Fraction(1,2)) // 1 + 50) // 100

    first = Fraction(65535*536870913,4294967291)
    step = (65535-first)/65534
    for i, end in enumerate(ends):
        if cell(first+i*step) != end:
            raise ValueError(f"invalid wide ratio prefix {i}")
    print(f"verified {len(ends)} horizontal boundaries with a large scaled pool")

    for i, row in enumerate(rows):
        d = 2**32-1-i
        w, gap = 65535-i*151%65000, i%7-3
        budget = w-4*gap
        x = Fraction((123456789+i*100003)*budget,d)
        y = Fraction((987654321-i*200003)*budget,d)
        share = (budget-x-y)/(98303*1000000+1)
        cursor = Fraction(65535-w)
        expected = ""
        for size in [(65535-i)*1000000*share,x,share,y,(32768+i)*1000000*share]:
            expected += f"{cell(cursor)},{cell(cursor+size)-cell(cursor)}|"
            cursor += size+gap
        if expected != row:
            raise ValueError(f"case {i}: expected {expected}, got {row}")
    print(f"verified {len(rows)} vertical splits with near-u32 denominators")


def check_recording(directory, cases, groups, frames, count, unresolved):
    labels, _, _ = parity.wide_ratios()
    failures = []
    rows = differences.read_audit(directory, "wide_ratios", labels, failures=failures)
    expected = [f"wide_ratios: no matching full replay at {i}" for i in unresolved]
    if len(rows) != count or failures != expected:
        raise ValueError(f"wide ratio replay audit changed in {directory}")
    for row in rows:
        i = row["index"]
        n, _, _, width = cases[i]
        problem = ties.prepare(groups[i].splitlines()[1:], n)
        if row["ktui"] != frames[i] or ties.check(problem, width, row["upstream"]) != unsat:
            raise ValueError(f"unexpected recorded wide ratio result at {i}")
    print(f"recorded reference: {len(rows)} non-optimal first frames, {len(failures)} failed replays")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    parser.add_argument("--captured", action="store_true",
                        help="also require the raw decimal model for every emitted frame")
    args = parser.parse_args()
    check_prefixes()
    cases, groups, frames = differences.capture_current(dense.pinned_upstream(args.upstream), "wide_ratios")
    if len(cases) != 378 or cases != [(len(cs), mode, gap, w) for cs, mode, gap, w in parity.wide_ratio_inputs()]:
        raise ValueError("wide ratio cases changed")
    rational, displaced = between_projection.verify(list(parity.wide_ratio_inputs()), groups, frames)
    differences.check_rational_frames(parity.wide_ratio_inputs(), rational)
    rejected = []
    for i, ((n, _, _, width), group, frame) in enumerate(zip(cases, groups, rational)):
        rules = group.splitlines()[1:]
        # Recover the exact dyadic coefficients from Rust's shortest
        # round-trip strings, keeping rational coordinates throughout.
        if ties.check(ties.prepare(binary_rules(rules), n), width, frame) != sat:
            raise ValueError(f"no dyadic certificate for case {i}")
        if ties.check(ties.prepare(rules, n), width, frame) != sat:
            rejected.append(i)
    print(f"certified {len(cases)} wide dyadic layouts")
    if rejected:
        raise ValueError(f"decimal model rejected {rejected}")
    print(f"certified {len(cases)} rational layouts with captured decimal coefficients")
    decimal_witnesses.check("wide_ratios", displaced, frames)
    print(f"captured decimals: {len(frames)-len(displaced)}/{len(frames)} emitted frames certified, rejected {displaced}")
    directory = parity.TESTS / "audits/f711172-wide-ratios"
    if displaced != list(range(10, 378, 21)):
        raise ValueError(f"unexpected decimal rejections after projection: {displaced}")
    between_projection.check_replays(directory, "wide_ratios", parity.wide_ratios()[0], frames, 21)
    check_recording(directory, cases, groups, rational, 35, (10,52,73,178,199,262,283,304,325,346))
    check_recording(directory / "full", cases, groups, rational, 36, (10,52,136,178,199,241,262,304,325,346,367))
    if displaced and args.captured:
        raise SystemExit("captured decimal optimality check failed")


if __name__ == "__main__":
    main()
