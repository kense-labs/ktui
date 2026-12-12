"""Compare Start boundaries at exact half-hundredths on a clean Ratatui checkout."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

SPACINGS = (0,1,2,7,31,1000)
OVERLAPS = (-31,-7,-2,-1)


RUST = """
use ratatui_core::layout::{Constraint::*, Flex, Layout, Rect};

fn probe<const N: usize>(cs: [ratatui_core::layout::Constraint; N], width: u32,
                         index: &mut usize, replay: &[usize]) {
    'spacing: for gap in GAPS {
        let extent = width as i32 + i32::from(gap)*(N as i32-1);
        if extent <= 0 { continue; }
        let mut start = 0;
        for c in cs {
            let size = match c { Ratio(n,200) => (width*n) as i32, Max(0) => 0, _ => unreachable!() };
            if start < 0 || start+size > extent*200 { continue 'spacing; }
            start += size + i32::from(gap)*200;
        }
        let row = *index;
        *index += 1;
        if !replay.is_empty() && replay.binary_search(&row).is_err() { continue; }
        let area = Rect::new(0,0,extent as u16,1);
        let spec = Layout::horizontal(cs).flex(Flex::Start).spacing(gap);
        let (panes,gaps) = spec.split_with_spacers(area);
        for p in panes.iter().chain(gaps.iter()) { print!("{},{}|",p.x,p.width); }
        println!();
    }
}

fn main() {
    let replay: Vec<usize> = std::env::args().skip(1).map(|s| s.parse().unwrap()).collect();
    let mut index = 0;
    for w in 1..=200u32 {
        for s in 2..200 {
            if w*s%200 != 99 { continue; }
            for a in 1..s {
                let first = Ratio(a,200);
                let second = Ratio(s-a,200);
                for last in [Ratio(200-s,200), Max(0)] {
                    probe([first,second,last],w,&mut index,&replay);
                }
                if a+1 < s {
                    let b = (s-a)/2;
                    let cs = [first,Ratio(b,200),Ratio(s-a-b,200),Max(0)];
                    probe(cs,w,&mut index,&replay);
                }
            }
        }
    }
}
"""

K = """
import ktui from "../..";

fn emit(cs: const ktui::Constraint[:], width: i64) {
    for gap in GAPS {
        let extent = width+gap*(cs.len-1);
        if extent <= 0 { continue; }
        var start = 0;
        var fits = true;
        for c in cs {
            let size = match c { Ratio r => width*r.numerator, _ => 0, };
            if start < 0 || start+size > extent*200 { fits = false; break; }
            start += size + gap*200;
        }
        if !fits { continue; }
        let area = ktui::rect(0,0,extent,1);
        let layout = ktui::horizontal(cs).with_spacing(gap);
        write_frame(layout,area);
        if BOTH { write_frame(layout.with_ties(ktui::LayoutTies.Rational),area); }
    }
}
fn write_frame(layout: ktui::Layout, area: ktui::Rect) {
    let panes,gaps = layout.split_with_spacers(area);
    var out: u8[>..] = [];
    for p in panes {format(out,p.x,",",p.width,"|");}
    for p in gaps {format(out,p.x,",",p.width,"|");}
    print(out);
}
fn main() {
    for w in 1..201 {
        for s in 2..200 {
            if w*s%200 != 99 { continue; }
            for a in 1..s {
                let first = ktui::ratio(a,200);
                let second = ktui::ratio(s-a,200);
                for last in [ktui::ratio(200-s,200),ktui::constraint_max(0)] {
                    emit([first,second,last],w);
                }
                if a+1 < s {
                    let b = (s-a)/2;
                    let cs = [first,ktui::ratio(b,200),ktui::ratio(s-a-b,200),ktui::constraint_max(0)];
                    emit(cs,w);
                }
            }
        }
    }
}
"""


def rust_probe(gaps):
    return RUST.replace("GAPS", "["+",".join(f"{g}i16" for g in gaps)+"]")


def native_probe(gaps, both=True):
    return K.replace("GAPS", str(list(gaps))).replace("BOTH", str(both).lower())


def cases():
    for width in range(1,201):
        for total in range(2,200):
            if width*total%200 != 99:
                continue
            for first in range(1,total):
                yield width, (first,total-first), "remainder"
                yield width, (first,total-first), "max"
                if first+1 < total:
                    second = (total-first)//2
                    yield width, (first,second,total-first-second), "max"


def fitting_cases(gaps):
    # Only compare the closed-form solution when every unrounded pane
    # fits. With overlap a pane can escape either edge of the viewport.
    for width, ns, last in cases():
        parts = (*ns, 200-sum(ns) if last == "remainder" else 0)
        for gap in gaps:
            extent = width+len(ns)*gap
            if extent > 0 and all(0 <= width*sum(parts[:i])+200*i*gap and
                                  width*sum(parts[:i+1])+200*i*gap <= 200*extent
                                  for i in range(len(parts))):
                yield width, ns, last, gap


def rational_frame(width, numerators, last, gap):
    # All targets fit. Round each cumulative position once and leave
    # the unused space after Max(0) in the trailing spacer.
    points = [0]
    total = 0
    for numerator in numerators:
        total += numerator
        points.append((width*total+101)//200)
    points.append(width if last == "remainder" else points[-1])
    panes = [(a+i*gap,b-a) for i,(a,b) in enumerate(zip(points,points[1:]))]
    gaps = [(0,0)] + [(x+i*gap,max(0,gap)) for i,x in enumerate(points[1:-1])]
    gaps.append((points[-1]+gap*len(numerators),width-points[-1]))
    return "".join(f"{x},{size}|" for x,size in panes+gaps)


def main():
    import parity
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    upstream = parser.parse_args().upstream.resolve()
    if (subprocess.check_output(["git","rev-parse","HEAD"], cwd=upstream, text=True).strip() != parity.REV
            or subprocess.check_output(["git","status","--porcelain"], cwd=upstream)):
        parser.error(f"expected clean Ratatui checkout at {parity.REV}")
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        root = Path(tmp)
        (root / "src").mkdir()
        (root / "src/main.rs").write_text(rust_probe(SPACINGS))
        (root / "edges.k").write_text(native_probe(SPACINGS))
        shutil.copy(upstream / "Cargo.lock", root)
        core = json.dumps(str(upstream / "ratatui-core"))
        (root / "Cargo.toml").write_text(f'''[package]
name="fixed_ratio_edges"
version="0.1.0"
edition="2024"
[dependencies]
ratatui-core={{path={core}}}
[profile.dev.package.kasuari]
opt-level=3
''')

        def run(command):
            output = subprocess.check_output(command, cwd=root, text=True)
            return output.splitlines()

        reference = run(["cargo","run","--quiet"])
        native = run(["k","run","edges.k","--debug"])
        (root / "edges.k").write_text(native_probe(OVERLAPS))
        overlaps = run(["k","run","edges.k","--debug"])
    negative = list(fitting_cases(OVERLAPS))
    if len(negative) != 59579 or len(overlaps) != 2*len(negative):
        raise ValueError("incomplete overlap boundary scan")
    inputs = list(fitting_cases(SPACINGS))
    if len(native) != 2*len(inputs) or len(reference) != len(inputs) or len(inputs) != 6*23681:
        raise ValueError("incomplete Start boundary scan")
    for case, actual in zip(inputs+negative, native[1::2]+overlaps[1::2]):
        model = rational_frame(*case)
        if actual != model:
            raise ValueError(f"rational frame for {case}: K {actual} != model {model}")
    print(f"{len(inputs)+len(negative)} rational Start frames matched the integer model")
    errors = []
    rational = matched = 0
    for case, found, expected in zip(inputs, native[::2], reference):
        width, numerators, _, gap = case
        def end(row):
            parts = row.rstrip("|").split("|")
            if len(parts) != 2*(len(numerators)+1)+1:
                raise ValueError(f"incomplete frame for {case}")
            return sum(map(int, parts[len(numerators)-1].split(",")))
        rational += (width*sum(numerators)+101)//200 + gap*(len(numerators)-1) == end(expected)
        matched += end(found) == end(expected)
        if found != expected:
            errors.append((case,found,expected))
    print(f"{len(inputs)} Start endpoints: rational {rational}, K {matched} matched, {len(inputs)-len(errors)} full frames matched")
    if errors:
        raise SystemExit(f"{len(errors)} different frames, first (case, K, reference): {errors[0]}")


if __name__ == "__main__":
    main()
