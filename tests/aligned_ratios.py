"""End and Center layouts whose fixed ratios hit a half-hundredth cell tie."""
from itertools import accumulate


def cases():
    # Coordinates use 1/400 of a column to represent centered half-surpluses.
    for w in range(1,201):
        for a in range(1,200,13):
            for b in range(1,201-a):
                for cap in (0,2):
                    left = (200-a-b)*w-200*cap
                    if left < 0:
                        continue
                    for mode,lead in (("End",2*left),("Center",left)):
                        sizes = [2*a*w,2*b*w,400*cap]
                        ends = list(accumulate(sizes,initial=lead))
                        if not any(x%400 == 198 for x in ends):
                            continue
                        for gap in (-1,0,1,7):
                            width = w+2*gap
                            if width > 0 and all(0 <= ends[i]+400*i*gap and
                                                  ends[i+1]+400*i*gap <= 400*width for i in range(3)):
                                yield w,a,b,cap,mode,gap


RUST = """
use ratatui_core::layout::{Constraint::*, Flex, Layout, Rect};
fn main() {
    let replay: Vec<usize> = std::env::args().skip(1).map(|s| s.parse().unwrap()).collect();
    let mut index = 0;
    for w in 1..=200i32 {
        for a in (1..200).step_by(13) {
            for b in 1..=200-a {
                for cap in [0,2] {
                    let left = (200-a-b)*w-200*cap;
                    if left < 0 { continue; }
                    for (mode,lead) in [(Flex::End,2*left),(Flex::Center,left)] {
                        let edges = [lead, lead+2*a*w, lead+2*(a+b)*w, lead+2*(a+b)*w+400*cap];
                        if !edges.iter().any(|v| v%400==198) { continue; }
                        for gap in [-1i16,0,1,7] {
                            let extent = w+2*i32::from(gap);
                            if extent <= 0 || (0..3).any(|i| {
                                let delta = i as i32*400*i32::from(gap);
                                edges[i]+delta < 0 || edges[i+1]+delta > extent*400
                            }) { continue; }
                            let row = index;
                            index += 1;
                            if !replay.is_empty() && replay.binary_search(&row).is_err() { continue; }
                            let cs = [Ratio(a as u32,200), Ratio(b as u32,200), Max(cap as u16)];
                            let spec = Layout::horizontal(cs).flex(mode).spacing(gap);
                            let (panes,gaps) = spec.split_with_spacers(Rect::new(0,0,extent as u16,1));
                            for p in panes.iter().chain(gaps.iter()) { print!("{},{}|",p.x,p.width); }
                            println!();
                        }
                    }
                }
            }
        }
    }
}
"""

K = """
import ktui from "../..";
fn show(spec: ktui::Layout, area: ktui::Rect) {
    let panes,gaps = spec.split_with_spacers(area);
    var out: u8[>..] = [];
    for p in panes { format(out,p.x,",",p.width,"|"); }
    for p in gaps { format(out,p.x,",",p.width,"|"); }
    print(out);
}
fn main() {
    for w in 1..201 {
        for k in 16 {
            let a = 1+13*k;
            for b in 1..(201-a) {
                for cap in [0,2] {
                    let left = (200-a-b)*w-200*cap;
                    if left < 0 { continue; }
                    for mode in [ktui::Flex.End,ktui::Flex.Center] {
                        let lead = if mode == ktui::Flex.End { 2*left } else { left };
                        let edges = [lead,lead+2*a*w,lead+2*(a+b)*w,lead+2*(a+b)*w+400*cap];
                        var tied = false;
                        for v in edges { if v%400 == 198 { tied = true; } }
                        if !tied { continue; }
                        for gap in [-1,0,1,7] {
                            let extent = w+2*gap;
                            var fits = extent > 0;
                            for i in 3 {
                                if edges[i]+i*400*gap < 0 || edges[i+1]+i*400*gap > extent*400 { fits = false; }
                            }
                            if !fits { continue; }
                            let cs = [ktui::ratio(a,200),ktui::ratio(b,200),ktui::constraint_max(cap)];
                            let spec = ktui::horizontal(cs).with_flex(mode).with_spacing(gap);
                            let area = ktui::rect(0,0,extent,1);
                            show(spec,area);
                            if BOTH { show(spec.with_ties(ktui::LayoutTies.Rational),area); }
                        }
                    }
                }
            }
        }
    }
}
"""
