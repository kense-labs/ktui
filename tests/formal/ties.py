"""Prove a rounded layout frame admits a global optimum.

For each affine residual a*x+b choose a slope y. For absolute penalties
w*abs(r), |y| <= w, and for one-sided penalties w*max(0,r), 0 <= y <= w.
A feasible point also satisfies y*r <= 0 for required inequalities (y >= 0)
or y*r == 0 for required equalities. If sum(y*a) == 0, sum(y*b) is therefore
a global lower bound. A feasible frame with total epigraph cost <= this
bound is optimal. All checks use linear rational arithmetic.
"""
from itertools import product
from fractions import Fraction
from pathlib import Path
import subprocess
import sys
import tempfile

from z3 import Real, RealVal, SolverFor, Sum, sat, unsat, unknown
import dense
import parity

MODES = [*parity.FLEX, "Legacy"]
GAPS = [-1, 0, 1, 2, 3]
WIDTHS = [*range(31), 39, 76, 79, 80, 87, 99, 100, 120]
SPECS = [
    (f"Length({a}),Min({b}),Length({c})",
     f"ktui::length({a}),ktui::constraint_min({b}),ktui::length({c})")
    for a,b,c in parity.FLANKING_TRIPLES
] + [
    ("Length(6),Fill(1),Length(6)", "ktui::length(6),ktui::fill(),ktui::length(6)"),
    ("Ratio(1,3),Percentage(20),Ratio(2,3)", "ktui::ratio(1,3),ktui::percentage(20),ktui::ratio(2,3)"),
]


def programs(specs, gaps, widths, modes=MODES):
    rust = """
fn main() {
    for (cs,flex) in [%s] {
        for spacing in %s {
            for width in %s {
""" % (",\n".join(f"([{r}],Flex::{mode})" for mode,(r,_) in product(modes,specs)), gaps, widths)
    k = """
import ktui from "../..";
fn main() {
    let sets = [%s];
    for flex in [%s] {
      for cs in sets {
        for gap in %s {
            let l = ktui::horizontal(cs).with_flex(flex).with_spacing(gap);
            for w in %s {
                let panes,gaps = l.split_with_spacers(ktui::rect(0,0,w,1));
                var out: u8[>..] = [];
                for p in panes {format(out,p.x,",",p.width,"|");}
                for p in gaps {format(out,p.x,",",p.width,"|");}
                print(out);
            }
        }
      }
    }
}
""" % (",".join(f"[{k}]" for _,k in specs), ",".join(f"ktui::Flex.{m}" for m in modes), gaps, widths)
    return rust,k


def prepare(rules, panes=3, *, terms=None, tight=None):
    solver = SolverFor("QF_LRA")
    solver.set(timeout=5000)
    points = [Real(f"x{i}") for i in range(2*panes+2)]
    slopes = [[] for _ in points]
    cost, bound = [], []
    for n,line in enumerate(rules):
        op,weight,constant,*fields = line.split()
        if op not in ("Equal","LessOrEqual","GreaterOrEqual") or len(fields)%2:
            raise ValueError(line)
        sign = -1 if op == "GreaterOrEqual" else 1
        # The second required equality pins the right endpoint. Keep the
        # expression linear by instantiating its constant once per check.
        if n == 1:
            if (op,weight,fields) != ("Equal","-1",[str(len(points)-1),"1"]):
                raise ValueError(line)
            endpoint_slope = Real("y1")
            slopes[-1].append(endpoint_slope)
            continue
        b = sign*RealVal(constant)
        residual = b
        y = Real(f"y{n}")
        for i,c in zip(fields[::2],fields[1::2]):
            a = sign*RealVal(c)
            residual += a*points[int(i)]
            slopes[int(i)].append(a*y)
        bound.append(b*y)
        eq = op == "Equal"
        if weight == "-1":
            solver.add(residual == 0 if eq else residual <= 0)
            if not eq:
                solver.add(y >= 0)
        else:
            if tight is not None and Fraction(weight) >= 10_000_000:
                tight.append(residual == 0)
            w = RealVal(weight)
            penalty = Real(f"p{n}")
            solver.add(w > 0, y <= w, y >= (-w if eq else 0),
                       penalty >= residual, penalty >= (-residual if eq else 0))
            cost.append(w*penalty)
        if terms is not None:
            terms.append((y, residual, 0 if weight == "-1" else w*penalty))
    solver.add(*(Sum(column)==0 for column in slopes))
    return solver,points,Sum(cost)-Sum(bound),endpoint_slope


def tight_targets(rules, panes):
    # Large Fill(0) systems have many interchangeable gap constraints
    # and pairwise penalties with tiny coefficients.
    return [] if panes >= 8 and any("0.000001" in line for line in rules) else None


def check(problem, width, frame, *, witnesses=None, tight=None):
    solver,points,duality_gap,endpoint_slope = problem
    solver.push()
    solver.add(points[-1] == 100*width, duality_gap <= -100*width*endpoint_slope)
    cells = [tuple(map(int,item.split(","))) for item in frame.rstrip("|").split("|")]
    # Interleave spacers and panes. Ratatui rounds first to hundredths and
    # then to integer cells, saturating negative spacer widths at zero.
    panes = len(points)//2-1
    if len(cells) != 2*panes+1:
        raise ValueError(frame)
    ordered = cells.copy()
    ordered[::2], ordered[1::2] = cells[panes:], cells[:panes]
    for i,(start,length) in enumerate(ordered):
        if i+1 < len(ordered) and max(0,ordered[i+1][0]-start) != length:
            raise ValueError(frame)
    for point,cell in zip(points,[x for x,_ in ordered]+[sum(ordered[-1])]):
        solver.add(point*2 >= 200*cell-101, point*2 < 200*cell+99)
    # A satisfying assignment with additional primal equalities still
    # has to attain the original dual bound. Never infer infeasibility
    # from this restricted search. Drop the hints before checking again.
    if tight:
        solver.push()
        solver.add(*tight)
        status = solver.check()
        if status == sat and witnesses is not None:
            witnesses.append(solver.model())
        solver.pop()
        if status == sat:
            solver.pop()
            return sat
    active = solver
    status = solver.check()
    if status == unknown:
        # Incremental bases can stall on near-degenerate Fill(0) ties.
        # Retry exactly the current obligations without the earlier pivots.
        fresh = SolverFor("QF_LRA")
        fresh.set(timeout=15000)
        fresh.add(*solver.assertions())
        active = fresh
        status = fresh.check()
    if status == sat and witnesses is not None:
        witnesses.append(active.model())
    solver.pop()
    return status


def check_pair(rules, panes, width, native, reference):
    # A feasible dual certificate attaining the native cost bounds every
    # primal solution of this same input. Every other optimum attains that
    # same bound, even when it rounds to different cells. Fix only the dual
    # slopes. No native coordinates or penalties constrain the second frame.
    terms = []
    tight = tight_targets(rules, panes)
    problem = prepare(rules, panes, terms=terms, tight=tight)
    witnesses = []
    first = check(problem, width, native, witnesses=witnesses, tight=tight)
    if first == sat:
        solver, _, _, endpoint = problem
        model = witnesses[0]
        solver.add(endpoint == model.eval(endpoint, model_completion=True))
        # Each penalty minus its supporting linear form is nonnegative.
        # Their sum vanishes at optimum, so each term must vanish too.
        for y, residual, penalty in terms:
            slope = model.eval(y, model_completion=True)
            solver.add(y == slope, penalty == slope*residual)
    return first, check(problem, width, reference)


def capture_frames(upstream,rust,k):
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        root = Path(tmp)
        groups = dense.capture(upstream,root,rust).split("case ")[1:]
        (root / "probe.k").write_text(k)
        rows = subprocess.check_output(["k","run","probe.k","--debug"],cwd=root,text=True).splitlines()
    return groups,rows


def certify(cases,groups,rows,progress=0):
    if len(rows) != len(cases) or len(groups) != len(cases):
        raise ValueError(f"expected {len(cases)} layouts, got {len(groups)} constraint sets and {len(rows)} K frames")
    previous = None
    for i, ((panes,mode,gap,width),group,row) in enumerate(zip(cases,groups,rows),1):
        header,*rules = group.splitlines()
        if header != f"{panes} {mode} {gap} {width}" or not rules:
            raise ValueError(header)
        endpoint = rules[1].split()
        if Fraction(endpoint[2]) != -100*width:
            raise ValueError(rules[1])
        endpoint[2] = "0"
        rules[1] = " ".join(endpoint)
        if rules != previous:
            tight = tight_targets(rules, panes)
            problem = prepare(rules,panes,tight=tight)
            previous = rules
        status = check(problem,width,row,tight=tight)
        if status != sat:
            raise ValueError(f"case {i} {mode} gap={gap} width={width} {row} {status}")
        if progress and i%progress == 0:
            print(f"{mode} proofs {i}/{len(rows)}",flush=True)
    return problem


def certify_pairs(upstream):
    specs = [(f"{a},{b}", f"ktui::{ka},ktui::{kb}")
             for (a,ka),(b,kb) in product(parity.PAIR_INPUTS, repeat=2)]
    gaps, widths = [-parity.PAIR_OVERLAP], list(range(21))
    groups,rows = capture_frames(upstream,*programs(specs,gaps,widths))
    cases = [(2,mode,gap,width) for mode,_,gap,width in product(MODES,specs,gaps,widths)]
    problem = certify(cases,groups,rows,len(specs)*len(widths))
    # The last pair has two Fill(0) panes in Legacy. An empty frame with
    # a positive gap cannot be optimal when overlap is requested.
    if check(problem,20,"0,0|20,0|0,0|0,20|20,0|") != unsat:
        raise ValueError("suboptimal overlapping pair accepted")
    print(f"certified {len(rows)} overlapping pairs and rejected a suboptimal frame")


def certify_overlapping_triples(upstream):
    # Batch by leading constraint to bound memory for the captured LPs.
    inputs = parity.TRIPLE_INPUTS
    total = 0
    for first in inputs:
        specs = [parity.length_constraints([first,a,b]) for a,b in product(inputs, repeat=2)]
        widths = list(range(21))
        groups,rows = capture_frames(upstream,*programs(specs,[-5],widths))
        cases = [(3,mode,-5,width) for mode,_,width in product(MODES,specs,widths)]
        certify(cases,groups,rows)
        total += len(rows)
        print(f"certified {total} overlapping triples", flush=True)


def main():
    upstream = dense.pinned_upstream(sys.argv[1])
    certify_pairs(upstream)
    certify_overlapping_triples(upstream)
    groups,rows = capture_frames(upstream,*programs(SPECS,GAPS,WIDTHS))
    cases = [(3,mode,gap,width) for mode,_,gap,width in product(MODES,SPECS,GAPS,WIDTHS)]
    problem = certify(cases,groups,rows,len(WIDTHS)*len(GAPS))
    # A feasible frame covering the same area, with a deliberately worse
    # objective than the final ratio/percentage/ratio layout.
    bad = "0,120|120,0|120,0|0,0|120,0|120,0|120,0|"
    if check(problem,120,bad) != unsat:
        raise ValueError("suboptimal frame accepted")
    print(f"certified {len(rows)} three-pane frames and rejected a suboptimal frame")


if __name__ == "__main__":
    main()
