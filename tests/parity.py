"""Compare ktui output to a pinned local ratatui checkout. No Rust dependency for ktui."""
import argparse
import json
from itertools import product, zip_longest
from concurrent.futures import ThreadPoolExecutor, as_completed
from contextlib import contextmanager
from threading import Event, Thread
from time import monotonic
from pathlib import Path
from typing import NamedTuple
import shutil
import subprocess
import tempfile

REV = "f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a"
TESTS = Path(__file__).resolve().parent
CONSTRAINTS = [
    ("Length(6)", "length(6)"), ("Min(4)", "constraint_min(4)"),
    ("Max(5)", "constraint_max(5)"), ("Fill(1)", "fill(1)"),
    ("Fill(2)", "fill(2)"), ("Ratio(1,3)", "ratio(1,3)"),
    ("Percentage(50)", "percentage(50)"),
]
FLEX = ["Start", "End", "Center", "SpaceBetween", "SpaceAround", "SpaceEvenly"]


def geometry():
    rects = [[0,0,0,0],[0,0,10,10],[2,3,5,8],[4,6,0,2],[4,6,4,0],[5,3,2,9],
             [10,2,4,6],[7,11,2,3],[65535,65535,1,1],[65534,65534,3,3],
             [65530,4,12,8],[3,65530,10,7],[0,0,65535,65535],[1,2,65534,65533]]
    margins = [[0,0],[1,2],[3,0],[0,4],[32767,32768],[65535,65535]]
    shifts = [[0,0],[2,-4],[-65536,65536],[2147483647,-2147483648],[-2147483648,2147483647]]
    labels = [f"rect={a} other={b} margin={m} shift={s}"
              for a in rects for b in rects for m in margins for s in shifts]
    data = tuple(map(json.dumps,(rects,margins,shifts)))
    return labels, """
use ratatui_core::layout::{Rect,Offset,Margin};
fn main() {
    let cases = %s;
    let margins = %s;
    let shifts = %s;
    for [x,y,w,h] in cases {
        let a = Rect::new(x,y,w,h);
        for [x,y,w,h] in cases {
            let b = Rect::new(x,y,w,h);
            for [horizontal,vertical] in margins {
                let m = Margin::new(horizontal,vertical);
                for [dx,dy] in shifts {
                    let by = Offset::new(dx,dy);
                    for r in [a,a.inner(m),a.outer(m),a.intersection(b),a.union(b),
                              a.clamp(b),a.resize(b.as_size()),a.offset(by)] {
                        print!("{},{},{},{}|",r.left(),r.top(),r.width,r.height);
                    }
                    let p = a.as_position().offset(by);
                    println!("{},{},{},{},{}", p.x,p.y,a.as_size().area(),
                             a.intersects(b) as u8,a.contains(b.as_position()) as u8);
                }
            }
        }
    }
}
""" % data, """
import ktui from "../..";
fn main() {
    let cases = %s;
    let margins = %s;
    let shifts = %s;
    for v in cases {
        let a = ktui::rect(v[0],v[1],v[2],v[3]);
        for w in cases {
            let b = ktui::rect(w[0],w[1],w[2],w[3]);
            for pair in margins {
                let m = ktui::Margin { pair[0] as u16,pair[1] as u16 };
                for delta in shifts {
                    let by = ktui::Offset { delta[0] as i32,delta[1] as i32 };
                    var out: u8[>..] = [];
                    for r in [a,a.inner(m),a.outer(m),a.intersection(b),a.union(b),
                              a.clamp_rect(b),a.resize(b.as_size()),a.offset(by)] {
                        format(out,r.left(),",",r.top(),",",r.width,",",r.height,"|");
                    }
                    let p = a.as_position().offset(by);
                    format(out,p.x,",",p.y,",",a.as_size().area(),",",
                           if a.intersects(b) { 1 } else { 0 },",",if a.contains(b.as_position()) { 1 } else { 0 });
                    print(out);
                }
            }
        }
    }
}
""" % data


def layouts():
    inputs = CONSTRAINTS + [(f"Min({m})", f"constraint_min({m})") for m in (32767,32768,65535)]
    return pair_layouts(inputs, FLEX, 0)


PAIR_INPUTS = CONSTRAINTS + [("Length(0)", "length(0)"), ("Fill(0)", "fill(0)")]
PAIR_OVERLAP = 5


def overlapping_pairs():
    return pair_layouts(PAIR_INPUTS, FLEX + ["Legacy"], PAIR_OVERLAP)


def pair_layouts(inputs, modes, overlap):
    rust, k, labels = [], [], []
    for a, ka in inputs:
        for b, kb in inputs:
            rust.append(f'probe([Constraint::{a}, Constraint::{b}]);')
            k.append(f'probe([ktui::{ka}, ktui::{kb}]);')
            labels.extend(f'{a} {b} {flex} width={w}' for flex in modes for w in range(21))
    rflex = ", ".join("Flex::" + f for f in modes)
    kflex = ", ".join("ktui::Flex." + f for f in modes)
    return labels, """
use ratatui_core::layout::{Constraint, Flex, Layout, Rect};
fn probe(pair: [Constraint; 2]) {
    for flex in [%s] {
        for w in 0..=20 {
            let r = Layout::horizontal(pair).flex(flex).spacing(ratatui_core::layout::Spacing::Overlap(%d)).split(Rect::new(3,2,w,1));
            println!("{},{},{},{}", r[0].x, r[0].width, r[1].x, r[1].width);
        }
    }
}
fn main() { %s }
""" % (rflex, overlap, "\n".join(rust)), """
import ktui from "../..";
fn probe(pair: const ktui::Constraint[:]) {
    let modes = [%s];
    for mode in modes {
        for w in 0..21 {
            let r = ktui::horizontal(pair).with_flex(mode).with_overlap(%d).split(ktui::rect(3,2,w,1));
            print(r[0].x, ",", r[0].width, ",", r[1].x, ",", r[1].width);
        }
    }
}
fn main() { %s }
""" % (kflex, overlap, "\n".join(k))


FLANKING_TRIPLES = [(9,8,7),(7,8,9),(9,8,9),(7,8,7),(6,4,6),(9,2,7),(3,8,5),
               (2,4,7),(8,8,8),(9,0,7),(0,3,4),(4,3,0)]


class Min(NamedTuple):
    value: int


ISOLATED_PATTERNS = [[0,3,0,Min(0),0,5,0], [0,5,0,Min(0),0,3,0], [4,0,2,0,3],
                     [0,2,0,3,0,4,0], [3,Min(0),2,0,4,0], [0,3,0,2,Min(0),4],
                     [2,0,3,Min(0),1,0,4], [0,4,0,1,0,3,0,2,0]]
LENGTH_RUNS = [[5,1,5,1], [1,5,1,5], [4,2,5,3,1], [1,3,5,2,4],
               [2,3,4,2,3,1], [0,2,2,0,2,1,0], [1,3,2,3,1,4,1],
               [0,4,3,2,1,0], [0,1,2,3,4,0], [0,3,3,1,2,2,2,0]]
ANCHORED_LENGTHS = [
    [Min(2),4,4,Min(2),4,Min(2)], [Min(2),4,Min(2),4,4,Min(2)],
    [Min(1),4,3,5,Min(3)], [Min(3),5,3,4,Min(1)],
    [5,Min(3),3,2,Min(2),1], [1,Min(2),2,3,Min(3),5],
    [3,2,Min(3),5,4,1,Min(1),2], [2,Min(1),1,4,5,Min(3),2,3],
    [Min(3),4,2,3,1,Min(2),0,2], [0,2,Min(2),1,3,2,4,Min(3)],
]
CAPPED_PATTERNS = [[Min(1),Min(2),Min(3),Min(8)], [8,Min(6),Min(1),Min(6)],
                   [Min(0),Min(1),Min(2),8,Min(7),Min(32767)],
                   [Min(9),4,Min(2),Min(2),0,Min(9),Min(0)],
                   [Min(2),8]+[Min(2)]*6, [0,Min(4),Min(5),Min(6),Min(7),0]]


# Secondary constraints remain in the upstream model even when the
# stronger Length and Min requests exceed the available pane budget.
SECONDARY = dict(CONSTRAINTS[2:] + [("Fill(0)","fill(0)"), ("Fill(65535)","fill(65535)")])
MIXED_SHORTAGES = [
    [9,1,9,1,"Fill(1)"], ["Fill(2)",1,9,1,9],
    [9,1,9,1,"Max(5)"], ["Ratio(1,3)",1,9,1,9],
    [9,1,9,1,"Percentage(50)"], [9,"Fill(0)",9,"Max(5)",1],
    [Min(6),9,Min(2),"Fill(2)",1,9], [9,1,"Ratio(1,3)",Min(2),9,Min(6)],
    [Min(6),9,"Fill(65535)",Min(2),9,Min(3)],
    [Min(6),"Percentage(50)",Min(4),"Fill(1)",Min(8),"Max(5)"],
]


SECONDARY.update({"Percentage(25)":"percentage(25)", "Percentage(75)":"percentage(75)",
                  "Ratio(2,3)":"ratio(2,3)", "Ratio(1,4)":"ratio(1,4)",
                  "Max(1)":"constraint_max(1)","Max(9)":"constraint_max(9)"})
PROPORTIONAL_SHORTAGES = [
    ["Percentage(75)",1,"Percentage(75)",1],
    [1,"Percentage(75)",1,"Percentage(75)"],
    ["Ratio(2,3)",1,"Ratio(2,3)",1], [1,"Ratio(2,3)",1,"Ratio(2,3)"],
    ["Max(9)","Max(1)","Max(9)","Max(1)"],
    ["Percentage(50)","Percentage(25)","Percentage(75)",1,"Fill(1)"],
    ["Ratio(2,3)","Ratio(1,4)","Ratio(2,3)",1,"Fill(2)"],
    [Min(3),"Percentage(50)",2,"Percentage(50)","Ratio(1,3)"],
    ["Percentage(25)","Ratio(2,3)",1,"Ratio(1,3)","Max(5)"],
    [Min(2),"Max(9)",1,"Max(9)","Fill(2)"],
]


ZERO_FILLS = [
    ["Fill(0)",1,"Fill(0)",1], [1,"Fill(0)",1,"Fill(0)"],
    ["Fill(0)",2,6,"Fill(0)"], [3,"Fill(0)",1,5,"Fill(0)",2],
    [1,"Fill(0)","Fill(0)",5], ["Fill(0)","Fill(0)",4],
    ["Fill(0)",1,"Fill(0)",2,"Fill(0)",3],
    [2,"Fill(0)",4,"Fill(0)",1,"Fill(0)"],
]


Z = "Fill(0)"
ZERO_RUNS = [
    [Z,1,Z,1,Z,1], [1,Z,1,Z,1,Z], [Z,Z,1,Z,1,Z],
    [3,Z,Z,6,Z,1,Z,2], [Z,3,Z,Z,Z,1,Z,Z,2],
    [Z,Z,2,Z,Z,Z,Z,1,Z], [2,Z,Z,Z,1,Z,5,Z,Z,4],
    [Z,"Percentage(25)",Z,Z,"Ratio(1,4)",Z,1],
    [Z,Z,"Ratio(1,3)",Z,1,Z,Z], [Z,2,Z,1,Z,"Max(5)",Z,1],
]


ZERO_OVERLAPS = [
    [Z,1,Z,1], [1,Z,1,Z], [Z,1,Z,1,Z,1], [1,Z,1,Z,1,Z],
    [Z,Z,2,Z,2,Z,2], [2,Z,2,Z,2,Z,Z],
    [Z,2,Z,Z,3,Z,2], [Z,"Percentage(25)",Z,2,Z,2],
    [Z,2,Z,"Ratio(1,3)",Z,2], [Z,2,Z,"Max(5)",Z,1],
]


def zero_overlaps():
    return length_probes(ZERO_OVERLAPS,[-1,-2],0,20)


def zero_runs():
    return length_probes(ZERO_RUNS,[0,1],2,24)


def zero_fills():
    return length_probes(ZERO_FILLS,[0,1],2,24)


def proportional_shortages():
    return length_probes(PROPORTIONAL_SHORTAGES,[-1,0,1],2,21)


SECONDARY["Fill(16974)"] = "fill(16974)"
SECONDARY["Fill(16975)"] = "fill(16975)"
HEAVY_FILLS = [
    [Min(4)] + ["Fill(65535)"]*15,
    [Min(4)] + ["Fill(65535)"]*16,
    ["Fill(65535)"]*8 + [Min(4)] + ["Fill(65535)"]*8,
    ["Fill(65535)"]*15 + ["Fill(16975)",Min(4)],
    [Min(2)] + ["Fill(65535)"]*16 + [Min(6)],
]


def heavy_fills():
    return length_probes(HEAVY_FILLS,[0,1],2,8)


_HEAVY_FILL = "Fill(65535)"
_MIXED_BASE = [Min(4)] + [_HEAVY_FILL]*16
MIXED_FILLS = [
    _MIXED_BASE+[6],
    ["Percentage(50)"]+_MIXED_BASE,
    _MIXED_BASE[:8]+["Ratio(1,4)"]+_MIXED_BASE[8:],
    ["Max(5)"]+_MIXED_BASE,
    _MIXED_BASE+["Fill(0)"],
    _MIXED_BASE+[6,6],
    [6,"Percentage(25)"]+_MIXED_BASE+["Ratio(1,4)","Max(5)","Fill(0)"],
    ["Fill(0)",Min(3),5]+_MIXED_BASE+["Percentage(25)","Ratio(1,4)"],
]
MIXED_WIDTHS = [24,39,120,65535]


def mixed_fills():
    specs = [length_constraints(p) for p in MIXED_FILLS]
    labels = [f"pattern={i} {mode} gap={gap} width={w}" for i in range(len(specs))
              for mode in FLEX for gap in (0,1) for w in MIXED_WIDTHS]
    rust = """
use ratatui_core::layout::{Layout,Rect,Constraint::{self,*},Flex};
fn main() {
    let selected = std::env::args().nth(1).map(|v| v.parse::<usize>().unwrap());
    let mut index = 0;
    for cs in [%s] {
        for mode in [%s] {
            for gap in [0,1] {
                let layout = Layout::horizontal(cs.iter().copied()).flex(mode).spacing(gap as i16);
                for w in %s {
                    let row = index;
                    index += 1;
                    if selected.is_some_and(|i| i != row) { continue; }
                    let (panes,gaps) = layout.split_with_spacers(Rect::new(0,0,w,1));
                    for r in panes.iter().chain(gaps.iter()) {print!("{},{}|",r.x,r.width);}
                    println!();
                }
            }
        }
    }
}
""" % (",".join(f"&[{r}] as &[Constraint]" for r,_ in specs),
       ",".join("Flex::"+mode for mode in FLEX),MIXED_WIDTHS)
    k = """
import ktui from "../..";
fn probe(cs: const ktui::Constraint[:]) {
    for mode in [%s] {
        for gap in [0,1] {
            let l = ktui::horizontal(cs).with_flex(mode).with_spacing(gap);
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
fn main() { %s }
""" % (",".join("ktui::Flex."+mode for mode in FLEX),MIXED_WIDTHS,
       "".join(f"probe([{k}]);" for _,k in specs))
    return labels,rust,k


def mixed_shortages():
    return length_probes(MIXED_SHORTAGES,[0,1],2,18)


def length_constraints(pattern):
    def pair(x):
        if isinstance(x,str):
            if x.startswith("Max("):
                return x,"constraint_"+x.lower()
            if x.startswith(("Fill(", "Ratio(")):
                return x,x.lower()
            return x,SECONDARY[x]
        if isinstance(x,Min):
            return f"Min({x.value})",f"constraint_min({x.value})"
        return f"Length({x})",f"length({x})"
    rust,k = zip(*(pair(x) for x in pattern))
    return ",".join(rust),",".join("ktui::"+v for v in k)


def isolated_lengths():
    return length_probes(ISOLATED_PATTERNS, [0,2], 2)


def length_runs():
    return length_probes(LENGTH_RUNS, [0,2], 2)


def anchored_lengths():
    return length_probes(ANCHORED_LENGTHS, [0,2], 2)


OVERLAPPING_LENGTHS = [[9,1,9,1], [1,9,1,9], [6,3,6,3], [Min(6),9,Min(2),Min(1),1,9],
                [Min(3),5,4,6,Min(3)], [4,0,3,0,2], [2,Min(1),1,4,5,Min(3),2,3]]


def overlapping_lengths():
    return length_probes(OVERLAPPING_LENGTHS, [-1,-2], 0, 20)


OVERLAPPING_MINIMA = CAPPED_PATTERNS + [[Min(2)]*3, [Min(2)]*4,
    [Min(3),Min(2),4,Min(3),Min(2)], [Min(1),Min(7),Min(8),Min(7),Min(1)]]


def overlapping_minima():
    return length_probes(OVERLAPPING_MINIMA, [-1,-2], 0)


def capped_minima():
    return length_probes(CAPPED_PATTERNS, [0,1,2], 1)


TRIPLE_INPUTS = [6, Min(4), "Max(5)", "Fill(1)", "Fill(2)", "Ratio(1,3)", "Percentage(50)", 0, Z]


def legacy_overlaps():
    return length_probes(product(TRIPLE_INPUTS, repeat=3), [-5], 0, 21, ["Legacy"])


def length_probes(patterns, spacings, around, widths=12, modes=FLEX):
    labels, rust, k = [], [], []
    for pattern in patterns:
        rc,kc = length_constraints(pattern)
        rust.append(f"probe(&mut index,&replay,&[{rc}]);")
        k.append(f"probe([{kc}]);")
        labels.extend(f"{pattern} {mode} gap={gap} {'width' if gap < 0 else 'budget'}={w}"
                      for mode in modes for gap in spacings for w in range(widths))
    return labels, """
use ratatui_core::layout::{Constraint::{self,*},Flex,Layout,Rect};
fn probe(index: &mut usize, replay: &[usize], cs: &[Constraint]) {
    for mode in [%s] {
        for gap in %s {
            let n = cs.len() as u16;
            let gaps = match mode {Flex::SpaceAround=>%d*n, Flex::SpaceEvenly=>n+1, _=>n-1};
            let spec = Layout::vertical(cs.iter().copied()).flex(mode).spacing(gap as i16);
            for w in 0..%d {
                let row = *index;
                *index += 1;
                if !replay.is_empty() && !replay.contains(&row) { continue; }
                let r = spec.split(Rect::new(2,1,6,w+gaps*gap.max(0) as u16));
                for p in r.iter() {print!("{},{}|",p.y,p.height);}
                println!();
            }
        }
    }
}
fn main() {
    let replay: Vec<usize> = std::env::args().skip(1).map(|s| s.parse().unwrap()).collect();
    let mut index = 0;
    %s
}
""" % (",".join("Flex::"+mode for mode in modes), spacings, around, widths, "\n".join(rust)), """
import ktui from "../..";
fn probe(cs: const ktui::Constraint[:]) {
    for mode in [%s] {
        for gap in %s {
            let n = cs.len;
            let gaps = if mode == ktui::Flex.SpaceAround { %d*n }
                else if mode == ktui::Flex.SpaceEvenly { n+1 } else { n-1 };
            let spec = ktui::vertical(cs).with_flex(mode).with_spacing(gap);
            for w in %d {
                var out: u8[>..] = [];
                for p in spec.split(ktui::rect(2,1,6,w+gaps*(if gap > 0 { gap } else { 0 }))) { format(out,p.y,",",p.height,"|"); }
                print(out);
            }
        }
    }
}
fn main() { %s }
""" % (",".join("ktui::Flex."+mode for mode in modes), spacings, around, widths, "\n".join(k))


SECONDARY.update({"Ratio(5,4)":"ratio(5,4)", "Max(32768)":"constraint_max(32768)"})


# Each of these 17 frames failed the optimality check at Min(32768).
# Keep the original spacing and width, including overlaps and partial gaps.
SIGNED_MINIMA = [
    ("SpaceEvenly", -5, 8, [7, "Ratio(1,3)", 7, None, 2]),
    ("End", 2, 15, [7, 0, "Percentage(50)", "Fill(65535)", 2, None]),
    ("End", 0, 2, [7, "Ratio(1,3)", "Ratio(1,3)", "Ratio(5,4)", None, 2, None]),
    ("End", 2, 13, [0, "Percentage(50)", 7, "Fill(0)", None, 7]),
    ("SpaceBetween", 3, 19, ["Max(32768)", None, 7, "Fill(2)", 7]),
    ("SpaceAround", 1, 20, [2, 2, "Ratio(5,4)", 7, None, 7]),
    ("SpaceEvenly", 1, 14, [0, None, "Ratio(5,4)", 2, "Fill(2)", 7]),
    ("End", 1, 11, [None, 2, "Fill(0)", "Percentage(50)", "Fill(2)", 7]),
    ("SpaceEvenly", -1, 4, [7, "Ratio(5,4)", 2, None]),
    ("SpaceAround", -3, 7, [7, None, "Ratio(1,3)", "Max(5)", 7, 0]),
    ("SpaceAround", -4, 7, [7, None, "Ratio(1,3)", "Percentage(25)", "Percentage(25)", 2, "Percentage(50)"]),
    ("SpaceEvenly", 2, 14, ["Fill(65535)", "Fill(2)", 2, None, 2]),
    ("SpaceEvenly", 3, 34, [2, 0, Min(9), 7, None, None]),
    ("End", 3, 18, [7, None, "Fill(65535)", 7, 0]),
    ("SpaceAround", -4, 1, ["Fill(0)", "Fill(0)", None, "Percentage(25)", 2, 0, 2]),
    ("Start", 2, 21, [0, "Ratio(5,4)", 7, "Percentage(50)", None, None, 7]),
    ("End", 1, 4, ["Percentage(50)", 7, None, 2]),
]


def signed_minimum_inputs():
    # None marks each occurrence of the parameterized minimum.
    for mode, gap, width, pattern in SIGNED_MINIMA:
        for value in (32768, 65535, 0, 32767):
            yield [Min(value) if c is None else c for c in pattern], mode, gap, width


# Exact half-hundredth boundaries previously lost a cell when the
# floating-point unit was multiplied back by the first weight.
WEIGHT_TIES = [(41,139), (47,117), (57,107), (69,71), (71,69),
               (77,87), (87,77), (89,91), (97,67)]


def weighted_inputs():
    patterns = [([f"Fill({a})", f"Fill({200-a})"], width) for width,a in WEIGHT_TIES]
    patterns.extend([
        (["Fill(3)", "Fill(136)", "Fill(61)"], 41),
        ([3, "Fill(139)", 2, "Fill(61)"], 46),
        (["Fill(139)", "Percentage(25)", "Fill(61)", "Ratio(1,4)"], 82),
        (["Max(5)", "Fill(139)", "Ratio(1,3)", "Fill(61)"], 69),
        (["Fill(139)", "Fill(0)", "Fill(61)"], 41),
        ([Min(0), "Fill(138)", "Fill(61)"], 41),
        (["Fill(0)"]*4, 41),
    ])
    for pattern, width in patterns:
        n = len(pattern)
        for mode in FLEX + ["Legacy"]:
            for gap in (-1,0,1):
                if mode in ("SpaceEvenly","SpaceAround"):
                    reserved = max(0,gap)*(n+1 if mode == "SpaceEvenly" else 2*n)
                else:
                    reserved = gap*(n-1)
                for delta in (-1,0,1):
                    yield pattern, mode, gap, width+reserved+delta


def weighted_boundaries():
    return layout_frames(weighted_inputs())


def fixed_ratio_inputs():
    # The first pair sums to a half-hundredth at the central width.
    # The third target either consumes the remainder or leaves flex space.
    for (basis, combined), first in zip(WEIGHT_TIES, (11,14,11,11,12,10,10,15,10)):
        pair = [f"Ratio({first},200)", f"Ratio({combined-first},200)"]
        for mode in FLEX + ["Legacy"]:
            for delta in (-1,0,1):
                yield pair + [f"Ratio({200-combined},200)"], mode, 0, basis+delta
                for gap in (-1,0,1):
                    yield pair + ["Max(5)"], mode, gap, basis+delta+2*gap


def aligned_ratios():
    import aligned_ratios as edges
    labels = [f"{mode} basis={w} ratios=({a},{b})/200 max={cap} gap={gap}"
              for w,a,b,cap,mode,gap in edges.cases()]
    if len(labels) != 22700:
        raise ValueError("unexpected aligned ratio coverage")
    return labels, edges.RUST, edges.K.replace("BOTH","false")


def distributed_ratios():
    import distributed_ratios as edges
    labels = [f"{mode} basis={w} ratios=({a},{b})/200 max={cap} gap={gap}"
              for w,a,b,cap,mode,gap in edges.cases()]
    if len(labels) != 37014:
        raise ValueError("unexpected distributed ratio coverage")
    return labels, *edges.probes()


def overlap_ratios():
    import fixed_ratio_edges as edges
    labels = [f"Start basis={width} ratios={ns}/200 tail={last} gap={gap}"
              for width, ns, last, gap in edges.fitting_cases(edges.OVERLAPS)]
    if len(labels) != 59579:
        raise ValueError("unexpected overlap ratio coverage")
    return labels, edges.rust_probe(edges.OVERLAPS), edges.native_probe(edges.OVERLAPS, both=False)


def fixed_ratios():
    return layout_frames(fixed_ratio_inputs())


def wide_ratio_inputs():
    # Two dyadic targets add to one half. Perturb the width around the
    # half-hundredth tie and place the pair before, after or across Fill.
    for den in (2**22, 2**26, 2**31):
        x = f"Ratio({den//8+1},{den})"
        y = f"Ratio({3*den//8-1},{den})"
        for width, weight in WEIGHT_TIES[:2]:
            a, b = f"Fill({weight})", f"Fill({200-weight})"
            for cs in ([a,b,x,y], [x,y,a,b], [a,x,b,y]):
                for mode in FLEX + ["Legacy"]:
                    for delta in (-1, 0, 1):
                        yield cs, mode, 0, 2*width+delta


def wide_ratios():
    return layout_frames(wide_ratio_inputs())


def signed_minima():
    return layout_frames(signed_minimum_inputs())


def layout_frames(inputs, *, rational=False):
    policy = ".with_ties(ktui::LayoutTies.Rational)" if rational else ""
    labels, rust, k = [], [], []
    for cs, mode, gap, width in inputs:
        r, native = length_constraints(cs)
        labels.append(f"{r} {mode} gap={gap} width={width}")
        rust.append(f"(&[{r}] as &[Constraint],Flex::{mode},{gap}i16,{width}u16)")
        k.append(f"probe([{native}],ktui::Flex.{mode},{gap},{width});")
    return labels, """
use ratatui_core::layout::{Constraint::{self,*}, Flex, Layout, Rect};
fn main() {
    let replay: Vec<usize> = std::env::args().skip(1).map(|s| s.parse().unwrap()).collect();
    for (index,(cs,mode,gap,width)) in [%s].into_iter().enumerate() {
        if !replay.is_empty() && !replay.contains(&index) { continue; }
        let layout = Layout::horizontal(cs.iter().copied()).flex(mode).spacing(gap);
        let (panes,gaps) = layout.split_with_spacers(Rect::new(0,0,width,1));
        for p in panes.iter().chain(gaps.iter()) {print!("{},{}|",p.x,p.width);}
        println!();
    }
}
""" % ",\n".join(rust), """
import ktui from "../..";
fn probe(cs: const ktui::Constraint[:], mode: ktui::Flex, gap: i64, w: i64) {
    let layout = ktui::horizontal(cs).with_flex(mode).with_spacing(gap)%s;
    let panes,gaps = layout.split_with_spacers(ktui::rect(0,0,w,1));
    var out: u8[>..] = [];
    for p in panes { format(out,p.x,",",p.width,"|"); }
    for p in gaps { format(out,p.x,",",p.width,"|"); }
    print(out);
}
fn main() { %s }
""" % (policy, "\n".join(k))


def flanking_lengths():
    triples = FLANKING_TRIPLES
    modes = FLEX + ["Legacy"]
    labels = [f"{cs} {mode} spacing={gap} width={w}" for cs in triples
              for mode in modes for gap in (-1,0,1,3) for w in range(31)]
    return labels, """
use ratatui_core::layout::{Constraint::*,Flex,Layout,Rect};
fn main() {
    let replay: Vec<usize> = std::env::args().skip(1).map(|s| s.parse().unwrap()).collect();
    let mut index = 0;
    for (a,b,c) in %s {
        for mode in [%s] {
            for gap in [-1i16,0,1,3] {
                let spec = Layout::horizontal([Length(a),Min(b),Length(c)]).flex(mode).spacing(gap);
                for w in 0..=30 {
                    let row = index;
                    index += 1;
                    if !replay.is_empty() && !replay.contains(&row) {continue;}
                    for _ in 0..if replay.is_empty() {1} else {32} {
                        let parts = spec.split(Rect::new(2,1,w,1));
                        for p in parts.iter() {print!("{},{}|",p.x,p.width);}
                        println!();
                    }
                }
            }
        }
    }
}
""" % (triples,", ".join("Flex::"+mode for mode in modes)), """
import ktui from "../..";
fn main() {
    let triples = %s;
    for v in triples {
        let cs = [ktui::length(v[0]),ktui::constraint_min(v[1]),ktui::length(v[2])];
        for mode in [%s] {
            for gap in [-1,0,1,3] {
                let spec = ktui::horizontal(cs).with_flex(mode).with_spacing(gap);
                for w in 31 {
                    var out: u8[>..] = [];
                    for p in spec.split(ktui::rect(2,1,w,1)) { format(out,p.x,",",p.width,"|"); }
                    print(out);
                }
            }
        }
    }
}
""" % (json.dumps(triples),", ".join("ktui::Flex."+mode for mode in modes))


def long_layouts():
    """Oversubscribed layouts with adjacent and distant competing constraints."""
    labels = [f"{n} panes pattern={pattern} width={n+extra}"
              for n in (17,24,32,48,64) for pattern in range(4) for extra in (2,7,12,16)]
    return labels, """
use ratatui_core::layout::{Layout,Rect,Constraint::*,Flex};
fn main() {
    let replay: Vec<usize> = std::env::args().skip(1).map(|s| s.parse().unwrap()).collect();
    let mut index = 0;
    for n in [17usize,24,32,48,64] {
        for pattern in 0..4 {
            let mut cs = vec![Length(1);n];
            cs[0] = Min(6);
            cs[1] = Length(9);
            cs[2] = Length(9);
            match pattern {
                1 => { cs[2] = Length(1); cs[n-1] = Length(9); }
                2 => { cs[0] = Length(9); cs[2] = Length(1); cs[n/2] = Min(6); }
                3 => { cs[3] = Min(2); }
                _ => {}
            }
            let layout = Layout::horizontal(cs).flex(Flex::Start);
            for width in [n+2,n+7,n+12,n+16] {
                let row = index;
                index += 1;
                if !replay.is_empty() && !replay.contains(&row) { continue; }
                let (panes,gaps) = layout.split_with_spacers(Rect::new(0,0,width as u16,1));
                for r in panes.iter().chain(gaps.iter()) { print!("{},{}|",r.x,r.width); }
                println!();
            }
        }
    }
}
""", """
import ktui from "../..";
fn main() {
    for n in [17,24,32,48,64] {
        for pattern in 4 {
            var cs: ktui::Constraint[>..] = [];
            cs.resize(n,ktui::length(1));
            cs[0] = ktui::constraint_min(6);
            cs[1] = ktui::length(9);
            cs[2] = ktui::length(9);
            if pattern == 1 { cs[2] = ktui::length(1); cs[n-1] = ktui::length(9); }
            if pattern == 2 { cs[0] = ktui::length(9); cs[2] = ktui::length(1); cs[n/2] = ktui::constraint_min(6); }
            if pattern == 3 { cs[3] = ktui::constraint_min(2); }
            let layout = ktui::horizontal(cs).with_flex(ktui::Flex.Start);
            for width in [n+2,n+7,n+12,n+16] {
                let panes,gaps = layout.split_with_spacers(ktui::rect(0,0,width,1));
                var out: u8[>..] = [];
                for r in panes { format(out,r.x,",",r.width,"|"); }
                for r in gaps { format(out,r.x,",",r.width,"|"); }
                print(out);
            }
        }
    }
}
"""


def dense_layouts():
    """Large pairwise penalties, including cases beyond the old dictionary limit."""
    counts = [40,48,64]
    modes = ["SpaceBetween","SpaceAround","SpaceEvenly","Start"]
    labels = [f"{n} panes {mode} spacing={spacing}" for n in counts
              for mode in modes for spacing in (0,1)]
    return labels, """
use ratatui_core::layout::{Layout,Rect,Constraint::*,Flex};
fn main() {
    let selected = std::env::args().nth(1).map(|v| v.parse::<usize>().unwrap());
    let mut index = 0;
    for n in %s {
        for flex in [%s] {
            for spacing in [0u16,1] {
                let current = index;
                index += 1;
                if selected.is_some_and(|row| row != current) { continue; }
                let mut cs = vec![Length(1);n];
                cs[0] = Min(6);
                cs[1] = Length(9);
                cs[n-1] = Length(9);
                let mut width = n as u16 + 12;
                if flex == Flex::Start {
                    cs.fill(Min(2));
                    cs[1] = Length(8);
                    width = 20;
                }
                width += spacing * match flex {
                    Flex::SpaceAround => 2*n as u16,
                    Flex::SpaceEvenly => n as u16 + 1,
                    _ => n as u16 - 1,
                };
                let layout = Layout::horizontal(cs).flex(flex).spacing(spacing);
                let (panes,gaps) = layout.split_with_spacers(Rect::new(0,0,width,1));
                for r in panes.iter().chain(gaps.iter()) { print!("{},{}|",r.x,r.width); }
                println!();
            }
        }
    }
}
""" % (counts, ", ".join("Flex::"+m for m in modes)), """
import ktui from "../..";
fn main() {
    for n in %s {
        for flex in [%s] {
            for spacing in [0,1] {
                var cs: ktui::Constraint[>..] = [];
                cs.resize(n,ktui::length(1));
                cs[0] = ktui::constraint_min(6);
                cs[1] = ktui::length(9);
                cs[n-1] = ktui::length(9);
                var width = n+12;
                if flex == ktui::Flex.Start {
                    for i in n { cs[i] = ktui::constraint_min(2); }
                    cs[1] = ktui::length(8);
                    width = 20;
                }
                let gaps_count = match flex {
                    SpaceAround => 2*n, SpaceEvenly => n+1, _ => n-1,
                };
                width += spacing * gaps_count;
                let layout = ktui::horizontal(cs).with_flex(flex).with_spacing(spacing);
                let panes,gaps = layout.split_with_spacers(ktui::rect(0,0,width,1));
                var out: u8[>..] = [];
                for r in panes { format(out,r.x,",",r.width,"|"); }
                for r in gaps { format(out,r.x,",",r.width,"|"); }
                print(out);
            }
        }
    }
}
""" % (counts, ", ".join("ktui::Flex."+m for m in modes))


def grid():
    """Exercise both axes and all segment and spacer coordinates."""
    constraints = CONSTRAINTS + [
        ("Length(0)", "length(0)"), ("Fill(0)", "fill(0)"),
        ("Ratio(1,0)", "ratio(1,0)"), ("Min(1)", "constraint_min(1)"),
    ]
    cases = [
        (10,7,10), (1,0,1), (1,3,1), (1,4,1), (1,1,1,1), (0,1,0,1),
        (3,4,3,4), (8,3,8), (9,3), (4,1,4), (3,1,3), (2,3,2), (1,1,3,4),
        (0, 0, 0), (0, 3, 0), (1, 3, 4), (2, 2, 2), (5, 5, 5),
        (6, 3, 1), (3, 4, 3), (0, 6, 5), (1, 0, 2), (0, 5, 3),
        (0, 0), (1, 1), (0, 3), (3,), (0,), (6, 5), (2, 3),
    ]
    labels, rust, k = [], [], []
    modes = FLEX + ["Legacy"]
    for indices in cases:
        rc = ", ".join("Constraint::" + constraints[i][0] for i in indices)
        kc = ", ".join("ktui::" + constraints[i][1] for i in indices)
        rust.append(f"probe(&[{rc}], &mut index, &replay);")
        k.append(f"probe([{kc}]);")
        labels.extend(f"{indices} {mode} spacing={s} extent={w} {axis}" for mode in modes
                      for s in [-1, 0, 1, 3] for w in [0, 1, 5, 10, 17, 30, 80]
                      for axis in ["H", "V", "H-margin", "V-margin"])
    return labels, """
use ratatui_core::layout::{Constraint, Flex, Layout, Rect, Spacing};
fn probe(cs: &[Constraint], index: &mut usize, replay: &[usize]) {
    for flex in [%s] {
        for s in [Spacing::Overlap(1), Spacing::Space(0), Spacing::Space(1), Spacing::Space(3)] {
            for w in [0, 1, 5, 10, 17, 30, 80] {
                for (l, r) in [(Layout::horizontal(cs), Rect::new(3,2,w,4)),
                               (Layout::vertical(cs), Rect::new(3,2,4,w)),
                               (Layout::horizontal(cs).horizontal_margin(2).vertical_margin(1),
                                Rect::new(65535-w,65529,w,6)),
                               (Layout::vertical(cs).vertical_margin(2).horizontal_margin(1),
                                Rect::new(65529,65535-w,6,w))] {
                    let row = *index;
                    *index += 1;
                    if !replay.is_empty() && !replay.contains(&row) { continue; }
                    let layout = l.flex(flex).spacing(s.clone());
                    for _ in 0..if replay.is_empty() { 1 } else { 32 } {
                        let (a,b) = layout.split_with_spacers(r);
                        for item in a.iter().chain(b.iter()) {
                            print!("{},{},{},{}|",item.x,item.y,item.width,item.height);
                        }
                        println!();
                    }
                }
            }
        }
    }
}
fn main() {
    let replay: Vec<usize> = std::env::args().skip(1).map(|s| s.parse().unwrap()).collect();
    let mut index = 0;
    %s
}
""" % (", ".join("Flex::" + f for f in modes), "\n".join(rust)), """
import ktui from "../..";
fn probe(cs: const ktui::Constraint[:]) {
    let modes = [%s];
    let spacing = [-1, 0, 1, 3];
    let widths = [0, 1, 5, 10, 17, 30, 80];
    for mode in modes {
        for s in spacing {
            for w in widths {
                for axis in 4 {
                    let l = match axis {
                        0 => ktui::horizontal(cs), 1 => ktui::vertical(cs),
                        2 => ktui::horizontal(cs).with_horizontal_margin(2).with_vertical_margin(1),
                        _ => ktui::vertical(cs).with_vertical_margin(2).with_horizontal_margin(1),
                    };
                    let r = match axis {
                        0 => ktui::rect(3,2,w,4), 1 => ktui::rect(3,2,4,w),
                        2 => ktui::rect(65535-w,65529,w,6), _ => ktui::rect(65529,65535-w,6,w),
                    };
                    let a,b = l.with_flex(mode).with_spacing(s).split_with_spacers(r);
                    var out: u8[>..] = [];
                    for item in a { format(out,item.x,",",item.y,",",item.width,",",item.height,"|"); }
                    for item in b { format(out,item.x,",",item.y,",",item.width,",",item.height,"|"); }
                    print(out);
                }
            }
        }
    }
}
fn main() { %s }
""" % (", ".join("ktui::Flex." + f for f in modes), "\n".join(k))


def widget_refs():
    """Borrowed strings, optional WidgetRefs, ordered layers and stateful list reuse."""
    samples = ["", "Hello", "ab\ncd", "a\r\nb", "\tZ", "界ab", "a❤️b", "👩‍💻!",
               "e"+"\u0301"*35+"Z", "a\u200bb", "☀️界", "🇨🇳", "a\x1bb", "🧑🏽‍🚀"]
    areas = [[2,3,8,3],[1,2,6,4],[3,4,10,2],[0,0,1,1],[2,3,4,0],[9,5,2,1],[6,2,0,3]]
    sizes = [[1,1],[2,2],[3,3],[6,4],[10,6],[13,7],[21,9]]
    labels = [f"string {text!r} {area} mode={m}" for text in samples for area in areas for m in range(4)]
    labels += [f"nested {size} visible={v} selected={sel} frame={step}"
               for size in sizes for v in range(2) for sel in range(5) for step in range(3)]
    params = (json.dumps(samples,ensure_ascii=False).replace(r"\u001b",r"\x1b"),areas,sizes)
    return labels, """
use ratatui::{buffer::Buffer, layout::{Rect,Constraint,Layout},style::{Style,Modifier},
              widgets::{Block,List,ListState,Paragraph,StatefulWidgetRef,Widget,WidgetRef}};
fn emit(buf:&Buffer) {
    for c in &buf.content {print!("{}:{}|",c.symbol(),c.modifier.bits());}
    println!();
}
fn main() {
    for s in %s {
        let text=s.to_owned();
        for [x,y,w,h] in %s { for mode in 0..4 {
            let mut buf=Buffer::empty(Rect::new(2,3,8,3));
            let area=Rect::new(x,y,w,h);
            let optional=(mode==2).then_some(&text);
            match mode {
                0=>s.render(area,&mut buf),
                1=>WidgetRef::render_ref(&&text,area,&mut buf),
                _=>WidgetRef::render_ref(&optional,area,&mut buf),
            }
            emit(&buf);
        }}
    }
    for [w,h] in %s { for visible in 0..2 { for selected in 0..5 {
        let area=Rect::new(2,3,w,h);
        let list=List::new(["aa","bb","cc","dd","ee"]).highlight_symbol(">")
            .highlight_style(Style::new().add_modifier(Modifier::BOLD));
        let header=Paragraph::new("Hello").block(Block::bordered());
        let optional=(visible==1).then_some(&header);
        let stateful:&dyn StatefulWidgetRef<State=ListState>=&&list;
        let mut states=[ListState::default(),ListState::default()];
        for step in 0..3 {
            let mut buf=Buffer::empty(area);
            let rows=Layout::vertical([Constraint::Percentage(50),Constraint::Percentage(50)]).split(area);
            let cols=Layout::horizontal([Constraint::Fill(1),Constraint::Fill(1)]).split(rows[1]);
            let base=String::from("background");
            let layers:[&dyn WidgetRef;2]=[&&base,&optional];
            for layer in layers { layer.render_ref(rows[0],&mut buf); }
            for i in 0..2 {
                states[i].select(Some((selected+step+2*i)%%5));
                stateful.render_ref(cols[i],&mut buf,&mut states[i]);
                print!("{},{};",states[i].selected().unwrap(),states[i].offset());
            }
            emit(&buf);
        }
    }}}
}
""" % params, """
import ktui from "../..";
fn emit(buf: const ktui::Buffer&, out: u8[>..]&) {
    for i in buf.area.area() {
        let cell = buf.content[i];
        let pos = buf.pos_of(i);
        if cell.skip { out.push(' '); } else { out.append(buf.symbol_at(pos.x,pos.y)); }
        format(out,":",cell.style.effective_modifiers(),"|");
    }
    print(out);
}
fn main() {
    for text in %s {
        for a in %s { for mode in 4 {
            var t = ktui::Terminal { .. };
            t.terminal_with_options(40,24,ktui::fixed_options(ktui::rect(2,3,8,3)));
            defer t.restore();
            var f = t.get_frame();
            let area = ktui::rect(a[0],a[1],a[2],a[3]);
            let value = ktui::widget_ref(text);
            let optional: ktui::WidgetRef = if mode == 2 { value } else { ktui::WidgetRef.Empty };
            match mode {
                0 => f.render_widget(text,area),
                1 => f.render_widget_ref(value,area),
                _ => f.render_widget(optional,area),
            }
            var out: u8[>..] = [];
            emit(t.current,out);
        }}
    }
    for size in %s { for visible in 2 { for selected in 5 {
        var t = ktui::Terminal { .. };
        t.terminal_with_options(40,24,ktui::fixed_options(ktui::rect(2,3,size[0],size[1])));
        defer t.restore();
        let items = [ktui::list_item("aa"),ktui::list_item("bb"),ktui::list_item("cc"),ktui::list_item("dd"),ktui::list_item("ee")];
        let list = ktui::List { items: items,highlight_style: ktui::style().bold(),highlight_symbol: ">",.. };
        let header = ktui::paragraph("Hello").with_paragraph_block(ktui::bordered());
        let optional: ktui::WidgetRef = if visible == 1 { ktui::widget_ref(header) } else { ktui::WidgetRef.Empty };
        let layers = [ktui::widget_ref("background"),optional];
        let halves = [ktui::percentage(50),ktui::percentage(50)];
        let fills = [ktui::fill(),ktui::fill()];
        let slots = [ktui::widget_slot(0),ktui::widget_slot(1)];
        let rows = [ktui::widget_layers(layers),ktui::widget_stack(slots,ktui::horizontal(fills))];
        let root = ktui::widget_stack(rows,ktui::vertical(halves));
        var states = [ktui::ListState { .. },ktui::ListState { .. }];
        for step in 3 {
            var frame = t.get_frame();
            var out: u8[>..] = [];
            frame.render_widget_tree(root,frame.area()) { i,area,f =>
                states[i].select((selected+step+2*i)%%5);
                f.render_stateful_widget_ref(list,states[i],area);
                format(out,states[i].selected,",",states[i].offset,";");
            };
            emit(t.current,out);
        }
    }}}
}
""" % params


def collection_navigation():
    labels = [f"{mode} count={n} selected={s} step={step}"
              for mode in ("Clamp", "Wrap") for n in (-1, 0, 1, 3, 7)
              for s in (-1, 0, 1, 5, 99) for step in (0, 1, 2, 7, 65535)]
    return labels, r"""
use ratatui_widgets::list::{ListState,SelectionMode};
fn emit(st:&ListState){
    let value=match st.selected() {
        None => -1,
        Some(usize::MAX) => i64::MAX,
        Some(s) => s as i64,
    };
    print!("{},{},{}|",value,st.offset(),st.is_following_last() as u8);
}
fn main(){
    for mode in [SelectionMode::Clamp,SelectionMode::Wrap] {
        for n in [-1i32,0,1,3,7] { for s in [-1i32,0,1,5,99] { for step in [0,1,2,7,65535] {
            let initial=ListState::default().with_offset(2).with_item_count(usize::try_from(n).ok())
                .with_selected(usize::try_from(s).ok()).with_selection_mode(mode);
            let mut a=initial.clone();
            a.scroll_up_by(step); emit(&a);
            a.scroll_down_by(step); emit(&a);
            a.select_next(); emit(&a);
            a.select_previous(); emit(&a);
            let mut b=initial.clone();
            b.scroll_down_by(step); emit(&b);
            b.follow_last(); emit(&b);
            b.select_next(); emit(&b);
            b.select(None); emit(&b);
            b.select_previous(); emit(&b);
            b.select_first(); emit(&b);
            println!();
        }}}
    }
}
""", r"""
import ktui from "../..";
fn emit(out: u8[>..]&, st: ktui::ListState) {
    format(out,st.selected,",",st.offset,",",if st.following_last { 1 } else { 0 },"|");
}
fn main() {
    for mode in [ktui::SelectionMode.Clamp,ktui::SelectionMode.Wrap] {
        for n in [-1,0,1,3,7] { for s in [-1,0,1,5,99] { for step in [0,1,2,7,65535] {
            let initial=ktui::ListState { offset:2,selected:s,.. }.with_item_count(n).with_selection_mode(mode);
            var out: u8[>..] = [];
            var a=initial;
            a.scroll_up_by(step); emit(out,a);
            a.scroll_down_by(step); emit(out,a);
            a.select_next(); emit(out,a);
            a.select_previous(); emit(out,a);
            var b=initial;
            b.scroll_down_by(step); emit(out,b);
            b.follow_last(); emit(out,b);
            b.select_next(); emit(out,b);
            b.select_none(); emit(out,b);
            b.select_previous(); emit(out,b);
            b.select_first(); emit(out,b);
            print(out);
        }}}
    }
}
"""


def collection_windows():
    labels = [f"mode={m} {w}x{h} selected={s} offset={o} padding={p}"
              for m in range(6) for w in (1, 5, 9) for h in range(8)
              for s in (-1, 0, 1, 2, 4, 9) for o in (0, 2, 8) for p in (0, 1, 8)]
    return labels, r"""
use ratatui_core::{buffer::Buffer, layout::{Rect,Constraint}, style::{Modifier,Style}, widgets::StatefulWidget};
use ratatui_widgets::{list::{List,ListState,ListDirection},table::{Table,Row,TableState}};
fn index(s:Option<usize>)->i32 { s.map_or(-1,|i|i as i32) }
fn main(){
 for m in 0..6 { for w in [1,5,9] { for h in 0..8 {
 for s in [-1i32,0,1,2,4,9] { for o in [0,2,8] { for p in [0,1,8] {
    let a=Rect::new(2,3,w,h);
    let mut b=Buffer::empty(a);
    for c in &mut b.content { c.set_symbol("."); }
    let bold=Style::new().add_modifier(Modifier::BOLD);
    let sel=usize::try_from(s).ok();
    let items=["a\nb","c","d\ne\nf","g","h\ni"];
    if m<3 {
        let mut l=List::new(items).scroll_padding(p).highlight_style(bold);
        if m>0 {l=l.highlight_symbol(">>");}
        if m==2 {l=l.direction(ListDirection::BottomToTop).repeat_highlight_symbol(true);}
        let mut st=ListState::default().with_selected(sel).with_offset(o);
        l.render(a,&mut b,&mut st);
        print!("{},{},-1|",index(st.selected()),st.offset());
    } else {
        let rows=items.into_iter().enumerate().map(|(i,v)| {
            let r=Row::new([v,"Z"]).height([2,1,3,1,2][i]);
            if m==4 {r.top_margin((i==1) as u16).bottom_margin((i==3) as u16)} else {r}
        });
        let widths=if m==5 {vec![]} else {vec![Constraint::Length(2),Constraint::Fill(1)]};
        let mut t=Table::new(rows,widths).scroll_padding(p).row_highlight_style(bold)
            .column_highlight_style(Style::new().add_modifier(Modifier::ITALIC))
            .cell_highlight_style(Style::new().add_modifier(Modifier::UNDERLINED));
        if m>3 {t=t.highlight_symbol(">>");}
        if m==5 {t=t.header(Row::new(["H"])).footer(Row::new(["F"]).bottom_margin(1));}
        let mut st=TableState::default().with_selected(sel).with_offset(o).with_selected_column(sel);
        t.render(a,&mut b,&mut st);
        print!("{},{},{}|",index(st.selected()),st.offset(),index(st.selected_column()));
    }
    for c in b.content {print!("{}{}|",c.symbol(),c.modifier.bits());}
    println!();
 }}}}}}
}
""", r"""
import ktui from "../..";
fn main() {
 let items=[ktui::list_item("a\nb"),ktui::list_item("c"),ktui::list_item("d\ne\nf"),ktui::list_item("g"),ktui::list_item("h\ni")];
 let z=ktui::raw_text("Z");
 let head=[ktui::raw_text("H")];
 let foot=[ktui::raw_text("F")];
 let widths=[ktui::length(2),ktui::fill()];
 for m in 6 { for w in [1,5,9] { for h in 8 {
 for s in [-1,0,1,2,4,9] { for o in [0,2,8] { for p in [0,1,8] {
    let a=ktui::rect(2,3,w,h);
    var b=ktui::buffer(a);
    ktui::render_fill(b,a,ktui::Fill { symbol: ".",.. });
    var out: u8[>..]=[];
    if m<3 {
        var l=ktui::list(items).with_scroll_padding(p);
        l.highlight_style=ktui::style().bold();
        if m>0 { l.highlight_symbol=">>"; }
        if m==2 { l.direction=ktui::ListDirection.BottomToTop; l.repeat_highlight_symbol=true; }
        var st=ktui::ListState { selected:s,offset:o,.. };
        ktui::render_list(b,a,l,st);
        format(out,st.selected,",",st.offset,",-1|");
    } else {
        let cells=[[items[0].text,z],[items[1].text,z],[items[2].text,z],[items[3].text,z],[items[4].text,z]];
        var rows=[ktui::text_row(cells[0]),ktui::text_row(cells[1]),ktui::text_row(cells[2]),ktui::text_row(cells[3]),ktui::text_row(cells[4])];
        rows[0].height=2; rows[2].height=3; rows[4].height=2;
        if m==4 { rows[1].top_margin=1; rows[3].bottom_margin=1; }
        var t=ktui::table(rows,widths).with_scroll_padding(p);
        t.highlight_style=ktui::style().bold();
        t.column_highlight_style=ktui::style().italic();
        t.cell_highlight_style=ktui::style().underlined();
        if m>3 { t.highlight_symbol=">>"; }
        if m==5 {
            t.widths=widths[..0];
            t=t.with_header(ktui::text_row(head)).with_footer(ktui::Row { cells:foot,bottom_margin:1,.. });
        }
        var st=ktui::TableState { selected:s,offset:o,selected_column:s,.. };
        ktui::render_table(b,a,t,st);
        format(out,st.selected,",",st.offset,",",st.selected_column,"|");
    }
    for i in a.area() { format(out,b.content[i].symbol,b.content[i].style.effective_modifiers(),"|"); }
    print(out);
 }}}}}}
}
"""


def rich_text():
    samples = [
        ("A","b"),("",""),("界","XY"),("A界","B"),("Z","🇨🇳!"),("a","\u0301b"),
        ("a\u0301","👩‍💻"),("👩‍","💻"),("ab","\u200bx"),("ab\u200b","c"),
        ("\u0301",""),("♥","️x"),("a\nb","c"),("a\r\n","b"),("ab\t","c"),
        ("\u200b\u200bA","界"),("a"+"\u0301"*40,"b"),("界\u200b","!"),
        (" ab "," cd "),("🙂","🙂"),("xx","a\x1bb"),("∑","✓"),("☀️","flag"),
    ]
    widths = [1,2,3,4,5,8,12]
    modes = ["Span","Line","Text","Spans"]
    alignments = ["Left","Center","Right"]
    labels = [f"{a!r}+{b!r} {m} {align} {width}" for a,b in samples
              for m in modes for align in alignments for width in widths]
    strings = json.dumps(samples, ensure_ascii=False).replace(r"\u001b",r"\x1b")
    return labels, r"""
use ratatui_core::{buffer::Buffer, layout::{Alignment,Rect}, widgets::Widget,
                   style::{Modifier, Style}, text::{Line,Span,Text}};
fn main() {
    for [a,b] in %s {
        for mode in 0..4 {
            for alignment in [Alignment::Left,Alignment::Center,Alignment::Right] {
                for w in %s {
                    let area = Rect::new(2,3,w,2);
                    let mut buf = Buffer::empty(area);
                    let bold = Style::default().add_modifier(Modifier::BOLD);
                    let dim = Style::default().add_modifier(Modifier::DIM);
                    let text = format!("{a}{b}");
                    match mode {
                        0 => Span::styled(text,bold).render(area,&mut buf),
                        1 => Line::styled(text,bold).alignment(alignment).render(area,&mut buf),
                        2 => Text::styled(text,bold).alignment(alignment).render(area,&mut buf),
                        _ => Line::from(vec![Span::styled(a,bold),Span::styled(b,dim)])
                            .alignment(alignment).render(area,&mut buf),
                    }
                    for c in &buf.content {
                        print!("{}:{}|",c.symbol(),c.modifier.bits());
                    }
                    println!();
                }
            }
        }
    }
}
""" % (strings,widths), r"""
import ktui from "../..";
fn main() {
    let samples = %s;
    let widths = %s;
    for pair in samples {
        var text: u8[>..] = [];
        text.append(pair[0]);
        text.append(pair[1]);
        for mode in 4 {
            for align in [ktui::Alignment.Left,ktui::Alignment.Center,ktui::Alignment.Right] {
                for w in widths {
                    let area = ktui::rect(2,3,w,2);
                    var t = ktui::Terminal { .. };
                    ktui::terminal_with_options(t,40,24,ktui::fixed_options(area));
                    var f = t.get_frame();
                    let bold = ktui::style().bold();
                    let dim = ktui::style().dim();
                    match mode {
                        0 => f.render_widget(ktui::styled_span(text,bold),area),
                        1 => f.render_widget(ktui::styled_line(text,bold).aligned_line(align),area),
                        2 => {
                            var value = ktui::raw_text(text).styled_text(bold);
                            value.alignment = align;
                            f.render_widget(value,area);
                        },
                        _ => {
                            let spans = [ktui::styled_span(pair[0],bold),ktui::styled_span(pair[1],dim)];
                            f.render_widget(ktui::spanned_line(spans).aligned_line(align),area);
                        },
                    }
                    var out: u8[>..] = [];
                    for i in area.area() {
                        let cell = t.current.content[i];
                        let p = t.current.pos_of(i);
                        if cell.skip && cell.symbol.len == 0 { out.push(' '); }
                        else { out.append(t.current.symbol_at(p.x,p.y)); }
                        format(out,":",cell.style.effective_modifiers(),"|");
                    }
                    print(out);
                }
            }
        }
    }
}
""" % (strings,widths)


def line_composer():
    samples = ["", " ", "a", "\n", "a\n\nb", "x\r\ny\n", "abc def", "  abc   def    ",
               "a\tb", "  \n \n", "abcd efgh", "a\u00a0b", "a\u200bb", "\u200b  a",
               "e\u0301x", "界a界", "a 界界 z", "😀😁", "👩‍💻 ok", "x\u3000y",
               "aa   x y", "a  b    c ", "1234567890123", "\r\n\nend\r", "x\u200b\u200by"]
    widths = [0,1,2,3,4,7,20]
    modes = ["keep", "trim", "clip", "offset1", "offset4"]
    labels = [f"{s!r} {kind} {align} {width} {mode}" for s in samples for kind in ("raw","styled")
              for align in ("Left","Center","Right") for width in widths for mode in modes]
    # Exhaust short words with ordinary, nonbreaking and zero-width separators.
    edges = ["".join(row) for n in range(5) for row in product(("a", " ", "界", "\u200b", "\u00a0"), repeat=n)]
    labels.extend(f"edge {s!r} {width} {mode}" for s in edges for width in widths[1:5] for mode in modes[:2])
    strings = json.dumps(samples+edges,ensure_ascii=False)
    return labels, r"""
extern crate alloc;
mod reflow;
use reflow::{LineComposer, WordWrapper, LineTruncator};
use ratatui_core::{layout::Alignment, style::{Style,Modifier}, text::{Line,Span,Text}};
fn main() {
    for (index,s) in %s.into_iter().enumerate() {
        for styled in [false,true] {
            for align in [Alignment::Left,Alignment::Center,Alignment::Right] {
                let bold = Style::default().add_modifier(Modifier::BOLD);
                let italic = Style::default().add_modifier(Modifier::ITALIC);
                let dim = Style::default().add_modifier(Modifier::DIM);
                let text = if styled {
                    Text::from(vec![
                        Line::from(vec![Span::styled(s,italic),Span::raw(" xy")]).style(bold),
                        Line::from("foo 界").right_aligned(),Line::from("abcdef").left_aligned(),
                    ])
                } else { Text::raw(s) }.style(dim);
                for width in %s {
                    for mode in 0..5 {
                        if index >= %d && (styled || align != Alignment::Left || width == 0 || width > 4 || mode >= 2) { continue; }
                        let source = text.iter().map(|line|
                            (line.styled_graphemes(text.style),line.alignment.unwrap_or(align)));
                        let mut composer: Box<dyn LineComposer> = if mode < 2 {
                            Box::new(WordWrapper::new(source,width,mode==1))
                        } else {
                            let mut t = LineTruncator::new(source,width);
                            t.set_horizontal_offset([0,1,4][mode-2]);
                            Box::new(t)
                        };
                        print!(">");
                        while let Some(row) = composer.next_line() {
                            print!("{}:{}:",row.width,match row.alignment { Alignment::Left=>0,Alignment::Center=>1,Alignment::Right=>2 });
                            for g in row.graphemes {
                                for byte in g.symbol.bytes() { print!("{byte},"); }
                                print!("/{};",g.style.add_modifier.bits());
                            }
                            print!("|");
                        }
                        assert!(composer.next_line().is_none());
                        println!();
                    }
                }
            }
        }
    }
}
""" % (strings,widths,len(samples)), r"""
import ktui from "../..";
fn emit(c: ktui::LineComposer&) {
    var out: u8[>..] = ">";
    loop {
        let ok = c.next_line() { row =>
            let a = if row.alignment == ktui::Alignment.Left { 0 } else if row.alignment == ktui::Alignment.Center { 1 } else { 2 };
            format(out,row.width,":",a,":");
            for g in row.graphemes {
                for b in g.symbol { format(out,b as i64,","); }
                format(out,"/",g.style.effective_modifiers(),";");
            }
            out.push('|');
        };
        if !ok { break; }
    }
    let extra = c.next_line() { row => assert(false); };
    assert(!extra);
    print(out);
}
fn main() {
    let samples = %s;
    for s,index in samples {
        for styled in 2 {
            for align in [ktui::Alignment.Left,ktui::Alignment.Center,ktui::Alignment.Right] {
                let spans = [ktui::styled_span(s,ktui::style().italic()),ktui::span(" xy")];
                let lines = [ktui::spanned_line(spans).patch_style(ktui::style().bold()),
                    ktui::raw_line("foo 界").aligned_line(ktui::Alignment.Right),
                    ktui::raw_line("abcdef").aligned_line(ktui::Alignment.Left)];
                let source = if styled == 1 { ktui::text_from_lines(lines) } else { ktui::raw_text(s) };
                let text = source.styled_text(ktui::style().dim()).aligned_text(align);
                for width in %s {
                    for mode in 5 {
                        if index >= %d && (styled != 0 || align != ktui::Alignment.Left || width == 0 || width > 4 || mode >= 2) { continue; }
                        if mode < 2 {
                            var wrapper = ktui::word_wrapper(text,width,mode == 1);
                            emit(wrapper);
                        } else {
                            var truncator = ktui::line_truncator(text,width);
                            let offsets = [0,1,4];
                            truncator.set_horizontal_offset(offsets[mode-2]);
                            emit(truncator);
                        }
                    }
                }
            }
        }
    }
}
""" % (strings,widths,len(samples))


def text_display():
    samples = ["", "a", "\n", "\r", "\r\n", "a\r\nb", "a\n\n", "\r\r\n", "A\nB\n",
               "\n\nend", "a\tb", "\r\n\n", "e\u0301", "\u754c", "\U0001f469\u200d\U0001f4bb", "\u754c\nx\r\n", "\u200b", "a\n\rb"]
    modes = ["string","span","line","text","segments","rows","owned","mask","custom"]
    labels = [f"{s!r} {mode}" for s in samples for mode in modes]
    data = json.dumps(samples, ensure_ascii=False)
    return labels, r"""
use ratatui_core::{style::{Style,Modifier},text::{Span,Line,Text,Masked,ToSpan,ToLine,ToText}};
struct Label<'a>(&'a str);
impl std::fmt::Display for Label<'_> {
    fn fmt(&self,f:&mut std::fmt::Formatter<'_>)->std::fmt::Result { write!(f,"[{}]\n",self.0) }
}
fn report(source:impl std::fmt::Display) {
    let span = source.to_span();
    let line = source.to_line();
    let text = source.to_text();
    assert_eq!(span.style,Style::default());
    assert_eq!(line.style,Style::default());
    assert_eq!(text.style,Style::default());
    for s in [source.to_string(),span.content.into_owned(),line.to_string(),text.to_string()] {
        for b in s.bytes() { print!("{b},"); }
        print!("|");
    }
    println!("{}:{}",line.spans.len(),text.height());
}
fn main() {
    for s in %s {
        let style = Style::default().add_modifier(Modifier::BOLD);
        let parts = Line::from(vec![Span::styled(s,style),Span::raw("\r"),Span::raw("\nx")]);
        let rows = Text::from(vec![Line::raw(""),parts.clone(),Line::raw(s),Line::raw("")]);
        report(s);
        report(Span::styled(s,style));
        report(Line::styled(s,style));
        report(Text::styled(s,style));
        report(parts);
        report(rows.clone());
        report(rows.into_owned());
        report(Masked::new(s,'*'));
        report(Label(s));
    }
}
""" % data, r"""
import ktui from "../..";
struct Label { s: const u8[:] }
fn label(out: u8[>..]&, value: Label) { format(out,"[",value.s,"]\n"); }
fn emit(out: u8[>..]&, bytes: const u8[:]) {
    for b in bytes { format(out,b as i64,","); }
    out.push('|');
}
fn report<T,W>(source: T) {
    var out: u8[>..] = [];
    emit(out,ktui::display(source,W));
    var doc = ktui::OwnedText { .. };
    ktui::to_span(source,W) { part =>
        assert(part.style == ktui::style());
        emit(out,part.content);
    };
    ktui::to_line(source,W) { line =>
        assert(line.style == ktui::style());
        emit(out,line.display());
        line.into_owned(doc);
    };
    ktui::to_text(source,W) { text =>
        assert(text.style == ktui::style());
        emit(out,text.display());
        format(out,doc.spans.len,":",text.text_height());
    };
    print(out);
}
fn report_owned(source: const ktui::OwnedText&) {
    var out: u8[>..] = [];
    emit(out,ktui::display(source));
    var doc = ktui::OwnedText { .. };
    ktui::to_span(source) { part =>
        assert(part.style == ktui::style());
        emit(out,part.content);
    };
    ktui::to_line(source) { line =>
        assert(line.style == ktui::style());
        emit(out,line.display());
        line.into_owned(doc);
    };
    ktui::to_text(source) { text =>
        assert(text.style == ktui::style());
        emit(out,text.display());
        format(out,doc.spans.len,":",text.text_height());
    };
    print(out);
}
fn main() {
    let samples = %s;
    for s in samples {
        let style = ktui::style().bold();
        let spans = [ktui::styled_span(s,style),ktui::span("\r"),ktui::span("\nx")];
        let parts = ktui::spanned_line(spans);
        let lines = [ktui::raw_line(""),parts,ktui::raw_line(s),ktui::raw_line("")];
        let rows = ktui::text_from_lines(lines);
        var doc = ktui::OwnedText { .. };
        rows.into_owned(doc);
        report(s,ktui::default_display);
        report(ktui::styled_span(s,style),ktui::default_display);
        report(ktui::styled_line(s,style),ktui::default_display);
        report(ktui::raw_text(s).styled_text(style),ktui::default_display);
        report(parts,ktui::default_display);
        report(rows,ktui::default_display);
        report_owned(doc);
        report(ktui::masked(s),ktui::default_display);
        report(Label { s },label);
    }
}
""" % data


def text_windows():
    samples = ["", "a\n", "\n\r\nend", "1\n2\n3\n4\n5\n6\n7", "A\r\n\u754c\r\n\r\nend",
               "x\u0301\n\U0001f469\u200d\U0001f4bb\n\U0001f1e8\U0001f1f3\n\u754c\u754c", "0123456789\nxy\n\n12345678"]
    targets = [(2,3,7,4), (3,4,4,2), (1,2,4,3), (5,5,8,8), (0,0,1,1), (2,3,0,3), (2,3,3,0)]
    modes = ["raw","lines","owned","tree","middle","tail","past"]
    labels = [f"{s!r} {align} {mode} {target}" for s in samples for align in ("Left","Center","Right")
              for mode in modes for target in targets]
    data = json.dumps(samples, ensure_ascii=False)
    areas = ",".join(f"Rect::new({x},{y},{w},{h})" for x,y,w,h in targets)
    return labels, r"""
use ratatui_core::{buffer::Buffer, layout::{Alignment,Rect}, widgets::Widget,
                   style::{Modifier, Style}, text::Text};
fn main() {
    for s in %s {
        for align in [Alignment::Left,Alignment::Center,Alignment::Right] {
            for mode in 0..7 {
                let mut text = Text::raw(s).alignment(align).style(Style::default().add_modifier(Modifier::DIM));
                if mode >= 4 {
                    let (start,count) = [(1,2),(3,100),(10,1)][mode-4];
                    text.lines = text.lines.into_iter().skip(start).take(count).collect();
                }
                for target in [%s] {
                    let mut buf = Buffer::empty(Rect::new(2,3,7,4));
                    for c in &mut buf.content { c.set_symbol("."); }
                    (&text).render(target,&mut buf);
                    for c in &buf.content { print!("{}:{}|",c.symbol(),c.modifier.bits()); }
                    println!();
                }
            }
        }
    }
}
""" % (data, areas), r"""
import ktui from "../..";
fn main() {
    let samples = %s;
    let areas = [%s];
    for s in samples {
        for align in [ktui::Alignment.Left,ktui::Alignment.Center,ktui::Alignment.Right] {
            let text = ktui::raw_text(s).aligned_text(align).styled_text(ktui::style().dim());
            var doc = ktui::OwnedText { .. };
            text.into_owned(doc);
            let tree = ktui::widget_ref(doc);
            for mode in 7 {
                for target in areas {
                    var buf = ktui::filled_buffer(ktui::rect(2,3,7,4),ktui::Cell { symbol: ".", .. });
                    match mode {
                        0 => buf.render_widget(text,target),
                        1 => doc.with_text() { view => buf.render_widget(view,target); },
                        2 => buf.render_widget(doc,target),
                        3 => buf.render_widget(tree,target),
                        _ => {
                            let starts = [1,3,10];
                            let counts = [2,100,1];
                            doc.with_text_window(starts[mode-4],counts[mode-4]) { view =>
                                buf.render_widget(view,target);
                            };
                        },
                    }
                    var out: u8[>..] = [];
                    for i in buf.area.area() {
                        let cell = buf.content[i];
                        let p = buf.pos_of(i);
                        if cell.skip && cell.symbol.len == 0 { out.push(' '); }
                        else { out.append(buf.symbol_at(p.x,p.y)); }
                        format(out,":",cell.style.effective_modifiers(),"|");
                    }
                    print(out);
                }
            }
        }
    }
}
""" % (data, areas.replace("Rect::new","ktui::rect"))


def owned_text():
    samples = ["", "A", "ab", "A\nB", "\n", "\r\n", "hi\r\n界\n", "界", "a\u0301",
               "👩‍💻", "\u200bA", "ab\tcd"]
    widths = [1, 2, 3, 5, 8, 12]
    modes = ["empty", "raw", "span", "line", "append", "replace"]
    labels = [f"{s!r} {m} {align} {width}" for s in samples for m in modes
              for align in ["Left","Center","Right"] for width in widths]
    strings = json.dumps(samples, ensure_ascii=False)
    return labels, r"""
use ratatui_core::{buffer::Buffer, layout::{Alignment,Rect}, widgets::Widget,
                   style::{Modifier, Style}, text::{Line,Span,Text}};
fn main() {
    for s in %s {
        let bold = Style::default().add_modifier(Modifier::BOLD);
        let dim = Style::default().add_modifier(Modifier::DIM);
        for mode in 0..6 {
            for align in [Alignment::Left,Alignment::Center,Alignment::Right] {
                let source = s.to_owned();
                let mut text = match mode {
                    0 => Text::default(),
                    1 => Text::raw(source.as_str()).into_owned(),
                    2 => Text::from(Span::styled(source.as_str(),bold).into_owned()),
                    3 => Text::from(Line::styled(source.as_str(),bold).into_owned()),
                    _ => Text::styled(source.as_str(),dim).into_owned(),
                }.alignment(align);
                drop(source);
                if mode >= 4 {
                    text.push_span(Span::styled("!",bold));
                    text.push_line(Line::from(vec![Span::raw("x"), Span::styled("界",dim)]));
                    let row = text.iter_mut().last().unwrap();
                    row.alignment = Some(Alignment::Right);
                    let part = row.iter_mut().next().unwrap();
                    part.style = bold;
                    if mode == 5 { *part = Span::styled("edited",bold); }
                }
                for width in %s {
                    let area = Rect::new(2,3,width,4);
                    let mut buf = Buffer::empty(area);
                    (&text).render(area,&mut buf);
                    print!("{},{}|",text.width(),text.height());
                    for c in &buf.content { print!("{}:{}|",c.symbol(),c.modifier.bits()); }
                    println!();
                }
            }
        }
    }
}
""" % (strings, widths), r"""
import ktui from "../..";
fn copy(doc: ktui::OwnedText&, s: const u8[:], mode: i64) {
    var source: u8[>..] = [];
    source.append(s);
    let bold = ktui::style().bold();
    match mode {
        0 => doc.clear(),
        1 => ktui::raw_text(source).into_owned(doc),
        2 => ktui::styled_span(source,bold).into_owned(doc),
        3 => ktui::styled_line(source,bold).into_owned(doc),
        _ => ktui::raw_text(source).styled_text(ktui::style().dim()).into_owned(doc),
    }
    source.clear();
    source.append("overwritten");
}
fn main() {
    let samples = %s;
    let widths = %s;
    var doc = ktui::OwnedText { .. };
    let bold = ktui::style().bold();
    for s in samples {
        for mode in 6 {
            for align in [ktui::Alignment.Left,ktui::Alignment.Center,ktui::Alignment.Right] {
                copy(doc,s,mode);
                doc.alignment = align;
                if mode >= 4 {
                    doc.push_span(ktui::styled_span("!",bold));
                    let parts = [ktui::span("x"),ktui::styled_span("界",ktui::style().dim())];
                    doc.push_line(ktui::spanned_line(parts));
                    let last = doc.lines.len-1;
                    doc.lines_mut()[last].has_alignment = true;
                    doc.lines_mut()[last].alignment = ktui::Alignment.Right;
                    doc.line_spans_mut(last)[0].style = bold;
                    if mode == 5 { assert(doc.replace_span(last,0,ktui::styled_span("edited",bold))); }
                }
                for width in widths {
                    let area = ktui::rect(2,3,width,4);
                    var buf = ktui::buffer(area);
                    buf.render_widget(doc,area);
                    var out: u8[>..] = [];
                    doc.with_text() { text => format(out,text.text_width(),",",text.text_height(),"|"); };
                    for i in area.area() {
                        let cell = buf.content[i];
                        let p = buf.pos_of(i);
                        if cell.skip && cell.symbol.len == 0 { out.push(' '); }
                        else { out.append(buf.symbol_at(p.x,p.y)); }
                        format(out,":",cell.style.effective_modifiers(),"|");
                    }
                    print(out);
                }
            }
        }
    }
}
""" % (strings, widths)


def buffers():
    strings = ["    ", "abcd", "界  ", "a界b", "❤️ab", "x❤️ ", "界界", " XY "]
    variants = ["normal", "bg", "skip", "always", "forced2", "forced3"]
    states = [f"{text!r} {option}" for text in strings for option in variants]
    labels = [f"{a} -> {b}" for a in states for b in states]
    strings_literal = json.dumps(strings, ensure_ascii=False)
    return labels, """
use ratatui_core::{buffer::{Buffer, CellDiffOption}, layout::Rect, style::{Color, Style}};
fn main() {
    let mut states = Vec::new();
    for text in %s {
        for mode in 0..6 {
            let mut b = Buffer::empty(Rect::new(2,3,4,1));
            let style = if mode == 1 { Style::default().bg(Color::Blue) } else { Style::default() };
            b.set_string(2,3,text,style);
            let option = match mode {
                2 => CellDiffOption::Skip,
                3 => CellDiffOption::AlwaysUpdate,
                4 => CellDiffOption::ForcedWidth(2.try_into().unwrap()),
                5 => CellDiffOption::ForcedWidth(3.try_into().unwrap()),
                _ => CellDiffOption::None,
            };
            b.content[0].set_diff_option(option);
            states.push(b);
        }
    }
    for a in &states {
        for b in &states {
            for (x,y,c) in a.diff_iter(b) { print!("{x},{y}:{}|",c.symbol()); }
            println!(".");
        }
    }
}
""" % strings_literal, """
import ktui from "../..";
fn state(s: const u8[:], mode: i64) -> ktui::Buffer {
    var b = ktui::buffer(ktui::rect(2,3,4,1));
    let style = if mode == 1 { ktui::style().on(ktui::Color.Blue) } else { ktui::style() };
    b.set_string(2,3,s,style);
    let opt: ktui::CellDiffOption = match mode {
        2 => ktui::CellDiffOption.Skip,
        3 => ktui::CellDiffOption.AlwaysUpdate,
        4 => ktui::CellDiffOption.ForcedWidth { width: 2 },
        5 => ktui::CellDiffOption.ForcedWidth { width: 3 },
        _ => ktui::CellDiffOption.None,
    };
    b.content[0].set_diff_option(opt);
    return b;
}
fn main() {
    let strings: const u8[:][8] = %s;
    for s in strings {
        for i in 6 {
            let a = state(s,i);
            for t in strings {
                for j in 6 {
                    let b = state(t,j);
                    let changes = a.diff(b);
                    var out: u8[>..] = [];
                    for c in changes { format(out,c.x,",",c.y,":",c.cell.symbol,"|"); }
                    print(out,".");
                }
            }
        }
    }
}
""" % strings_literal


K_CHECK_RUNS = """
fn check_runs(a: const ktui::Buffer&, b: const ktui::Buffer&, changes: const ktui::CellUpdate[:]) {
    var last = ktui::Position { .. };
    var state = ktui::StreamState.Fresh;
    var stream = ktui::CellStream { a,b,last,state,.. };
    let plan = ktui::FramePlan { 0,b.area,ktui::Viewport.Fullscreen,false,ktui::Rect{..},
        ktui::Rect{..},ktui::Position{..},false,false };
    var expected: u8[>..] = [];
    var actual: u8[>..] = [];
    ktui::encode_ansi(expected,plan,changes);
    assert(ktui::encode_ansi_stream(actual,plan,stream) && actual == expected);
    if changes.len > 0 {
        let end = changes[changes.len-1];
        assert(last.x == end.x && last.y == end.y);
    }
}
"""


def wide_buffers():
    """Compare full glyphs, style, update order and Crossterm cursor movements."""
    cluster = "界" + "\u0301"*24
    late_vs = "👩\u200d"*5 + "❤️"
    strings = ["        ", "abcdefgh", "界界界界", "辑重重x", "a界b界cd",
               "❤️bc❤️de", "1️⃣2️⃣3️⃣4️⃣", "x❤️y❤️ab", " ❤️❤️❤️ ", "❤️❤️❤️❤️",
               "界 ❤️ab ", "👩‍💻a👋🏽bc ", "a"+cluster+"界abc", "a"+cluster+"\u0300界abc",
               late_vs+"ab"+late_vs+"cd", "a"+late_vs+"bcdef"]
    modes = ["plain","bg","underline","skip","always","forced"]
    states = [f"row={i} {mode}" for i in range(len(strings)) for mode in modes]
    labels = [f"{a} -> {b}" for a in states for b in states]
    inputs = json.dumps(strings,ensure_ascii=False)
    return labels, """
use ratatui_core::{backend::Backend,buffer::{Buffer,CellDiffOption},layout::Rect,
                   style::{Color,Modifier,Style}};
use ratatui_crossterm::CrosstermBackend;
""" + RUST_COLOR + """
fn main() {
    let mut states = Vec::new();
    for text in %s {
        for mode in 0..6 {
            let mut b = Buffer::empty(Rect::new(2,3,8,1));
            let style = match mode {
                1 => Style::default().bg(Color::Blue),
                2 => Style::default().add_modifier(Modifier::UNDERLINED),
                _ => Style::default(),
            };
            b.set_string(2,3,text,style);
            match mode {
                3 => { b.content[1].set_diff_option(CellDiffOption::Skip); }
                4 => { b.content[2].set_diff_option(CellDiffOption::AlwaysUpdate); }
                5 => { b.content[1].set_diff_option(CellDiffOption::ForcedWidth(2.try_into().unwrap())); }
                _ => {}
            }
            states.push(b);
        }
    }
    for a in &states {
        for b in &states {
            for (x,y,c) in a.diff_iter(b) {
                print!("{x},{y}:{}:{},{}|",c.symbol(),color(c.bg),c.modifier.bits());
            }
            let mut bytes = Vec::new();
            CrosstermBackend::new(&mut bytes).draw(a.diff_iter(b)).unwrap();
            print!("#");
            for seq in std::str::from_utf8(&bytes).unwrap().split("\\x1b[").skip(1) {
                let end = seq.find(|ch:char| ch.is_ascii_alphabetic()).unwrap();
                if seq.as_bytes()[end] == b'H' { print!("{}|",&seq[..end]); }
            }
            println!();
        }
    }
}
""" % inputs, """
import ktui from "../..";
""" + K_COLOR + K_CHECK_RUNS + """
fn wide_state(text: const u8[:], mode: i64) -> ktui::Buffer {
    var b = ktui::buffer(ktui::rect(2,3,8,1));
    let style = match mode {
        1 => ktui::style().on(ktui::Color.Blue),
        2 => ktui::style().underlined(),
        _ => ktui::style(),
    };
    b.set_string(2,3,text,style);
    match mode {
        3 => b.content[1].set_diff_option(ktui::CellDiffOption.Skip),
        4 => b.content[2].set_diff_option(ktui::CellDiffOption.AlwaysUpdate),
        5 => b.content[1].set_diff_option(ktui::CellDiffOption.ForcedWidth { width: 2 }),
        _ => {},
    }
    return b;
}
fn main() {
    let strings = %s;
    for s in strings {
        for i in 6 {
            let a = wide_state(s,i);
            for t in strings {
                for j in 6 {
                    let b = wide_state(t,j);
                    let changes = a.diff(b);
                    check_runs(a,b,changes);
                    var out: u8[>..] = [];
                    for c in changes {
                        format(out,c.x,",",c.y,":",c.cell.symbol);
                        for part in c.tail { out.append(part.symbol); }
                        format(out,":",color(c.cell.style.bg),",",c.cell.style.effective_modifiers(),"|");
                    }
                    var ansi: u8[>..] = [];
                    ktui::flush_updates(ansi,changes);
                    out.push('#');
                    for byte,k in ansi {
                        if byte != 27 { continue; }
                        var end = k+2;
                        while end < ansi.len && (ansi[end] == ';' || (ansi[end] >= '0' && ansi[end] <= '9')) { end++; }
                        if end < ansi.len && ansi[end] == 'H' { out.append(ansi[k+2..end]); out.push('|'); }
                    }
                    print(out);
                }
            }
        }
    }
}
""" % inputs


def ascii_buffers():
    """Check transitions into and out of aligned runs at nonzero origins."""
    rows = ["        ", "01234567", "~123456!", "0123AB67", "0123456!",
            "a界bcdef", "abc界def", "abcdef界", "abc❤️def", "abc界"+"\u0301"*24+"def"]
    modes = ["plain", "fg", "bg", "bold", "skip", "always", "forced", "reverse"]
    states = [f"{row!r} {mode}" for row in rows for mode in modes]
    labels = [f"{a} -> {b}" for a in states for b in states]
    inputs = json.dumps(rows,ensure_ascii=False)
    return labels, """
use ratatui_core::{buffer::{Buffer,CellDiffOption},layout::Rect,style::{Color,Modifier,Style}};
""" + RUST_COLOR + """
fn main() {
    let mut states = Vec::new();
    for text in %s {
        for mode in 0..8 {
            let mut b = Buffer::empty(Rect::new(7,9,8,2));
            b.set_string(7,9,text,Style::default());
            b.set_string(7,10,"abcdefgh",Style::default());
            let style = match mode {
                1 => Style::default().fg(Color::Indexed(29)),
                2 => Style::default().bg(Color::Blue),
                3 => Style::default().add_modifier(Modifier::BOLD),
                7 => Style::default().add_modifier(Modifier::REVERSED),
                _ => Style::default(),
            };
            for i in [0,7,8,15] { b.content[i].set_style(style); }
            match mode {
                4 => { b.content[2].set_diff_option(CellDiffOption::Skip); }
                5 => { b.content[8].set_diff_option(CellDiffOption::AlwaysUpdate); }
                6 => { b.content[9].set_diff_option(CellDiffOption::ForcedWidth(3.try_into().unwrap())); }
                _ => {}
            }
            states.push(b);
        }
    }
    for a in &states {
        for b in &states {
            for (x,y,c) in a.diff_iter(b) {
                print!("{x},{y}:{}:{},{},{}|",c.symbol(),color(c.fg),color(c.bg),c.modifier.bits());
            }
            println!(".");
        }
    }
}
""" % inputs, """
import ktui from "../..";
""" + K_COLOR + K_CHECK_RUNS + """
fn state(text: const u8[:], mode: i64) -> ktui::Buffer {
    var b = ktui::buffer(ktui::rect(7,9,8,2));
    b.set_string(7,9,text,ktui::style());
    b.set_string(7,10,"abcdefgh",ktui::style());
    let style = match mode {
        1 => ktui::styled(ktui::Color.Indexed { index: 29 }),
        2 => ktui::style().on(ktui::Color.Blue),
        3 => ktui::style().bold(),
        7 => ktui::add_modifier(ktui::style(),ktui::REVERSED),
        _ => ktui::style(),
    };
    for i in [0,7,8,15] { b.content[i].style = style; }
    match mode {
        4 => b.content[2].set_diff_option(ktui::CellDiffOption.Skip),
        5 => b.content[8].set_diff_option(ktui::CellDiffOption.AlwaysUpdate),
        6 => b.content[9].set_diff_option(ktui::CellDiffOption.ForcedWidth { width: 3 }),
        _ => {},
    }
    return b;
}
fn main() {
    let rows = %s;
    for from in rows {
        for i in 8 {
            let a = state(from,i);
            for to in rows {
                for j in 8 {
                    let b = state(to,j);
                    check_runs(a,b,a.diff(b));
                    var out: u8[>..] = [];
                    a.each_diff(b) { c =>
                        format(out,c.x,",",c.y,":",c.cell.symbol);
                        for part in c.tail { out.append(part.symbol); }
                        let s = c.cell.style;
                        format(out,":",color(s.fg),",",color(s.bg),",",s.effective_modifiers(),"|");
                    };
                    print(out,".");
                }
            }
        }
    }
}
""" % inputs


def canvas_circles():
    centers = [(0.,0.),(2.,2.),(1.25,1.75),(-1.,3.),(4.1,0.2),(2.,6.),(-10000.,2.)]
    radii = [0.,0.0000001,0.25,0.5,1.,1.25,2.,-2.,3.5,5.,10000.,1.0e10]
    sizes = [(1,1),(1,7),(8,1),(2,3),(5,5),(8,8),(10,5),(15,9),(24,13)]
    markers = ("Dot","HalfBlock","Braille","Quadrant","Sextant","Octant","Block")
    labels = [f"circle {marker} {w}x{h} {p} radius={r}" for marker in markers for w,h in sizes
              for p in centers for r in radii]
    return labels, """
use ratatui_core::{buffer::Buffer,layout::Rect,style::Color,symbols::Marker,widgets::Widget};
use ratatui_widgets::canvas::{Canvas,Circle};
""" + RUST_COLOR + """
fn main(){
    for marker in [%s] { for (w,h) in %s { for (x,y) in %s { for radius in %s {
        let a=Rect::new(2,3,w,h);
        let mut b=Buffer::empty(a);
        Canvas::default().x_bounds([0.,4.]).y_bounds([0.,4.]).marker(marker)
            .paint(|ctx|ctx.draw(&Circle::new(x,y,radius,Color::Cyan))).render(a,&mut b);
        for c in b.content {print!("{}:{},{}|",c.symbol(),color(c.fg),color(c.bg));}
        println!();
    }}}}
}
""" % (",".join("Marker::"+m for m in markers),sizes,centers,radii), """
import ktui from "../..";
""" + K_COLOR + """
fn main(){
    let centers=[%s];
    for marker in [%s] { for size in %s { for p in centers { for radius in %s {
        let a=ktui::rect(2,3,size[0],size[1]);
        var b=ktui::buffer(a);
        ktui::render_canvas(b,a,ktui::canvas(0.0,4.0,0.0,4.0).with_canvas_marker(marker)) { ctx =>
            ctx.draw_circle(p,radius,ktui::styled(ktui::Color.Cyan));
        };
        var out: u8[>..]=[];
        for i in a.area() {
            let c=b.content[i];
            format(out,c.symbol,":",color(c.style.fg),",",color(c.style.bg),"|");
        }
        print(out);
    }}}}
}
""" % (",".join(f"ktui::DataPoint {{ {x}, {y} }}" for x,y in centers),
       ",".join("ktui::Marker."+m for m in markers),json.dumps(sizes),radii)


def canvas_fills():
    # Include reversed, vertical, degenerate and partially clipped segments.
    points = [(0.,0.), (0.,4.), (1.,4.), (1.,2.), (3.,0.), (4.,4.), (-2.,1.), (6.,-2.)]
    sizes = [(1,1),(2,7),(6,3),(9,12)]
    markers = ("Dot","Block","HalfBlock","Braille","Quadrant","Sextant","Octant")
    bases = [-1.,2.,5.]
    labels = [f"{marker} {w}x{h} {p}->{q} baseline={base}" for marker in markers
              for w,h in sizes for p in points for q in points for base in bases]
    rust = """
use ratatui_core::{buffer::Buffer,layout::Rect,style::Color,symbols::Marker,widgets::Widget};
use ratatui_widgets::canvas::{Canvas,FilledLine,Line};
""" + RUST_COLOR + """
fn main(){
    let points=%s;
    for marker in [%s] { for (w,h) in %s { for (x1,y1) in points { for (x2,y2) in points { for base in %s {
        let a=Rect::new(2,3,w,h);
        let mut b=Buffer::empty(a);
        Canvas::default().x_bounds([0.,4.]).y_bounds([0.,4.]).marker(marker)
            .paint(|ctx|{
                ctx.draw(&Line::new(0.,0.,4.,4.,Color::Red));
                ctx.draw(&FilledLine::new(x1,y1,x2,y2,base,Color::Cyan));
            }).render(a,&mut b);
        for c in b.content {print!("{}:{},{}|",c.symbol(),color(c.fg),color(c.bg));}
        println!();
    }}}}}
}
""" % (points, ",".join("Marker::"+m for m in markers), sizes, bases)
    k = """
import ktui from "../..";
""" + K_COLOR + """
fn main(){
    let points=[%s];
    for marker in [%s] { for size in %s { for p in points { for q in points { for base in %s {
        let a=ktui::rect(2,3,size[0],size[1]);
        var b=ktui::buffer(a);
        ktui::render_canvas(b,a,ktui::canvas(0.0,4.0,0.0,4.0).with_canvas_marker(marker)) { ctx =>
            ctx.draw_line(ktui::DataPoint {0.0,0.0},ktui::DataPoint {4.0,4.0},ktui::styled(ktui::Color.Red));
            ctx.draw_filled_line(p,q,base,ktui::styled(ktui::Color.Cyan));
        };
        var out: u8[>..]=[];
        for i in a.area() {
            let c=b.content[i];
            format(out,c.symbol,":",color(c.style.fg),",",color(c.style.bg),"|");
        }
        print(out);
    }}}}}
}
""" % (",".join(f"ktui::DataPoint {{ {x}, {y} }}" for x,y in points),
       ",".join("ktui::Marker."+m for m in markers), json.dumps(sizes), bases)
    return labels,rust,k


def canvas_segments():
    points = [(-3.,-2.),(-2.,3.),(-1.,8.),(0.,0.),(0.,4.),(1.,2.),(2.,1.),
              (2.,2.),(3.,5.),(4.,4.),(5.,-2.),(6.,2.),(7.,8.)]
    sizes = [(1,1),(2,3),(5,4),(8,8),(10,5),(15,9)]
    markers = ("Dot","HalfBlock","Braille","Sextant","Block")
    labels = [f"{marker} {w}x{h} {p}->{q}" for marker in markers for w,h in sizes
              for p in points for q in points]
    return labels, """
use ratatui_core::{buffer::Buffer,layout::Rect,style::Color,symbols::Marker,widgets::Widget};
use ratatui_widgets::canvas::{Canvas,Line};
""" + RUST_COLOR + """
fn main(){
    let points=%s;
    for marker in [%s] { for (w,h) in %s { for (x1,y1) in points { for (x2,y2) in points {
        let a=Rect::new(2,3,w,h);
        let mut b=Buffer::empty(a);
        Canvas::default().x_bounds([0.,4.]).y_bounds([0.,4.]).marker(marker)
            .paint(|ctx|ctx.draw(&Line::new(x1,y1,x2,y2,Color::Cyan))).render(a,&mut b);
        for c in b.content {print!("{}:{},{}|",c.symbol(),color(c.fg),color(c.bg));}
        println!();
    }}}}
}
""" % (points, ",".join("Marker::"+m for m in markers),sizes), """
import ktui from "../..";
""" + K_COLOR + """
fn main(){
    let points=[%s];
    for marker in [%s] { for size in %s { for p in points { for q in points {
        let a=ktui::rect(2,3,size[0],size[1]);
        var b=ktui::buffer(a);
        ktui::render_canvas(b,a,ktui::canvas(0.0,4.0,0.0,4.0).with_canvas_marker(marker)) { ctx =>
            ctx.draw_line(p,q,ktui::styled(ktui::Color.Cyan));
        };
        var out: u8[>..]=[];
        for i in a.area() {
            let c=b.content[i];
            format(out,c.symbol,":",color(c.style.fg),",",color(c.style.bg),"|");
        }
        print(out);
    }}}}
}
""" % (",".join(f"ktui::DataPoint {{ {x}, {y} }}" for x,y in points),
       ",".join("ktui::Marker."+m for m in markers),json.dumps(sizes))


def chart_overlays():
    cases = []
    for anchor in ("TopLeft", "Right", "Bottom"):
        rust = f"""
            use ratatui_core::{{text::Line,style::Style}};
            buf.set_style(area,Style::new().fg(Color::Red).bg(Color::Yellow));
            let ds = chart::Dataset::default().name(Line::styled("CPU",Color::Green))
                .data(&[(0.,4.),(4.,0.)]).style(Color::Cyan);
            let c = chart::Chart::new(vec![ds]).legend_position(Some(chart::LegendPosition::{anchor}))
                .hidden_legend_constraints((Constraint::Percentage(100),Constraint::Percentage(100)))
                .x_axis(chart::Axis::default().bounds([0.,4.]).title("time"))
                .y_axis(chart::Axis::default().bounds([0.,4.]).title("load"));
            Widget::render(c,area,&mut buf);"""
        k = f"""
            t.current.set_style(area,ktui::styled(ktui::Color.Red).on(ktui::Color.Yellow));
            let points = [ktui::DataPoint {{0.0,4.0}},ktui::DataPoint {{4.0,0.0}}];
            let name = ktui::styled_line("CPU",ktui::styled(ktui::Color.Green));
            let ds = [ktui::scatter_dataset(points,ktui::styled(ktui::Color.Cyan)).named_dataset(name)];
            let c = ktui::chart(ds).with_legend_position(ktui::LegendPosition.{anchor})
                .with_hidden_legend_constraints(ktui::percentage(100),ktui::percentage(100))
                .with_axes(ktui::axis(0.0,4.0).with_axis_title(ktui::raw_line("time")),
                           ktui::axis(0.0,4.0).with_axis_title(ktui::raw_line("load")));
            frame.render_widget(c,area);"""
        cases.append((f"ChartProbe overlay {anchor}",rust,k))
    for pos in ("0.0", "0.5", "0.75", "1.0"):
        rust = f"""
            use ratatui_core::{{text::{{Line,Span}},style::Style}};
            buf.set_style(area,Style::new().fg(Color::Red).bg(Color::Yellow));
            let c=canvas::Canvas::default().x_bounds([0.,1.]).y_bounds([0.,1.]).paint(|ctx|{{
                ctx.print({pos},0.5,Line::from(vec![Span::styled("界",Color::Blue),Span::styled("x",Color::Cyan)]));
                ctx.draw(&canvas::Points {{ coords:&[(1.,0.)],color:Color::Green }});
            }});
            Widget::render(c,area,&mut buf);"""
        k = f"""
            t.current.set_style(area,ktui::styled(ktui::Color.Red).on(ktui::Color.Yellow));
            ktui::render_canvas(t.current,area,ktui::canvas(0.0,1.0,0.0,1.0)) {{ ctx =>
                let parts = [ktui::styled_span("界",ktui::styled(ktui::Color.Blue)),ktui::styled_span("x",ktui::styled(ktui::Color.Cyan))];
                ctx.draw_label({pos},0.5,ktui::spanned_line(parts));
                ctx.draw_point(1.0,0.0,ktui::styled(ktui::Color.Green));
            }};"""
        cases.append((f"ChartProbe label {pos}",rust,k))
    return widget_rows(cases, [(w,h) for w in (1,2,3,4,5,6,8,12,18,24) for h in (1,2,3,4,5,6,8,10)])


def chart_edges():
    sizes = [(w, h) for w in (1, 2, 3, 4, 5, 7, 10, 13, 19, 27) for h in (1, 2, 3, 4, 5, 7, 10, 15)]
    cases = []
    for pos in ("Top","TopLeft","TopRight","Left","Right","Bottom","BottomLeft","BottomRight"):
        for align in ("Left", "Center", "Right"):
            rust = f"""
                let series = vec![
                    chart::Dataset::default().name("cpu").data(&[(0.,4.),(4.,0.)])
                        .graph_type(chart::GraphType::Line).style(ratatui_core::style::Style::new()
                        .fg(Color::Cyan).bg(Color::Red).add_modifier(ratatui_core::style::Modifier::BOLD)),
                    chart::Dataset::default().name("").data(&[(1.,3.)]).style(Color::Yellow),
                    chart::Dataset::default().name("memory").data(&[(2.,1.)]).style(Color::Blue)];
                let x = chart::Axis::default().bounds([0.,4.]).labels(["zero","1","two","3","end"])
                    .labels_alignment(ratatui_core::layout::Alignment::{align}).title("time");
                let y = chart::Axis::default().bounds([0.,4.]).labels(["min","2","max"])
                    .labels_alignment(ratatui_core::layout::Alignment::{align}).title("load");
                let c = chart::Chart::new(series).x_axis(x).y_axis(y)
                    .legend_position(Some(chart::LegendPosition::{pos}))
                    .hidden_legend_constraints((Constraint::Percentage(100),Constraint::Percentage(100)));
                Widget::render(c,area,&mut buf);"""
            k = f"""
                let pts = [ktui::DataPoint {{0.0,4.0}},ktui::DataPoint {{4.0,0.0}}];
                let mid = [ktui::DataPoint {{1.0,3.0}},ktui::DataPoint {{2.0,1.0}}];
                let series = [ktui::line_dataset(pts,ktui::styled(ktui::Color.Cyan).on(ktui::Color.Red).bold()).named_dataset("cpu"),
                    ktui::scatter_dataset(mid[..1],ktui::styled(ktui::Color.Yellow)).named_dataset(""),
                    ktui::scatter_dataset(mid[1..],ktui::styled(ktui::Color.Blue)).named_dataset("memory")];
                let xl = [ktui::raw_line("zero"),ktui::raw_line("1"),ktui::raw_line("two"),ktui::raw_line("3"),ktui::raw_line("end")];
                let yl = [ktui::raw_line("min"),ktui::raw_line("2"),ktui::raw_line("max")];
                let x = ktui::axis(0.0,4.0).with_axis_labels(xl).with_labels_alignment(ktui::Alignment.{align}).with_axis_title(ktui::raw_line("time"));
                let y = ktui::axis(0.0,4.0).with_axis_labels(yl).with_labels_alignment(ktui::Alignment.{align}).with_axis_title(ktui::raw_line("load"));
                let c = ktui::chart(series).with_axes(x,y).with_legend_position(ktui::LegendPosition.{pos})
                    .with_hidden_legend_constraints(ktui::percentage(100),ktui::percentage(100));
                frame.render_widget(c,area);"""
            cases.append((f"ChartProbe {pos}/{align}",rust,k))
    return widget_rows(cases, sizes)


def bar_edges():
    sizes = [(w, h) for w in (1, 2, 4, 7, 12, 21) for h in (1, 2, 3, 5, 8)]
    cases = []
    for direction in ("Vertical", "Horizontal"):
        for width in (1, 2, 4):
            for maximum in (0, 4, 17):
                rust = f"""let bars = [
                    barchart::Bar::new(2).label("long").text_value("界x").style(Color::Green),
                    barchart::Bar::new(4).label("").text_value(""),
                    barchart::Bar::new(1)];
                    let chart = barchart::BarChart::default().data(barchart::BarGroup::default().bars(&bars))
                        .direction(ratatui_core::layout::Direction::{direction}).bar_width({width}).max({maximum})
                        .bar_style(Color::Blue).value_style(Color::Yellow).label_style(Color::Red);
                    Widget::render(chart,area,&mut buf);"""
                k = f"""var bars = [ktui::bar(2,"long").with_text_value("界x"),
                        ktui::bar(4,"").with_text_value(""),ktui::bar(1)];
                    bars[0].style=ktui::styled(ktui::Color.Green);
                    var chart=ktui::bar_chart(bars).with_barchart_direction(ktui::Direction.{direction}).with_max({maximum});
                    chart.bar_width={width};
                    chart.bar_style=ktui::styled(ktui::Color.Blue);
                    chart.value_style=ktui::styled(ktui::Color.Yellow);
                    chart.label_style=ktui::styled(ktui::Color.Red);
                    frame.render_widget(chart,area);"""
                cases.append((f"BarProbe {direction} {width}/{maximum}", rust, k))
    return widget_rows(cases, sizes)


def indicator_edges():
    sizes = [(w, h) for w in range(1, 19) for h in (1, 2, 4)]
    cases = []
    for selected in (-1, 0, 1, 2):
        sel = "None" if selected < 0 else str(selected)
        for padded in (False, True):
            rust = f'tabs::Tabs::new(["A","界界","C"]).select({sel}).style(ratatui_core::style::Style::new().bg(Color::Yellow))'
            k = f'ktui::tabs([ktui::raw_line("A"),ktui::raw_line("界界"),ktui::raw_line("C")]).select_tab({selected}).with_tabs_style(ktui::style().on(ktui::Color.Yellow))'
            if padded:
                rust += ('.padding(ratatui_core::text::Line::styled("[",Color::Red),ratatui_core::text::Line::styled("]",Color::Blue))'
                         '.divider(ratatui_core::text::Span::styled("/",Color::Green)).block(block::Block::bordered())')
                k += ('.with_tabs_padding(ktui::styled_line("[",ktui::styled(ktui::Color.Red)),ktui::styled_line("]",ktui::styled(ktui::Color.Blue)))'
                      '.with_tabs_divider(ktui::styled_span("/",ktui::styled(ktui::Color.Green))).with_tabs_block(ktui::bordered())')
            else:
                rust += '.padding("","")'
                k += '.with_tabs_padding("","")'
            cases.append((f"Tabs{selected}/{padded}", rust, k))
    for ratio in (0.0, 0.005, 0.125, 0.375, 0.505, 0.625, 0.999, 1.0):
        cases.append((f"LineGauge{ratio}",
                      f'gauge::LineGauge::default().ratio({ratio}).style(ratatui_core::style::Style::new().bg(Color::Yellow)).filled_style(Color::Red).unfilled_style(Color::Blue)',
                      f'ktui::LineGauge {{ ratio: {ratio}, style: ktui::style().on(ktui::Color.Yellow), filled_style: ktui::styled(ktui::Color.Red), unfilled_style: ktui::styled(ktui::Color.Blue), .. }}'))
    for direction in ("LeftToRight", "RightToLeft"):
        for marker in ("Bar", "Quadrant", "Braille"):
            cases.append((f"Sparkline{direction}/{marker}",
                          f'sparkline::Sparkline::default().data([2u64,1,8]).marker(ratatui_core::symbols::Marker::{marker}).direction(sparkline::RenderDirection::{direction}).style(Color::Green)',
                          f'ktui::sparkline([2,1,8]).with_marker(ktui::Marker.{marker}).with_sparkline_direction(ktui::RenderDirection.{direction}).with_sparkline_style(ktui::styled(ktui::Color.Green))'))
    return widget_rows(cases, sizes)


def block_titles(*, direct=False):
    areas = [(3,4,0,0),(3,4,1,1),(3,4,2,1),(3,4,3,2),(3,4,6,3),(3,4,11,4),
             (3,4,19,5),(65530,65530,5,4),(65535,65535,0,0)]
    labels = [f"{mask} {side} {align} {mode} {area}" for mask in range(16)
              for side in ("Top","Bottom") for align in ("Left","Center","Right")
              for mode in ("absent","default","fixed","ordered","padded") for area in areas]
    rects = ",".join("Rect::new(%d,%d,%d,%d)" % a for a in areas)
    origin = "" if direct else "let area = if area.x == 65530 { Rect::new(0,0,area.width,area.height) } else { area };"
    return labels, r"""
use ratatui_core::{buffer::Buffer,layout::{Rect,Alignment},text::Line,style::Stylize,widgets::Widget};
use ratatui_widgets::{block::{Block,BlockExt,Padding,TitlePosition},borders::Borders};
fn main() {
    for mask in 0..16 {
        let mut borders = Borders::NONE;
        for (i,b) in [Borders::LEFT,Borders::RIGHT,Borders::TOP,Borders::BOTTOM].into_iter().enumerate() {
            if mask & (1<<i) != 0 { borders |= b; }
        }
        for side in [TitlePosition::Top,TitlePosition::Bottom] {
            for align in [Alignment::Left,Alignment::Center,Alignment::Right] {
                for mode in 0..5 {
                    let base = Block::new().borders(borders);
                    let block = match mode {
                        0 => None,
                        1 => Some(base.title("abc")),
                        2 => Some(base.title("abc").title_top("T").title_bottom("status")),
                        3 => Some(base.title_bottom("L").title("abc").title_top("T").title("界")
                                     .title_bottom(Line::from("end").right_aligned().bold())),
                        _ => Some(base.title("").padding(Padding::new(65535,2,1,65535))),
                    }.map(|b| b.title_position(side).title_alignment(align));
                    for area in [%s] {
                        let r = block.inner_if_some(area);
                        // Check geometry at the original origin. At the u16 edge the
                        // upstream buffer can panic. See tests/block_edges.py.
                        %s
                        let mut buf = Buffer::empty(area);
                        if let Some(b) = block.as_ref() { b.render(area,&mut buf); }
                        print!("{},{},{},{}|",r.x,r.y,r.width,r.height);
                        for c in &buf.content { print!("{}:{}|",c.symbol(),c.modifier.bits()); }
                        println!();
                    }
                }
            }
        }
    }
}
""" % (rects, origin), r"""
import ktui from "../..";
fn main() {
    let areas = [%s];
    let mixed = [ktui::block_title(ktui::raw_line("L"),ktui::TitlePosition.Bottom),
        ktui::block_title(ktui::raw_line("abc")),
        ktui::block_title(ktui::raw_line("T"),ktui::TitlePosition.Top),
        ktui::block_title(ktui::raw_line("界")),
        ktui::block_title(ktui::styled_line("end",ktui::style().bold()).aligned_line(ktui::Alignment.Right),
            ktui::TitlePosition.Bottom)];
    for mask in 16 {
        for side in [ktui::TitlePosition.Top,ktui::TitlePosition.Bottom] {
            for align in [ktui::Alignment.Left,ktui::Alignment.Center,ktui::Alignment.Right] {
                for mode in 5 {
                    let base = ktui::new_block().with_borders(mask as u8);
                    var b = base;
                    if mode == 1 { b = base.with_title(ktui::raw_line("abc")); }
                    if mode == 2 { b = base.with_title(ktui::raw_line("abc"))
                        .with_top_title(ktui::raw_line("T")).with_bottom_title(ktui::raw_line("status")); }
                    if mode == 3 { b = base.with_positioned_titles(mixed); }
                    if mode == 4 { b = base.with_title(ktui::raw_line("")).with_padding(ktui::Padding { 65535,2,1,65535 }); }
                    b = b.with_title_position(side).with_title_alignment(align);
                    var p = ktui::paragraph("").with_paragraph_block(b);
                    p.has_block = mode != 0;
                    for area in areas {
                        let r = p.inner_if_some(area);
                        var buf = ktui::buffer(area);
                        assert(ktui::render_container(buf,area,p) == r);
                        if area.x == 65530 {
                            let local = ktui::rect(0,0,area.width,area.height);
                            var translated = ktui::buffer(local);
                            ktui::render_container(translated,local,p);
                            assert(buf.render_to_string() == translated.render_to_string());
                        }
                        var out: u8[>..] = [];
                        format(out,r.x,",",r.y,",",r.width,",",r.height,"|");
                        for c,i in buf.content {
                            let pos = buf.pos_of(i);
                            if c.skip && c.symbol.len == 0 { out.push(' '); }
                            else { out.append(buf.symbol_at(pos.x,pos.y)); }
                            format(out,":",c.style.effective_modifiers(),"|");
                        }
                        print(out);
                    }
                }
            }
        }
    }
}
""" % rects.replace("Rect::new","ktui::rect")


def border_edges():
    rust = """
use ratatui_core::{terminal::Terminal,backend::TestBackend,style::{Color,Stylize},
    symbols::{border,merge::MergeStrategy}};
use ratatui_widgets::{block::Block,borders::Borders};
"""
    draw = """
        let styles = [border::PLAIN,border::QUADRANT_OUTSIDE,border::QUADRANT_INSIDE];
        let modes = [MergeStrategy::Replace,MergeStrategy::Exact,MergeStrategy::Fuzzy];
        let sides = [Borders::LEFT,Borders::RIGHT,Borders::TOP,Borders::BOTTOM];
        let mut mask = Borders::NONE;
        for (index,side) in sides.into_iter().enumerate() {
            if state & (1 << index) != 0 { mask |= side; }
        }
        let panel = Block::new().borders(mask).border_set(styles[app/3])
            .merge_borders(modes[app%3]).cyan();
        let rendered = term.draw(|f|f.render_widget(panel,f.area())).unwrap();"""
    view = """
        let styles = [ktui::BorderType.Plain,ktui::BorderType.QuadrantOutside,ktui::BorderType.QuadrantInside];
        let modes = [ktui::MergeStrategy.Replace,ktui::MergeStrategy.Exact,ktui::MergeStrategy.Fuzzy];
        let panel = ktui::new_block().with_borders(state[1] as u8).with_border_type(styles[state[0]/3])
            .with_border_merging(modes[state[0]%3]).with_block_style(ktui::styled(ktui::Color.Cyan));
        let ok = t.draw() { f => f.render_widget(panel); };
        assert(ok);"""
    return compare_frames("border_edges",[(i,m) for i in range(9) for m in range(16)],
                          rust,draw,'import ktui from "../..";\n',view,
                          sizes=[(1,1),(1,2),(2,1),(1,4),(4,1),(2,2),(3,4)])


def widgets():
    """Check the full rendered cell grid including visible modifiers and colors."""
    cases = [
        ("Block", 'block::Block::bordered().title("Hi")',
         'ktui::bordered().with_title(ktui::raw_line("Hi"))'),
        ("Clear", "clear::Clear", "ktui::Clear {}"),
        ("Fill", 'fill::Fill::new(".")', 'ktui::Fill { symbol: ".", .. }'),
        ("Paragraph", 'paragraph::Paragraph::new("one two three").wrap(paragraph::Wrap { trim:true })',
         'ktui::paragraph("one two three").with_wrap(true)'),
        ("List", 'list::List::new(["one","two","three"])',
         'ktui::list([ktui::list_item("one"),ktui::list_item("two"),ktui::list_item("three")])'),
        ("Table", 'table::Table::new([table::Row::new(["a","b"]),table::Row::new(["c","d"])],[Constraint::Length(2),Constraint::Fill(1)])',
         'ktui::table([ktui::text_row([ktui::raw_text("a"),ktui::raw_text("b")]),ktui::text_row([ktui::raw_text("c"),ktui::raw_text("d")])],[ktui::length(2),ktui::fill()])'),
        ("Tabs", 'tabs::Tabs::new(["A","B"]).select(1)',
         'ktui::tabs([ktui::raw_line("A"),ktui::raw_line("B")]).select_tab(1)'),
        ("Gauge", "gauge::Gauge::default().ratio(0.39)", "ktui::new_gauge(0.39)"),
        ("StyledGauge", 'gauge::Gauge::default().ratio(0.61).gauge_style(ratatui_core::style::Style::new().fg(Color::Blue).bg(Color::Yellow)).label(ratatui_core::text::Span::styled("Load",Color::Red))',
         'ktui::new_gauge(0.61).with_gauge_style(ktui::styled(ktui::Color.Blue).on(ktui::Color.Yellow)).with_label(ktui::styled_span("Load",ktui::styled(ktui::Color.Red)))'),
        ("LineGauge", "gauge::LineGauge::default().ratio(0.39)", "ktui::line_gauge(0.39)"),
        ("Sparkline", "sparkline::Sparkline::default().data([1u64,3,5,2])",
         "ktui::sparkline([1,3,5,2])"),
        ("BarChart", 'barchart::BarChart::default().data(&[("a",2u64),("b",5u64)])',
         'ktui::bar_chart([ktui::bar(2,"a"),ktui::bar(5,"b")])'),
        ("Scrollbar", "scrollbar::Scrollbar::new(scrollbar::ScrollbarOrientation::VerticalRight)",
         "ktui::Scrollbar { .. }"),
        ("TinyLogo", "logo::RatatuiLogo::tiny()", "ktui::RatatuiLogo { .. }"),
        ("SmallLogo", "logo::RatatuiLogo::small()", "ktui::RatatuiLogo { size: ktui::LogoSize.Small }"),
        ("Mascot", "mascot::RatatuiMascot::new()", "ktui::RatatuiMascot { .. }"),
        ("RedEye", "mascot::RatatuiMascot::new().set_eye(mascot::MascotEyeColor::Red)",
         "ktui::RatatuiMascot { eye: ktui::MascotEyeColor.Red }"),
    ]
    cases.append(("StyledTitles",
        'block::Block::bordered().border_style(ratatui_core::style::Style::default().fg(Color::Red).add_modifier(ratatui_core::style::Modifier::BOLD)).title_style(ratatui_core::style::Style::default().fg(Color::Green)).title("Hi").title("There")',
        'ktui::bordered().with_border_style(ktui::styled(ktui::Color.Red).bold()).with_title_style(ktui::styled(ktui::Color.Green)).with_titles([ktui::raw_line("Hi"),ktui::raw_line("There")])'))
    for align in ("Left","Center","Right"):
        cases.append(("Clipped"+align,
            'ratatui_core::text::Line::from("123456789").alignment(ratatui_core::layout::Alignment::'+align+')',
            'ktui::raw_line("123456789").aligned_line(ktui::Alignment.'+align+')'))
    for kind, rw, kw in cases[4:6]:
        style = "ratatui_core::style::Style::default().fg(Color::Red)"
        if kind == "List":
            rw += f'.highlight_symbol(">").highlight_style({style})'
            kw += '.with_highlight(">",ktui::styled(ktui::Color.Red))'
        else:
            rw += f'.highlight_symbol(">").row_highlight_style({style})'
            kw += '.with_table_highlight(">",ktui::styled(ktui::Color.Red))'
        cases.append((kind + "Navigation", rw, kw))
    scrolls = [(10,3,0), (2**64-1,2**64-2,2**64-1), (2**64-1,2**63,1), (12,7,5), (4,3,12)]
    for j in range(1,len(scrolls)):
        cases.append((f"Scrollbar{j}", "scrollbar::Scrollbar::new(scrollbar::ScrollbarOrientation::HorizontalBottom)",
                      "ktui::Scrollbar { orientation: ktui::ScrollbarOrientation.HorizontalBottom, .. }"))
    for r_opts, k_opts in [
            (".begin_symbol(None)", "show_begin: false"),
            (".end_symbol(None).track_symbol(None)", "show_end: false, show_track: false"),
            (".begin_symbol(None).end_symbol(None)", "arrows: false")]:
        cases.append((f"Scrollbar{len(scrolls)}", "scrollbar::Scrollbar::new(scrollbar::ScrollbarOrientation::VerticalLeft)" + r_opts,
                      "ktui::Scrollbar { orientation: ktui::ScrollbarOrientation.VerticalLeft, " + k_opts + ", .. }"))
        scrolls.append((50, 7, 5))
    points = [(0.0,0.0),(1.0,3.0),(3.0,1.0),(4.0,4.0)]
    data = "[" + ",".join(f"ktui::DataPoint {{ {x}, {y} }}" for x, y in points) + "]"
    def chart_pair(graph, marker):
        rm = "Custom('*')" if marker == "Custom" else marker
        km = "Custom { code: 42 }" if marker == "Custom" else marker
        rw = (f"chart::Chart::new(vec![chart::Dataset::default().data(&{points})"
              f".graph_type(chart::GraphType::{graph}).marker(ratatui_core::symbols::Marker::{rm})"
              ".style(Color::Cyan).fill_to_y(1.0)]).x_axis(chart::Axis::default().bounds([0.,4.]))"
              ".y_axis(chart::Axis::default().bounds([0.,4.]))")
        kw = (f"ktui::chart([ktui::{graph.lower()}_dataset({data},ktui::styled(ktui::Color.Cyan))"
              f".with_marker(ktui::Marker.{km}).with_fill_to_y(1.0)])"
              ".with_axes(ktui::axis(0.0,4.0),ktui::axis(0.0,4.0))")
        return rw, kw

    for graph in ("Scatter","Line","Bar","Area"):
        for marker in ("Dot","Block","Bar","HalfBlock","Braille","Quadrant","Sextant","Octant","Custom"):
            cases.append((graph + marker, *chart_pair(graph, marker)))
    for pos in ("Top","TopLeft","TopRight","Left","Right","Bottom","BottomLeft","BottomRight"):
        rw, kw = chart_pair("Line","Dot")
        rw = rw.replace(".data(", '.name("CPU").data(') + f".legend_position(Some(chart::LegendPosition::{pos}))"
        kw = kw.replace(".with_marker(", '.named_dataset("CPU").with_marker(') + f".with_legend_position(ktui::LegendPosition.{pos})"
        cases.append(("Legend" + pos, rw, kw))
    for align in ("Left","Center","Right"):
        rw, kw = chart_pair("Line","Dot")
        for axis in ("x","y"):
            ra = (f'.labels(["0","2","4"]).title("{axis}")'
                  f'.labels_alignment(ratatui_core::layout::Alignment::{align}).style(Color::Red)')
            ka = (f'.with_axis_labels([ktui::raw_line("0"),ktui::raw_line("2"),ktui::raw_line("4")])'
                  f'.with_axis_title(ktui::raw_line("{axis}")).with_labels_alignment(ktui::Alignment.{align})'
                  '.with_axis_style(ktui::styled(ktui::Color.Red))')
            rw = rw.replace('.bounds([0.,4.]))', '.bounds([0.,4.])' + ra + ')', 1)
            kw = kw.replace('ktui::axis(0.0,4.0)', f'ktui::axis(0.0,4.0){ka}', 1) if axis == "x" else kw[:-1] + ka + ")"
        cases.append(("Axes" + align, rw, kw))
    cases.append(("Layers",
        """canvas::Canvas::default().x_bounds([0.,1.]).y_bounds([0.,1.]).paint(|ctx|{
            ctx.print(0.6,0.6,"X");
            ctx.draw(&canvas::Points { coords:&[(0.,1.),(1.,0.)],color:Color::Red });
            ctx.layer();
            ctx.draw(&canvas::Points { coords:&[(0.,0.)],color:Color::Cyan });
            ctx.marker(ratatui_core::symbols::Marker::Block);
            ctx.draw(&canvas::Points { coords:&[(0.6,0.6)], color:Color::Green });
        })""",
        """ktui::render_canvas(t.current,area,ktui::canvas(0.0,1.0,0.0,1.0)) { ctx =>
            ctx.draw_label(0.6,0.6,ktui::raw_line("X"));
            ctx.draw_point(0.0,1.0,ktui::styled(ktui::Color.Red));
            ctx.draw_point(1.0,0.0,ktui::styled(ktui::Color.Red));
            ctx.layer();
            ctx.draw_point(0.0,0.0,ktui::styled(ktui::Color.Cyan));
            ctx.set_marker(ktui::Marker.Block);
            let point = ktui::DataPoint { 0.6,0.6 };
            ctx.draw_shape(point) { painter, p => painter.draw_point(p.x,p.y,ktui::styled(ktui::Color.Green)); };
        };"""))
    for resolution in ("Low","High"):
        rw = ("canvas::Canvas::default().x_bounds([-180.,180.]).y_bounds([-90.,90.])"
              ".paint(|ctx|ctx.draw(&canvas::Map { color: Color::Cyan, resolution: canvas::MapResolution::" + resolution + " }))")
        kw = ("ktui::render_canvas(t.current,area,ktui::canvas(-180.0,180.0,-90.0,90.0)) { ctx => "
              "ctx.draw(ktui::CanvasMap { resolution: ktui::MapResolution." + resolution + ", style: ktui::styled(ktui::Color.Cyan) }); };")
        cases.append(("Map" + resolution, rw, kw))
    for name,block,container in [
        ("Border","block::Block::bordered()","ktui::bordered()"),
        ("Titles",'block::Block::new().title_top("T").title_bottom("B")',
         'ktui::new_block().with_title(ktui::raw_line("T")).with_bottom_title(ktui::raw_line("B"))'),
    ]:
        cases.append(("Measure"+name,
            r'let p=paragraph::Paragraph::new("hi\r\nbye\n").block('+block+
            '); print!("{},{}|",p.line_count(area.width),p.line_width()); Widget::render(p,area,&mut buf);',
            r'let p=ktui::paragraph("hi\r\nbye\n").with_paragraph_block('+container+
            '); format(out,p.line_count(area.width),",",p.line_width(),"|"); frame.render_widget(p,area);'))
    for filled in ("true","false"):
        cases.append(("Polygon" + filled,
            "canvas::Canvas::default().x_bounds([0.,4.]).y_bounds([0.,4.]).paint(|ctx|ctx.draw(&canvas::Area::new(&[(-1.,0.),(1.,5.),(2.,2.),(5.,4.),(4.,-1.)],Color::Red,"+filled+"))) ",
            """ktui::render_canvas(t.current,area,ktui::canvas(0.0,4.0,0.0,4.0)) { ctx =>
                let pts = [ktui::DataPoint { -1.0,0.0 },ktui::DataPoint { 1.0,5.0 },ktui::DataPoint { 2.0,2.0 },
                           ktui::DataPoint { 5.0,4.0 },ktui::DataPoint { 4.0,-1.0 }];
                ctx.draw(ktui::CanvasArea { vertices: pts, fill: """+filled+""", style: ktui::styled(ktui::Color.Red) });
            };"""))
    for effect,r,k in [("Shade","medium_shade()", 'symbol: "▒"'),("Dim","custom(block::dimmed())","dimmed: true")]:
        cases.append(("Shadow"+effect,
            "let mut base=area; base.width/=2; base.height/=2; Widget::render(block::Block::bordered().shadow(block::Shadow::"+r+".style(ratatui_core::style::Style::default().bg(Color::Rgb(21,40,65)))),base,&mut buf);",
            "let base=ktui::rect(2,3,area.width/2,area.height/2); frame.render_widget(ktui::bordered().with_shadow(ktui::Shadow { style: ktui::style().on(ktui::color_from_u32(0x152841)), "+k+", .. }),base);"))
    cases.extend([
        ("BarSymbols", 'barchart::BarChart::default().data(&[("a",2u64),("b",5u64)]).bar_set(ratatui_core::symbols::bar::THREE_LEVELS).label_style(ratatui_core::style::Style::default().fg(Color::Red))',
         'ktui::bar_chart([ktui::bar(2,"a"),ktui::bar(5,"b")]).with_bar_set([" "," ","▄","▄","▄","▄","▄","█","█"]).with_label_style(ktui::styled(ktui::Color.Red))'),
        ("BarHorizontal", 'barchart::BarChart::default().data(&[("a",2u64),("b",5u64)]).direction(ratatui_core::layout::Direction::Horizontal)',
         'ktui::horizontal_bar_chart([ktui::bar(2,"a"),ktui::bar(5,"b")])'),
    ])
    for marker in ("Bar","Block","Dot","HalfBlock","Quadrant","Sextant","Octant","Braille","Custom"):
        for direction in ("LeftToRight","RightToLeft"):
            r = "Custom('x')" if marker == "Custom" else marker
            k = "Custom { code: 120 }" if marker == "Custom" else marker
            cases.append((f"Sparkline {marker} {direction}",
                f"sparkline::Sparkline::default().data([0u64,1,4,2,9,8,7]).marker(ratatui_core::symbols::Marker::{r}).direction(sparkline::RenderDirection::{direction})",
                f"ktui::sparkline([0,1,4,2,9,8,7]).with_marker(ktui::Marker.{k}).with_sparkline_direction(ktui::RenderDirection.{direction})"))
    for flex in ("Start","Center","SpaceBetween"):
        for span in (0,1,2,5):
            cases.append((f"SpanTable {span} {flex}",
                f'Widget::render(table::Table::new([table::Row::new([table::Cell::new("abcdef").column_span({span}).style(ratatui_core::style::Style::default().bg(Color::Red)),table::Cell::new("Z")])],[Constraint::Length(2),Constraint::Length(3),Constraint::Length(2)]).flex(ratatui_core::layout::Flex::{flex}),area,&mut buf);',
                f'let cells=[ktui::TableCell {{ content: ktui::raw_text("abcdef"), column_span: {span}, style: ktui::style().on(ktui::Color.Red), .. }}, ktui::table_cell(ktui::raw_text("Z"))]; let parts=[ktui::length(2),ktui::length(3),ktui::length(2)]; let rows=[ktui::cell_row(cells)]; frame.render_widget(ktui::table(rows,parts).with_flex(ktui::Flex.{flex}),area);'))
    sizes = [(1,1),(3,2),(7,3),(12,5),(32,16)]
    for direction in ("Vertical","Horizontal"):
        for width,gap in [(0,1),(1,0),(2,1),(3,2)]:
            rust = f"""let chart = barchart::BarChart::default()
                .data(barchart::BarGroup::default().label("G1").bars(&[
                    barchart::Bar::default().value(5).label("a"),
                    barchart::Bar::default().value(10).label("b")]))
                .data(barchart::BarGroup::default().label("G2").bars(&[
                    barchart::Bar::default().value(8).label("c")]))
                .direction(ratatui_core::layout::Direction::{direction}).bar_width({width}).group_gap({gap});
                Widget::render(chart,area,&mut buf);"""
            k = f"""let a = [ktui::bar(5,"a"),ktui::bar(10,"b")];
                let b = [ktui::bar(8,"c")];
                let groups = [ktui::bar_group(a).with_group_label(ktui::raw_line("G1")),
                              ktui::bar_group(b).with_group_label(ktui::raw_line("G2"))];
                var chart = ktui::bar_chart_from_groups(groups).with_group_gap({gap});
                chart.bar_width = {width};
                chart.direction = ktui::Direction.{direction};
                frame.render_widget(chart,area);"""
            cases.append((f"BarProbe {direction} {width}/{gap}",rust,k))
    cases.append(("BarProbe precision",
        'Widget::render(barchart::BarChart::default().data(&[("a",9999999999999999u64)]).max(10000000000000000).bar_width(3),area,&mut buf);',
        'let bars=[ktui::bar(9999999999999999,"a")]; var chart=ktui::bar_chart(bars); chart.max=10000000000000000; chart.bar_width=3; frame.render_widget(chart,area);'))
    return widget_rows(cases, sizes, scrolls)


def calendar_events():
    cases = []
    for y,m in [(-400,2),(-1,12),(0,1),(1900,2),(2000,2),(2020,12),(2021,1),(2024,3)]:
        for day in ("Monday","Thursday","Sunday"):
            rust = f"""
                use ratatui_core::style::Style;
                buf.set_style(area,Style::new().bg(Color::Yellow));
                let first=jiff::civil::date({y},{m},1);
                let mut events=ratatui_calendar::CalendarEventStore::default();
                for i in -30..50 {{
                    let d=first.checked_add(jiff::Span::new().days(i)).unwrap();
                    events.add(d,if i%2==0 {{Color::Blue}} else {{Color::Green}});
                }}
                events.add(first,Color::Red);
                let c=ratatui_calendar::Monthly::new(first,events)
                    .default_style(Style::new().bg(Color::Reset))
                    .show_surrounding(Style::new().bg(Color::Cyan))
                    .show_month_header(Color::Magenta).show_weekdays_header(Color::Red)
                    .show_week_numbers(Color::Blue).first_day_of_week(jiff::civil::Weekday::{day});
                Widget::render(c,area,&mut buf);"""
            k = f"""
                t.current.set_style(area,ktui::style().on(ktui::Color.Yellow));
                let first=ktui::date({y},{m},1);
                var events: ktui::CalendarEvent[>..]=[];
                for i in 80 {{
                    let d=first.add_days(i-30);
                    let color=if i%2==0 {{ktui::Color.Blue}} else {{ktui::Color.Green}};
                    events.push(ktui::CalendarEvent {{ d,ktui::styled(color) }});
                }}
                events.push(ktui::CalendarEvent {{ first,ktui::styled(ktui::Color.Red) }});
                let c=ktui::monthly_with_events(first,events).with_calendar_style(ktui::style().on(ktui::Color.Reset))
                    .with_surrounding_dates(ktui::style().on(ktui::Color.Cyan))
                    .show_month_header(ktui::styled(ktui::Color.Magenta)).show_weekdays_header(ktui::styled(ktui::Color.Red))
                    .with_week_numbers(ktui::styled(ktui::Color.Blue)).with_first_weekday(ktui::Weekday.{day});
                frame.render_widget(c,area);"""
            cases.append((f"Calendar events {y}-{m} {day}",rust,k))
    return widget_rows(cases, [(w,h) for w in (1,3,5,11,21,24,28) for h in (2,3,5,7,8,10)])


def calendars():
    cases = []
    days = ["Sunday","Monday","Tuesday","Wednesday","Thursday","Friday","Saturday"]
    for year, month in [(2021,1), (2024,2), (9999,12), (-9999,1), (1,2)]:
        for j, day in enumerate(days):
            date = f"{year},{month},1"
            rw = (f"ratatui_calendar::Monthly::new(jiff::civil::date({date}),events)"
                  f".first_day_of_week(jiff::civil::Weekday::{day})"
                  ".default_style(ratatui_core::style::Style::new().bg(Color::Blue))")
            kw = (f"ktui::monthly_with_events(ktui::date({date}),events.entries)"
                  f".with_first_weekday(ktui::Weekday.{day})"
                  ".with_calendar_style(ktui::style().on(ktui::Color.Blue))")
            for enabled, r, k, color in [
                    (j != 0,"show_week_numbers","with_week_numbers","Yellow"),
                    (j != 3,"show_surrounding","with_surrounding_dates","DarkGray"),
                    (j % 2 == 0,"show_month_header","show_month_header","Green"),
                    (j % 3 != 0,"show_weekdays_header","show_weekdays_header","Cyan")]:
                if enabled:
                    rw += f".{r}(Color::{color})"
                    kw += f".{k}(ktui::styled(ktui::Color.{color}))"
            if j == 5:
                rw += ".block(block::Block::bordered())"
                kw += ".with_calendar_block(ktui::bordered())"
            rust = (f"let mut events = ratatui_calendar::CalendarEventStore::default();"
                    f"events.add(jiff::civil::date({date}),Color::Red); let cal = {rw};"
                    'print!("{},{}|",cal.width(),cal.height()); Widget::render(cal,area,&mut buf);')
            k = (f"var events = ktui::CalendarEventStore {{ .. }};"
                 f"events.add_calendar_event(ktui::date({date}),ktui::styled(ktui::Color.Red)); let cal = {kw};"
                 'format(out,cal.monthly_width(),",",cal.monthly_height(),"|"); frame.render_widget(cal,area);')
            cases.append((f"Calendar {year}-{month} {day}",rust,k))
    return widget_rows(cases, [(2,2),(11,4),(21,6),(24,8),(27,10)])


RUST_COLOR = """
fn color(c: Color) -> i32 { match c { Color::Reset => -1, Color::Indexed(i) => i.into(),
        Color::Black => 256,
        Color::Red => 257,
        Color::Green => 258,
        Color::Yellow => 259,
        Color::Blue => 260,
        Color::Magenta => 261,
        Color::Cyan => 262,
        Color::Gray => 263,
        Color::DarkGray => 264,
        Color::LightRed => 265,
        Color::LightGreen => 266,
        Color::LightYellow => 267,
        Color::LightBlue => 268,
        Color::LightMagenta => 269,
        Color::LightCyan => 270,
        Color::White => 271,
        Color::Rgb(r,g,b) => 512 + i32::from(r)*65536 + i32::from(g)*256 + i32::from(b) } }
"""

K_COLOR = """
fn color(c: ktui::Color) -> i64 {
    match c { Reset => -1, Indexed index => index.index,
        Black => 256,
        Red => 257,
        Green => 258,
        Yellow => 259,
        Blue => 260,
        Magenta => 261,
        Cyan => 262,
        Gray => 263,
        DarkGray => 264,
        LightRed => 265,
        LightGreen => 266,
        LightYellow => 267,
        LightBlue => 268,
        LightMagenta => 269,
        LightCyan => 270,
        White => 271,
        Rgb v => 512 + (v.r as i64) * 65536 + (v.g as i64) * 256 + v.b, }
}
"""


def rgb_frames(upstream):
    source = (upstream / "examples/apps/colors-rgb/src/main.rs").read_text()
    gallery = (TESTS.parent / "examples/gallery.k").read_text().split("fn main()")[0]
    gallery = gallery.replace('import ktui from "..";', 'import ktui from "../..";')
    widget = source[source.index("#[derive(Debug, Default)]"):source.index("impl App {")]
    widget += source[source.index("impl Widget for &mut App"):]
    rust = """
use std::time::{Duration,Instant};
use palette::{convert::FromColorUnclamped,Okhsv,Srgb};
use ratatui_core::{terminal::Terminal,backend::TestBackend,buffer::Buffer,
    layout::{Constraint,Layout,Position,Rect},style::Color,text::Text,widgets::Widget};
""" + widget
    draw = """
        let mut demo = App::default();
        demo.colors_widget.frame_count = state;
        if state != 0 {demo.fps_widget.fps = Some(59.9);}
        let rendered = term.draw(|frame|frame.render_widget(&mut demo,frame.area())).unwrap();"""
    view = """
        var spectrum = Spectrum { position:state[1],tenths:if state[1]==0 { -1 } else { 599 }, .. };
        assert(draw_app(t,spectrum,state[0],0,100,TEMPS));"""
    # Upstream setup_colors indexes colors[0] when the gradient has zero rows.
    return compare_frames("colors_rgb",[(6,i) for i in (0,1,9,145)],rust,draw,gallery,view,
                          sizes=[(1,2),(4,3),(8,4),(11,7),(23,8),(40,10),(80,24),(88,28),
                                 (120,40),(145,30),(256,64)])


def square_frames(upstream):
    source = (upstream / "examples/apps/advanced-widget-impl/src/main.rs").read_text()
    gallery = (TESTS.parent / "examples/gallery.k").read_text().split("fn main()")[0]
    gallery = gallery.replace('import ktui from "..";', 'import ktui from "../..";')
    # Feed both renderers a deterministic clock for the same frame.
    widget = source[source.index("#[derive(Default)]"):source.index("impl App {")]
    widget += source[source.index("impl Widget for &mut App"):]
    widget = widget.replace("self.start.elapsed().as_secs_f32()", "0.1_f32")
    rust = """
use std::time::Instant;
use ratatui_core::{terminal::Terminal,backend::TestBackend,buffer::Buffer,
    layout::{Constraint,Layout,Position,Rect,Size},style::{Color,Style},widgets::Widget};
use ratatui::widgets::WidgetRef;
""" + widget
    draw = """
        let _ = state;
        let mut demo = App::default();
        let rendered = term.draw(|frame|frame.render_widget(&mut demo,frame.area())).unwrap();"""
    return compare_frames("advanced_widget", [(4,0)], rust, draw, gallery,
                          "var spectrum = Spectrum { .. }; assert(draw_app(t,spectrum,state[0],state[1],100,TEMPS));",
                          sizes=[(4,4),(5,5),(7,6),(8,6),(9,7),(12,5),(40,10),(80,24),(145,30)])


def release_frames(upstream):
    source = (upstream / "examples/apps/release-header/src/main.rs").read_text()
    gallery = (TESTS.parent / "examples/gallery.k").read_text().split("fn main()")[0]
    gallery = gallery.replace('import ktui from "..";', 'import ktui from "../..";')
    rust = """
use std::iter::zip;
use ratatui_core::{terminal::{Frame,Terminal},backend::TestBackend,
    layout::{Constraint,Flex,Layout,Margin,Rect,Spacing},style::{Color,Stylize},text::Line,
    symbols::merge::MergeStrategy};
use ratatui_widgets::{block::{Block,Padding},borders::BorderType,logo::RatatuiLogo,paragraph::Paragraph};
""" + source[source.index("const SEMVER"):source.index("fn main()")] + source[source.index("fn render("):]
    return compare_frames("release_header", [(9,0)], rust,
                          "let _ = state; let rendered=term.draw(render).unwrap();", gallery,
                          "var spectrum = Spectrum { .. }; assert(draw_app(t,spectrum,state[0],state[1],100,TEMPS));",
                          sizes=[(1,1),(10,4),(23,7),(40,10),(54,11),(68,16),(80,24),(145,30)])


def color_frames(upstream):
    source = (upstream / "examples/apps/color-explorer/src/main.rs").read_text()
    gallery = (TESTS.parent / "examples/gallery.k").read_text().split("fn main()")[0]
    gallery = gallery.replace('import ktui from "..";', 'import ktui from "../..";')
    rust = """
use itertools::Itertools;
use ratatui_core::{terminal::{Frame,Terminal},backend::TestBackend,
    layout::{Alignment,Constraint,Layout,Rect},style::{Color,Style,Stylize},text::Line};
use ratatui_widgets::{block::Block,borders::Borders,paragraph::Paragraph};
""" + source[source.index("fn render("):]
    return compare_frames("color_explorer", [(5,0)], rust,
                          "let _ = state; let rendered=term.draw(render).unwrap();", gallery,
                          "var spectrum = Spectrum { .. }; assert(draw_app(t,spectrum,state[0],state[1],100,TEMPS));",
                          sizes=[(1,1),(10,4),(23,7),(40,10),(80,24),(88,28),(81,49),(100,55),(145,60)])


def app_frames(upstream):
    """Render the actual example functions from the pinned checkout and gallery."""
    def source(name):
        return (upstream / "examples/apps" / name / "src/main.rs").read_text()

    def renderer(name):
        code = source(name)
        return code[code.index("fn render("):]

    gallery = (TESTS.parent / "examples/gallery.k").read_text().split("fn main()")[0]
    gallery = gallery.replace('import ktui from "..";', 'import ktui from "../..";')
    temperatures = gallery.split("TEMPS: u64[24] = ")[1].split(";")[0]
    minimal = source("minimal").split("terminal.draw(|frame| ")[1].split(")?;")[0]
    hello = renderer("hello-world").split("\n}")[0] + "\n}"
    modifiers = source("modifiers")
    constants = modifiers[modifiers.index("const COLORS:"):modifiers.index("fn main()")]
    states = [(0,0),(1,0),(2,0),(2,1),(8,0)] + [(7,i) for i in range(5)]
    rust = """
use ratatui_core::{terminal::{Frame,Terminal}, backend::TestBackend,
    layout::{Constraint,Layout},style::{Color,Style,Stylize},text::Line};
use ratatui_widgets::{barchart::{Bar,BarChart,BarGroup},block::Block,clear::Clear,paragraph::Paragraph};

mod hello { use super::*; pub %s }
mod popup { use super::*; pub %s }
mod weather { use super::*; pub %s }
mod modifiers {
    use super::*;
    use std::iter::{once,repeat_n};
    use ratatui_core::style::Modifier;
    use ratatui_widgets::{table::{Cell,Row,Table},tabs::Tabs};
    %s
    pub %s
}
""" % (hello, renderer("popup"), renderer("weather"), constants, renderer("modifiers"))
    draw = """
            let rendered = term.draw(|frame| match app {
                0 => %s,
                1 => hello::render(frame),
                2 => popup::render(frame,state == 1),
                7 => modifiers::render(frame,state),
                8 => weather::render(frame,&%s),
                _ => unreachable!(),
            }).unwrap();
""" % (minimal, temperatures)
    view = "var spectrum = Spectrum { .. }; assert(draw_app(t,spectrum,state[0],state[1],100,TEMPS));"
    return compare_frames("gallery",states,rust,draw,gallery,view)


def container_frames(upstream):
    """Run the upstream boxed trait objects and the K borrowed stack unchanged."""
    source = (upstream / "examples/apps/widget-ref-container/src/main.rs").read_text()
    rust = """
use std::iter::zip;
use ratatui::{Frame,Terminal,backend::TestBackend,buffer::Buffer,
    layout::{Constraint,Direction,Layout,Rect},style::Color,
    widgets::{Block,Paragraph,Widget,WidgetRef}};
""" + source[source.index("fn render("):]
    k = (TESTS.parent / "examples/widget_ref_container.k").read_text().split("fn main()")[0]
    k = k.replace('import ktui from "..";', 'import ktui from "../..";')
    return compare_frames("widget_container", [(0,0)], rust,
                          "let _ = state; let rendered = term.draw(render).unwrap();",
                          k, "assert(t.draw(render));")


def github_frames(upstream):
    """Keep upstream App and Widget drawing intact, inject a page without networking."""
    source = (upstream / "examples/apps/async-github/src/main.rs").read_text()
    app = source[source.index("#[derive(Debug, Default)]\nstruct App"):source.index("impl App {")]
    render = source[source.index("    fn render(&self"):source.index("    fn handle_event")]
    models = source[source.index("#[derive(Debug, Clone, Default)]\nstruct PullRequestListWidget"):
                    source.index("impl PullRequestListWidget {")]
    widget = source[source.index("impl Widget for &PullRequestListWidget"):]
    examples = TESTS.parent / "examples"
    sample = (examples / "pulls.k").read_text().split("let SAMPLE = ")[1].split(";")[0]
    entries = json.loads(json.loads(sample))
    rows = ",\n".join(
        'PullRequest { id: "%s".into(), title: %s.into(), url: %s.into() }' %
        (entry["number"], json.dumps(entry["title"]), json.dumps(entry["html_url"]))
        for entry in entries)
    rust = """
#![allow(dead_code)]
use std::sync::{Arc,RwLock};
use ratatui_core::{terminal::{Frame,Terminal},backend::TestBackend,buffer::Buffer,
    layout::{Constraint,Layout,Rect},style::{Color,Style,Stylize},text::Line,
    widgets::{StatefulWidget,Widget}};
use ratatui_widgets::{block::Block,table::{Row,Table,TableHighlightSpacing,TableState}};
""" + app + "impl App {\n" + render + "}\n" + models + widget
    draw = """
            let app = App::default();
            {
                let mut data = app.pull_requests.state.write().unwrap();
                data.loading_state = LoadingState::Loaded;
                data.pull_requests = vec![%s];
                data.table_state.select(Some(state));
            }
            let rendered = term.draw(|frame| app.render(frame)).unwrap();
""" % rows
    lists = (examples / "lists.k").read_text().split("fn main()")[0]
    lists = lists.replace('import ktui from "..";', 'import ktui from "../..";')
    view = """
            var page = pulls::Page { .. };
            assert(page.parse_page(pulls::SAMPLE));
            var model = Model { app: 3, pull_count: page.entries.len, .. };
            model.table.selected = state[1];
            assert(view(t,model,page));
"""
    return compare_frames("github", [(3,i) for i in range(len(entries))], rust, draw, lists, view)


def paragraphs():
    samples = ["hello","abc de","a bb cc","  hi world","hi abcdefg","界ab","x界ab","👩‍💻a",
               "a 界 b ","ab  c  ","ab\ncd","  ","A\u00a0B","a\u200bb"]
    return paragraph_cases("paragraphs",samples)


def paragraph_edges():
    samples = ["a\tbcd", "a\rb c", "a\t \tb", "\t  a", "x\ty\tz", "a\tbc de",
               "aa\u200b\u0301 b", "a\u200b\u0301", "\u0301 a", "a\u200b\u200d b",
               "a\u200b\u200c b", "  \u200b \u0301", "a\u200b界界", "a　界b",
               "a　　界", "ab　   cd", "  a　b  cd", "aa　aaa", "界　abcdef界",
               "x\n\r\ny\n", "a\u00a0b　c", "x\u200b  \u200b", "a\u2060 b", "ab\u00ad c",
               "a\u200b\u2060", "z\ufe0f abc", "x👩‍💻y🇨🇳z", "e\u0301界 text"]
    return paragraph_cases("paragraph_edges",samples)


def paragraph_scroll():
    samples = ["a\nb\nc\nd\r\ne\nf", "\n\nx\n\ny\n\nz\n",
               "first\nsecond\nthird\nfourth\nfifth\nsixth\nlast",
               "ab cd\n界a\tb\nx\u200b y\n z\nx\r\nq"]
    return paragraph_cases("paragraph_scroll",samples,[(0,1),(1,2),(2,3),(6,9)])


def paragraph_cases(name,samples,scrolls=((0,0),(1,0),(2,0),(6,0))):
    values = json.dumps(samples,ensure_ascii=False)
    rust = """
use ratatui_core::{backend::TestBackend,terminal::Terminal,layout::Alignment,style::Color};
use ratatui_widgets::paragraph::{Paragraph,Wrap};
"""
    draw = """
        let text = %s[app];
        let align = [Alignment::Left,Alignment::Center,Alignment::Right][state%%3];
        let mut p = Paragraph::new(text).alignment(align).scroll((state/63,state/9%%7));
        if state/3%%3 != 0 { p = p.wrap(Wrap { trim: state/3%%3 == 2 }); }
        print!("lines={}|",p.line_count(w));
        let rendered = term.draw(|frame| frame.render_widget(p,frame.area())).unwrap();""" % values
    view = """
        let texts = %s;
        let align = [ktui::Alignment.Left,ktui::Alignment.Center,ktui::Alignment.Right];
        let code = state[1];
        let text = ktui::raw_text(texts[state[0]]).aligned_text(align[code%%3]);
        var p = ktui::paragraph_from_text(text).with_scroll(code/9%%7,code/63);
        if code/3%%3 != 0 { p = p.with_wrap(code/3%%3 == 2); }
        format(out,"lines=",p.line_count(size[0]),"|");
        assert(t.draw() { f => f.render_widget(p); });""" % values
    states = [(i,mode+dx*9+dy*63) for i in range(len(samples))
              for dx,dy in scrolls for mode in range(9)]
    return compare_frames(name,states,rust,draw,'import ktui from "../..";\n',view,
                          sizes=[(w,4) for w in (1,2,3,4,5,6,7,8,12)])


def error_frames(upstream):
    apps = upstream / "examples/apps"
    panic = (apps / "panic/src/main.rs").read_text()
    tracing = (apps / "tracing/src/main.rs").read_text()
    rust = """
use ratatui_core::{backend::TestBackend,terminal::{Terminal,Frame},style::Color,text::Line};
use ratatui_widgets::{block::Block,paragraph::Paragraph};
use crossterm::event::{Event,KeyEvent,KeyCode,KeyModifiers,MouseEvent,MouseEventKind,MouseButton};
""" + panic[panic.index("#[derive(Debug)]"):panic.index("fn main()")]
    rust += panic[panic.index("fn render(frame:"):].replace("fn render(", "fn panic_view(")
    trace = tracing[tracing.index("fn render(frame:"):tracing.index("/// Initialize the tracing")]
    rust += "\n".join(line for line in trace.splitlines() if "trace!(" not in line)
    draw = """
        let hook = if state==0 { PanicHandlerState::Enabled } else { PanicHandlerState::Disabled };
        let mut events = Vec::new();
        for i in 0..state {
            let event = match i {
                0 => Event::Key(KeyEvent::new(KeyCode::Enter,KeyModifiers::NONE)),
                1 => Event::Key(KeyEvent::new(KeyCode::Left,KeyModifiers::CONTROL | KeyModifiers::SHIFT)),
                2 => Event::FocusGained,
                3 => Event::FocusLost,
                4 => Event::Resize(80,24),
                5 => Event::Mouse(MouseEvent {kind:MouseEventKind::Drag(MouseButton::Left),
                         column:3,row:4,modifiers:KeyModifiers::ALT}),
                _ => Event::Key(KeyEvent::new(KeyCode::Char((97+i as u8) as char),KeyModifiers::NONE)),
            };
            events.insert(0,event);
            events.truncate(10);
        }
        let rendered = term.draw(|f| if app==0 {panic_view(f,&hook)} else {render(f,&events)}).unwrap();
    """
    program = (TESTS.parent / "examples/errors.k").read_text().split("fn main()")[0]
    program = program.replace('import ktui from "..";', 'import ktui from "../..";')
    view = """
        var model = State { trace:state[0]==1, hook:state[1]==0, .. };
        for i in 0..state[1] {
            let event: ktui::Event.. = match i {
                0 => ktui::key(ktui::KeyCode.Enter),
                1 => ktui::key(ktui::KeyCode.Left,ktui::CONTROL | ktui::SHIFT),
                2 => ktui::Event.FocusGained,
                3 => ktui::Event.FocusLost,
                4 => ktui::Event.Resize { width:80,height:24 },
                5 => ktui::Event.Mouse { kind:ktui::MouseEventKind.Drag,button:ktui::MouseButton.Left,
                                        x:3,y:4,modifiers:ktui::ALT },
                _ => ktui::char_key((97+i) as u32),
            };
            model.record(event);
        }
        assert(view(t,model));
    """
    states = [(0,0),(0,1)] + [(1,n) for n in range(13)]
    return compare_frames("error_apps",states,rust,draw,program,view,
                          sizes=[(1,1),(4,3),(10,4),(23,7),(40,10),(80,12),(88,28),(145,30)])


def plot_program():
    program = (TESTS.parent / "examples/plot.k").read_text().split("fn main()")[0]
    return program.replace('import ktui from "..";', 'import ktui from "../..";')


def surface_frames(upstream):
    src = upstream / "examples/apps/volatility-surface/src"
    app = (src / "main.rs").read_text()
    engine = (src / "volatility.rs").read_text().replace("use rand::RngExt;", "")
    # Same deterministic 500 draws for every regeneration on both sides.
    engine = engine.replace("let mut rng = rand::rng();", "let mut sample = 0;")
    engine = engine.replace("rng.random::<f64>()",
                            "{ sample += 1; ((sample*73)%1024) as f64/1024.0 }")
    rust = """
use std::time::{Duration,Instant};
use ratatui::{backend::TestBackend,Terminal,Frame,style::Color};
use crossterm::event::{KeyCode,KeyModifiers};
"""
    rust += "mod volatility {" + engine + "}\nuse volatility::VolatilityEngine;\n"
    rust += "mod display { mod palette {" + (src / "display/palette.rs").read_text()
    rust += "} use palette::Palette; mod surface_3d {" + (src / "display/surface_3d.rs").read_text()
    rust += "} pub use surface_3d::{Surface3D,VolatilitySurface}; }\n"
    rust += app[app.index("use display::"):app.index("use ratatui::{DefaultTerminal")]
    rust += app[app.index("struct App {"):app.index("    fn run(")] + app[app.index("    fn update(&mut self)",app.index("    fn run(")):]
    keys = ["","p","ppkhlz","pppjllx ","pppp"+"j"*30+"h"*64+"z"*20,"ppppp"+"k"*20+"x"*20,"pppppp "]
    inputs = json.dumps(keys)
    draw = """
        let mut demo = App::new();
        for _ in 0..state { demo.update(); }
        for key in %s[app].chars() { demo.handle_key(KeyCode::Char(key),KeyModifiers::empty()); }
        demo.fps_counter.fps = if state == 0 { 0.0 } else { 49.0 };
        let rendered = term.draw(|frame| demo.render(frame)).unwrap();""" % inputs
    view = """
        var demo = App { demo: 4, .. };
        demo.mesh.initialize();
        var noise: f64[500] = [0.0;500];
        for i in 500 { noise[i] = (((i+1)*73)%%1024/1024.0-0.5)*0.5; }
        for i in state[1] { demo.mesh.time += 0.05; }
        demo.mesh.regenerate(noise);
        let inputs = %s;
        for key in inputs[state[0]] { demo.handle(ktui::KeyCode.Char { ch: key }); }
        if state[1] > 0 { demo.mesh.fps = 49; }
        assert(view(t,demo));""" % inputs
    return compare_frames("surface_app",[(i,t) for i in range(len(keys)) for t in (0,1,39,120)],
                          rust,draw,plot_program(),view,
                          sizes=[(1,1),(4,2),(12,6),(27,11),(40,16),(64,21),(88,28),(120,45),(171,60)])


def demo2_frames(upstream):
    src = upstream / "examples/apps/demo2/src"
    app = (src / "app.rs").read_text()
    app = app[app.index("use itertools::Itertools;"):].replace("use ratatui::{DefaultTerminal, Frame};","")
    app = app[:app.index("    pub fn run(")] + app[app.index("    const fn prev("):]
    app += """
pub fn draw(f:&mut ratatui::Frame, tab:usize, steps:usize) {
    let mut app = App::default();
    for _ in 0..tab { app.next_tab(); }
    for _ in 0..steps { app.next(); }
    f.render_widget(&app,f.area());
}
"""
    rust = """
#![allow(dead_code,unused_imports)]
use ratatui::{backend::TestBackend,Terminal,style::Color};
pub use colors::{RgbSwatch,color_from_oklab};
pub use theme::THEME;
"""
    # Inject a clock into the original animation, leaving the seeded RNG intact.
    destroy = (src / "destroy.rs").read_text().replace("pub fn destroy(", "pub fn destroy(count:usize,")
    destroy = destroy.replace("frame.count().saturating_sub(DELAY)", "count.saturating_sub(DELAY)")
    for name,code in [("app",app),("destroy",destroy),("colors",(src/"colors.rs").read_text()),
                      ("theme",(src/"theme.rs").read_text())]:
        rust += "mod "+name+" {\n"+code+"\n}\n"
    tabs = (src/"tabs.rs").read_text()
    for name in ("about","recipe","email","traceroute","weather"):
        code = (src/"tabs"/(name+".rs")).read_text()
        if name == "weather":
            code = code.replace("use jiff::ZonedDateTime;","")
            code = code.replace("let date = ZonedDateTime::now().date();", """
                let date = jiff::civil::date(2024,2,29);
                let mut events = CalendarEventStore::default();
                events.add(date,Style::new().red().bold());""")
            code = code.replace("CalendarEventStore::today(Style::new().red().bold())","events")
        tabs = tabs.replace("mod "+name+";", "mod "+name+" {\n"+code+"\n}")
    rust += "mod tabs {\n"+tabs+"\n}\n"
    draw = """
        let rendered = term.draw(|f|{
            app::draw(f,app%5,if app<5 {state} else {0});
            if app>=5 {destroy::destroy(state,f);}
        }).unwrap();"""
    program = (TESTS.parent / "examples/demo2.k").read_text().split("fn main()")[0]
    program = program.replace('import ktui from "..";', 'import ktui from "../..";')
    view = """
        var demo = Demo { tab:state[0]%5, .. };
        if state[0] < 5 {
            for i in state[1] { demo.handle(ktui::KeyCode.Down); }
        } else { demo.destroy = state[1]; }
        assert(render(t,demo));"""
    states = [(tab,n) for tab,count in enumerate((2,11,5,29,35)) for n in range(count+1)]
    states += [(5,n) for n in (120,121,150,200,300,301,360,480,780)]
    # The upstream recipe and traceroute views subtract fixed header heights.
    return compare_frames("demo2_app",states,rust,draw,program,view,
                          sizes=[(40,12),(65,16),(81,18),(90,30),(121,44),(155,60)])


def dashboard_frames(upstream):
    src = upstream / "examples/apps/demo/src"
    model = (src / "app.rs").read_text()
    ui = (src / "ui.rs").read_text()
    # Keep the upstream tick, rotation, selection and rendering code. Substitute
    # the entropy source only, so both renderers consume the same sample stream.
    model = model[model.index("use ratatui::widgets::ListState;"):]
    model = model[:model.index("#[derive(Clone)]")] + """
pub struct RandomSignal(u64);
impl RandomSignal {fn new(_:u64,_:u64)->Self {Self(0)}}
impl Iterator for RandomSignal {
    type Item = u64;
    fn next(&mut self)->Option<u64> {
        let sample = (self.0 * 37 + 13) % 100;
        self.0+=1;
        Some(sample)
    }
}
""" + model[model.index("#[derive(Clone)]\npub struct SinSignal"):]
    rust = """
#![allow(dead_code)]
use ratatui::{backend::TestBackend,Terminal,style::Color};
mod app {
""" + model + "\n}\nmod ui {\n" + ui + "\n}\n"
    keys = ["","j","kk","t","tjjjj","l","h","lllt"]
    ticks = [0,1,19,25,99,121,0,1000]
    draw = """
        let mut demo = app::App::new("Crossterm Demo",app==1);
        for _ in 0..%s[state] {demo.on_tick();}
        for key in %s[state].chars() {
            match key {
                'h' => demo.on_left(), 'l' => demo.on_right(),
                'j' => demo.on_down(), 'k' => demo.on_up(),
                c => demo.on_key(c)
            }
        }
        let rendered = term.draw(|f|ui::render(f,&mut demo)).unwrap();""" % (ticks,json.dumps(keys))
    view = """
        var demo = App {demo:2,enhanced:state[0]==1,..};
        let ticks = %s;
        let keys = %s;
        demo.sample_chart();
        for i in 300 { demo.spark[i] = ((i*37+13)%%100) as u64; }
        for i in ticks[state[1]] {
            demo.advance(((i+300)*37+13)%%100);
        }
        for key in keys[state[1]] { demo.handle(ktui::KeyCode.Char {ch:key}); }
        assert(view(t,demo));""" % (ticks,json.dumps(keys))
    return compare_frames("demo_app",[(m,i) for m in range(2) for i in range(len(keys))],
                          rust,draw,plot_program(),view,
                          sizes=[(1,1),(4,3),(10,8),(16,13),(23,18),(40,24),(80,24),(88,28),(121,40),(160,60)])


def chart_frames(upstream):
    source = (upstream / "examples/apps/chart/src/main.rs").read_text()
    rust = """
use ratatui_core::{terminal::{Terminal,Frame},backend::TestBackend,layout::{Constraint,Layout,Rect},
    style::{Color,Modifier,Style,Stylize},symbols::{self,Marker},text::{Line,Span}};
use ratatui_widgets::{block::Block,chart::{Axis,Chart,Dataset,GraphType,LegendPosition}};
""" + source[source.index("struct App {"):source.index("    fn run(")]
    rust += source[source.index("    fn on_tick("):]
    draw = """
        let mut demo = App::new();
        for _ in 0..state {demo.on_tick();}
        let rendered=term.draw(|frame| demo.render(frame)).unwrap();"""
    view = """
        var demo = App { demo: 1, .. };
        demo.sample_chart();
        for i in state[1] { demo.advance(); }
        assert(view(t,demo));"""
    return compare_frames("chart_app",[(1,t) for t in (0,1,9,20,40,99,121)],
                          rust,draw,plot_program(),view,
                          sizes=[(1,1),(4,4),(10,8),(23,11),(40,16),(80,24),(88,28),(145,60)])


def canvas_frames(upstream):
    source = (upstream / "examples/apps/canvas/src/main.rs").read_text()
    rust = """
#![allow(dead_code)]
use itertools::Itertools;
use ratatui_core::{terminal::{Terminal,Frame},backend::TestBackend,layout::{Constraint,Layout,Position,Rect},
    style::{Color,Stylize},symbols::Marker,text::Text,widgets::Widget};
use ratatui_widgets::{block::Block,canvas::{Canvas,Circle,Map,MapResolution,Points,Rectangle}};
""" + source[source.index("struct App {"):source.index("    pub fn run(")]
    rust += source[source.index("    const fn cycle_marker"):]
    draw = """
        let mut demo = App::new();
        for _ in 0..app {demo.cycle_marker();}
        for _ in 0..state {demo.on_tick();}
        if state > 0 {
            demo.x = 35.0; demo.y = -21.0;
            demo.points = vec![Position::new(3,4),Position::new(5,6),Position::new(17,8)];
        }
        let rendered=term.draw(|frame| demo.render(frame)).unwrap();"""
    view = """
        var demo = App { demo: 0, marker: state[0], .. };
        for i in state[1] { demo.advance(); }
        if state[1] > 0 {
            demo.x = 35.0; demo.y = -21.0;
            for p in [[3,4],[5,6],[17,8]] { demo.move_pen(ktui::MouseEventKind.Drag,p[0],p[1]); }
        }
        assert(view(t,demo));"""
    return compare_frames("canvas_app",[(m,t) for m in range(9) for t in (0,61,183)],
                          rust,draw,plot_program(),view,
                          sizes=[(1,1),(4,4),(10,8),(23,11),(40,16),(80,24),(88,28),(145,60)])


def mouse_frames(upstream):
    source = (upstream / "examples/apps/mouse-drawing/src/main.rs").read_text()
    rust = """
#![allow(dead_code)]
use ratatui_core::{terminal::{Terminal,Frame},backend::TestBackend,layout::{Position,Rect,Size},
    style::{Color,Stylize},symbols,text::Line};
""" + source[source.index("#[derive(Default)]"):source.index("    fn run(")]
    rust += source[source.index("    fn draw_line("):]
    ends = [(15,6),(2,8),(13,10),(4,1),(5,10),(13,0),(1,2),(10,6),(8,5),(8,10),(1,5)]
    draw = """
        let mut demo = MouseDrawingApp::default();
        let (x,y) = %s[app];
        let start=Position::new(8,5);
        let end=Position::new(x,y);
        if state > 0 { demo.mouse_position=Some(start); }
        if state > 1 { demo.points.push((start,demo.current_color)); }
        if state > 2 {
            demo.current_color=Color::Rgb(98,12,54);
            demo.draw_line(end);
            demo.mouse_position=Some(end);
        }
        if state > 3 { demo.mouse_position=Some(Position::new(18,13)); }
        let rendered=term.draw(|frame| demo.render(frame)).unwrap();""" % ends
    view = """
        var demo = App { demo: 3, .. };
        let ends = %s;
        let pos = ends[state[0]];
        if state[1] > 0 { demo.move_pen(ktui::MouseEventKind.Moved,8,5); }
        if state[1] > 1 { demo.move_pen(ktui::MouseEventKind.Down,8,5); }
        if state[1] > 2 {
            demo.ink = ktui::Color.Rgb { 98,12,54 };
            demo.move_pen(ktui::MouseEventKind.Drag,pos[0],pos[1]);
        }
        if state[1] > 3 { demo.move_pen(ktui::MouseEventKind.Moved,18,13); }
        assert(view(t,demo));""" % json.dumps(ends)
    states = [(0,i) for i in range(3)] + [(i,s) for i in range(len(ends)) for s in (3,4)]
    return compare_frames("mouse_drawing",states,rust,draw,plot_program(),view,
                          sizes=[(1,1),(4,3),(10,6),(18,12),(40,16),(80,24)])


def inline_frames(upstream):
    source = (upstream / "examples/apps/inline/src/main.rs").read_text()
    rust = """
use ratatui_core::{backend::TestBackend,terminal::Terminal,layout::{Layout,Constraint,Rect},
    style::{Color,Stylize},text::Span,buffer::Buffer,widgets::Widget};
use ratatui_widgets::gauge::{Gauge,LineGauge};
use ratatui_macros::{line,span};
const NUM_DOWNLOADS: u32 = 10;
struct App { workers: Vec<Worker>, finished: u32 }
struct Worker { id: usize, current: Option<ActiveDownload> }
struct ActiveDownload { id: u32, elapsed: u32, progress: f64 }
"""
    rust += source[source.index("impl Widget for &App"):source.index("/// The main thread")]
    rust += "impl Worker {" + source[source.index("    fn label("):source.index("/// The actor")]
    rust += source[source.index("impl Widget for &ActiveDownload"):].replace(
        "self.started_at.elapsed().as_millis()", "self.elapsed")
    draw = """
        let workers = (0..4).map(|id| {
            let n = app + id as u32;
            let current = (n < NUM_DOWNLOADS).then_some(ActiveDownload {
                id: n, elapsed: state, progress: f64::from(state.min(1000))/1000.0
            });
            Worker { id, current }
        }).collect();
        let demo = App { workers, finished: app };
        let rendered = term.draw(|frame| frame.render_widget(&demo,frame.area())).unwrap();"""
    program = (TESTS.parent / "examples/inline.k").read_text().split("fn downloads(")[0]
    program = program.replace('import ktui from "..";','import ktui from "../..";')
    view = """
        var demo = Downloads { finished: state[0], .. };
        for i in 4 {
            if state[0]+i < 10 {
                demo.workers[i] = Slot { id: state[0]+i,
                    progress: if state[1] > 1000 { 1.0 } else { state[1]/1000.0 }, .. };
            }
        }
        assert(draw_downloads(t,demo,state[1]));"""
    return compare_frames("inline_app",[(n,t) for n in (0,3,6,7,9,10) for t in (0,125,500,999,12500)],
                          rust,draw,program,view,
                          sizes=[(1,1),(4,2),(10,3),(18,4),(32,5),(34,6),(80,6),(120,9)])


def resizable_frames(upstream):
    source = (upstream / "examples/apps/inline-resizable/src/main.rs").read_text()
    rust = """
use std::time::{Duration,Instant};
use ratatui_core::{backend::TestBackend,terminal::{Frame,Terminal},layout::{Layout,Constraint},
    style::{Color,Stylize},text::Span};
use ratatui_widgets::{block::Block,gauge::Gauge,list::{List,ListItem}};
use ratatui_macros::line;
""" + source[source.index("const INITIAL_HEIGHT"):source.index("fn main()")]
    rust += source[source.index("struct App {"):source.index("    fn run(")]
    rust += source[source.index("    fn render(&self"):].replace("self.start_time.elapsed()",
                                                               "Duration::from_secs(125)")
    draw = """
        let mut demo = App::new();
        demo.height = app;
        for index in 1..=state {
            demo.messages.push(format!("Inserted line #{index}"));
        }
        let rendered = term.draw(|frame| demo.render(frame)).unwrap();"""
    program = (TESTS.parent / "examples/inline_resizable.k").read_text()
    setup = program[program.index("    var app = App"):program.index("    let options =")]
    program = program.split("fn main()")[0].replace('import ktui from "..";','import ktui from "../..";')
    view = setup + """
        app.height = state[0];
        for i in state[1] { app.messages.push(Message { "Inserted line #",i+1 }); }
        assert(draw_app(t,app,125));"""
    # Exercise the actual render area at and below the requested height.
    return compare_frames("inline_resizable",[(h,n) for h in (3,6,9,15) for n in (0,1,15)],
                          rust,draw,program,view,
                          sizes=[(1,1),(4,3),(15,4),(23,6),(32,7),(40,9),(74,12),(80,15)])


def hyperlink_frames(upstream):
    source = (upstream / "examples/apps/hyperlink/src/main.rs").read_text()
    rust = """
use itertools::Itertools;
use ratatui_core::{backend::TestBackend,buffer::Buffer,terminal::Terminal,layout::Rect,
    style::{Color,Stylize},text::{Line,Text},widgets::Widget};
""" + source[source.index("struct Hyperlink<"):]
    draw = source[source.index("    let text = Line"):source.index("    ratatui::run(")]
    draw += """
        let _ = state;
        let rendered = term.draw(|frame| frame.render_widget(&hyperlink,frame.area())).unwrap();"""
    gallery = (TESTS.parent / "examples/gallery.k").read_text().split("fn main()")[0]
    gallery = gallery.replace('import ktui from "..";', 'import ktui from "../..";')
    # Upstream indexes column 16 unconditionally. The K snapshot also covers
    # clipped links at every width from zero through the full label length.
    return compare_frames("hyperlink",[(3,0)],rust,draw,gallery,
                          "var spectrum = Spectrum { .. }; assert(draw_app(t,spectrum,state[0],0,0,TEMPS));",
                          sizes=[(17,1),(18,1),(20,3),(40,10),(80,24),(145,30)])


def constraints_frames(upstream):
    source = (upstream / "examples/apps/constraints/src/main.rs").read_text()
    rust = """
#![allow(dead_code)]
use std::sync::LazyLock;
use ratatui_core::{terminal::Terminal,backend::TestBackend,buffer::Buffer,
    layout::{Constraint::{self,Fill,Length,Max,Min,Percentage,Ratio},Layout,Rect},
    style::{Color,Style,Stylize,Modifier,palette::tailwind},symbols,text::Line,widgets::{Widget,StatefulWidget}};
use ratatui_widgets::{block::{Block,Padding},paragraph::Paragraph,tabs::Tabs,
    scrollbar::{Scrollbar,ScrollbarOrientation,ScrollbarState}};
use strum::{Display,EnumIter,FromRepr,IntoEnumIterator};
"""
    body = source[source.index("const SPACER_HEIGHT"):source.index("fn main()")]
    body += source[source.index("#[derive(Default, Clone, Copy)]"):source.index("impl App {")]
    body += "impl App {\n"+source[source.index("    const fn update_max_scroll_offset"):source.index("    fn is_running")]+"}\n"
    body += source[source.index("impl Widget for App"):source.index("#[cfg(test)]")]
    for theme,true_color in [("truecolor","true"),("indexed","false")]:
        rust += "mod "+theme+" { use super::*;\n"
        rust += body.replace("LazyLock::new(Theme::new)",f"LazyLock::new(||Theme::from_true_color({true_color}))")
        rust += """
pub fn demo(tab:usize,offset:u16) -> impl Widget {
    let mut model = App {selected_tab:SelectedTab::from_repr(tab).unwrap(),..App::default()};
    model.update_max_scroll_offset();
    model.scroll_offset = offset;
    model
}
}
"""
    draw = """
        let rendered = term.draw(|f| {
            if app < 6 { f.render_widget(truecolor::demo(app,state),f.area()); }
            else { f.render_widget(indexed::demo(app-6,state),f.area()); }
        }).unwrap();"""
    program = (TESTS.parent / "examples/constraints.k").read_text().split("fn main()")[0]
    program = program.replace('import ktui from "..";', 'import ktui from "../..";')
    view = """
        let model = State {tab:state[0]%6,offset:state[1],indexed:state[0]>=6};
        assert(render(t,model));"""
    counts = [5,5,4,5,4,2]
    states = [(tab,offset) for tab in range(12) for offset in (0,1,(counts[tab%6]-1)*4)]
    # Rust's axis formatter subtracts half the label length from the viewport width.
    return compare_frames("constraints_app",states,rust,draw,program,view,
                          sizes=[(2,2),(4,5),(10,7),(16,8),(23,9),(40,12),(80,24),(88,28),(121,60)])


def flex_frames(upstream):
    source = (upstream / "examples/apps/flex/src/main.rs").read_text()
    rust = """
#![allow(dead_code)]
use ratatui_core::{terminal::{Terminal,Frame},backend::TestBackend,style::Color};
"""
    body = "use std::sync::LazyLock;\n"+source[source.index("use ratatui::buffer"):source.index("fn main()")]
    body += source[source.index("static THEME:"):source.index("    fn run(")]
    body += source[source.index("    fn next(&mut self)"):]
    for theme, rgb in [("truecolor","true"),("indexed","false")]:
        rust += "mod "+theme+" {use super::*;\n"
        rust += body.replace("let is_true_color = Self::is_true_color_supported();",
                             f"let is_true_color = {rgb};") + """
pub fn draw(frame:&mut Frame, index:usize, spacing:u16, offset:u16) {
    let mut model = App::new();
    for _ in 0..index {model.next();}
    for _ in 0..spacing {model.increment_spacing();}
    for _ in 0..offset {model.down();}
    frame.render_widget(model,frame.area());
}
}
"""
    cases = [(0,0),(1,2),(2,12),(0,48),(3,90),(1,200)]
    draw = """
        let (spacing,offset) = %s[state];
        let rendered = term.draw(|f| if app<7 {truecolor::draw(f,app,spacing,offset)}
            else {indexed::draw(f,app-7,spacing,offset)}).unwrap();""" % cases
    program = (TESTS.parent / "examples/explorer.k").read_text().split("fn main()")[0]
    program = program.replace('import ktui from "..";', 'import ktui from "../..";')
    view = """
        var a = init_app(1);
        let cases = %s;
        a.indexed = state[0]>=7;
        for i in (state[0]%%7) {a.handle(ktui::KeyCode.Right);}
        for i in cases[state[1]][0] {a.handle(ktui::KeyCode.Char {ch:'+'});}
        for i in cases[state[1]][1] {a.handle(ktui::KeyCode.Down);}
        assert(view(t,a));""" % json.dumps(cases)
    return compare_frames("flex_app",[(m,i) for m in range(14) for i in range(len(cases))],
                          rust,draw,program,view,
                          sizes=[(8,5),(23,12),(40,16),(80,24),(88,28),(121,44),(100,150)])


def editor_frames(upstream):
    source = (upstream / "examples/apps/constraint-explorer/src/main.rs").read_text()
    rust = """
#![allow(dead_code)]
use std::cmp::Ordering;
use itertools::Itertools;
use ratatui_core::{terminal::Terminal,backend::TestBackend,buffer::Buffer,
    layout::{Constraint::{self,Fill,Length,Max,Min,Percentage,Ratio},Layout,Flex,Rect},
    style::{Color,Style,Stylize,palette::tailwind::{SLATE,BLUE,SKY,STONE}},
    symbols::{self,line},text::{Line,Span,Text},widgets::Widget};
use ratatui_widgets::{block::Block,paragraph::{Paragraph,Wrap}};
use strum::{Display,EnumIter,FromRepr};
"""
    rust += source[source.index("#[derive(Default)]"):source.index("impl App {")]
    rust += "impl App {\n" + source[source.index("    fn insert_test_defaults"):source.index("    fn is_running")]
    rust += source[source.index("    fn increment_value"):]
    # Exercise the actual event mapping and mutation methods without reading a TTY.
    dispatch = source[source.index("match key.code {"):source.index("        Ok(())",source.index("fn handle_events"))]
    dispatch = dispatch[:dispatch.rindex("}")].replace("match key.code", "match KeyCode::Char(ch)")
    rust += "use crossterm::event::KeyCode;\nimpl App {fn press(&mut self,ch:char) {"+dispatch+"}}\n"
    keys = ["","k","h5","l1l2","4++","6-","a5j","xxx","xxxa","lll3","xha4","5jjjjj"]
    draw = """
        let mut demo = App::default();
        demo.insert_test_defaults();
        for ch in %s[state].chars() {demo.press(ch);}
        let rendered = term.draw(|frame|frame.render_widget(&demo,frame.area())).unwrap();""" % json.dumps(keys)
    program = (TESTS.parent / "examples/explorer.k").read_text().split("fn main()")[0]
    program = program.replace('import ktui from "..";', 'import ktui from "../..";')
    view = """
        var a = init_app(0);
        let keys = %s;
        for ch in keys[state[1]] { a.handle(ktui::KeyCode.Char { ch:ch }); }
        assert(view(t,a));""" % json.dumps(keys)
    return compare_frames("constraint_explorer",[(0,i) for i in range(len(keys))],rust,draw,program,view,
                          sizes=[(1,1),(4,3),(10,8),(16,13),(23,18),(40,24),(80,24),(88,28),(121,60)])


def gauge_frames(upstream):
    source = (upstream / "examples/apps/gauge/src/main.rs").read_text()
    body = source[source.index("#[derive(Debug, Default, Clone, Copy)]"):source.index("fn main()")]
    body += "impl App {\n" + source[source.index("    fn update("):source.index("    fn handle_events(")]
    body += source[source.index("    const fn start("):]
    rust = """
#![allow(dead_code)]
use std::sync::LazyLock;
use ratatui_core::{backend::TestBackend,terminal::{Frame,Terminal},buffer::Buffer,
    layout::{Alignment,Constraint,Layout,Rect},style::{palette::tailwind,Color,Style,Stylize},
    text::{Line,Span},widgets::Widget};
use ratatui_widgets::{block::{Block,Padding},borders::Borders,gauge::Gauge,paragraph::Paragraph};
"""
    for theme, rgb in [("rgb","true"),("indexed","false")]:
        rust += "mod "+theme+" { use super::*;\n"
        rust += "static THEME: LazyLock<Theme> = LazyLock::new(Theme::new);\n"
        rust += body.replace("let is_true_color = Self::is_true_color_supported();",
                             f"let is_true_color = {rgb};") + """
pub fn draw(frame:&mut Frame, ticks:usize) {
    let mut demo = App::default();
    demo.start();
    for _ in 0..ticks { demo.update(frame.area().width); }
    frame.render_widget(&demo,frame.area());
}
}
"""
    draw = """
        let rendered = term.draw(|frame| if app == 0 { rgb::draw(frame,state) }
            else { indexed::draw(frame,state) }).unwrap();"""
    program = (TESTS.parent / "examples/explorer.k").read_text().split("fn main()")[0]
    program = program.replace('import ktui from "..";', 'import ktui from "../..";')
    view = """
        var a = init_app(2);
        a.indexed = state[0] == 1;
        a.handle(ktui::KeyCode.Enter);
        for i in state[1] { a.advance(size[0]); }
        assert(view(t,a));"""
    return compare_frames("gauge_app",[(theme,t) for theme in range(2) for t in (0,1,2,5,16,39,90,301,602)],
                          rust,draw,program,view,
                          sizes=[(1,1),(4,3),(10,4),(16,19),(23,21),(40,24),(80,24),(88,28),(121,37)])


def list_program():
    lists = (TESTS.parent / "examples/lists.k").read_text().split("fn main()")[0]
    return lists.replace('import ktui from "..";', 'import ktui from "../..";')


def table_frames(upstream):
    source = (upstream / "examples/apps/table/src/main.rs").read_text()
    program = list_program()
    contacts = json.loads(program.split("let CONTACTS = ",1)[1].split(";",1)[0])
    # Keep the real column measurements and renderer. Replace only fakeit's random input.
    data = []
    for i,(first,last,road,city) in enumerate(contacts):
        values = [f"{first} {last}", f"{10+i} {road}\n{city} {10000+317*i}", f"{first}.{last}@example.org"]
        data.append("Data {" + ",".join(f"{name}: {json.dumps(v)}.into()"
                    for name,v in zip(("name","address","email"),values)) + "}")
    rust = "use ratatui::{backend::TestBackend,Terminal,Frame};\n"
    rust += source[source.index("use ratatui::layout"):source.index("use ratatui::{DefaultTerminal")]
    rust += source[source.index("use style::palette"):source.index("fn main()")]
    rust += source[source.index("struct TableColors"):source.index("    fn run(")]
    rust += source[source.index("    fn render("):source.index("fn generate_fake_names")]
    rust += "fn generate_fake_names() -> Vec<Data> { vec![" + ",".join(data) + "] }\n"
    rust += source[source.index("fn constraint_len_calculator"):source.index("#[cfg(test)]")]
    draw = """
        let mut demo = App::new();
        for _ in 0..app { demo.next_color(); }
        for _ in 0..(state / 4) { demo.next_row(); }
        for _ in 0..(state % 4) { demo.next_column(); }
        let rendered = term.draw(|frame| demo.render(frame)).unwrap();"""
    view = """
        var m = Model { app: 1, .. };
        make_contacts(m.contacts,true);
        for i in state[0] { m.handle(ktui::KeyCode.Right,true); }
        for i in (state[1]/4) { m.handle(ktui::KeyCode.Down); }
        for i in (state[1]%4) { m.handle(ktui::KeyCode.Right); }
        let page = pulls::Page { .. };
        assert(view(t,m,page));"""
    states = [(theme,4*row+column) for theme in range(4)
              for row in (0,1,3,8,19,20) for column in range(4)]
    return compare_frames("table_app",states,rust,draw,program,view,
                          sizes=[(1,1),(4,5),(10,7),(24,9),(40,16),(60,22),(88,28),(120,44),(144,90)])


def tea_frames(upstream):
    source = (upstream / "examples/apps/table-detail-tea/src/main.rs").read_text()
    rust = """
use ratatui::{backend::TestBackend,Terminal,Frame,layout::{Constraint,Layout},
    style::{Color,Style,Stylize},widgets::{Block,Padding,Paragraph,Row,Table,TableState,Wrap}};
""" + source[source.index("const SPINNER"):source.index("/// Everything that can happen")]
    rust += "impl Model {" + source[source.index("    fn view("):source.index("/// Waits for the next event")]
    draw = """
        let mut model = match app {
            0 => Model::Loading { spinner: state },
            1 => Model::Failed { error: "Load failed".into() },
            2 => Model::Loaded { teas: vec![], table: TableState::default() },
            _ => Model::Loaded { teas: TEAS.to_vec(), table: TableState::default().with_selected(state) },
        };
        let rendered = term.draw(|frame| model.view(frame)).unwrap();"""
    view = """
        var m = Model { app: 2, .. };
        m.update(Action.Reload);
        if state[0] == 0 { for i in state[1] { m.update(Action.Tick); } }
        else if state[0] == 1 { m.update(Action.Failure); }
        else {
            if state[0] == 2 { m.tea_count = 0; }
            m.update(Action.Success);
            for i in state[1] { m.update(Action.Next); }
        }
        let page = pulls::Page { .. };
        assert(view(t,m,page));"""
    states = [(0,i) for i in range(11)] + [(1,0),(2,0)] + [(3,i) for i in range(14)]
    return compare_frames("tea_app",states,rust,draw,list_program(),view,
                          sizes=[(1,1),(3,4),(9,7),(18,10),(27,13),(33,14),(42,21),(60,28),(88,28),(112,44)])


def scrollbar_frames(upstream):
    source = (upstream / "examples/apps/scrollbar/src/main.rs").read_text()
    rust = """
use std::rc::Rc;
use ratatui_core::{terminal::{Terminal,Frame},backend::TestBackend,
    layout::{Alignment,Constraint,Layout,Margin,Rect},style::{Color,Style,Stylize},
    symbols::scrollbar,text::{Line,Masked,Span}};
use ratatui_widgets::{block::Block,paragraph::Paragraph,
    scrollbar::{Scrollbar,ScrollbarOrientation,ScrollbarState}};
""" + source[source.index("#[derive(Default)]"):source.index("fn main()")]
    rust += "impl App {\n" + source[source.index("    fn create_block"):]
    draw = """
        let mut demo = App::default();
        for _ in 0..app { demo.scroll_right(); }
        for _ in 0..state { demo.scroll_down(); }
        let rendered = term.draw(|frame| demo.render(frame)).unwrap();"""
    view = """
        let model = Model { app: 4, x: state[0], y: state[1], .. };
        assert(t.draw() { f => scrollbars(f,model); });"""
    return compare_frames("scrollbars",[(0,0),(1,1),(5,4),(14,6),(21,7),(82,12),(327,13),(512,20)],
                          rust,draw,list_program(),view,
                          sizes=[(1,1),(4,3),(10,4),(17,11),(30,16),(40,20),(80,24),(88,28),(120,50)])


def todo_frames(upstream):
    source = (upstream / "examples/apps/todo-list/src/main.rs").read_text()
    # Render both upstream themes without changing the process environment.
    body = source[source.index("struct App {"):source.index("impl App {")]
    body += "impl App {\n" + source[source.index("    const fn select_none"):]
    rust = """
#![allow(dead_code)]
use std::sync::LazyLock;
use ratatui_core::{backend::TestBackend,terminal::{Frame,Terminal},buffer::Buffer,
    layout::{Constraint,Layout,Rect},style::{palette::tailwind,Color,Modifier,Style,Stylize},
    symbols,text::Line,widgets::{StatefulWidget,Widget}};
use ratatui_widgets::{block::{Block,Padding},borders::Borders,
    list::{List,ListHighlightSpacing,ListItem,ListState,SelectionMode},paragraph::{Paragraph,Wrap}};
"""
    for theme, rgb in [("rgb","true"),("indexed","false")]:
        rust += "mod "+theme+" { use super::*;\n"
        rust += f"static THEME: LazyLock<Theme> = LazyLock::new(|| Theme::from_true_color({rgb}));\n"
        rust += body + """
pub fn draw(frame:&mut Frame, state:usize) {
    let mut demo = App::default();
    if state != 0 { demo.todo_list.state.select(Some((state-1)%6)); }
    if state > 6 { demo.toggle_status(); demo.toggle_selection_mode(); }
    frame.render_widget(&mut demo,frame.area());
}
}
"""
    draw = """
        let rendered = term.draw(|frame| if app == 0 { rgb::draw(frame,state) }
            else { indexed::draw(frame,state) }).unwrap();"""
    view = """
        var model = Model { app: 0, indexed: state[0] == 1, .. };
        if state[1] > 0 { model.list.select((state[1]-1)%6); }
        if state[1] > 6 {
            model.handle(ktui::KeyCode.Enter);
            model.handle(ktui::KeyCode.Char { ch: 't' });
        }
        assert(t.draw() { f => todo(f,model); });"""
    return compare_frames("todo",[(theme,state) for theme in range(2) for state in range(13)],
                          rust,draw,list_program(),view,
                          sizes=[(1,1),(4,3),(10,4),(16,7),(23,10),(40,13),(80,24),(88,28)])


def button_frames(upstream):
    source = (upstream / "examples/apps/custom-widget/src/main.rs").read_text()
    program = (TESTS.parent / "examples/custom_widget.k").read_text().split("fn main()")[0]
    program = program.replace('import ktui from "..";', 'import ktui from "../..";')
    rust = """
use ratatui_core::{backend::TestBackend,buffer::Buffer,terminal::{Terminal,Frame},
    layout::{Layout,Constraint,Flex,Rect},text::Line,style::{Color,Style},widgets::Widget};
use ratatui_widgets::paragraph::Paragraph;
""" + source[source.index("struct Button<"):source.index("fn run(mut terminal:")]
    rust += source[source.index("fn render(frame:"):source.index("fn handle_key_event(")]
    draw = """
        let options = [State::Normal,State::Selected,State::Active];
        let buttons = [options[state%3],options[state/3%3],options[state/9]];
        let rendered = term.draw(|frame| render(frame,buttons)).unwrap();"""
    view = """
        let options = [State.Normal,State.Selected,State.Active];
        let n = state[1];
        let buttons = Buttons { states: [options[n%3],options[n/3%3],options[n/9]], .. };
        assert(t.draw() { frame => buttons_frame(frame,buttons); });"""
    return compare_frames("custom_buttons", [(0,i) for i in range(27)], rust, draw, program, view,
                          sizes=[(1,1),(4,2),(10,3),(17,4),(30,5),(40,6),(45,5),(80,24)])


def input_frames(upstream):
    apps = upstream / "examples/apps"
    editor = (apps / "user-input/src/main.rs").read_text()
    form = (apps / "input-form/src/main.rs").read_text()
    program = (TESTS.parent / "examples/input.k").read_text().split("fn snapshots()")[0]
    program = program.replace('import ktui from "..";', 'import ktui from "../..";')
    # Keep upstream editing, focus, field validation, layout and rendering.
    # Substitute only a local key representation and omit serde annotations.
    rust = """
use ratatui_core::{backend::TestBackend,buffer::Buffer,terminal::{Terminal,Frame},
    layout::{Layout,Constraint,Offset,Rect,Position},text::{Text,Line,Span},
    style::{Color,Style,Modifier,Stylize},widgets::Widget};
use ratatui_widgets::{block::Block,list::{List,ListItem},paragraph::Paragraph};
enum KeyCode { Tab, Char(char), Backspace, Up, Down }
struct KeyEvent { code: KeyCode }
""" + editor[editor.index("struct App {"):editor.index("    fn run(")]
    rust += editor[editor.index("    fn render(&self, frame:"):]
    fields = form[form.index("struct InputForm {"):]
    rust += fields.replace(", Serialize", "").replace("#[serde(skip)]", "")
    draw = """
        let mut editor = App::new();
        let mut form = InputForm::default();
        if app == 0 {
            if state > 0 { editor.input_mode = InputMode::Editing; }
            if state >= 2 {
                for c in "ac".chars() { editor.enter_char(c); }
                editor.move_cursor_left();
                editor.enter_char('b');
            }
            if state >= 3 { editor.delete_char(); editor.move_cursor_right(); }
            if state >= 4 { editor.submit_message(); }
            if state >= 5 {
                editor.enter_char('界');
                editor.submit_message();
                editor.input_mode = InputMode::Normal;
            }
        } else {
            for c in ["","Ada","Ada|Li","Ada|Li|1309+-","Ada|Li|42<|!"][state].chars() {
                let code = match c {
                    '|' => KeyCode::Tab, '+' => KeyCode::Up, '-' => KeyCode::Down,
                    '<' => KeyCode::Backspace, c => KeyCode::Char(c)
                };
                form.on_key_press(KeyEvent{code});
            }
        }
        let rendered = term.draw(|frame| if app == 0 { editor.render(frame) }
            else { form.render(frame) }).unwrap();"""
    view = """
        var editor = Editor { active: state[1] > 0, .. };
        var form = Form { .. };
        if state[0] == 0 {
            if state[1] >= 2 {
                editor.insert("ac");
                editor.edit(ktui::KeyCode.Left);
                editor.insert("b");
            }
            if state[1] >= 3 { editor.edit(ktui::KeyCode.Backspace); editor.edit(ktui::KeyCode.Right); }
            if state[1] >= 4 { editor.edit(ktui::KeyCode.Enter); }
            if state[1] >= 5 {
                editor.insert("界");
                editor.edit(ktui::KeyCode.Enter);
                editor.edit(ktui::KeyCode.Esc);
            }
            assert(t.draw() { f => render(f,editor); });
        } else {
            let keys = ["","Ada","Ada|Li","Ada|Li|1309+-","Ada|Li|42<|!"];
            for c in keys[state[1]] {
                match c {
                    '|' => form.edit(ktui::KeyCode.Tab),
                    '+' => form.edit(ktui::KeyCode.Up),
                    '-' => form.edit(ktui::KeyCode.Down),
                    '<' => form.edit(ktui::KeyCode.Backspace),
                    _ => form.edit(ktui::KeyCode.Char { ch: c }),
                }
            }
            assert(t.draw() { f => render(f,form); });
        }"""
    states = [(0,i) for i in range(6)] + [(1,i) for i in range(5)]
    return compare_frames("input_apps", states, rust, draw, program, view,
                          sizes=[(1,1),(4,3),(10,4),(16,5),(23,7),(40,10),(80,24)], cursor=True)


def compare_frames(name, states, rust, draw, program, view, sizes=None, cursor=False):
    sizes = sizes or [(1,1),(4,3),(10,4),(23,7),(40,10),(80,24),(145,30)]
    labels = [f"{name} {app}/{state} {w}x{h}" for app,state in states for w,h in sizes]
    # At narrow widths the K editor scrolls and hides out-of-bounds cursors.
    rust_cursor = """
            if w >= 16 && h >= 5 {
                let b = term.backend();
                if b.cursor_visible() {
                    let p = b.cursor_position();
                    print!("cursor={},{}|",p.x,p.y);
                } else { print!("hidden|"); }
            }""" if cursor else ""
    k_cursor = """
            if size[0] >= 16 && size[1] >= 5 {
                if t.cursor_visible { format(out,"cursor=",t.cursor_position.x,",",t.cursor_position.y,"|"); }
                else { out.append("hidden|"); }
            }""" if cursor else ""
    return labels, rust + RUST_COLOR + """
fn main() {
    let replay: Vec<usize> = std::env::args().skip(1).map(|s| s.parse().unwrap()).collect();
    let mut index = 0;
    for (app,state) in %s {
        let _ = app;
        for (w,h) in %s {
            let current = index;
            index += 1;
            if !replay.is_empty() && !replay.contains(&current) { continue; }
            let mut term = Terminal::new(TestBackend::new(w,h)).unwrap();
            %s
            for c in &rendered.buffer.content {
                print!("{}:{},{},{}|",c.symbol(),color(c.fg),color(c.bg),c.modifier.bits());
            }
            %s
            println!();
        }
    }
}
""" % (states, sizes, draw, rust_cursor), program + K_COLOR + """
fn main() {
    let sizes = %s;
    let states = %s;
    for state in states {
        for size in sizes {
            var t = ktui::Terminal { .. };
            ktui::terminal(t,size[0],size[1]);
            defer t.restore();
            var out: u8[>..] = [];
            %s
            // Storage after the visible cells holds continuation chunks.
            for c in t.current.content[..t.current.area.area()] {
                // K tracks wide continuations explicitly. Rust retains a blank.
                if c.skip && c.symbol.len == 0 { out.push(' '); }
                else {
                    out.append(c.symbol);
                    for tail in t.current.symbol_tail(c) { out.append(tail.symbol); }
                }
                format(out,":",color(c.style.fg),",",color(c.style.bg),",",c.style.effective_modifiers(),"|");
            }
            %s
            print(out);
        }
    }
}
""" % (json.dumps(sizes), json.dumps(states), view, k_cursor)


def widget_rows(cases, sizes, scrolls=()):
    labels = [f"{name} {w}x{h}" for name, _, _ in cases for w, h in sizes]
    rust, k = [], []
    for i, (name, r_widget, k_widget) in enumerate(cases):
        if name.startswith(("Calendar","Shadow","Measure","SpanTable","BarProbe","ChartProbe")):
            rust.append(f"{i} => {{ {r_widget} }},")
            k.append(f"{i} => {{ {k_widget} }},")
        elif name == "Clear":
            rust.append(f'{i} => {{ buf.set_string(2,3,"xx",ratatui_core::style::Style::default()); Widget::render({r_widget},area,&mut buf); }},')
            k.append(f'{i} => {{ t.current.set_string(2,3,"xx",ktui::style()); frame.render_widget({k_widget},area); }},')
        elif name.startswith("Scrollbar"):
            length, pos, viewport = scrolls[int(name[9:] or "0")]
            rust.append(f"{i} => {r_widget}.render(area,&mut buf,&mut scrollbar::ScrollbarState::new({length}).position({pos}).viewport_content_length({viewport})),")
            k.append(f"{i} => {{ var state = ktui::ScrollbarState {{ content_length: {length}, position: {pos}, viewport_content_length: {viewport} }}; ktui::render_scrollbar_state(t.current,area,{k_widget},state); }},")
        elif name.startswith(("Map","Polygon")) or name == "Layers":
            rust.append(f"{i} => Widget::render({r_widget},area,&mut buf),")
            k.append(f"{i} => {{ {k_widget} }},")
        elif name.endswith("Navigation"):
            kind = name.removesuffix("Navigation")
            rust.append(f"{i} => {{ let mut state = {kind.lower()}::{kind}State::default();")
            k.append(f"{i} => {{ var state = ktui::{kind}State {{ .. }};")
            for action in ("select_next", "select_last", "select_previous", "select_first", "select_next"):
                rust.append(f"buf.reset(); state.{action}(); StatefulWidget::render({r_widget},area,&mut buf,&mut state);")
                rust.append('print!("{},{}|",state.selected().unwrap(),state.offset());')
                k.append(f"t.current.reset(); state.{action}(); frame.render_stateful_widget({k_widget},state,area);")
                k.append('format(out,state.selected,",",state.offset,"|");')
            rust.append("},")
            k.append("},")
        else:
            rust.append(f"{i} => Widget::render({r_widget},area,&mut buf),")
            k.append(f"{i} => frame.render_widget({k_widget},area),")
    return labels, """
#[allow(unused_imports)]
use ratatui_core::{buffer::Buffer,layout::{Constraint,Rect},style::Color,widgets::{StatefulWidget,Widget}};
use ratatui_widgets::*;
""" + RUST_COLOR + """
fn main() {
    for n in 0..%d {
        for (w,h) in %s {
            let area = Rect::new(2,3,w,h);
            let mut buf = Buffer::empty(area);
            match n {
                %s
                _ => unreachable!(),
            }
            for c in buf.content {
                print!("{}:{},{},{}|",c.symbol(),color(c.fg),color(c.bg),c.modifier.bits());
            }
            println!();
        }
    }
}
""" % (len(cases), sizes, "\n".join(rust)), """
import ktui from "../..";
""" + K_COLOR + """
fn main() {
    let sizes = %s;
    for n in %d {
        for size in sizes {
            let area = ktui::rect(2,3,size[0],size[1]);
            var t = ktui::Terminal { .. };
            ktui::terminal_with_options(t,40,24,ktui::fixed_options(area));
            var out: u8[>..] = [];
            var frame = t.get_frame();
            match n {
                %s
                _ => assert(false),
            }
            for i in area.area() {
                let c = t.current.content[i];
                if c.skip && c.symbol.len == 0 { out.push(' '); } else { out.append(c.symbol); }
                format(out,":",color(c.style.fg),",",color(c.style.bg),",",c.style.effective_modifiers(),"|");
            }
            print(out);
        }
    }
}
""" % (json.dumps(sizes), len(cases), "\n".join(k))


def backends():
    clears = ["All","AfterCursor","BeforeCursor","CurrentLine","UntilNewLine"]
    cases = [(name, f"b.clear_region(ClearType::{name}).unwrap();", f"b.clear_region(ktui::ClearType.{name});") for name in clears]
    for n in (0,1,2,4,7):
        cases.append((f"append {n}",f"b.append_lines({n}).unwrap();",f"b.append_lines({n});"))
        for top,end in ((0,3),(0,2),(1,4),(2,3)):
            for direction in ("up","down"):
                fn = "scroll_region_" + direction
                cases.append((f"{fn} {top}..{end} {n}",f"b.{fn}({top}..{end},{n}).unwrap();",f"b.{fn}({top},{end},{n});"))
    cases.append(("resize", "b.append_lines(4).unwrap(); b.resize(3,4);", "b.append_lines(4); b.resize(3,4);"))
    cases.append(("save", "b.save_cursor_position().unwrap(); b.set_cursor_position((0,0)).unwrap(); b.restore_cursor_position().unwrap();",
                  "b.save_cursor(); b.set_cursor_position(ktui::Position { .. }); assert(b.restore_cursor());"))
    labels = [f"{name} cursor {x},{y}" for name,_,_ in cases for x in range(4) for y in range(3)]
    return labels, """
use ratatui_core::backend::{Backend,TestBackend,ClearType,ScrollByRegion};
fn main() {
    for i in 0..%d { for x in 0..4 { for y in 0..3 {
        let mut b=TestBackend::with_lines(["abcd","efgh","ijkl"]);
        b.set_cursor_position((x,y)).unwrap();
        b.show_cursor().unwrap(); b.hide_cursor().unwrap(); b.show_cursor().unwrap();
        match i { %s _=>unreachable!() }
        let pos=b.cursor_position();
        print!("{},{},{},{},{},{}|",pos.x,pos.y,b.cursor_visible(),b.cursor_position_query_count(),b.hide_cursor_count(),b.show_cursor_count());
        for buf in [b.buffer(),b.scrollback()] {
            print!("{}x{}:",buf.area.width,buf.area.height);
            for c in &buf.content { print!("{}",c.symbol()); }
        }
        println!();
    }}}
}
""" % (len(cases),"\n".join(f"{i} => {{ {r} }}," for i,(_,r,_) in enumerate(cases))), """
import ktui from "../..";
fn main() {
    for i in %d { for x in 4 { for y in 3 {
        var b = ktui::TestBackend { .. };
        b.with_lines([ktui::raw_line("abcd"),ktui::raw_line("efgh"),ktui::raw_line("ijkl")]);
        b.set_cursor_position(ktui::Position { x as u16,y as u16 });
        b.show_cursor(); b.hide_cursor(); b.show_cursor();
        match i { %s _ => {}, }
        var out: u8[>..] = [];
        format(out,b.position.x,",",b.position.y,",",b.visible,",",b.cursor_position_query_count,",",b.hide_cursor_count,",",b.show_cursor_count,"|");
        fn emit(buf: const ktui::Buffer&) {
            format(out,buf.area.width,"x",buf.area.height,":");
            for j in buf.area.area() { out.append(buf.content[j].symbol); }
        }
        emit(b.screen);
        emit(b.scrollback);
        print(out);
    }}}
}
""" % (len(cases),"\n".join(f"{i} => {{ {k} }}," for i,(_,_,k) in enumerate(cases)))


def sparse_frames():
    """Check committed buffers and device state on both sides of the sparse limit."""
    labels = [f"edits={n} {stage}" for n in range(289)
              for stage in ("text", "style", "steady", "clear")]
    return labels, """
use ratatui_core::{terminal::Terminal,backend::TestBackend,style::{Style,Color}};
fn main() {
    let mut t = Terminal::new(TestBackend::new(32,9)).unwrap();
    for n in 0..=288 {
        for stage in 0..4 {
            let done = t.draw(|f| {
                let style = if stage == 0 { Style::default() } else { Style::default().fg(Color::Red) };
                if stage != 3 {
                    for i in 0..n {
                        let p = (i*73+17)%288;
                        f.buffer_mut().set_string(p%32,p/32,"x",style);
                    }
                }
            }).unwrap();
            let snapshot = done.buffer.clone();
            print!("{}|",done.count);
            for c in &done.buffer.content {
                print!("{}{}",c.symbol(),if c.fg == Color::Red { "r" } else { "-" });
            }
            assert_eq!(&snapshot,t.backend().buffer());
            println!();
        }
    }
}
""", """
import ktui from "../..";
fn paint(f: ktui::Frame&, n: i64, stage: i64) {
    let style = if stage == 0 { ktui::style() } else { ktui::styled(ktui::Color.Red) };
    if stage != 3 {
        for i in n {
            let p = (i*73+17)%288;
            f.buffer.set_string(p%32,p/32,"x",style);
        }
    }
}
fn main() {
    var b = ktui::TestBackend { .. };
    b.test_backend(32,9);
    var t = ktui::Terminal { .. };
    t.terminal_for(b);
    defer t.restore();
    var ansi = ktui::Terminal { .. };
    ansi.terminal(32,9);
    defer ansi.restore();
    for n in 289 {
        for stage in 4 {
            assert(t.draw_cells_to(b) { f => paint(f,n,stage); });
            assert(ansi.draw() { f => paint(f,n,stage); });
            let done = t.completed_frame();
            assert(done.buffer.content[..288] == b.screen.content[..288]);
            assert(done.buffer.content[..288] == ansi.completed_frame().buffer.content[..288]);
            assert(done.count == ansi.completed_frame().count);
            var out: u8[>..] = [];
            format(out,done.count,"|");
            for c in done.buffer.content[..288] {
                out.append(c.symbol);
                out.push(if c.style.fg == ktui::Color.Red { 'r' } else { '-' });
            }
            print(out);
        }
    }
}
"""


def viewports(*, stream=False):
    """Trace inline lifecycle against a real Terminal<TestBackend>."""
    stages = ("open","draw","insert","redraw","height","paint","clear","restore","resize")
    labels = [f"height={h} y={y} known={known} insert={n} next={new} {stage}"
              for h in (0,1,2,4,6) for y in range(4) for known in range(2)
              for n in (0,1,3,7) for new in (0,1,3,6) for stage in stages]
    return labels, """
use ratatui_core::{terminal::{Terminal,TerminalOptions,Viewport},backend::{Backend,TestBackend},
                   buffer::Buffer,layout::{Position,Rect},style::Style};
fn report(t:&mut Terminal<TestBackend>) {
    let f=t.get_frame();
    let a=f.area();
    print!("{},{},{},{},{}|",a.x,a.y,a.width,a.height,f.count());
    let b=t.backend();
    let p=b.cursor_position();
    print!("{},{},{},{},{},{}|",p.x,p.y,b.cursor_visible(),b.cursor_position_query_count(),b.hide_cursor_count(),b.show_cursor_count());
    for buf in [b.buffer(),b.scrollback()] {
        print!("{}x{}:",buf.area.width,buf.area.height);
        for c in &buf.content { print!("{}",c.symbol()); }
    }
    println!();
}
fn paint(b:&mut Buffer,text:&str) {
    for y in b.area.top()..b.area.bottom() { b.set_string(0,y,text,Style::default()); }
}
fn draw(t:&mut Terminal<TestBackend>,show:bool) {
    let size=t.size().unwrap();
    let done=t.draw(|f| {
        let area=f.area();
        paint(f.buffer_mut(),"UI..");
        if show && area.height>0 { f.set_cursor_position((1,area.y)); }
    }).unwrap();
    assert_eq!(done.area,Rect::new(0,0,size.width,size.height));
    assert_eq!(done.count+1,t.get_frame().count());
    report(t);
}
fn main() {
    for h in [0,1,2,4,6] { for y in 0..4 { for known in 0..2 {
        for n in [0,1,3,7] { for new in [0,1,3,6] {
            let mut b=TestBackend::with_lines(["AAAA","BBBB","CCCC","DDDD"]);
            let pos=Position::new(2,y);
            b.set_cursor_position(pos).unwrap();
            let o=TerminalOptions{viewport:Viewport::Inline(h)};
            let mut t=if known==1 { Terminal::with_cursor_position(b,o,pos) }
                      else { Terminal::with_options(b,o) }.unwrap();
            report(&mut t);
            draw(&mut t,true);
            t.insert_before(n,|buf| {
                for (i,text) in ["1111","2222","3333","4444","5555","6666","7777"].iter().take(n as usize).enumerate() {
                    buf.set_string(0,i as u16,text,Style::default());
                }
            }).unwrap();
            report(&mut t);
            draw(&mut t,false);
            // At y=4 a zero-height viewport is just beyond the last row.
            // Ratatui TestBackend::clear_region panics there. Grow before
            // the first clear, and exercise the unexpanded case in K.
            if h==0 && y+n>=4 {
                t.backend_mut().resize(4,5);
                t.autoresize().unwrap();
            }
            t.set_viewport_height(new).unwrap();
            report(&mut t);
            draw(&mut t,true);
            t.clear().unwrap();
            report(&mut t);
            draw(&mut t,false);
            t.backend_mut().resize(5,5);
            t.draw(|f|paint(f.buffer_mut(),"final")).unwrap();
            report(&mut t);
        }}
    }}}
}
""", """
import ktui from "../..";
fn report(t: const ktui::Terminal&, b: const ktui::TestBackend&) {
    let a = t.viewport_area();
    var out: u8[>..] = [];
    format(out,a.x,",",a.y,",",a.width,",",a.height,",",t.frame_count,"|");
    format(out,b.position.x,",",b.position.y,",",b.visible,",",b.cursor_position_query_count,",",b.hide_cursor_count,",",b.show_cursor_count,"|");
    fn emit(buf: const ktui::Buffer&) {
        format(out,buf.area.width,"x",buf.area.height,":");
        for j in buf.area.area() { out.append(buf.content[j].symbol); }
    }
    emit(b.screen);
    emit(b.scrollback);
    print(out);
}
fn paint(b: ktui::Buffer&, text: const u8[:]) {
    for y in (b.area.y as i64)..(b.area.bottom() as i64) { b.set_string(0,y,text,ktui::style()); }
}
fn draw_frame(t: ktui::Terminal&, b: ktui::TestBackend&, show: bool) {
    assert(t.%s(b) { f =>
        let area = f.area();
        paint(f.buffer,"UI..");
        if show && area.height>0 { f.set_cursor_position(ktui::Position { 1,area.y }); }
    });
    assert(t.completed_frame().area == b.screen.area);
    assert(t.completed_frame().count+1 == t.frame_count);
    report(t,b);
}
fn main() {
    for h in [0,1,2,4,6] { for y in 4 { for known in 2 {
        for n in [0,1,3,7] { for new_height in [0,1,3,6] {
            var b = ktui::TestBackend { .. };
            b.with_lines([ktui::raw_line("AAAA"),ktui::raw_line("BBBB"),ktui::raw_line("CCCC"),ktui::raw_line("DDDD")]);
            let pos = ktui::Position { 2,y as u16 };
            b.set_cursor_position(pos);
            var t = ktui::Terminal { .. };
            if known == 1 { t.terminal_for_with_cursor(b,ktui::inline_options(h),pos); }
            else { t.terminal_for(b,ktui::inline_options(h)); }
            defer t.restore();
            report(t,b);
            draw_frame(t,b,true);
            assert(t.insert_before_to(b,n) { buf =>
                let words = ["1111","2222","3333","4444","5555","6666","7777"];
                for i in n { buf.set_string(0,i,words[i],ktui::style()); }
            });
            report(t,b);
            draw_frame(t,b,false);
            if h == 0 && y+n >= 4 {
                b.resize(4,5);
                t.autoresize_to(b);
            }
            assert(t.set_viewport_height_to(b,new_height));
            report(t,b);
            draw_frame(t,b,true);
            assert(t.clear_to(b));
            report(t,b);
            draw_frame(t,b,false);
            b.resize(5,5);
            assert(t.%s(b) { f => paint(f.buffer,"final"); });
            report(t,b);
        }}
    }}}
}
""" % (("draw_cells_to" if stream else "draw_to",)*2)


def streamed_viewports():
    return viewports(stream=True)


def inserted_rows():
    """Direct cell writes can put text behind wide glyphs in inserted rows."""
    symbols = ["x","界","❤️","1️⃣","👩‍💻","界"+"\u0301"*24]
    inputs = json.dumps(symbols,ensure_ascii=False)
    labels = [f"screen={h} viewport={v} y={y} n={n} lead={a!r} tail={b!r}"
              for h in (1,2,4) for v in (0,1,2,4) for y in range(h)
              for n in (1,2,5) for a in symbols for b in symbols]
    return labels, """
use ratatui_core::{terminal::{Terminal,TerminalOptions,Viewport},backend::{Backend,TestBackend}};
fn main() {
    let symbols=%s;
    for h in [1,2,4] { for v in [0,1,2,4] { for y in 0..h {
        for n in [1,2,5] { for a in symbols { for b in symbols {
            let mut device=TestBackend::new(3,h);
            device.set_cursor_position((0,y)).unwrap();
            let mut t=Terminal::with_options(device,TerminalOptions{viewport:Viewport::Inline(v)}).unwrap();
            t.insert_before(n,|grid| {
                for j in 0..n {
                    grid[(0,j)].set_symbol(if j%%2==0 {a} else {"b"});
                    grid[(1,j)].set_symbol("!");
                    grid[(2,j)].set_symbol(b);
                }
            }).unwrap();
            for grid in [t.backend().buffer(),t.backend().scrollback()] {
                for cell in &grid.content { print!("{}|",cell.symbol()); }
                print!("#");
            }
            println!();
        }}}
    }}}
}
""" % inputs, """
import ktui from "../..";
fn emit(grid: const ktui::Buffer&, out: u8[>..]&) {
    for y in grid.area.height { for x in grid.area.width {
        // ktui stores an explicit continuation, Rust keeps a blank cell.
        if grid.cell(x,y).skip { out.append(" "); }
        else { out.append(grid.symbol_at(x,y)); }
        out.push('|');
    }}
    out.push('#');
}
fn main() {
    let symbols = %s;
    for h in [1,2,4] { for v in [0,1,2,4] { for y in h {
        for n in [1,2,5] { for a in symbols { for b in symbols {
            var device = ktui::TestBackend { .. };
            device.test_backend(3,h);
            device.set_cursor_position(ktui::Position { 0,y as u16 });
            var t = ktui::Terminal { .. };
            t.terminal_for(device,ktui::inline_options(v));
            defer t.restore();
            assert(t.insert_before_to(device,n) { grid =>
                for j in n {
                    grid.set_symbol(0,j,if j%%2 == 0 { a } else { "b" });
                    grid.set_symbol(1,j,"!");
                    grid.set_symbol(2,j,b);
                }
            });
            var out: u8[>..] = [];
            emit(device.screen,out);
            emit(device.scrollback,out);
            print(out);
        }}}
    }}}
}
""" % inputs


def gauges():
    return [f'Gauge unicode ratio={i}/100' for i in range(101)], """
use ratatui_core::{buffer::Buffer, widgets::Widget};
use ratatui_widgets::gauge::Gauge;
fn main() {
    for i in 0..=100 {
        let mut buf = Buffer::with_lines(["abcdefghij"]);
        Gauge::default().ratio(i as f64 / 100.).use_unicode(true).label("").render(buf.area, &mut buf);
        println!("{}", buf.content.iter().map(|c| c.symbol()).collect::<String>());
    }
}
""", """
import ktui from "../..";
fn main() {
    for i in 0..101 {
        var buf = ktui::buffer(ktui::rect(0,0,10,1));
        buf.set_string(0,0,"abcdefghij",ktui::style());
        ktui::render_gauge(buf, buf.area, ktui::new_gauge(i / 100.0).with_unicode().with_label(""));
        print(buf.render_to_string());
    }
}
"""


@contextmanager
def progress(label, interval=15):
    start = monotonic()
    done = Event()

    def heartbeat():
        while not done.wait(interval):
            print(f"{label} still running ({monotonic()-start:.0f}s)", flush=True)

    print(f"{label} starting", flush=True)
    thread = Thread(target=heartbeat, daemon=True)
    thread.start()
    try:
        yield
    finally:
        done.set()
        thread.join()
    print(f"{label} finished in {monotonic()-start:.1f}s", flush=True)


def compare_dense(root, probe, labels, verbose, strict, audit=None, name="dense_layouts"):
    """Stress the live solver. Only incomplete timeout attempts may be retried."""
    actual = subprocess.check_output([root / probe], text=True).splitlines()
    if len(actual) != len(labels):
        raise RuntimeError("wrong dense layout probe row count")
    timeouts = [75] if strict else ([2] if name in ("heavy_fills","mixed_fills") else [5,10,20])

    def compare(i):
        command = [root / "target/debug/reference", str(i)]
        attempts = []
        for timeout in timeouts:
            start = monotonic()
            try:
                proc = subprocess.run(command, capture_output=True, timeout=timeout)
                code, out, err = proc.returncode, proc.stdout, proc.stderr
                status = "exit" if code else "matched" if out.decode().splitlines() == [actual[i]] else "different"
            except subprocess.TimeoutExpired as exc:
                code, out, err = None, exc.stdout or b"", exc.stderr or b""
                status = "timeout"
            attempts.append(dict(status=status, limit=timeout, seconds=round(monotonic()-start,6),
                                 exit_code=code, stdout=out.decode(errors="replace"), stderr=err.decode(errors="replace")))
            if status != "timeout":
                break
            print(f"  {labels[i]} reference timed out after {timeout}s", flush=True)
        return dict(index=i, label=labels[i], ktui=actual[i], attempts=attempts)

    counts = dict(matched=0, different=0, exit=0, timeout=0)
    with ThreadPoolExecutor(max_workers=4) as pool:
        jobs = [pool.submit(compare, i) for i in range(len(labels))]
        for count, job in enumerate(as_completed(jobs), 1):
            record = job.result()
            if audit is not None:
                path = audit / f"{name}.{record['index']:02d}.json"
                with path.open("x", encoding="utf-8") as out:
                    json.dump(dict(revision=REV, strict=strict, **record), out, indent=2)
            last = record["attempts"][-1]
            status = last["status"]
            counts[status] += 1
            detail = ""
            if status == "exit":
                detail = f" reference exited with {last['exit_code']} {last['stderr'].strip()}"
            if status == "different":
                detail = f" ratatui={last['stdout']!r} ktui={record['ktui']!r}"
            if verbose or status != "matched":
                print(f"  [{count}/{len(labels)}] {record['label']} {status} ({last['seconds']:.3f}s){detail}",flush=True)
    print(f"{name}: {counts['matched']}/{len(labels)} live comparisons matched, "
          f"{counts['different']} different, {counts['exit']} exits, {counts['timeout']} timeouts")
    return len(labels)-counts["matched"]


class Comparison(NamedTuple):
    total: int
    first: int
    replayed: int
    failed: int


def build_probe(root, name, source):
    # All probes import the same read-only sibling modules. Never share output
    # paths between the running comparison and the compiler looking ahead.
    probe = "probe_" + name
    (root / (probe + ".k")).write_text(source)
    subprocess.run(["k", "build", probe + ".k", "-o", probe], cwd=root, check=True)
    return probe


def write_audit(directory, suite, labels, reference, actual, mismatches, alternatives=None):
    # Keep the first observation even if replay crashes or times out.
    if directory is None:
        return
    stage = "first" if alternatives is None else "replay"
    report = dict(revision=REV, suite=suite.__name__, total=len(labels), differences=[])
    for i in mismatches:
        entry = dict(index=i, label=labels[i], upstream=reference[i], ktui=actual[i])
        if alternatives is not None:
            entry["replays"] = alternatives.get(i, [])
        report["differences"].append(entry)
    path = directory / f"{suite.__name__}.{stage}.json"
    with path.open("x", encoding="utf-8") as out:
        json.dump(report, out, ensure_ascii=False, indent=2)


def run(root, suite, prepared, verbose, strict=False, audit=None):
    labels, rust, build = prepared
    (root / "src/main.rs").write_text(rust)
    subprocess.run(["cargo", "build", "--quiet", "--target-dir", "target"], cwd=root, check=True)
    probe = build.result()

    def checked_reference(command):
        # Random pivot choices in the pinned solver can stall optimization.
        # Restart only incomplete, timed-out runs, never a completed comparison.
        for attempt in range(3):
            try:
                return subprocess.check_output(command, encoding="utf-8", timeout=75).splitlines()
            except subprocess.TimeoutExpired as exc:
                count = (exc.output or b"").count(b"\n")
                if len(command) == 1:
                    index = count
                else:
                    per_case = 32 if suite in (grid, flanking_lengths) else 1
                    offset = 1 + count // per_case
                    index = int(command[offset]) if offset < len(command) else len(labels)
                label = labels[index] if index < len(labels) else "end of output"
                print(f"{suite.__name__} reference timeout on attempt {attempt+1} after {count} rows; "
                      f"next expected input {index} {label}", flush=True)
                if strict or attempt == 2:
                    raise

    if suite in (dense_layouts,heavy_fills,mixed_fills):
        # Live results may follow a timeout. Report them separately.
        return compare_dense(root, probe, labels, verbose, strict, audit, suite.__name__)

    def rows(binary):
        command = [root / binary]
        if binary == "target/debug/reference":
            out = checked_reference(command)
        else:
            out = subprocess.check_output(command, encoding="utf-8").splitlines()
        if len(out) != len(labels):
            raise RuntimeError(f"{binary} produced {len(out)} rows, expected {len(labels)}")
        return out

    reference, actual = rows("target/debug/reference"), rows(probe)
    mismatches = [i for i, value in enumerate(actual) if value != reference[i]]
    print(f"{suite.__name__}: {len(labels)-len(mismatches)}/{len(labels)} matched on first run")
    write_audit(audit, suite, labels, reference, actual, mismatches)
    diagnose = bool(mismatches) and (not strict or audit is not None)
    diffs = []
    # Kasuari can choose different optima in separate runs. Require a complete
    # matching row from exactly the same input, never mix individual coordinates.
    alternatives = {}
    if suite in (grid,flanking_lengths) and diagnose:
        command = [root / "target/debug/reference", *map(str, mismatches)]
        replay = checked_reference(command)
        if len(replay) != 32 * len(mismatches):
            raise RuntimeError("reference replay row count changed")
        for n, index in enumerate(mismatches):
            alternatives[index] = replay[32*n:32*(n+1)]
    if (suite in (isolated_lengths,length_runs,anchored_lengths,overlapping_lengths,overlapping_minima,mixed_shortages,proportional_shortages,zero_fills,zero_runs,zero_overlaps,legacy_overlaps,signed_minima,weighted_boundaries,wide_ratios,fixed_ratios,overlap_ratios,distributed_ratios,long_layouts) or suite.__name__ == "flex_app") and diagnose:
        # Repeated layout solves can be expensive. Stop replaying a row once it matches.
        alternatives = {i:[] for i in mismatches}
        pending = mismatches
        for _ in range(32):
            command = [root / "target/debug/reference", *map(str,pending)]
            replay = checked_reference(command)
            if len(replay) != len(pending):
                raise RuntimeError(f"{suite.__name__} replay row count changed")
            for i,row in zip(pending,replay):
                alternatives[i].append(row)
            pending = [i for i in pending if actual[i] not in alternatives[i]]
            if not pending:
                break
    write_audit(audit, suite, labels, reference, actual, mismatches, alternatives)
    for i in mismatches:
        if actual[i] in alternatives.get(i, ()):
            if verbose and suite.__name__ == "flex_app":
                print(f"  upstream variant {labels[i]} (complete frame)")
            elif verbose:
                print(f"  upstream variant {labels[i]} first={reference[i]!r} replay={actual[i]!r}")
        else:
            diffs.append((labels[i], reference[i], actual[i]))
    if alternatives:
        print(f"  {len(mismatches)-len(diffs)} upstream variants, {len(diffs)} unresolved")
    for case, expected, actual in (diffs if verbose else diffs[:4]):
        if case.startswith(("flex_app ", "demo2_app ", "demo_app ", "border_edges ", "constraints_app ", "constraint_explorer ", "colors_rgb ", "error_apps ", "chart_app ", "canvas_app ", "mouse_drawing ", "circle ", "table_app ", "surface_app ", "tea_app ", "inline_app ", "inline_resizable ", "hyperlink ", "paragraphs ", "gauge_app ", "todo ", "scrollbars ", "custom_buttons ", "input_apps ", "gallery ", "advanced_widget ", "release_header ", "color_explorer ", "github ", "widget_container ")):
            cells = zip_longest(expected.split("|"), actual.split("|"))
            first = next(((i,a,b) for i,(a,b) in enumerate(cells) if a!=b), None)
            print(f"  {case} first differing cell (index, ratatui, ktui)={first}")
            continue
        print(f"  {case}  ratatui={expected!r} ktui={actual!r}")
    return Comparison(len(labels), len(labels)-len(mismatches),
                      len(mismatches)-len(diffs), len(diffs))


def main():
    def constraints_app():
        return constraints_frames(upstream)

    def constraint_explorer():
        return editor_frames(upstream)

    def colors_rgb():
        return rgb_frames(upstream)

    def error_apps():
        return error_frames(upstream)

    def flex_app():
        return flex_frames(upstream)

    def demo2_app():
        return demo2_frames(upstream)

    def surface_app():
        return surface_frames(upstream)

    def demo_app():
        return dashboard_frames(upstream)

    def chart_app():
        return chart_frames(upstream)

    def canvas_app():
        return canvas_frames(upstream)

    def mouse_drawing():
        return mouse_frames(upstream)

    def inline_app():
        return inline_frames(upstream)

    def inline_resizable():
        return resizable_frames(upstream)

    def hyperlink():
        return hyperlink_frames(upstream)

    def gauge_app():
        return gauge_frames(upstream)

    def table_app():
        return table_frames(upstream)

    def tea_app():
        return tea_frames(upstream)

    def scrollbars():
        return scrollbar_frames(upstream)

    def todo():
        return todo_frames(upstream)

    def custom_buttons():
        return button_frames(upstream)

    def input_apps():
        return input_frames(upstream)

    def advanced_widget():
        return square_frames(upstream)

    def release_header():
        return release_frames(upstream)

    def color_explorer():
        return color_frames(upstream)

    def applications():
        return app_frames(upstream)

    def github():
        return github_frames(upstream)

    def widget_container():
        return container_frames(upstream)

    suites = (geometry, layouts, overlapping_pairs, legacy_overlaps, signed_minima, weighted_boundaries, wide_ratios, fixed_ratios, overlap_ratios, aligned_ratios, distributed_ratios, isolated_lengths, length_runs, anchored_lengths, overlapping_lengths, overlapping_minima, heavy_fills, mixed_fills, mixed_shortages, proportional_shortages, zero_fills, zero_runs, zero_overlaps, capped_minima, flanking_lengths, grid, long_layouts, buffers, ascii_buffers, wide_buffers, backends, sparse_frames, viewports, streamed_viewports, inserted_rows, widget_refs, collection_windows, collection_navigation, rich_text, owned_text, line_composer, text_display, text_windows, paragraphs, paragraph_edges, paragraph_scroll,
              gauges, indicator_edges, bar_edges, widgets, block_titles, border_edges, chart_edges, chart_overlays, canvas_segments, canvas_fills, canvas_circles, calendars, calendar_events, applications, advanced_widget, color_explorer, release_header, github, widget_container, input_apps, custom_buttons, table_app, tea_app, scrollbars, todo, gauge_app, hyperlink, inline_app, inline_resizable, canvas_app, mouse_drawing, chart_app, error_apps, colors_rgb, constraint_explorer, constraints_app, demo_app, demo2_app, flex_app, surface_app, dense_layouts)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--suite", action="append", choices=[s.__name__ for s in suites],
                        help="only run this comparison group (repeat for multiple groups)")
    parser.add_argument("upstream", type=Path)
    parser.add_argument("--verbose", action="store_true")
    parser.add_argument("--jobs", type=int, default=1, metavar="N",
                        help="compile up to N K probes concurrently, compare in order (default 1)")
    parser.add_argument("--audit-dir", type=Path,
                        help="save first differences, ordered replays and dense solver attempts in a new directory; strict still fails on any difference")
    parser.add_argument("--strict", action="store_true", help="fail on any first-run difference")
    parser.add_argument("--live-dense", action="store_true",
                        help="also stress the upstream solver on 24 dense, 480 heavy Fill and 384 mixed Fill cases")
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be a positive integer")
    # verify.sh always certifies dense and heavy Fill cases. Direct solving
    # is separately selectable because the pinned solver can hang or panic.
    if not args.suite and not args.strict and not args.live_dense:
        suites = tuple(s for s in suites if s not in (dense_layouts,heavy_fills,mixed_fills))
    upstream = args.upstream.resolve()
    rev = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=upstream, text=True).strip()
    if rev != REV or subprocess.check_output(["git", "status", "--porcelain"], cwd=upstream):
        parser.error(f"expected clean ratatui checkout at {REV}")
    if args.audit_dir is not None:
        args.audit_dir.mkdir(parents=True)
    with tempfile.TemporaryDirectory(dir=TESTS) as tmp:
        root = Path(tmp)
        (root / "src").mkdir()
        shutil.copy(upstream / "Cargo.lock", root)
        # lists.k resolves its sibling imports relative to the generated K probe.
        if not args.suite or {"github","scrollbars","todo","tea_app","table_app"}.intersection(args.suite):
            for module in ("pulls.k","tea_data.k","terminal_theme.k"):
                shutil.copy(TESTS.parent / "examples" / module, root)
        if not args.suite or {"gauge_app","constraint_explorer","constraints_app","flex_app"}.intersection(args.suite):
            shutil.copy(TESTS.parent / "examples/terminal_theme.k",root)
            flex = (TESTS.parent / "examples/flex_data.k").read_text()
            (root / "flex_data.k").write_text(flex.replace('from "..";','from "../..";'))
        manifest = '[package]\nname="reference"\nversion="0.1.0"\nedition="2024"\n[dependencies]\n'
        if not args.suite or "surface_app" in args.suite:
            manifest += 'colorgrad = {version="=0.9.0",features=["preset"]}\n'
        crates = ["ratatui-core", "ratatui-widgets", "ratatui-calendar"]
        if not args.suite or {"inline_app","inline_resizable"}.intersection(args.suite):
            crates.append("ratatui-macros")
        if not args.suite or "wide_buffers" in args.suite:
            crates.append("ratatui-crossterm")
        for crate in crates:
            features = ',features=["unstable-rendered-line-info"]' if crate == "ratatui-widgets" else ""
            manifest += f'{crate} = {{path={json.dumps(str(upstream / crate))}{features}}}\n'
        if not args.suite or "demo2_app" in args.suite:
            data = (TESTS.parent / "examples/demo2_data.k").read_text()
            (root / "demo2_data.k").write_text(data.replace('from "..";','from "../..";'))
            manifest += 'rand = "0.10"\nrand_chacha = "0.10"\nindoc = "2"\n'
        if not args.suite or {"demo2_app","table_app"}.intersection(args.suite):
            manifest += 'unicode-width = "0.2.3"\n'
        if not args.suite or {"widget_refs","widget_container","advanced_widget","demo_app","demo2_app","flex_app","tea_app","table_app","surface_app"}.intersection(args.suite):
            manifest += f'ratatui = {{path={json.dumps(str(upstream / "ratatui"))},default-features=false,features=["unstable-widget-ref","widget-calendar"]}}\n'
        if not args.suite or {"color_explorer","hyperlink","canvas_app","constraint_explorer","demo2_app"}.intersection(args.suite):
            manifest += 'itertools = "0.15"\n'
        if not args.suite or {"colors_rgb","demo2_app"}.intersection(args.suite):
            manifest += 'palette = {version="=0.7.7",default-features=false,features=["libm"]}\n'
        if not args.suite or {"constraint_explorer","constraints_app","demo2_app","flex_app"}.intersection(args.suite):
            manifest += 'strum = {version="0.28",features=["derive"]}\n'
        if not args.suite or {"error_apps","constraint_explorer","surface_app"}.intersection(args.suite):
            manifest += 'crossterm = "0.29"\n'
        if not args.suite or "mouse_drawing" in args.suite:
            manifest += 'line_drawing = "=1.0.1"\n'
        if not args.suite or "line_composer" in args.suite:
            # The pinned implementation is private. Compile its exact source
            # as a sibling module without changing the upstream checkout.
            shutil.copy(upstream / "ratatui-widgets/src/reflow.rs", root / "src")
            manifest += 'unicode-segmentation = "=1.13.3"\n'
        manifest += 'jiff = {version="1.0.0", default-features=false}\n'
        # Pairwise constraints exercise the upstream solver thousands of times.
        # Keep debug assertions and overflow checks in the reference program.
        manifest += '[profile.dev.package.kasuari]\nopt-level=3\n'
        (root / "Cargo.toml").write_text(manifest)
        comparisons = []
        live_failures = 0
        selected = [s for s in suites if not args.suite or s.__name__ in args.suite]
        # Bound lookahead as well as worker count. Only the main thread writes
        # Cargo sources, invokes the upstream solver or records test results.
        pending = {}
        with ThreadPoolExecutor(max_workers=min(args.jobs,len(selected))) as pool:
            for index, suite in enumerate(selected):
                with progress(f"[{index+1}/{len(selected)}] {suite.__name__}"):
                    while len(pending) < min(args.jobs,len(selected)-index):
                        upcoming = selected[index+len(pending)]
                        labels, rust, source = upcoming()
                        pending[upcoming] = (labels, rust, pool.submit(
                            build_probe, root, upcoming.__name__, source))
                    result = run(root, suite, pending.pop(suite), args.verbose, args.strict, args.audit_dir)
                    if suite in (dense_layouts,heavy_fills,mixed_fills):
                        live_failures += result
                    else:
                        comparisons.append(result)
        failures = sum(result.failed for result in comparisons)
        if comparisons:
            total = sum(result.total for result in comparisons)
            first = sum(result.first for result in comparisons)
            variants = sum(result.replayed for result in comparisons)
            print(f"{len(comparisons)} suites: {first}/{total} matched on first run, "
                  f"{variants} upstream variants, {failures} unresolved")
        strict_differences = sum(result.total-result.first for result in comparisons) if args.strict else 0
        if strict_differences:
            print(f"strict comparison failed: {strict_differences} first-run differences")
        return int(failures > 0 or live_failures > 0 or strict_differences > 0)


if __name__ == "__main__":
    raise SystemExit(main())
