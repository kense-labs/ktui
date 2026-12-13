"""Certify fixed Ratio layouts, including flex space and overlap."""
import argparse
from fractions import Fraction
from pathlib import Path
import re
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


def start_projection(cs, gap, width):
    # Independently compute the rational targets, then use Z3's IEEE
    # operators on ground constants. The K output is never an operand.
    from z3 import Float64, FPVal, RNE, fpAdd, fpDiv, fpMul, fpSub, fpToReal, simplify
    fp = lambda v: FPVal(v, Float64())
    basis = width - (len(cs)-1)*gap
    aligned = Fraction(0)
    cursor = fp(0)
    exact, projected = [], []
    last = 0

    def cell(hundredths):
        return ((hundredths+Fraction(1,2))//1+50)//100

    targets = []
    for c in cs:
        match = re.fullmatch(r"Ratio\((\d+),(\d+)\)", c)
        if match:
            a,b = map(int, match.groups())
            size = Fraction(100*basis*a,b)
            delta = fpMul(RNE(), fp(100*basis), fpDiv(RNE(),fp(a),fp(b)))
        elif c == "Max(5)":
            size, delta = Fraction(500), fp(500)
        else:
            raise ValueError(c)
        targets.append((size,simplify(delta)))

    # Minimize total adjacent variation directly over possible deficit
    # placements. This does not rely on the local slope used in K.
    remaining = fp(100*basis)
    absorb = len(cs)
    if sum(size for size,_ in targets) == 100*basis and all(c.startswith("Ratio(") for c in cs):
        for _,delta in targets:
            remaining = simplify(fpSub(RNE(),remaining,delta))
        loss = -simplify(fpToReal(remaining)).as_fraction()
        if loss > 0:
            sizes = [simplify(fpToReal(v)).as_fraction() for _,v in targets]

            def variation(i):
                adjusted = sizes.copy()
                adjusted[i] -= loss
                return sum(abs(a-b) for a,b in zip(adjusted,adjusted[1:]))
            absorb = min((i for i,x in enumerate(sizes) if x >= loss), key=variation)

    for i,(size,delta) in enumerate(targets):
        before = cell(aligned)
        aligned += size
        end = cell(aligned)
        exact.append((before,end))
        cursor = simplify(fpAdd(RNE(),cursor,delta))
        value = cursor if i < absorb else fpAdd(RNE(),cursor,remaining)
        observed = cell(simplify(fpToReal(value)).as_fraction())
        # On this suite the binary64 and exact results may differ
        # only at a half-hundredth separating consecutive cells.
        if observed != end and (aligned % 100 != Fraction(99,2) or observed+1 != end):
            raise ValueError(f"unexpected displacement at {aligned}")
        projected.append((last,observed))
        last = observed+gap
        aligned += 100*gap
        cursor = simplify(fpAdd(RNE(),cursor,fp(100*gap)))

    def frame(parts):
        gaps = list(zip([0]+[b for _,b in parts], [a for a,_ in parts]+[width]))
        return "".join(f"{a},{max(0,b-a)}|" for a,b in parts+gaps)
    return frame(exact), frame(projected)


def check_spaced_start(upstream):
    import between_bits
    import between_projection
    import differences
    from weighted_projection import project

    # Include a consumed remainder, a zero-width terminal pane and a
    # chain of caps reaching the maximum supported number of panes.
    patterns = [
        (7, ["Ratio(108,200)", "Ratio(49,200)", "Ratio(43,200)"]),
        (7, ["Ratio(113,200)", "Ratio(44,200)", "Max(0)"]),
        (19, ["Ratio(113,200)", "Ratio(4,200)", "Ratio(4,200)", "Max(0)"]),
        (19, ["Ratio(113,200)", "Ratio(4,200)", "Ratio(4,200)"] + ["Max(0)"]*9),
    ]
    inputs = [(cs, "Start", gap, basis+gap*(len(cs)-1))
              for basis, cs in patterns for gap in (1,2,7,31,1000)]
    # Both sides of an overlap can round independently. Compare the
    # last start with a fixed remainder and with a zero-width cap.
    for basis, gap, a, b in [(7,-1,42,115), (17,-2,32,115), (27,-7,67,70), (103,-31,63,70)]:
        for tail in (f"Ratio({200-a-b},200)", "Max(0)"):
            cs = [f"Ratio({a},200)", f"Ratio({b},200)", tail]
            inputs.append((cs, "Start", gap, basis+2*gap))
    _, origin, marker, emit = differences.PROBES["fixed_ratios"]
    cases, groups, frames = differences.capture_probe(
        upstream, "spaced Start", parity.layout_frames(inputs), origin, marker, emit)
    expected = []
    for i, (cs, mode, gap, width) in enumerate(inputs):
        if cases[i] != (len(cs), mode, gap, width):
            raise ValueError(f"wrong Start constraint capture at {i}")
        points = between_projection.coordinates(groups[i].splitlines()[1:], len(cs))
        result = between_projection.frame([project(Fraction(x)) for x in points])
        if result != frames[i]:
            raise ValueError(f"Start case {i}: sparse {result} vs K {frames[i]}")
        expected.append(points)
    between_bits.check_coordinates(inputs, expected)
    print(f"verified {len(inputs)} spaced Start frames from captured constraints")


def main():
    import dense
    import between_projection
    import decimal_witnesses
    import differences
    import ties
    from z3 import sat, unsat

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    parser.add_argument("--captured", action="store_true",
                        help="also require rational-only projection of every emitted frame")
    args = parser.parse_args()
    upstream = dense.pinned_upstream(args.upstream)
    check_spaced_start(upstream)
    check_prefixes()
    cases, groups, frames = differences.capture_current(upstream, "fixed_ratios")
    expected = [(len(cs), mode, gap, width) for cs, mode, gap, width in parity.fixed_ratio_inputs()]
    if cases != expected or len(cases) != 756:
        raise ValueError("fixed ratio case order or count changed")
    rational = frames.copy()
    rejected = []
    starts = 0
    for i, (cs, mode, gap, width) in enumerate(parity.fixed_ratio_inputs()):
        if mode == "Start":
            starts += 1
            rational[i], projected = start_projection(cs, gap, width)
        elif mode in ("SpaceBetween","SpaceEvenly","SpaceAround") and cs[-1].startswith("Ratio"):
            # These three ratios exhaust the viewport. All gaps vanish
            # in the rational optimum, but their endpoints can round apart.
            rational[i], _ = start_projection(cs, gap, width)
            raw = between_projection.coordinates(groups[i].splitlines()[1:],len(cs))
            projected = between_projection.frame([between_projection.project_coordinate(x) for x in raw])
        else:
            continue
        if frames[i] != projected:
            raise ValueError(f"case {i}: K {frames[i]} != IEEE projection {projected}")
        if frames[i] != rational[i]:
            status = ties.check(ties.prepare(groups[i].splitlines()[1:], len(cs)), width, frames[i])
            if status == unsat:
                rejected.append(i)
            elif status != sat:
                raise ValueError(f"case {i}: inconclusive captured model")
    differences.check_rational_frames(parity.fixed_ratio_inputs(), rational)
    ties.certify(cases, groups, rational)
    print(f"certified {len(cases)} rational layouts and {starts} Start projections")
    decimal_witnesses.check("fixed_ratios", rejected, frames)
    print(f"captured decimals: {len(cases)-len(rejected)}/{len(cases)} emitted frames certified, rejected {rejected}")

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
        if entry["ktui"] != rational[i] or reference != (sat if mode == "Legacy" else unsat):
            raise ValueError(f"unexpected fixed ratio audit result at {i}: {reference}")
    print("historical reference: 40 alternative optima, 8 non-optimal first frames, 4 failed replays")
    anchored = differences.read_audit(directory / "anchored", "fixed_ratios", labels)
    # The archived implementation projected Start only. Reconstruct
    # that policy independently of the current distributed projection.
    historical = [frame if case[1] == "Start" else exact
                  for frame,case,exact in zip(frames,cases,rational)]
    if len(anchored) != 40 or any(historical[row["index"]] != row["ktui"] for row in anchored):
        raise ValueError("anchored ratio frames changed")
    print("matched all 40 recorded full-frame replays after Start projection")
    if args.captured and rejected:
        raise SystemExit("captured decimal optimality check failed")


if __name__ == "__main__":
    main()
