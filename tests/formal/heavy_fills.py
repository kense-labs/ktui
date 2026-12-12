"""Check proportional and Min-bound allocations against captured Ratatui penalties."""
from fractions import Fraction
from itertools import groupby, product
import argparse
import json
from pathlib import Path

import dense
import parity
import ties


def candidate(pattern, mode, spacing, budget):
    weights = [1 if isinstance(c, parity.Min) else int(c[5:-1]) for c in pattern]
    total = sum(weights)
    if total > 1_000_000:
        sizes = [Fraction(budget*w,total) for w in weights]
    elif total == 1_000_000:
        fixed = min(4,Fraction(budget*weights[1],total-1+weights[1]))
        sizes = [fixed] + [Fraction((budget-fixed)*w,total-1) for w in weights[1:]]
    else:
        # Control case with one Min(4) and fifteen identical fills.
        fixed = min(budget,4)
        sizes = [fixed] + [Fraction(budget-fixed,15)]*15
    gap = 2*spacing if mode == "SpaceAround" else spacing
    edge = spacing if mode in ("SpaceAround","SpaceEvenly") else 0
    points = [0,100*edge]
    for size in sizes:
        end = points[-1]+100*size
        points.extend([end,end+100*gap])
    points[-1] = points[-2]+100*edge
    return points


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    parser.add_argument("--live-audit", type=Path)
    args = parser.parse_args()
    upstream = dense.pinned_upstream(args.upstream)
    live = {}
    budgets = [*range(8),120,65499]
    count = 0
    boundary = [parity.Min(4)] + ["Fill(65535)"]*15 + ["Fill(16974)"]
    for n, group in groupby([*parity.HEAVY_FILLS,boundary],len):
        patterns = list(group)
        specs = [parity.length_constraints(p) for p in patterns]
        rust,k = ties.programs(specs,[0,1],budgets,parity.FLEX)
        rust += """
                let gaps = match flex { Flex::SpaceAround => 2*cs.len(),
                    Flex::SpaceEvenly => cs.len()+1, _ => cs.len()-1 };
                let width = width + (gaps as u16)*spacing as u16;
"""
        k = k.replace("let panes,gaps", """
                let extra = if flex == ktui::Flex.SpaceAround { 2*cs.len }
                    else if flex == ktui::Flex.SpaceEvenly { cs.len+1 } else { cs.len-1 };
                let panes,gaps""").replace("0,0,w,1","0,0,w+extra*gap,1")
        cases = list(product(parity.FLEX,patterns,[0,1],budgets))
        groups,rows = ties.capture_frames(upstream,rust,k)
        if len(cases) != len(rows) or len(rows) != len(groups):
            raise ValueError("wrong weighted layout count")
        for (mode,pattern,gap,budget),group,row in zip(cases,groups,rows):
            header,*rules = group.splitlines()
            points = candidate(pattern,mode,gap,budget)
            if not rules or header != f"{n} {mode} {gap} {points[-1]//100}" or dense.frame(points) != row:
                raise ValueError(f"{pattern} {header} {budget}: {row} != {dense.frame(points)}")
            unique = len(pattern) >= 17 and pattern != boundary
            dense.certify(points,rules,unique=unique,prune_pairs=False)
            if pattern != boundary and budget < 8:
                # The live vertical probe starts at row one and omits spacers.
                panes = row.split("|")[:n]
                vertical = "".join(f"{int(y)+1},{h}|" for y,h in (r.split(",") for r in panes))
                live[tuple(pattern),mode,gap,budget] = (vertical,unique)
            count += 1
        print(f"certified {count} weighted layouts",flush=True)

    labels,_,_ = parity.heavy_fills()
    ordered = [live[tuple(p),mode,gap,b] for p,mode,gap,b in
               product(parity.HEAVY_FILLS,parity.FLEX,[0,1],range(8))]
    if len(live) != len(labels) or len(ordered) != len(labels):
        raise ValueError("missing live cases")
    rows,unique = zip(*ordered)
    recorded = json.loads((parity.TESTS/"audits/f711172-heavy-fills.json").read_text())
    if (recorded["revision"],recorded["suite"],recorded["total"]) != (parity.REV,"heavy_fills",len(rows)):
        raise ValueError("stale weighted layout audit")
    differences = recorded["differences"]
    if len(differences) != 8 or len({r["index"] for r in differences}) != 8:
        raise ValueError("missing or repeated weighted layout difference")
    for record in differences:
        i = record["index"]
        if not 0 <= i < len(rows) or not unique[i] or record["label"] != labels[i]:
            raise ValueError(f"uncertified weighted layout input {i}")
        if record["ktui"] != rows[i] or record["upstream"] == rows[i]:
            raise ValueError(f"weighted layout difference changed at {i}")
    print("verified eight recorded deviations from unique weighted layout optima")
    if args.live_audit and dense.verify_live(args.live_audit,labels,rows,"heavy_fills",unique):
        raise SystemExit("heavy Fill live comparison failed")


if __name__ == "__main__":
    main()
