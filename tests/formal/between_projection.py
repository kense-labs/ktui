"""Independent SpaceBetween projection from captured affine constraints.

Use sparse rows and an artificial objective for hard inequalities. The
production solver starts from a dense, pre-eliminated basis instead. No
candidate cells are supplied to either the rational or binary64 solve.
"""
from fractions import Fraction
import math
import re

from z3 import sat, unsat
import between_bits
from ieee64 import divide, plus, rounded, times
import ties
from weighted_projection import project


def add(row, other, scale):
    row[0] = plus(row[0], times(other[0], scale))
    for k, value in other.items():
        if k:
            updated = plus(row.get(k, 0.0), times(value, scale))
            if abs(updated) < 1e-8:
                row.pop(k, None)
            else:
                row[k] = updated


def coordinates(rules, n):
    last = 2*n+2
    index = last
    rows = {}
    dummy = set()
    cost = {0: 0.0}
    objectives = [cost]

    def pivot(row, symbol):
        factor = divide(-1.0, row.pop(symbol))
        for k in row:
            row[k] = times(row[k], factor)
        for other in [*rows.values(), *objectives]:
            if symbol in other:
                add(other, row, other.pop(symbol))
        rows[symbol] = row

    def optimize(target):
        for _ in range(1024):
            entering = min((k for k,v in target.items() if k and k not in dummy and v < 0), default=None)
            if entering is None:
                return
            _, leaving = min((divide(-r[0], r[entering]),i) for i,r in rows.items()
                             if i > last and r.get(entering,0) < 0)
            row = rows.pop(leaving)
            row[leaving] = -1.0
            pivot(row, entering)
        raise ValueError("pivot limit in independent projection")

    for rule in rules:
        relation, weight, constant, *fields = rule.split()
        weight = rounded(weight)
        row = {0: rounded(constant)}
        for col, value in zip(fields[::2], fields[1::2]):
            symbol = int(col)+1
            if symbol in rows:
                add(row, rows[symbol], rounded(value))
            else:
                row[symbol] = plus(row.get(symbol,0.0), rounded(value))
        index += 1
        marker = index
        if relation == "Equal" and weight < 0:
            row[marker] = 1.0
            dummy.add(marker)
        else:
            row[marker] = 1.0 if relation == "LessOrEqual" else -1.0
            if weight > 0:
                index += 1
                row[index] = -row[marker]
                cost[index] = weight
                if relation == "Equal":
                    cost[marker] = weight
        if row[0] < 0:
            row = {k:-v for k,v in row.items()}
        subject = next((k for k in row if 0 < k <= last), None)
        if subject is None:
            subject = next((k for k in range(marker,index+1) if row[k] < 0 and k not in dummy), None)
        if subject is not None:
            pivot(row, subject)
        else:
            index += 1
            rows[index] = row
            objectives.append(row.copy())
            optimize(objectives[-1])
            if abs(objectives.pop()[0]) >= 1e-8:
                raise ValueError("infeasible artificial objective")
            if index in rows:
                row = rows.pop(index)
                key = next((k for k in row if k and k not in dummy), None)
                if key is not None:
                    pivot(row, key)
            for other in [*rows.values(),cost]:
                other.pop(index,None)
        optimize(cost)
    return [rows[k][0] for k in range(1,last+1)]


def project_coordinate(value):
    # Cancellation may put an outer edge just below zero. Rust's
    # first round() maps such residuals to signed zero.
    if -0.5 < value < 0:
        return 0
    return project(Fraction(value))


def frame(cells):
    parts = [f"{a},{max(0,b-a)}|" for a,b in zip(cells,cells[1:])]
    return "".join(parts[1::2]+parts[::2])


def rational_points(cs, gap, width):
    basis = width-gap*(len(cs)-1)
    fixed, weights = [], []
    for c in cs:
        fill = re.fullmatch(r"Fill\((\d+)\)",str(c))
        ratio = re.fullmatch(r"Ratio\((\d+),(\d+)\)",str(c))
        percent = re.fullmatch(r"Percentage\((\d+)\)",str(c))
        if fill and int(fill[1]) > 0:
            weights.append(int(fill[1]))
            fixed.append(0)
            continue
        if ratio:
            size = Fraction(basis*int(ratio[1]),int(ratio[2]))
        elif percent:
            size = Fraction(basis*int(percent[1]),100)
        elif isinstance(c,int):
            size = c
        else:
            return None
        fixed.append(size)
        weights.append(0)
    if sum(bool(w) for w in weights) < 2 or sum(fixed) >= basis:
        return None
    unit = Fraction(basis-sum(fixed),sum(weights))
    cursor = Fraction(0)
    points = [cursor]
    for size,weight in zip(fixed,weights):
        points.extend([cursor, cursor+size+unit*weight])
        cursor = points[-1]+gap
    points.append(Fraction(width))
    if min(points) < 0 or max(points) > width:
        return None
    return [100*x for x in points]


def verify(inputs, groups, frames):
    ideal = frames.copy()
    changed, probes, expected = [], [], []
    if not len(inputs) == len(groups) == len(frames):
        raise ValueError("incomplete weighted projection")
    for i, ((cs, mode, gap, width),group,actual) in enumerate(zip(inputs,groups,frames)):
        if mode != "SpaceBetween":
            continue
        points = rational_points(cs,gap,width)
        if not points:
            continue
        cells = [(math.floor(p+Fraction(1,2))+50)//100 for p in points]
        ideal[i] = frame(cells)
        rules = group.splitlines()[1:]
        modeled = coordinates(rules,len(cs))
        if any(not math.isfinite(x) for x in modeled):
            raise ValueError(f"nonfinite projected coordinate at {i}")
        projected = [project(Fraction(x)) for x in modeled]
        result = frame(projected)
        if result != actual:
            raise ValueError(f"case {i}: incremental projection {result} differs from K {actual}")
        if actual != ideal[i]:
            # Require every changed coordinate to sit exactly on a
            # half-hundredth transition in the true rational solution.
            for observed, p, cell in zip(projected,points,cells):
                if observed != cell and (observed+1 != cell or p%100 != Fraction(99,2)):
                    raise ValueError(f"non-tie displacement at {i}")
            status = ties.check(ties.prepare(rules,len(cs)),width,actual)
            if status not in (sat,unsat):
                raise ValueError(f"inconclusive raw model for {i}")
            if status == unsat:
                changed.append(i)
        probes.append(inputs[i])
        expected.append(modeled)
    between_bits.check_coordinates(probes, expected)
    print(f"independent SpaceBetween projection: {len(probes)} full frames, decimal rejections {changed}")
    return ideal, changed


def check_replays(directory, name, labels, frames, count):
    import differences

    rows = differences.read_audit(directory / "between", name, labels)
    if len(rows) != count or any(row["ktui"] != frames[row["index"]] for row in rows):
        raise ValueError(f"{name}: emitted frames differ from the projection audit")
    print(f"{name}: all {count} recorded differences matched on full replay")
