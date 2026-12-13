"""Certify the fixed End and Center splits and check binary64 tie displacements."""
import argparse
from fractions import Fraction
from pathlib import Path
import subprocess
import tempfile

import dense
import aligned_ratios
import between_bits
import between_projection
import differences
from fixed_chain import certify
import parity
from weighted_projection import project


def positions(w, a, b, cap, mode, gap):
    # Work in hundredths. The left and right margins sum to the
    # remaining space. Center splits it exactly before either rounding.
    sizes = [Fraction(w*a,2), Fraction(w*b,2), 100*cap]
    width = 100*(w+2*gap)
    cursor = width - sum(sizes) - 200*gap
    if mode == "Center":
        cursor /= 2
    points = [0]
    for size in sizes:
        points.extend([cursor,cursor+size])
        cursor += size + 100*gap
    points.append(width)
    return points


def check_sizes(upstream):
    # Force a leading tie at every supported size, including a run of
    # zero-width targets that reaches the final coordinate.
    inputs = []
    for mode,a,b,basis in [("End",144,27,31), ("Center",118,56,23)]:
        for n in range(2,13):
            if n == 2:
                cs = [f"Ratio({101 if mode == 'End' else 2},200)", "Max(0)"]
                w = 1
            else:
                cs = [f"Ratio({a},200)",f"Ratio({b},200)","Max(2)"] + ["Max(0)"]*(n-3)
                w = basis
            inputs.append((cs,mode,1,w+n-1))
    _, origin, marker, emit = differences.PROBES["fixed_ratios"]
    cases, groups, frames = differences.capture_probe(
        upstream, "aligned sizes", parity.layout_frames(inputs), origin, marker, emit)
    expected = []
    for i, (cs,mode,gap,width) in enumerate(inputs):
        if cases[i] != (len(cs),mode,gap,width):
            raise ValueError(f"wrong size capture at {i}")
        raw = between_projection.coordinates(groups[i].splitlines()[1:],len(cs))
        expected.append(raw)
        if between_projection.frame([project(Fraction(x)) for x in raw]) != frames[i]:
            raise ValueError(f"binary64 size mismatch at {i}")
    between_bits.check_coordinates(inputs, expected)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    parser.add_argument("--captured", action="store_true", help="require exact decimal optima for default frames")
    args = parser.parse_args()
    upstream = dense.pinned_upstream(args.upstream)
    check_sizes(upstream)
    cases, groups, frames = differences.capture_current(upstream, "aligned_ratios")
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        path = Path(tmp)/"both.k"
        path.write_text(aligned_ratios.K.replace("BOTH","true"))
        both = subprocess.check_output(["k","run",path,"--debug"],text=True).splitlines()
    inputs = list(aligned_ratios.cases())
    if len(cases) != len(inputs) or len(both) != 2*len(inputs) or frames != both[::2]:
        raise ValueError("incomplete aligned frames")
    probes, expected = [], []
    for i, (w,a,b,cap,mode,gap) in enumerate(inputs):
        if cases[i] != (3,mode,gap,w+2*gap):
            raise ValueError(f"wrong constraint capture at {i}")
        rules = groups[i].splitlines()[1:]
        points = positions(w,a,b,cap,mode,gap)
        certify([2*x for x in points], rules, mode)
        rounded = [(x+Fraction(101,2))//100 for x in points]
        exact = between_projection.frame(rounded)
        if both[2*i+1] != exact:
            raise ValueError(f"rational frame mismatch at {i}")
        if frames[i] == exact:
            continue
        raw = between_projection.coordinates(rules,3)
        observed = [project(Fraction(x)) for x in raw]
        if between_projection.frame(observed) != frames[i]:
            raise ValueError(f"binary64 frame mismatch at {i}")
        for p,cell,result in zip(points,rounded,observed):
            if cell != result and (result+1 != cell or p%100 != Fraction(99,2)):
                raise ValueError(f"non-tie displacement at {i}")
        cs = [f"Ratio({a},200)",f"Ratio({b},200)",f"Max({cap})"]
        probes.append((cs,mode,gap,w+2*gap))
        expected.append(raw)
    print(f"unique decimal optima: {len(inputs)} rational, {len(inputs)-len(probes)} default")
    between_bits.check_coordinates(probes, expected)
    print(f"verified {len(probes)} displaced frames from captured constraints")
    if args.captured and probes:
        raise SystemExit("default aligned frames differ from exact decimal optima")


if __name__ == "__main__":
    main()
