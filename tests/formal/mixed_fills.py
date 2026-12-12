"""Certify mixed heavy Fill layouts against the constraints emitted by Ratatui."""
from fractions import Fraction
from itertools import groupby, product
import argparse
from pathlib import Path
import random
import subprocess
import tempfile

import dense
import parity
import ties


FILL = "Fill(65535)"
PATTERNS = parity.MIXED_FILLS
WIDTHS = parity.MIXED_WIDTHS
BELOW = [parity.Min(4)] + [FILL]*15 + [6]


def check_prefix():
    """Compare the native overflow path with arbitrary-precision division."""
    rng = random.Random(142)
    lines = ['import ktui from "../..";', 'fn main() {']
    large = 0
    for _ in range(512):
        scale = rng.randint(1,200*65535*1_000_000)
        total = rng.randint(1_000_001,65535**2)*rng.choice([1,1_000_000])
        prefix = rng.choice([total,1,0,total-1,rng.randint(0,total)])
        expected = scale*prefix//total
        large += scale*prefix >= 2**63
        lines.append(f"assert(ktui::weighted_prefix({scale},{prefix},{total}) == {expected});")
    lines.append('}')
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        (Path(tmp)/"prefix.k").write_text("\n".join(lines))
        subprocess.run(["k","run","prefix.k","--debug"],cwd=tmp,check=True)
    print(f"checked 512 prefix quotients including {large} products above i64",flush=True)


def candidate(pattern, mode, spacing, width):
    n = len(pattern)
    basis = width-spacing*(n-1)
    around = mode == "SpaceAround"
    even = mode == "SpaceEvenly"
    available = basis-spacing*(1 if around else 2 if even else 0)
    sizes = [Fraction(0)]*n
    weights = [Fraction(0)]*n
    for i,c in enumerate(pattern):
        if isinstance(c,int):
            sizes[i] = min(available,c)
            available -= sizes[i]
        elif isinstance(c,parity.Min):
            weights[i] = 1
        elif c == FILL:
            weights[i] = 65535
        elif c == "Fill(0)":
            weights[i] = Fraction(1,1_000_000)
    if pattern[-2:] == [6,6]:
        # At the trailing edge the adjacent cost is x+|x-y|, with
        # x+y fixed when both lengths cannot be met. It is least at x=y.
        sizes[-2] = sizes[-1] = Fraction(sizes[-2]+sizes[-1],2)
    # At 18 to 22 panes, a SpaceAround edge costs less than Length
    # and more than Percentage, Ratio, Max or the proportional group.
    gap = Fraction(spacing)
    if around:
        extra = min(available,n*spacing)
        gap += Fraction(extra,n)
        available -= extra
    for key,target in [("Percentage(50)",Fraction(basis,2)),
                       ("Percentage(25)",Fraction(basis,4)),
                       ("Ratio(1,4)",Fraction(basis,4)),("Max(5)",5)]:
        if key in pattern:
            sizes[pattern.index(key)] = min(available,target)
            available -= min(available,target)
    edge = gap/2 if around else gap if even else 0
    points = [0,100*edge]
    if pattern == BELOW:
        # Below one million the minimum still outranks growth of the
        # proportional group but loses to Length and the edge ties.
        sizes[0] = min(4,available)
        weights[0] = 0
        available -= sizes[0]
    total = sum(weights)
    for size,weight in zip(sizes,weights):
        end = points[-1]+100*(size+Fraction(available*weight,total))
        points.extend([end,end+100*gap])
    points[-1] = points[-2]+100*edge
    return points


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream",type=Path)
    parser.add_argument("--live-audit",type=Path)
    args = parser.parse_args()
    upstream = dense.pinned_upstream(args.upstream)
    check_prefix()
    certified = {}
    count = 0
    for n, group in groupby([*PATTERNS,BELOW],len):
        patterns = list(group)
        specs = [parity.length_constraints(p) for p in patterns]
        programs = ties.programs(specs,[0,1],WIDTHS,parity.FLEX)
        groups,rows = ties.capture_frames(upstream,*programs)
        cases = list(product(parity.FLEX,patterns,[0,1],WIDTHS))
        if len(groups) != len(cases) or len(rows) != len(cases):
            raise ValueError("wrong number of mixed Fill frames")
        for (mode,pattern,gap,width),group,row in zip(cases,groups,rows):
            header,*rules = group.splitlines()
            if not rules or header != f"{n} {mode} {gap} {width}":
                raise ValueError(header)
            points = candidate(pattern,mode,gap,width)
            dense.certify(points,rules,prune_pairs=False)
            if dense.frame(points) != row:
                raise ValueError(f"{header} pattern {pattern}: {row} != {dense.frame(points)}")
            certified[tuple(pattern),mode,gap,width] = row
            count += 1
        print(f"certified {count} unique mixed Fill frames",flush=True)

    labels,_,_ = parity.mixed_fills()
    rows = [certified[tuple(p),mode,gap,w] for p,mode,gap,w in
            product(PATTERNS,parity.FLEX,[0,1],WIDTHS)]
    if len(rows) != len(labels) or len(certified) != len(labels)+len(parity.FLEX)*2*len(WIDTHS):
        raise ValueError("missing mixed Fill frames")
    dense.verify_recorded_differences("mixed_fills",labels,rows,[True]*len(rows),2)
    if args.live_audit and dense.verify_live(args.live_audit,labels,rows,"mixed_fills"):
        raise SystemExit("mixed Fill live comparison failed")


if __name__ == "__main__":
    main()
