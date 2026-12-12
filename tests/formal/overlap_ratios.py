"""Exact supporting-plane certificates for fitting Start layouts with overlap."""
import argparse
from fractions import Fraction
from functools import lru_cache
from pathlib import Path
import subprocess
import tempfile

import decimal_witnesses
import dense
import differences
import fixed_ratio_edges as edges
import parity


@lru_cache(maxsize=8192)
def parse(rule):
    op, weight, constant, *fields = rule.split()
    if op not in ("Equal", "LessOrEqual", "GreaterOrEqual") or len(fields) % 2:
        raise ValueError(rule)
    terms = [(int(i), Fraction(v)*200) for i, v in zip(fields[::2], fields[1::2])]
    # Only exact multiples of 1/200 are admitted by this certificate.
    if any(v.denominator != 1 for _, v in terms) or (Fraction(constant)*400).denominator != 1:
        raise ValueError(rule)
    return op, int(weight), int(Fraction(constant)*400), [(i,int(v)) for i,v in terms]


def certify(points, rules):
    # Coordinates are in half-hundredths. Multiply every residual by
    # 400 to keep the original decimal coefficients exact.
    last = len(points)-1
    pinned = set()
    gradient = [0]*len(points)
    chain = {}
    for rule in rules:
        op, weight, constant, terms = parse(rule)
        value = constant + sum(points[i]*v for i,v in terms)
        if weight == -1:
            if ((op == "Equal" and value != 0) or (op == "LessOrEqual" and value > 0)
                    or (op == "GreaterOrEqual" and value < 0)):
                raise ValueError(f"infeasible hard constraint {rule}")
            if op == "Equal" and len(terms) == 1 and terms[0][1]:
                pinned.add(terms[0][0])
            continue
        if weight <= 0:
            raise ValueError(rule)
        if op == "Equal" and weight > 100 and value == 0:
            # Remove the pinned area endpoints. Every remaining target
            # fixes exactly one difference x[i]-x[i-1], with x[0] fixed.
            free = [(i,v) for i,v in terms if i not in (0,last)]
            i = free[0][0]
            if free != ([(1,200)] if i == 1 else [(i,200),(i-1,-200)]) or i in chain:
                raise ValueError(f"unexpected target {rule}")
            chain[i] = weight
            continue
        # Choose a supporting slope for every other convex penalty.
        slope = 0
        if value > 0 and op != "GreaterOrEqual":
            slope = weight
        if value < 0 and op != "LessOrEqual":
            slope = -weight
        for i,v in terms:
            gradient[i] += slope*v
    if not {0,last} <= pinned or set(chain) != set(range(1,last)):
        raise ValueError("missing pins or target intervals")
    # Cancel each free gradient from right to left. Strictly interior
    # slopes force ALL target residuals to stay zero at every optimum.
    # The leading pin and full chain then determine a unique solution.
    for i in range(last-1,0,-1):
        if abs(gradient[i]) >= 200*chain[i]:
            raise ValueError(f"no strict supporting slope at {i}")
        gradient[i-1] += gradient[i]


def model(width, ns, tail, gap):
    extent = width+gap*len(ns)
    points = [0]
    start = 0
    for n in (*ns, 200-sum(ns) if tail == "remainder" else 0):
        end = start+width*n
        points.extend([start,end])
        start = end+200*gap
    points.append(200*extent)
    cells = [(x+101)//200 for x in points]
    items = [f"{a},{max(0,b-a)}|" for a,b in zip(cells,cells[1:])]
    return points, "".join(items[1::2]+items[::2])


def check_rejections(points, rules):
    # A valid chain must lose its certificate if a pane moves, the area
    # is unpinned, or a target becomes too weak to offset the tail cost.
    moved = points.copy()
    moved[2] += 1
    weak = [r.replace("Equal 100000 ", "Equal 1 ") for r in rules]
    unpinned = [r for r in rules if not r.startswith("Equal -1 ")]
    for candidate, constraints in [(moved,rules), (points,weak), (points,unpinned)]:
        try:
            certify(candidate, constraints)
        except ValueError:
            continue
        raise ValueError("invalid overlap certificate accepted")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    parser.add_argument("--captured", action="store_true", help="require decimal optimality for default output too")
    parser.add_argument("--replay", action="store_true", help="check rejected default frames against Ratatui")
    args = parser.parse_args()
    upstream = dense.pinned_upstream(args.upstream)
    cases, groups, frames = differences.capture_current(upstream, "overlap_ratios")
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        path = Path(tmp)/"both.k"
        path.write_text(edges.native_probe(edges.OVERLAPS))
        both = subprocess.check_output(["k","run",path,"--debug"],text=True).splitlines()
    inputs = list(edges.fitting_cases(edges.OVERLAPS))
    if len(inputs) != len(cases) or len(both) != 2*len(inputs) or frames != both[::2]:
        raise ValueError("incomplete or inconsistent overlap capture")
    rejected = []
    for i, (width, ns, tail, gap) in enumerate(inputs):
        if cases[i] != (len(ns)+1,"Start",gap,width+len(ns)*gap):
            raise ValueError(f"capture mismatch at {i}")
        points, expected = model(width,ns,tail,gap)
        rules = groups[i].splitlines()[1:]
        certify(points, rules)
        if i == 0:
            check_rejections(points, rules)
        if both[2*i+1] != expected:
            raise ValueError(f"rational output differs at {i}")
        if frames[i] != expected:
            rejected.append(i)
    print(f"unique decimal optima: {len(inputs)} rational frames certified")
    print(f"default: {len(inputs)-len(rejected)} certified, {len(rejected)} rejected, first {rejected[:5]}")
    archive = parity.TESTS/"audits/f711172-overlap-ratios"
    labels, _, _ = parity.overlap_ratios()
    recorded = differences.read_audit(archive, "overlap_ratios", labels)
    if len(recorded) != 17 or any(frames[r["index"]] != r["ktui"] for r in recorded):
        raise ValueError("recorded overlap frames changed")
    print(f"verified {len(recorded)} recorded full-frame replays")
    if args.replay and rejected:
        rows, missing = decimal_witnesses.replay_probe(
            upstream, "overlap_ratios", rejected, parity.overlap_ratios())
        if missing or any(row["upstream"][-1] != frames[row["index"]] for row in rows):
            raise ValueError("default frames were not reproduced by Ratatui")
        first = sum(len(row["upstream"]) == 1 for row in rows)
        print(f"Ratatui reproduced {first} default frames immediately and {len(rows)-first} on replay")
    if args.captured and rejected:
        raise SystemExit("default overlap output differs from the exact decimal optimum")


if __name__ == "__main__":
    main()
