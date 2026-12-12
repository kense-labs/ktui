"""Compare exact Ratio semantics and the decimal coefficients emitted by Ratatui."""
import argparse
import json
from fractions import Fraction
from pathlib import Path
import subprocess
import tempfile

from z3 import sat, unsat
import dense
import decimal_witnesses
import differences
import parity
import ties
import weighted_projection
import between_projection


def exact_ratio(rules, cs, gap):
    # In this suite 1/3 is the only ratio without a finite decimal
    # expansion. Rebuild its affine equation from the input. The signed
    # spacing term is integral because the layout has three inner gaps.
    if "Ratio(1,3)" not in cs:
        return rules
    index = cs.index("Ratio(1,3)")
    start, end = 2*index+1, 2*index+2
    right = 2*len(cs)+1
    exact = rules.copy()
    found = 0
    for i, line in enumerate(rules):
        op, cost, constant, *fields = line.split()
        if op != "Equal" or cost != "100000":
            continue
        coefficients = {int(col): Fraction(v) for col, v in zip(fields[::2], fields[1::2])}
        third = Fraction("0.3333333333333333")
        offset = Fraction(100*gap*(len(cs)-1), 3)
        if coefficients != {end: 1, start: -1, right: -third, 0: third} or Fraction(constant) != offset:
            raise ValueError(f"unexpected captured Ratio equation: {line}")
        exact[i] = f"Equal 100000 {offset} {end} 1 {start} -1 {right} -1/3 0 1/3"
        found += 1
    if found != 1:
        raise ValueError("missing or duplicate Ratio equation")
    return exact


def check_large_prefixes():
    # Exercise products larger than i64 with a near-million denominator,
    # a zero weight, and a total integer weight above i32.
    program = """import ktui from "../..";
fn main() {
    for count in [200,4096,65535] {
        var cs:ktui::Constraint[>..]=[];
        for i in count {
            if i==0 {cs.push(ktui::ratio(1,999983));}
            else if i%11==0 {cs.push(ktui::fill(0));}
            else {cs.push(ktui::fill(65535-i%89));}
        }
        let spec=ktui::horizontal(cs);
        let area=ktui::rect(0,0,65535,2);
        let panes=spec.solve_layout(area);
        assert(panes.len==count && panes==spec.solve_fitting_fills(area,65535,0));
        var out:u8[>..]=[];
        for pane in panes {format(out,pane.right(),",");}
        print(out);
    }
}
"""
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        (Path(tmp) / "large.k").write_text(program)
        rows = subprocess.check_output(["k","run","large.k","--debug"], cwd=tmp, text=True).splitlines()
    counts = [200,4096,65535]
    if len(rows) != len(counts):
        raise ValueError("missing large weighted split")
    for n, row in zip(counts, rows):
        weights = [1 if i%11 == 0 else (65535-i%89)*1000000 for i in range(1,n)]
        denominator = sum(weights)*999983
        numerator = 65535*sum(weights)
        values = list(map(int, row.rstrip(",").split(",")))
        if len(values) != n:
            raise ValueError("incorrect pane count")
        for i, value in enumerate(values):
            if i:
                numerator += 65535*(999983-1)*weights[i-1]
            # Independent arbitrary-precision two-stage rounding.
            hundredths = (200*numerator+denominator)//(2*denominator)
            if value != (hundredths+50)//100:
                raise ValueError(f"incorrect prefix {i} of {n}")
    print(f"verified {sum(counts)} boundaries with arbitrary-precision integers")


def check_recording(inputs, groups, frames, directory, count):
    # Regression for the original counterexamples, independent of live
    # parity. Never treat a failed replay as a matching reference row.
    labels, _, _ = parity.weighted_boundaries()
    failures = []
    rows = differences.read_audit(directory, "weighted_boundaries", labels, failures=failures)
    expected = [f"weighted_boundaries: no matching full replay at {i}" for i in (721,724,727)]
    if failures != expected or len(rows) != count:
        raise ValueError("weighted replay records changed")
    for row in rows:
        i = row["index"]
        cs, _, gap, width = inputs[i]
        rules = exact_ratio(groups[i].splitlines()[1:], cs, gap)
        status = ties.check(ties.prepare(rules, len(cs)), width, row["upstream"])
        if frames[i] != row["ktui"] or status != unsat:
            raise ValueError(f"unexpected weighted audit result at {i}: {status}")
    print(f"recorded reference: {len(rows)} non-optimal first frames, {len(failures)} failed replays")


def check_space_evenly_tie(directory, cases, groups, frames):
    # At 41 * 139 / 200, the first Fill lands on a rounding threshold.
    # Keep the exhausted replay and the independent sample separate.
    record = json.loads((directory / "space-evenly.json").read_text(encoding="utf-8"))
    labels = parity.weighted_boundaries()[0]
    i = record["index"]
    if (record["revision"] != parity.REV or record["suite"] != "weighted_boundaries"
            or record["total"] != len(labels) or i != 682 or record["label"] != labels[i]
            or record["ktui"] != frames[i]):
        raise ValueError("SpaceEvenly witness does not describe the current input and output")
    full, isolated = record["full"], record["isolated"]
    if (len(full) != 33 or len(isolated) != 6 or frames[i] in full
            or frames[i] in isolated[:-1] or frames[i] != isolated[-1]):
        raise ValueError("SpaceEvenly replay histories changed")
    n, _, _, width = cases[i]
    rules = groups[i].splitlines()[1:]
    for row in set(full + isolated):
        status = ties.check(ties.prepare(rules, n), width, row)
        if status != (sat if row == frames[i] else unsat):
            raise ValueError(f"unexpected SpaceEvenly certificate for {row}: {status}")
    print("SpaceEvenly 682: 32 replays missed, independent replay 5 matched the certified frame")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    parser.add_argument("--captured", action="store_true", help="require the unmodified decimal model too")
    args = parser.parse_args()
    upstream = dense.pinned_upstream(args.upstream)
    check_large_prefixes()
    cases, groups, frames = differences.capture_current(upstream, "weighted_boundaries")
    inputs = list(parity.weighted_inputs())
    if cases != [(len(cs), mode, gap, width) for cs, mode, gap, width in inputs]:
        raise ValueError("weighted case order or count changed")
    # Verify the emitted binary64 endpoints first. The LP and the
    # historical records describe the rational split before projection.
    rational, displaced = between_projection.verify(inputs, groups, frames)
    differences.check_rational_frames(inputs, rational)
    rejected = []
    for i, ((cs, mode, gap, width), group, frame) in enumerate(zip(inputs, groups, rational)):
        _, *rules = group.splitlines()
        raw = ties.check(ties.prepare(rules, len(cs)), width, frame)
        if raw == unsat:
            rejected.append(i)
        elif raw != sat:
            raise ValueError(f"case {i}: inconclusive decimal model")
        exact = exact_ratio(rules, cs, gap)
        result = raw if exact is rules else ties.check(ties.prepare(exact, len(cs)), width, frame)
        if result != sat:
            raise ValueError(f"case {i} {cs} {mode} gap={gap} width={width}: {result}")
    print(f"exact ratios: {len(rational)} rational layouts certified")
    raw_failures = sorted([i for i in rejected if rational[i] == frames[i]] + displaced)
    decimal_witnesses.check("weighted_boundaries", raw_failures, frames)
    print(f"captured decimals: {len(frames)-len(raw_failures)}/{len(frames)} emitted frames certified, rejected {raw_failures}")
    directory = parity.TESTS / "audits/f711172-weighted-boundaries"
    check_space_evenly_tie(directory, cases, groups, frames)
    if displaced != [661, 721, 724, 727]:
        raise ValueError(f"unexpected decimal rejections after projection: {displaced}")
    between_projection.check_replays(directory, "weighted_boundaries", parity.weighted_boundaries()[0], frames, 45)
    check_recording(inputs, groups, rational, directory, 39)
    check_recording(inputs, groups, rational, directory / "wide-ratios", 46)
    weighted_projection.check(cases, groups, rational, rejected)
    if raw_failures and args.captured:
        raise SystemExit("captured decimal optimality check failed")


if __name__ == "__main__":
    main()
