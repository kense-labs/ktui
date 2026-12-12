"""Certify contested Length peaks and the SpaceAround spacing transition."""
from fractions import Fraction
from pathlib import Path
import sys
import subprocess
import tempfile

import dense
import parity
import ties
from z3 import RealVal, sat

# (pane count, Flex, spacing). Each is tested at all three marginal costs.
CASES = [(128,"SpaceEvenly",0),(144,"SpaceBetween",1),(192,"SpaceAround",0),
         (256,"SpaceEvenly",1),(512,"Start",0),(512,"End",1),(512,"Center",1),
         (11,"SpaceAround",1),(128,"SpaceAround",1),(144,"SpaceAround",2),
         (256,"SpaceAround",1)]


def programs():
    rust = """
fn main() {
    for (n,flex,spacing) in [%s] {
        for extra in [10,13,20,22,23] {
            if extra >= 22 && !(flex == Flex::SpaceAround && spacing > 0) { continue; }
            for reverse in [false,true] {
                let mut cs = vec![Length(1);n];
                cs[0] = Min(6);
                cs[1] = Length(9);
                cs[2] = Min(2);
                cs[3] = Min(1);
                cs[n-1] = Length(9);
                if reverse { cs.reverse(); }
                let gaps = if flex == Flex::SpaceEvenly { n+1 } else if flex == Flex::SpaceAround { n } else { n-1 };
                let width = (n+extra+gaps*spacing) as u16;
""" % ",".join(f"({n},Flex::{mode},{gap})" for n,mode,gap in CASES)
    k = """
import ktui from "../..";
fn check(n: i64, flex: ktui::Flex, gap: i64) {
    for extra in [10,13,20,22,23] {
        if extra >= 22 && !(flex == ktui::Flex.SpaceAround && gap > 0) { continue; }
        for reverse in [false,true] {
            var cs: ktui::Constraint[>..] = [];
            cs.resize(n,ktui::length(1));
            let first = if reverse { n-1 } else { 0 };
            let step = if reverse { -1 } else { 1 };
            cs[first] = ktui::constraint_min(6);
            cs[first+step] = ktui::length(9);
            cs[first+2*step] = ktui::constraint_min(2);
            cs[first+3*step] = ktui::constraint_min(1);
            cs[n-1-first] = ktui::length(9);
            let layout = ktui::horizontal(cs).with_flex(flex).with_spacing(gap);
            let width = n+extra+gap*(if flex == ktui::Flex.SpaceEvenly { n+1 } else if flex == ktui::Flex.SpaceAround { n } else { n-1 });
            let area = ktui::rect(0,0,width,1);
            if n >= 128 { assert(!ktui::fits_layout_tableau(layout,false)); }
            let panes,gaps = layout.split_with_spacers(area);
            assert(ktui::solve_peaks(layout,area,width,gap) == panes);
            var row: u8[>..] = [];
            for r in panes { format(row,r.x,",",r.width,"|"); }
            for r in gaps { format(row,r.x,",",r.width,"|"); }
            print(row);
        }
    }
}
fn main() { %s }
""" % " ".join(f"check({n},ktui::Flex.{mode},{gap});" for n,mode,gap in CASES)
    return rust,k


def capture_and_compare(upstream,rust,k,live_size):
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        root = Path(tmp)
        (root/"probe.k").write_text(k)
        rows = subprocess.check_output(["k","run","probe.k","--debug"],cwd=root,text=True).splitlines()
        groups = dense.capture(upstream,root,rust).split("case ")[1:]
        live = "use ratatui_core::layout::{Constraint::*,Flex,Layout,Rect};" + rust + """
                """ + (f"if n != {live_size} {{ continue; }}" if live_size is not None else "") + """
                let layout = Layout::horizontal(cs).flex(flex).spacing(spacing as i16);
                let (panes,gaps) = layout.split_with_spacers(Rect::new(0,0,width,1));
                for r in panes.iter().chain(gaps.iter()) { print!("{},{}|",r.x,r.width); }
                println!();
            }
        }
    }
}
"""
        (root/"src/main.rs").write_text(live)
        observed = subprocess.check_output(["cargo","run","--quiet"],cwd=root,text=True,timeout=60).splitlines()
    return rows,groups,observed


def certify_overlap(upstream):
    # With 21 panes it is cheaper to shrink Lengths. With 22 panes it
    # is cheaper to share the overlap, until the signed lower bound binds.
    rust = """
fn main() {
    for n in [21usize,22] {
        for width in [14u16, (n+13) as u16] {
            for reverse in [false,true] {
                let mut cs = vec![Length(1);n];
                cs[0] = Length(9);
                cs[2] = Length(9);
                if reverse { cs.reverse(); }
                let flex = Flex::SpaceAround;
                let spacing = -1i16;
"""
    k = """
import ktui from "../..";
fn main() {
    for n in [21,22] {
        for width in [14,n+13] {
            for reverse in [false,true] {
                var cs: ktui::Constraint[>..] = [];
                cs.resize(n,ktui::length(1));
                cs[if reverse { n-1 } else { 0 }] = ktui::length(9);
                cs[if reverse { n-3 } else { 2 }] = ktui::length(9);
                let spec = ktui::horizontal(cs).with_flex(ktui::Flex.SpaceAround).with_overlap(1);
                let area = ktui::rect(0,0,width,1);
                let panes,gaps = spec.split_with_spacers(area);
                assert(panes == ktui::solve_peaks(spec,area,width,-1));
                var row: u8[>..] = [];
                for r in panes { format(row,r.x,",",r.width,"|"); }
                for r in gaps { format(row,r.x,",",r.width,"|"); }
                print(row);
            }
        }
    }
}
"""
    rows,groups,observed = capture_and_compare(upstream,rust,k,None)
    if rows != observed:
        raise ValueError("live SpaceAround overlap transition mismatch")
    cases = [(n,"SpaceAround",-1,width) for n in (21,22) for width in (14,n+13) for _ in range(2)]
    if len(rows) != len(cases) or len(groups) != len(cases):
        raise ValueError("overlap transition count mismatch")
    for index,((n,mode,gap,width),row,group) in enumerate(zip(cases,rows,groups)):
        header,*rules = group.splitlines()
        if header != f"{n} {mode} {gap} {width}":
            raise ValueError(header)
        # Supply exact primal coordinates to avoid searching a large
        # family of rounded frames. Z3 still has to find a dual witness.
        sizes = [1]*n
        sizes[0],sizes[2] = 9, 9 if n == 22 and width > 14 else 6
        if n == 21 and width == 14:
            sizes = [Fraction(width,n)]*n
        if index%2:
            sizes.reverse()
        step = (width-sum(sizes))/Fraction(n-1)
        problem = ties.prepare(rules,n)
        solver,points,_,_ = problem
        solver.set(timeout=30000)
        x = 0
        for i,size in enumerate(sizes):
            solver.add(points[2*i+1] == RealVal(str(100*x)), points[2*i+2] == RealVal(str(100*(x+size))))
            x += size+step
        if ties.check(problem,width,row) != sat:
            raise ValueError(f"uncertified transition {header} reverse={index%2}")
    print(f"{len(rows)} SpaceAround overlap transitions certified and matched",flush=True)


def certify_around_minima(upstream):
    # Capture both sides of the transition for positive spacing and
    # overlap. The first pane is one column shorter below each threshold.
    # For the mixed cases, the signed contribution of just one adjacent
    # Length puts the optimum on opposite sides of the gap price.
    cases = [(n,spacing,fixed,neighbor) for n,spacing,fixed in
             ((1031,1,69),(1425,-1,28)) for neighbor in (1,3)]
    cases.extend((n,spacing,0,2) for n,spacing in ((1410,-1),(1411,-1),(996,1),(997,1),(1024,1)))
    for n,spacing,fixed,neighbor in cases:
        overlap = spacing < 0
        width = (n+1 if overlap else 3*n)+neighbor-2
        short = neighbor == 1 if fixed else n < (1411 if overlap else 997)
        rust = """
fn main() {
    let mut cs = vec![Min(2);%d];
    cs[0] = Min(1);
    if %d > 0 {
        cs[1..=%d].fill(Length(2));
        cs[1] = Length(%d);
    }
    emit(&cs, Flex::SpaceAround, %d, %d).unwrap();
}
""" % (n,fixed,fixed,neighbor,spacing,width)
        k = """
import ktui from "../..";
fn main() {
    var cs: ktui::Constraint[>..] = [];
    cs.resize(%d,ktui::constraint_min(2));
    cs[0] = ktui::constraint_min(1);
    if %d > 0 {
        for i in 1..(1+%d) { cs[i] = ktui::length(2); }
        cs[1] = ktui::length(%d);
    }
    let spec = ktui::horizontal(cs).with_flex(ktui::Flex.SpaceAround).with_spacing(%d);
    let panes,gaps = spec.split_with_spacers(ktui::rect(0,0,%d,1));
    var row: u8[>..] = [];
    for r in panes { format(row,r.x,",",r.width,"|"); }
    for r in gaps { format(row,r.x,",",r.width,"|"); }
    print(row);
}
""" % (n,fixed,fixed,neighbor,spacing,width)
        with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
            root = Path(tmp)
            (root/"probe.k").write_text(k)
            row = subprocess.check_output(["k","run","probe.k","--debug"],cwd=root,text=True).strip()
            header,*rules = dense.capture_program(upstream,root,rust).splitlines()
        if header != f"case {n} SpaceAround {spacing} {width}":
            raise ValueError(header)
        space = width-2*n+int(short)-(neighbor-2)
        gap = Fraction(space,n-1 if overlap else n)
        if gap.denominator == 1:
            gap = int(gap)
        points = [0]
        used = 0
        for i in range(n):
            start = 50*gap*(2*i+int(not overlap))+used
            size = 1 if short and i == 0 else neighbor if i == 1 else 2
            points.extend((start,start+100*size))
            used += 100*size
        points.append(100*width)
        if dense.frame(points) != row:
            raise ValueError(f"large minimum projection mismatch {header}")
        # Put both outer half-gap equations before the complete graph.
        # Otherwise the rank check eliminates every redundant pair while
        # still waiting for the two independent outer equations.
        rules.sort(key=lambda line: (line.count(" "), " -2 " not in line))
        rate = Fraction(200200200,n-1) if overlap else Fraction(100100100,n)
        # Use a strictly interior slope for the inner gap bound. A
        # taller neighbor saves one additional unit of variation.
        gain = 991 if neighbor == 3 else 990
        star = (gain-rate-Fraction(1,100))/(n-fixed-1) if not short else None
        dense.certify(points,rules,middle_tie=rate,minimum_tie=star)
        print(f"{n} panes ({fixed} fixed, neighbor {neighbor}) certified against {len(rules)} constraints",flush=True)


def certify_minimum_overlap(upstream):
    # Uniform Min targets cross the overlap threshold at four panes.
    # Check both an exhausted overlap and a fractional interior gap.
    counts = [3,4,21,22,40,48,64]
    rust = """
fn main() {
    for n in %s {
        for width in [1,n as u16,n as u16+2] {
            for spacing in [-1i16,-2] {
                let cs = vec![Min(2);n];
                let flex = Flex::SpaceAround;
""" % counts
    k = """
import ktui from "../..";
fn main() {
    for n in %s {
        for width in [1,n,n+2] {
            for spacing in [-1,-2] {
                var cs: ktui::Constraint[>..] = [];
                cs.resize(n,ktui::constraint_min(2));
                let spec = ktui::horizontal(cs).with_flex(ktui::Flex.SpaceAround).with_spacing(spacing);
                let area = ktui::rect(0,0,width,1);
                let panes,gaps = spec.split_with_spacers(area);
                let exact = ktui::solve_minimums(spec,area,width,spacing);
                if width == 1 && n >= 4 {
                    for pane in panes { assert(pane == area); }
                } else {
                    assert(panes == exact || (n >= 22 && panes == ktui::solve_peaks(spec,area,width,spacing)));
                }
                var row: u8[>..] = [];
                for r in panes { format(row,r.x,",",r.width,"|"); }
                for r in gaps { format(row,r.x,",",r.width,"|"); }
                print(row);
            }
        }
    }
}
""" % counts
    cases = [(n,width,spacing) for n in counts for width in (1,n,n+2) for spacing in (-1,-2)]
    rows,groups,observed = capture_and_compare(upstream,rust,k,4)
    if len(rows) != len(cases) or len(groups) != len(cases) or observed != rows[6:12]:
        raise ValueError("minimum overlap count or live comparison failed")
    for (n,width,spacing),row,group in zip(cases,rows,groups):
        header,*rules = group.splitlines()
        if header != f"{n} SpaceAround {spacing} {width}":
            raise ValueError(header)
        gap = 0 if n == 3 else max(-width,spacing,Fraction(width-2*n,n-1))
        size = Fraction(width-gap*(n-1),n)
        points = [0]
        for i in range(n):
            start = 100*i*(size+gap)
            points.extend((start,start+100*size))
        points.append(width*100)
        if dense.frame(points) != row:
            raise ValueError(f"minimum overlap projection mismatch {header}")
        tie = Fraction(200200200,n-1) if n > 3 else None
        dense.certify(points, sorted(rules,key=lambda line:line.count(" ")), middle_tie=tie)
    print(f"{len(cases)} minimum overlap optima certified, {len(observed)} live matches",flush=True)


def certify_proportional(upstream):
    # Keep each cap on the original axis. The leading pane costs one
    # unit of variation per extra cell, the interior one costs two.
    counts = [4,512,1024]
    rust = """
fn main() {
    for n in %s {
        for target in [Percentage(75),Ratio(5,8),Max(9)] {
            for reverse in [false,true] {
                let mut cs = vec![Length(0);n];
                cs[..4].copy_from_slice(&[target,Length(1),target,Length(1)]);
                if reverse { cs.reverse(); }
                let width = 17u16;
                let flex = Flex::Start;
                let spacing = 0;
""" % counts
    k = """
import ktui from "../..";
fn main() {
    for n in %s {
        for target in [ktui::percentage(75),ktui::ratio(5,8),ktui::constraint_max(9)] {
            for reverse in [false,true] {
                var cs: ktui::Constraint[>..] = [];
                cs.resize(n,ktui::length(0));
                let first = if reverse { n-1 } else { 0 };
                let step = if reverse { -1 } else { 1 };
                cs[first] = target;
                cs[first+step] = ktui::length(1);
                cs[first+2*step] = target;
                cs[first+3*step] = ktui::length(1);
                let spec = ktui::horizontal(cs);
                let area = ktui::rect(0,0,17,1);
                let panes,gaps = spec.split_with_spacers(area);
                var items: ktui::LayoutShare[>..] = [];
                for c in cs { items.push(ktui::layout_share(c,17.0,false)); }
                let rank = ktui::shortage_rank(items,17.0);
                assert(panes == ktui::solve_secondary(spec,area,items,rank,17,17,0));
                var row: u8[>..] = [];
                for r in panes { format(row,r.x,",",r.width,"|"); }
                for r in gaps { format(row,r.x,",",r.width,"|"); }
                print(row);
            }
        }
    }
}
""" % counts
    cases = [(n,cap,reverse) for n in counts for cap in (Fraction(51,4),Fraction(85,8),9)
             for reverse in (False,True)]
    rows,groups,observed = capture_and_compare(upstream,rust,k,4)
    if len(rows) != len(cases) or len(groups) != len(cases) or observed != rows[:6]:
        raise ValueError("proportional case count or live comparison failed")
    for (n,cap,reverse),row,group in zip(cases,rows,groups):
        header,*rules = group.splitlines()
        if header != f"{n} Start 0 17":
            raise ValueError(header)
        sizes = [cap,1,15-cap,1]+[0]*(n-4)
        if reverse:
            sizes.reverse()
        points = [0]
        for size in sizes:
            points.extend([points[-1],points[-1]+100*size])
        points.append(points[-1])
        if dense.frame(points) != row:
            raise ValueError(f"proportional projection mismatch {n} cap={cap} reverse={reverse}")
        dense.certify(points,sorted(rules,key=lambda line:line.count(" ")))
    print(f"{len(rows)} proportional layouts certified, {len(observed)} live matches",flush=True)


def certify_zero_runs(upstream, overlap=0):
    counts = [7,512,1024]
    anchor = max(1,overlap)
    rust = """
fn main() {
    for n in %s {
        for adjacent in [false,true] {
            for reverse in [false,true] {
                let mut cs = vec![Length(%d);n];
                cs[..6].copy_from_slice(&[Fill(0),Length(%d),Fill(0),Length(%d),Fill(0),Length(%d)]);
                if adjacent { cs.insert(0,Fill(0)); cs.pop(); }
                if reverse { cs.reverse(); }
                let width = 20u16;
                let flex = Flex::Start;
                let spacing = %d;
""" % (counts,overlap,anchor,anchor,anchor,-overlap)
    k = """
import ktui from "../..";
fn main() {
    for n in %s {
        for adjacent in [false,true] {
            for reverse in [false,true] {
                var cs: ktui::Constraint[>..] = [];
                cs.resize(n,ktui::length(%d));
                let first = if reverse { n-1 } else { 0 };
                let step = if reverse { -1 } else { 1 };
                let start = if adjacent { first+step } else { first };
                if adjacent { cs[first] = ktui::fill(0); }
                for j in 3 {
                    cs[start+2*j*step] = ktui::fill(0);
                    cs[start+(2*j+1)*step] = ktui::length(%d);
                }
                let spec = ktui::horizontal(cs).with_spacing(%d);
                let budget = 20-spec.spacing*(n-1);
                let area = ktui::rect(0,0,20,1);
                let panes,gaps = spec.split_with_spacers(area);
                assert(panes == ktui::solve_zero_runs(spec,area,budget,budget,spec.spacing));
                var row: u8[>..] = [];
                for r in panes { format(row,r.x,",",r.width,"|"); }
                for r in gaps { format(row,r.x,",",r.width,"|"); }
                print(row);
            }
        }
    }
}
""" % (counts,overlap,anchor,-overlap)
    cases = [(n,adjacent,reverse) for n in counts for adjacent in (False,True)
             for reverse in (False,True)]
    rows,groups,observed = capture_and_compare(upstream,rust,k,7)
    if len(rows) != len(cases) or len(groups) != len(cases) or observed != rows[:4]:
        raise ValueError("zero-fill case count or live comparison failed")
    for (n,adjacent,reverse),row,group in zip(cases,rows,groups):
        header,*rules = group.splitlines()
        if header != f"{n} Start {-overlap} 20":
            raise ValueError(header)
        leading = 20 if overlap else 15
        sizes = ([Fraction(leading+overlap,2)]*2 if adjacent else [leading])+[anchor]*5
        sizes.extend([overlap]*(n-len(sizes)))
        if reverse:
            sizes.reverse()
        points = [0]
        for index,size in enumerate(sizes):
            start = points[-1] - (100*overlap if index else 0)
            points.extend([start,start+100*size])
        points.append(points[-1])
        if dense.frame(points) != row:
            raise ValueError(f"zero-fill projection mismatch {n} adjacent={adjacent} reverse={reverse}")
        dense.certify(points,sorted(rules,key=lambda line:line.count(" ")),unique=False)
    print(f"{len(rows)} zero-fill layouts at overlap={overlap} certified, {len(observed)} live matches",flush=True)


def certify_secondary(upstream):
    # Keep lower-priority targets in the captured objective. Replacing
    # them with Length(0) in the reference would hide Fill/Min coupling.
    counts = [8,512,1024]
    rust = """
fn main() {
    for n in %s {
        for width in [5u16,14,16,17] {
            for reverse in [false,true] {
                let mut cs = vec![Length(0);n];
                cs[..4].copy_from_slice(if width == 17 {
                    &[Length(9),Length(1),Length(9),Length(1)]
                } else {
                    &[Min(6),Length(9),Min(2),Length(9)]
                });
                cs[4..8].copy_from_slice(&[Fill(65535),Max(5),Ratio(1,3),Percentage(50)]);
                if reverse { cs.reverse(); }
                let spacing = 0;
                let flex = Flex::Start;
""" % counts
    k = """
import ktui from "../..";
fn main() {
    for n in %s {
        for width in [5,14,16,17] {
            for reverse in [false,true] {
                var cs: ktui::Constraint[>..] = [];
                cs.resize(n,ktui::length(0));
                let first = if reverse { n-1 } else { 0 };
                let step = if reverse { -1 } else { 1 };
                cs[first] = if width == 17 { ktui::length(9) } else { ktui::constraint_min(6) };
                cs[first+step] = if width == 17 { ktui::length(1) } else { ktui::length(9) };
                cs[first+2*step] = if width == 17 { ktui::length(9) } else { ktui::constraint_min(2) };
                cs[first+3*step] = cs[first+step];
                cs[first+4*step] = ktui::fill(65535);
                cs[first+5*step] = ktui::constraint_max(5);
                cs[first+6*step] = ktui::ratio(1,3);
                cs[first+7*step] = ktui::percentage(50);
                let spec = ktui::horizontal(cs);
                let area = ktui::rect(0,0,width,1);
                let panes,gaps = spec.split_with_spacers(area);
                if width == 5 { assert(panes == ktui::solve_minimums(spec,area,width,0)); }
                else { assert(panes == ktui::solve_peaks(spec,area,width,0)); }
                var row: u8[>..] = [];
                for r in panes { format(row,r.x,",",r.width,"|"); }
                for r in gaps { format(row,r.x,",",r.width,"|"); }
                print(row);
            }
        }
    }
}
""" % counts
    cases = [(n,width,reverse) for n in counts for width in (5,14,16,17) for reverse in (False,True)]
    rows,groups,observed = capture_and_compare(upstream,rust,k,8)
    if len(rows) != len(cases) or len(groups) != len(cases) or len(observed) != 8:
        raise ValueError("secondary constraint count or live comparison failed")
    matched = 0
    for i,((n,width,reverse),row,group) in enumerate(zip(cases,rows,groups)):
        header,*rules = group.splitlines()
        if header != f"{n} Start 0 {width}":
            raise ValueError(header)
        sizes = {5:[3,0,2,0],14:([6,4,2,2] if reverse else [6,6,2,0]),16:[6,6,2,2],17:[9,1,6,1]}[width]+[0]*(n-4)
        if reverse:
            sizes.reverse()
        points = [0]
        for size in sizes:
            points.extend([points[-1],points[-1]+100*size])
        points.append(points[-1])
        if dense.frame(points) != row:
            raise ValueError(f"secondary projection mismatch {header} reverse={reverse}")
        # At width 14 the two Lengths can trade two columns without
        # changing adjacent variation. Check both outputs independently.
        dense.certify(points,sorted(rules,key=lambda line:line.count(" ")),unique=width != 14)
        if i < len(observed):
            if observed[i] == row:
                matched += 1
            elif width != 14 or ties.check(ties.prepare(rules,n),width,observed[i]) != sat:
                raise ValueError(f"invalid reference output {header} reverse={reverse}")
    print(f"{len(rows)} mixed-priority layouts certified, {matched}/{len(observed)} first-run matches, "
          f"{len(observed)-matched} independently certified ties",flush=True)


def certify_anchored(upstream):
    # The single pane between two minima has twice the reduction in
    # variation per cell of the two-pane run. Include fractional levels.
    cases = [(n,extra,rev) for n in (6,512,1024) for extra in (3,6,9,17)
             for rev in (False,True)]
    rust = """
fn main() {
    for n in [6usize,512,1024] {
        for extra in [3,6,9,17] {
            for reverse in [false,true] {
                let mut cs = vec![Length(0);n];
                for i in [0,3,5] { cs[i] = Min(6); }
                for i in [1,2,4] { cs[i] = Length(9); }
                if reverse { cs.reverse(); }
                let width = 18+extra;
                let flex = Flex::Start;
                let spacing = 0;
"""
    k = """
import ktui from "../..";
fn main() {
    for n in [6,512,1024] {
        for extra in [3,6,9,17] {
            for reverse in [false,true] {
                var cs: ktui::Constraint[>..] = [];
                cs.resize(n,ktui::length(0));
                for i in [0,3,5] { cs[if reverse { n-1-i } else { i }] = ktui::constraint_min(6); }
                for i in [1,2,4] { cs[if reverse { n-1-i } else { i }] = ktui::length(9); }
                let layout = ktui::horizontal(cs).with_flex(ktui::Flex.Start);
                let width = 18+extra;
                let area = ktui::rect(0,0,width,1);
                let panes,gaps = layout.split_with_spacers(area);
                assert(panes == ktui::solve_peaks(layout,area,width,0));
                var row: u8[>..] = [];
                for r in panes { format(row,r.x,",",r.width,"|"); }
                for r in gaps { format(row,r.x,",",r.width,"|"); }
                print(row);
            }
        }
    }
}
"""
    rows,groups,observed = capture_and_compare(upstream,rust,k,6)
    if len(rows) != len(cases) or len(groups) != len(cases) or observed != rows[:8]:
        raise ValueError("anchored frame count or live comparison failed")
    total = 0
    for (n,extra,rev),row,group in zip(cases,rows,groups):
        header,*rules = group.splitlines()
        if header != f"{n} Start 0 {18+extra}" or not rules:
            raise ValueError(header)
        single = min(extra,6)
        pair = Fraction(extra-single,2)
        sizes = [6,pair,pair,6,single,6]+[0]*(n-6)
        if rev:
            sizes.reverse()
        points = [0]
        for size in sizes:
            points.extend([points[-1],points[-1]+100*size])
        points.append(points[-1])
        if dense.frame(points) != row:
            raise ValueError(f"mixed projection mismatch {n} {extra} {rev}")
        dense.certify(points,sorted(rules,key=lambda line:line.count(" ")))
        total += len(rules)
    print(f"{len(cases)} mixed layouts certified against {total} constraints, {len(observed)} live matches",flush=True)


def certify_plateaus(upstream):
    # The isolated Length loses eight columns. A flat peak then loses
    # three columns spread equally across its members, including at edges.
    rust = """
fn main() {
    for n in [11usize,512,1024] {
        for (start,count) in [(1,2),(0,2),(1,3),(1,4)] {
            for reverse in [false,true] {
                let mut cs = vec![Length(1);n];
                let end = start+count;
                cs[if start==0 {end} else {0}] = Min(1);
                cs[start..end].fill(Length(9));
                cs[end+1] = Length(9);
                if reverse { cs.reverse(); }
                let flex = Flex::Start;
                let spacing = 0;
                let width = (n+8*count-3) as u16;
"""
    k = """
import ktui from "../..";
fn main() {
    for n in [11,512,1024] {
        for pair in [[1,2],[0,2],[1,3],[1,4]] {
            let start = pair[0];
            let count = pair[1];
            let end = start+count;
            for reverse in [false,true] {
                var cs: ktui::Constraint[>..] = [];
                for i in 0..n {
                    let j = if reverse { n-1-i } else { i };
                    if j == (if start == 0 { end } else { 0 }) { cs.push(ktui::constraint_min(1)); }
                    else if j == end+1 || (j >= start && j < end) { cs.push(ktui::length(9)); }
                    else { cs.push(ktui::length(1)); }
                }
                let layout = ktui::horizontal(cs).with_flex(ktui::Flex.Start);
                let width = n+8*count-3;
                let area = ktui::rect(0,0,width,1);
                let panes,gaps = layout.split_with_spacers(area);
                assert(panes == ktui::solve_peaks(layout,area,width,0));
                var row: u8[>..] = [];
                for r in panes { format(row,r.x,",",r.width,"|"); }
                for r in gaps { format(row,r.x,",",r.width,"|"); }
                print(row);
            }
        }
    }
}
"""
    rows,groups,observed = capture_and_compare(upstream,rust,k,11)
    cases = [(n,start,count,reverse) for n in (11,512,1024)
             for start,count in ((1,2),(0,2),(1,3),(1,4)) for reverse in (False,True)]
    if len(rows) != len(cases) or len(groups) != len(cases) or observed != rows[:8]:
        raise ValueError("plateau count or upstream comparison failed")
    total = 0
    for case,row,group in zip(cases,rows,groups):
        n,start,count,reverse = case
        header,*rules = group.splitlines()
        if header != f"{n} Start 0 {n+8*count-3}" or not rules:
            raise ValueError(header)
        sizes = [1]*n
        sizes[start:start+count] = [9-Fraction(3,count)]*count
        if reverse:
            sizes.reverse()
        points = [0]
        for size in sizes:
            points.extend([points[-1],points[-1]+100*size])
        points.append(points[-1])
        if dense.frame(points) != row:
            raise ValueError(f"plateau projection mismatch {case}")
        dense.certify(points,sorted(rules,key=lambda line:line.count(" ")))
        total += len(rules)
    print(f"{len(cases)} plateau layouts certified against {total} constraints, {len(observed)} live matches",flush=True)


def main():
    upstream = dense.pinned_upstream(sys.argv[1])
    certify_overlap(upstream)
    certify_minimum_overlap(upstream)
    certify_around_minima(upstream)
    certify_proportional(upstream)
    for overlap in (0,1,2):
        certify_zero_runs(upstream,overlap)
    certify_secondary(upstream)
    certify_anchored(upstream)
    certify_plateaus(upstream)
    rust,k = programs()
    count = 0
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        root = Path(tmp)
        (root/"probe.k").write_text(k)
        rows = subprocess.check_output(["k","run","probe.k","--debug"],cwd=root,text=True).splitlines()
        captured = dense.capture(upstream,root,rust).split("case ")[1:]
        # Compare the transition at n=11 directly with the pinned solver.
        # Larger pairwise systems are checked with the exact certificates below.
        live = "use ratatui_core::layout::{Constraint::*,Flex,Layout,Rect};" + rust + """
                if n != 11 { continue; }
                let layout = Layout::horizontal(cs).flex(flex).spacing(spacing as i16);
                let (panes,gaps) = layout.split_with_spacers(Rect::new(0,0,width,1));
                for r in panes.iter().chain(gaps.iter()) { print!("{},{}|",r.x,r.width); }
                println!();
            }
        }
    }
}
"""
        (root/"src/main.rs").write_text(live)
        observed = subprocess.check_output(["cargo","run","--quiet"],cwd=root,text=True,timeout=60).splitlines()
    cases = [(n,mode,gap,extra,reverse) for n,mode,gap in CASES
             for extra in (10,13,20,22,23) if extra < 22 or (mode == "SpaceAround" and gap)
             for reverse in (False,True)]
    if len(cases) != len(rows) or len(cases) != len(captured):
        raise ValueError("case count mismatch")
    transition = [row for case,row in zip(cases,rows) if case[0] == 11]
    if len(transition) != 10 or observed != transition:
        raise ValueError("live SpaceAround transition mismatch")
    print(f"{len(observed)} SpaceAround transition frames matched on first run",flush=True)
    for (n,mode,gap,extra,reverse),row,group in zip(cases,rows,captured):
        gaps = {"SpaceEvenly":n+1,"SpaceAround":n}.get(mode,n-1)
        width = n+extra+gap*gaps
        header,*rules = group.splitlines()
        if header != f"{n} {mode} {gap} {width}" or not rules:
            raise ValueError(header)
        # The exact optimum of these fixtures has integral lengths.
        sizes = [1]*n
        sizes[:3] = [6,{10:5,13:6,20:7,22:9,23:9}[extra],2]
        sizes[-1] = {10:1,13:3,20:9,22:9,23:9}[extra]
        if reverse:
            sizes.reverse()
        edge = gap if mode == "SpaceEvenly" else 0
        if mode == "SpaceAround":
            edge = Fraction(width-sum(sizes),2*n)
            gap = 2*edge
        points = [0]
        for i,size in enumerate(sizes):
            points.append(points[-1]+100*(gap if i else edge))
            points.append(points[-1]+100*size)
        points.append(100*width)
        if dense.frame(points) != row:
            raise ValueError(f"projection mismatch {header} reverse={reverse}")
        # Pivot on fixed positions and widths before reducing the quadratic
        # set of equal-gap rows. Every constraint is still checked.
        # Both edge equations must precede the redundant middle pairs:
        # otherwise the active matrix lacks the last pivot until every
        # pair has been reduced, even when all pane lengths are fixed.
        def rank_order(line):
            fields = line.count(" ")
            if fields == 10 and line.startswith("Equal 100100100 "):
                return 9 if any(abs(int(c)) == 2 for c in line.split()[4::2]) else 11
            return fields
        rules.sort(key=rank_order)
        # Strictly between the two gap limits, all middle gaps exceed
        # the minimum. The first gap transfers the edge cost to its peers.
        tie = Fraction(100100100,n) if mode == "SpaceAround" and extra > 22 else None
        dense.certify(points,rules,middle_tie=tie)
        count += len(rules)
        print(f"certified peak optimum {header} reverse={reverse}",flush=True)
    print(f"{len(rows)} peak layouts certified against {count} constraints")


if __name__ == "__main__":
    main()
