"""Check exact optimality against constraints emitted by pinned Ratatui code.

Capture constraints *before* the randomized simplex solver runs. For each
candidate we check primal feasibility and seek a supporting hyperplane for
every penalty such that the sum (including hard normals) is zero. This is
independent of the direct frame comparison. Strict complementary slopes and
full rank of the tight constraints certify uniqueness over the reals.
"""
import argparse
from fractions import Fraction
from math import lcm
from pathlib import Path
import hashlib
import json
import shutil
import subprocess
import sys
import tempfile

from z3 import Real, Solver, sat

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import parity


def probe(upstream, program):
    source = (upstream / "ratatui-core/src/layout/layout.rs").read_text()

    def section(start, end):
        i = source.index(start)
        return source[i:source.index(end, i)]

    return """
use std::iter;
use itertools::Itertools;
use kasuari::WeightedRelation::{EQ, GE, LE};
use kasuari::{AddConstraintError, Expression, Strength, Variable};
#[allow(unused_imports)]
use ratatui_core::layout::{Constraint, Constraint::*, Flex};
use strengths::*;
struct Solver(Vec<kasuari::Constraint>);
impl Solver {
    fn add_constraint(&mut self, c: kasuari::Constraint) -> Result<(), AddConstraintError> {
        self.0.push(c);
        Ok(())
    }
}
""" + section("const FLOAT_PRECISION_MULTIPLIER:", ";") + ";\n" + section(
        "fn configure_area(", "// Used instead of") + section(
        "#[derive(Debug, Clone, Copy, Eq, PartialEq, Hash)]\nstruct Element", "#[cfg(test)]") + """
fn emit(cs: &[Constraint], flex: Flex, spacing: i16, width: u16) -> Result<(), AddConstraintError> {
    let mut solver = Solver(Vec::new());
    let area_start = 0.0;
    let area_end = f64::from(width)*FLOAT_PRECISION_MULTIPLIER;
    let constraints = cs;
""" + section("let variable_count =", "let flex = self.flex;").replace(
        "self.constraints.len()", "cs.len()") + section(
        "let area_size = Element::from(", "let changes: HashMap") + """
    println!("case {} {:?} {} {}",cs.len(),flex,spacing,width);
    let indices: std::collections::HashMap<_,_> = variables.iter().copied()
        .enumerate().map(|(i,v)| (v,i)).collect();
    for c in solver.0 {
        let strength = if c.strength()==Strength::REQUIRED { -1.0 } else { c.strength().value() };
        print!("{:?} {} {}", c.op(), strength, c.expr().constant);
        for term in &c.expr().terms {
            let id = indices[&term.variable];
            print!(" {} {}",id,term.coefficient);
        }
        println!();
    }
    Ok(())
}
""" + program


def capture(upstream, root, cases):
    return capture_program(upstream, root, cases + """
                emit(&cs,flex,spacing as i16,width).unwrap();
            }
        }
    }
}
""")


def capture_program(upstream, root, program):
    (root / "src").mkdir()
    shutil.copy(upstream / "Cargo.lock", root)
    # When CARGO_TARGET_DIR is shared, different generated probes must
    # not overwrite one another's executable before cargo run launches it.
    source = probe(upstream,program)
    tag = hashlib.sha256(source.encode()).hexdigest()[:16]
    manifest = """[package]
name="dense_constraints_%s"
version="0.1.0"
edition="2024"
[dependencies]
kasuari="0.4"
itertools="0.15"
ratatui-core={path=%s}
""" % (tag,json.dumps(str(upstream / "ratatui-core")))
    (root / "Cargo.toml").write_text(manifest)
    (root / "src/main.rs").write_text(source)
    return subprocess.check_output(["cargo","run","--quiet"], cwd=root, text=True)


def candidate(n, mode, spacing, width):
    # Build exact rational endpoints in the upstream solver's hundredths.
    if mode == "Start":
        sizes = [Fraction(20,n-1)]*n
        sizes[1] = 0
        gaps = [0] + [spacing]*(n-1) + [0]
    else:
        sizes = [6,6]+[1]*(n-3)+[3]
        if mode == "SpaceAround" and spacing:
            sizes[1] = sizes[-1] = 9
        remaining = width-sum(sizes)
        if mode == "SpaceAround":
            edge = Fraction(remaining,2*n)
            gaps = [edge]+[2*edge]*(n-1)+[edge]
        elif mode == "SpaceBetween":
            gaps = [0]+[Fraction(remaining,n-1)]*(n-1)+[0]
        elif mode == "SpaceEvenly":
            gaps = [Fraction(remaining,n+1)]*(n+1)
        else:
            raise ValueError(mode)
    points = [Fraction(0)]
    for gap,size in zip(gaps,sizes):
        points.append(points[-1]+100*gap)
        points.append(points[-1]+100*size)
    points.append(points[-1]+100*gaps[-1])
    if points[-1] != width*100:
        raise ValueError("incorrect total extent")
    return points


def frame(points):
    rounded = [(int(x+Fraction(1,2))+50)//100 for x in points]
    if any(points[i+1] < points[i] for i in range(1,len(points)-1,2)):
        raise ValueError("negative pane width")
    # A negative gap moves the following start left. Its rendered Rect
    # retains the previous end coordinate and saturates its width at zero.
    order = [*range(1,len(points)-1,2), *range(0,len(points)-1,2)]
    return "".join(f"{rounded[i]},{max(0,rounded[i+1]-rounded[i])}|" for i in order)


def coefficient(value):
    # Ratio and Percentage use decimal coefficients in the captured LP.
    # Parse the printed rational exactly. Most terms are integral.
    return int(value) if value.lstrip("-").isdigit() else Fraction(value)


def certify(points, rules, *, unique=True, middle_tie=None, minimum_tie=None, prune_pairs=True):
    solver = Solver()
    solver.set(timeout=30000)
    # Only the sign and zero set of each residual matter. Clear the
    # common positive coordinate denominator once for the complete graph.
    # Keep the original coefficients for elimination and stationarity.
    denominator = lcm(*(x.denominator for x in points))
    scaled = [x.numerator*(denominator//x.denominator) for x in points]
    gradient = [0]*len(points)
    tight = {}
    for i,line in enumerate(rules):
        op, strength, constant, *fields = line.split()
        strength = int(strength)
        terms = [(int(j),coefficient(c)) for j,c in zip(fields[::2],fields[1::2])]
        residual = denominator*coefficient(constant)+sum(scaled[j]*c for j,c in terms)
        if op == "GreaterOrEqual":
            terms = [(j,-c) for j,c in terms]
            residual = -residual
        elif op not in ("Equal","LessOrEqual"):
            raise ValueError(op)
        equality = op == "Equal"
        if unique and residual == 0 and len(tight) < len(points):
            # With strict slopes, equality of the objective forces every
            # tight penalty to stay tight. Check independence over rationals.
            row = {}
            for j,c in terms:
                row[j] = row.get(j,Fraction(0))+c
            while row:
                pivot = min(row)
                scale = row.pop(pivot)
                if not scale:
                    continue
                if pivot not in tight:
                    tight[pivot] = {j:c/scale for j,c in row.items()}
                    break
                for j,c in tight[pivot].items():
                    row[j] = row.get(j,Fraction(0))-scale*c
        if strength == -1:
            if residual > 0 or (equality and residual != 0):
                raise ValueError(f"infeasible hard constraint {line}")
            if residual < 0:
                continue
            slope = Real(f"normal_{i}")
            if not equality:
                solver.add(slope > 0 if unique else slope >= 0)
        elif strength <= 0:
            raise ValueError(f"invalid weight {line}")
        elif residual == 0:
            # Zero is always a valid slope at a satisfied absolute penalty.
            # Fix redundant pair slopes at zero to keep the witness small.
            if prune_pairs and unique and equality and len(terms) == 4 and strength > 1 and min(j for j,c in terms) > 3:
                continue
            slope = Real(f"slope_{i}")
            # A known SpaceAround witness avoids a degenerate search over
            # hundreds of middle gaps. Keep the strict slope bounds, rank
            # and stationarity checks for the full captured system.
            if (middle_tie is not None and equality and strength == 100100100
                    and len(terms) == 4 and min(j for j,c in terms) == 2
                    and all(abs(c) == 1 for j,c in terms)):
                solver.add(slope == middle_tie)
            # A star centred on the short first Min can carry its entire
            # growth gradient. Keep adjacent ties at zero. The same strict
            # bounds and stationarity equations must validate the witness.
            if minimum_tie is not None and equality and len(terms) == 4:
                if strength == 100 and min(j for j,c in terms) == 1:
                    solver.add(slope == minimum_tie)
                if strength == 1:
                    solver.add(slope == 0)
            lower = -strength if equality else 0
            if unique:
                solver.add(slope > lower, slope < strength)
            else:
                solver.add(slope >= lower, slope <= strength)
        elif residual > 0:
            slope = strength
        elif equality:
            slope = -strength
        else:
            continue
        for j,c in terms:
            gradient[j] += c*slope
    if unique and len(tight) != len(points):
        raise ValueError(f"active rows have rank {len(tight)} of {len(points)}")
    solver.add(*[component == 0 for component in gradient])
    status = solver.check()
    if status != sat:
        raise ValueError(f"no optimality certificate ({status})")


def verify(labels, captured, actual):
    groups = captured.split("case ")[1:]
    if len(groups) != len(labels) or len(actual) != len(labels):
        raise ValueError("case counts disagree")
    for label, group, row in zip(labels, groups, actual):
        header, *rules = group.splitlines()
        n,mode,spacing,width = header.split()
        if label != f"{n} panes {mode} spacing={spacing}" or not rules:
            raise ValueError(f"unexpected constraint header {header}")
        points = candidate(int(n),mode,int(spacing),int(width))
        if frame(points) != row:
            raise ValueError(f"{label}: ktui did not render the candidate")
        certify(points,rules)
        print(f"certified unique optimum {label} ({len(rules)} constraints)",flush=True)


def verify_recorded_differences(name, labels, rows, unique, expected):
    path = parity.TESTS / "audits" / f"f711172-{name.replace('_','-')}.json"
    recorded = json.loads(path.read_text(encoding="utf-8"))
    if (recorded["revision"],recorded["suite"],recorded["total"]) != (parity.REV,name,len(rows)):
        raise ValueError(f"stale {name} audit")
    differences = recorded["differences"]
    if len(differences) != expected or len({r["index"] for r in differences}) != expected:
        raise ValueError(f"missing or repeated {name} difference")
    for record in differences:
        i = record["index"]
        if not 0 <= i < len(rows) or not unique[i] or record["label"] != labels[i]:
            raise ValueError(f"uncertified {name} input {i}")
        if record["ktui"] != rows[i] or record["upstream"] == rows[i]:
            raise ValueError(f"{name} difference changed at {i}")
    print(f"verified {expected} recorded deviations from unique {name} optima")


def verify_live(directory, labels, rows, name="dense_layouts", unique=None):
    """Compare the live evidence with certified K rows."""
    if unique is None:
        unique = [True]*len(labels)
    if len(rows) != len(labels) or len(unique) != len(labels):
        raise ValueError("missing certified rows")
    files = {f"{name}.{i:02d}.json" for i in range(len(labels))}
    if {f.name for f in directory.glob(f"{name}.*.json")} != files:
        raise ValueError("incomplete or unexpected dense audit files")
    counts = dict(matched=0, different=0, exit=0, timeout=0)
    mode = None
    for i,(label,row) in enumerate(zip(labels,rows)):
        report = json.loads((directory / f"{name}.{i:02d}.json").read_text(encoding="utf-8"))
        if (report["revision"],report["index"],report["label"],report["ktui"]) != (parity.REV,i,label,row):
            raise ValueError(f"stale or inconsistent dense audit at {label}")
        if mode is None:
            mode = report["strict"]
        if type(mode) is not bool or report["strict"] is not mode:
            raise ValueError(f"invalid or mixed dense audit modes at {label}")
        limits = [75] if mode else ([2] if name in ("heavy_fills","mixed_fills") else [5,10,20])
        attempts = report["attempts"]
        if not 1 <= len(attempts) <= len(limits):
            raise ValueError(f"invalid attempt count at {label}")
        for j,attempt in enumerate(attempts):
            code = attempt["exit_code"]
            if code is None:
                status = "timeout"
            elif code != 0:
                status = "exit"
            elif attempt["stdout"].splitlines() == [row]:
                status = "matched"
            else:
                status = "different"
            if (attempt["status"] != status or attempt["limit"] != limits[j] or
                    (status != "timeout" and j+1 != len(attempts)) or
                    (status == "timeout" and j+1 == len(attempts) < len(limits))):
                raise ValueError(f"invalid attempt history at {label}")
        counts[status] += 1
        if status == "different":
            kind = "unique optimum" if unique[i] else "certified optimum"
            print(f"{name} input {i}: live output differs from the rounded {kind}")
    print(name, "audit", "strict" if mode else "normal", counts)
    return len(labels)-counts["matched"]


def check_rejections():
    """Exercise every certificate gate on small counterexamples."""
    zero = [Fraction(0)]
    # Two coprime coordinate denominators and a decimal coefficient.
    fractional = [Fraction(1,3),Fraction(1,5)]
    certify(fractional, ["Equal -1 -1 0 3", "Equal -1 0.1 0 0.3 1 -1"])
    cases = [
        (fractional, ["Equal -1 0.10001 0 0.3 1 -1"], "infeasible hard constraint"),
        (zero, ["Equal -1 -1 0 1"], "infeasible hard constraint"),
        (zero, ["Equal 1 -1 0 1"], "active rows have rank"),
        (zero, ["Equal 1 0 0 1","Equal 2 -1 0 1"], "no optimality certificate"),
        # Every point of [0,1] minimizes |x|+|x-1|. Require a strict witness.
        (zero, ["Equal 1 0 0 1","Equal 1 -1 0 1"], "no optimality certificate"),
    ]
    for points, rules, reason in cases:
        try:
            certify(points,rules)
        except ValueError as exc:
            if not str(exc).startswith(reason):
                raise
        else:
            raise AssertionError(f"incorrectly certified {rules!r}")
    # Non-unique mode accepts a tied minimum but still rejects worse points.
    certify(zero, cases[-1][1], unique=False)
    try:
        certify(zero, cases[-2][1], unique=False)
    except ValueError as exc:
        if not str(exc).startswith("no optimality certificate"):
            raise
    else:
        raise AssertionError("accepted a non-optimal point")
    print("dense certificate rejection tests passed")


def pinned_upstream(path):
    upstream = Path(path).resolve()
    rev = subprocess.check_output(["git","rev-parse","HEAD"],cwd=upstream,text=True).strip()
    if rev != parity.REV or subprocess.check_output(["git","status","--porcelain"],cwd=upstream):
        raise ValueError(f"expected a clean Ratatui checkout at {parity.REV}")
    return upstream


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    parser.add_argument("--live-audit", type=Path,
                        help="also compare recorded live attempts with every certified row")
    args = parser.parse_args()
    check_rejections()
    upstream = pinned_upstream(args.upstream)
    labels, rust, k = parity.dense_layouts()
    cases = rust[rust.index("fn main()"):rust.index("let layout = Layout::")]
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        root = Path(tmp)
        captured = capture(upstream,root,cases)
        (root / "probe.k").write_text(k)
        actual = subprocess.check_output(["k","run","probe.k","--debug"],cwd=root,text=True)
        rows = actual.splitlines()
        verify(labels,captured,rows)
        if args.live_audit and verify_live(args.live_audit,labels,rows):
            raise SystemExit("dense live comparison failed")


if __name__ == "__main__":
    main()
