"""Solve the captured LP before looking at either implementation's cell output."""
from fractions import Fraction
import math
import struct

from z3 import sat
import ties
from ieee64 import rounded


def binary_rules(rules):
    # Rust Display emits shortest round-trip decimals for these f64 values.
    # Recover their actual bit values as rationals, including the constants.
    for line in rules:
        op, weight, constant, *terms = line.split()
        if len(terms) % 2:
            raise ValueError(line)
        fields = [op, str(Fraction(float(weight))), str(Fraction(float(constant)))]
        for col, value in zip(terms[::2], terms[1::2]):
            fields.extend((col, str(Fraction(float(value)))))
        yield " ".join(fields)


def project(point):
    # Check the nearest-even conversion against exact adjacent midpoints.
    # Values here are nonnegative and expressed in hundredths of a cell.
    value = float(point)
    if not 0 <= point <= 6553500:
        raise ValueError(f"coordinate out of bounds: {point}")
    exact = Fraction(value)
    if point != exact:
        neighbor = math.nextafter(value, math.inf if point > exact else -math.inf)
        distance = abs(point - exact)
        other = abs(point - Fraction(neighbor))
        odd = struct.pack(">d", value)[-1] & 1
        if distance > other or (distance == other and odd):
            raise ValueError(f"incorrect binary64 conversion of {point}")
    # Both remaining steps are half-up. Avoid an extra float addition.
    hundredths = (2*exact.numerator + exact.denominator) // (2*exact.denominator)
    return (hundredths + 50) // 100


def solve(rules, n, width):
    solver, points, gap, slope = ties.prepare(rules, n)
    solver.add(points[-1] == 100*width, gap <= -100*width*slope)
    status = solver.check()
    if status != sat:
        raise ValueError(f"no certified optimum: {status}")
    model = solver.model()
    coordinates = [model[p].as_fraction() for p in points]
    for p in coordinates:
        if rounded(str(p)) != float(p):
            raise ValueError(f"IEEE conversion differs from host for {p}")
    cells = [project(p) for p in coordinates]
    rects = [f"{a},{max(0,b-a)}|" for a,b in zip(cells, cells[1:])]
    return "".join(rects[1::2] + rects[::2])


def check(cases, groups, frames, decimal_rejections):
    if not cases or len(cases) != len(groups) or len(groups) != len(frames):
        raise ValueError("missing projection inputs")
    # Probe both sides of a binary64 midpoint for every cell transition.
    # The half-integer threshold has an even significand throughout u16.
    for cell in range(1, 65536):
        boundary = Fraction(200*cell - 101, 2)
        step = boundary - Fraction(math.nextafter(float(boundary), -math.inf))
        if (project(boundary - step) != cell - 1 or
                project(boundary - step/2) != cell or project(boundary) != cell):
            raise ValueError(f"incorrect binary64 transition at cell {cell}")
    print("verified binary64 transitions at 65535 cell boundaries")
    for i, ((n, _, _, width), group, frame) in enumerate(zip(cases, groups, frames)):
        rules = group.splitlines()[1:]
        actual = solve(binary_rules(rules), n, width)
        if actual != frame:
            raise ValueError(f"case {i}: binary64 projection {actual} differs from K {frame}")
        # Isolate coordinate conversion from coefficient conversion. Retain
        # every captured decimal as-is for this second, independent solve.
        if i in decimal_rejections and solve(rules, n, width) != frame:
            raise ValueError(f"case {i}: decimal optimum projected to binary64 differs from K")
    print(f"binary64 projection before incremental rounding: {len(cases)} frames matched without cell constraints")
    print(f"decimal coefficients retained: {len(decimal_rejections)} rejections matched after conversion")
