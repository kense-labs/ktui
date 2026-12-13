"""Strict supporting slopes for a fixed chain of panes and interior gaps."""
from fractions import Fraction
from functools import lru_cache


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


def certify(points, rules, mode="Start"):
    # Coordinates use half-hundredths, including fractional units for
    # centered odd surpluses. Multiply every residual by
    # 400 to keep the original decimal coefficients exact.
    last = len(points)-1
    pinned = set()
    gradient = [0]*len(points)
    chain = {}
    anchor = None
    ends = {"Start": [(1,200)], "End": [(last-1,-200)],
            "Center": [(1,200),(last-1,200)]}[mode]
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
            # Removing the two fixed viewport coordinates leaves a
            # chain of differences and one constraint on its translation.
            free = [(i,v) for i,v in terms if i not in (0,last)]
            if free == ends and anchor is None:
                anchor = weight
            elif len(free) == 2:
                i = free[0][0]
                if free != [(i,200),(i-1,-200)] or i in chain:
                    raise ValueError(f"unexpected target {rule}")
                chain[i] = weight
            else:
                raise ValueError(f"unexpected alignment {rule}")
            continue
        # Choose a supporting slope for every other convex penalty.
        slope = 0
        if value > 0 and op != "GreaterOrEqual":
            slope = weight
        if value < 0 and op != "LessOrEqual":
            slope = -weight
        for i,v in terms:
            gradient[i] += slope*v
    if not {0,last} <= pinned or set(chain) != set(range(2,last)) or anchor is None:
        raise ValueError("missing pins or target intervals")
    # Chain slopes cannot affect the sum of free gradients. Solve
    # that equation first, then cancel each difference from the right.
    slope = Fraction(-sum(gradient[1:last]), sum(v for _,v in ends))
    if abs(slope) >= anchor:
        raise ValueError("no strict alignment slope")
    for i,v in ends:
        gradient[i] += slope*v
    # Strictly interior slopes force every chain equality to hold
    # at every optimum. The alignment then fixes the translation.
    for i in range(last-1,1,-1):
        if abs(gradient[i]) >= 200*chain[i]:
            raise ValueError(f"no strict supporting slope at {i}")
        gradient[i-1] += gradient[i]
    if gradient[1]:
        raise ValueError("uncancelled free gradient")
