"""Certify the distributed splits and check binary64 tie displacements."""
import argparse
import json
from fractions import Fraction
from functools import lru_cache
from pathlib import Path
import subprocess
import tempfile

import dense
import distributed_ratios
import between_bits
import between_projection
import differences
from fixed_chain import parse
import parity
import ties
from z3 import sat, unsat


def positions(w, a, b, cap, mode, gap):
    sizes = [Fraction(w*a,2), Fraction(w*b,2), 100*cap]
    width = 100*(w+2*gap)
    scales = distributed_ratios.WEIGHTS[mode]
    share = (width-sum(sizes))/sum(scales)
    points = [0]
    for scale,size in zip(scales,sizes):
        start = points[-1]+share*scale
        points.extend([start,start+size])
    points.append(width)
    return points


@lru_cache(maxsize=2048)
def supporting_slopes(rows, gradient):
    # Solve A^T s = -gradient over rationals. A pivot in every free
    # coordinate proves the gap and target equalities have full rank.
    matrix = [[Fraction(row[i]) for row,_ in rows]+[Fraction(-g)]
              for i,g in enumerate(gradient)]
    pivots = []
    for j in range(len(rows)):
        k = len(pivots)
        pivot = next((i for i in range(k,len(matrix)) if matrix[i][j]),None)
        if pivot is None:
            continue
        matrix[k],matrix[pivot] = matrix[pivot],matrix[k]
        matrix[k] = [v/matrix[k][j] for v in matrix[k]]
        for i,row in enumerate(matrix):
            if i != k and row[j]:
                matrix[i] = [v-row[j]*u for v,u in zip(row,matrix[k])]
        pivots.append(j)
    if len(pivots) != len(gradient):
        raise ValueError("unconstrained coordinate")
    # Nonbasic slopes are zero. Strict interior slopes force every
    # optimal solution to satisfy all these equalities.
    if any(abs(row[-1]) >= rows[j][1] for row,j in zip(matrix,pivots)):
        raise ValueError("missing strict supporting slope")


def certify(points, rules):
    pinned, rows = set(), []
    last = len(points)-1
    gradient = [0]*len(points)
    for rule in rules:
        op, weight, constant, terms = parse(rule)
        value = constant+sum(points[i]*v for i,v in terms)
        sign = int(value > 0 and op != "GreaterOrEqual")-int(value < 0 and op != "LessOrEqual")
        if weight == -1:
            if sign:
                raise ValueError(f"infeasible viewport: {rule}")
            if op == "Equal" and len(terms) == 1 and terms[0][1]:
                pinned.add(terms[0][0])
        elif weight <= 0:
            raise ValueError(rule)
        elif op == "Equal" and weight > 100 and not value:
            coeff = [0]*len(points)
            for i,v in terms:
                coeff[i] += v
            rows.append((tuple(coeff[1:last]),weight))
        else:
            for i,v in terms:
                gradient[i] += weight*sign*v
    if not {0,last} <= pinned:
        raise ValueError("missing viewport pins")
    supporting_slopes(tuple(rows),tuple(gradient[1:last]))


def check_sizes(upstream):
    # The first pane ends at 0.495. All remaining space goes to
    # the second pane, so every additional cap has zero width.
    inputs = [(["Ratio(1,200)", "Ratio(199,200)"]+["Max(0)"]*(n-2),mode,0,99)
              for mode in distributed_ratios.WEIGHTS for n in range(2,13)]
    _,origin,marker,emit = differences.PROBES["fixed_ratios"]
    cases, groups, frames = differences.capture_probe(
        upstream,"distributed sizes",parity.layout_frames(inputs),origin,marker,emit)
    expected = []
    for i,(cs,mode,gap,width) in enumerate(inputs):
        if cases[i] != (len(cs),mode,gap,width):
            raise ValueError(f"wrong size capture at {i}")
        raw = between_projection.coordinates(groups[i].splitlines()[1:],len(cs))
        if between_projection.frame(list(map(between_projection.project_coordinate,raw))) != frames[i]:
            raise ValueError(f"binary64 size mismatch at {i}")
        expected.append(raw)
    # Check both elimination orders against the exact unrounded target
    # in hundredths, then require identical rounded cells. Pre-eliminating
    # viewport bounds can change low bits of a degenerate solution.
    native = between_bits.native_points(inputs)
    if len(native) != len(inputs):
        raise ValueError("missing size projection")
    distinct = 0
    residual = 0
    for i,((cs,mode,_,_),model,actual) in enumerate(zip(inputs,expected,native)):
        exact = [0,0,49.5,49.5]+[9900]*(2*len(cs)-2)
        if len(model) != len(exact) or len(actual) != len(exact):
            raise ValueError(f"wrong coordinate count at {i}")
        if between_projection.frame(list(map(between_projection.project_coordinate,actual))) != frames[i]:
            raise ValueError(f"native size mismatch at {i}")
        for x,y,z in zip(model,actual,exact):
            distinct += x != y
            residual = max(residual,abs(x-z),abs(y-z))
    if residual >= 1e-8:
        raise ValueError(f"coordinate outside tableau tolerance: {residual}")
    print(f"{len(inputs)} sizes matched, {distinct} unequal raw coordinates, max residual {residual}")


def check_recorded_variants(inputs, groups, both):
    # Keep the original replay failure separate from the later independent
    # sample. Neither set of observations changes the live pass criterion.
    path = parity.TESTS/"audits/f711172-distributed-variants.json"
    record = json.loads(path.read_text())
    i = record["index"]
    if (record["revision"] != parity.REV or record["suite"] != "distributed_ratios"
            or not 0 <= i < len(inputs) or record["label"] != parity.distributed_ratios()[0][i]):
        raise ValueError("wrong distributed layout recording")
    frames = record["frames"]
    trials = record["independent"]
    symbol = str(record["ktui"])
    # Reconstruct the old independent endpoint projection from the
    # captured LP. The recorded failure must remain reproducible.
    raw = between_projection.coordinates(groups[i].splitlines()[1:],3)
    historical = between_projection.frame(list(map(between_projection.project_coordinate,raw)))
    if (len(set(frames)) != len(frames) or len(frames) != 3
            or len(record["replays"]) != 32 or len(trials) != 256
            or set(trials) != set("012") or trials.count(symbol) != 63
            or set(str(record["first"])+record["replays"]) != set(trials)-{symbol}
            or frames[record["ktui"]] != historical):
        raise ValueError("inconsistent distributed layout observations")
    w,_,_,_,_,gap = inputs[i]
    problem = ties.prepare(groups[i].splitlines()[1:],3)
    exact = both[2*i+1]
    if exact not in frames or exact == historical or exact != both[2*i]:
        raise ValueError("missing exact alternative")
    for frame in frames:
        if ties.check(problem,w+2*gap,frame) != (sat if frame == exact else unsat):
            raise ValueError(f"unexpected decimal certificate at {i}: {frame}")
    current = str(frames.index(both[2*i]))
    if current not in record["replays"]:
        raise ValueError("corrected frame absent from the original replay")
    print(f"recorded case {i}: old frame missed 32 replays, new frame matched replay "
          f"{record['replays'].index(current)+1}, {trials.count(current)}/256 independent matches")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    parser.add_argument("--captured", action="store_true", help="require exact decimal optima for default frames")
    args = parser.parse_args()
    upstream = dense.pinned_upstream(args.upstream)
    check_sizes(upstream)
    cases, groups, frames = differences.capture_current(upstream, "distributed_ratios")
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        path = Path(tmp)/"both.k"
        path.write_text(distributed_ratios.probes(True)[1])
        both = subprocess.check_output(["k","run",path,"--debug"],text=True).splitlines()
    inputs = list(distributed_ratios.cases())
    if len(cases) != len(inputs) or len(both) != 2*len(inputs) or frames != both[::2]:
        raise ValueError("incomplete distributed frames")
    check_recorded_variants(inputs,groups,both)
    probes, expected = [], []
    displaced = anchors = conflicts = translations = 0
    for i, (w,a,b,cap,mode,gap) in enumerate(inputs):
        if cases[i] != (3,mode,gap,w+2*gap):
            raise ValueError(f"wrong constraint capture at {i}")
        rules = groups[i].splitlines()[1:]
        points = positions(w,a,b,cap,mode,gap)
        certify([2*x for x in points], rules)
        rounded = [(x+Fraction(101,2))//100 for x in points]
        exact = between_projection.frame(rounded)
        if both[2*i+1] != exact:
            raise ValueError(f"rational frame mismatch at {i}")
        displaced += frames[i] != exact
        # Include every simultaneous tie even if the final frame now
        # matches the exact optimum. Verify both unmodified coordinates
        # before enforcing the fixed target in the projected frame.
        pairs = [j for j in (1,3,5) if points[j]%100 == points[j+1]%100 == Fraction(99,2)]
        if not pairs and frames[i] == exact:
            continue
        raw = between_projection.coordinates(rules,3)
        observed = [between_projection.project_coordinate(x) for x in raw]
        for p,cell,result in zip(points,rounded,observed):
            if cell != result and (result+1 != cell or p%100 != Fraction(99,2)):
                raise ValueError(f"non-tie displacement at {i}")
        for j in pairs:
            length = (points[j+1]-points[j])/100
            if length.denominator != 1:
                raise ValueError("paired endpoints must span whole cells")
            if not length or observed[j+1]-observed[j] != length:
                if observed[j:j+2] != rounded[j:j+2]:
                    anchors += length == 0
                    conflicts += length != 0
                observed[j:j+2] = rounded[j:j+2]
            elif observed[j] != rounded[j]:
                translations += 1
        if between_projection.frame(observed) != frames[i]:
            raise ValueError(f"projected frame mismatch at {i}")
        cs = [f"Ratio({a},200)",f"Ratio({b},200)",f"Max({cap})"]
        probes.append((cs,mode,gap,w+2*gap))
        expected.append(raw)
    print(f"unique decimal optima: {len(inputs)} rational, {len(inputs)-displaced} default")
    between_bits.check_coordinates(probes, expected)
    print(f"verified {len(probes)} projections, {displaced} displaced frames, "
          f"{anchors} restored anchors, {conflicts} corrected lengths, {translations} translations")
    if args.captured and displaced:
        raise SystemExit("default distributed frames differ from exact decimal optima")


if __name__ == "__main__":
    main()
