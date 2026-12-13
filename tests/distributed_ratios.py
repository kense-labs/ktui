"""Fixed ratios with independent ties on the edges of distributed spacers."""
from functools import lru_cache

# Outer, inner, inner, outer. Sizes are in 1/200 columns before
# distributing the unused width, so no floating-point tie test is needed.
WEIGHTS = {"SpaceBetween": (0,1,1,0), "SpaceEvenly": (1,1,1,1), "SpaceAround": (1,2,2,1)}


@lru_cache(maxsize=1)
def cases():
    result = []
    for w in range(1,201):
        for a in range(1,200,13):
            for b in range(1,201-a):
                for cap in (0,2):
                    for gap in (-1,0,1):
                        width = w+2*gap
                        room = 200*(width-cap)-w*(a+b)
                        if width <= 0 or room < 400*gap:
                            continue
                        for mode,weights in WEIGHTS.items():
                            d = sum(weights)
                            if d > 2 and room < d*200*max(0,gap):
                                continue
                            cursor = 0
                            tied = False
                            for size,scale in zip((a*w,b*w,200*cap),weights):
                                start = cursor + room*scale
                                cursor = start + size*d
                                if start < 0 or cursor > width*200*d:
                                    break
                                tied |= start%(200*d) == 99*d or cursor%(200*d) == 99*d
                            else:
                                if tied:
                                    result.append((w,a,b,cap,mode,gap))
    return result


def probes(both=False):
    # Feed the same packed integer inputs to both solvers. The probes
    # contain no coordinates or reference output.
    rows = [f"{w:03}{a:03}{b:03}{cap}{list(WEIGHTS).index(mode)}{gap+1}"
            for w,a,b,cap,mode,gap in cases()]
    chunks = [f'"{"".join(rows[i:i+100])}"' for i in range(0,len(rows),100)]
    data = ",\n".join(chunks)
    return RUST.replace("ROWS",data), K.replace("ROWS",data).replace("BOTH",str(both).lower())


RUST = """
use ratatui_core::layout::{Constraint::*, Flex, Layout, Rect};
fn main() {
    let replay: Vec<usize> = std::env::args().skip(1).map(|s| s.parse().unwrap()).collect();
    let mut index = 0;
    for batch in [ROWS] {
        for row in batch.as_bytes().chunks_exact(12) {
            let i = index;
            index += 1;
            if !replay.is_empty() && replay.binary_search(&i).is_err() { continue; }
            let number = |start| std::str::from_utf8(&row[start..start+3]).unwrap().parse::<u32>().unwrap();
            let gap = i16::from(row[11]-b'0')-1;
            let width = (number(0) as i16 + 2*gap) as u16;
            let mode = [Flex::SpaceBetween,Flex::SpaceEvenly,Flex::SpaceAround][usize::from(row[10]-b'0')];
            let cs = [Ratio(number(3),200),Ratio(number(6),200),Max(u16::from(row[9]-b'0'))];
            let spec = Layout::horizontal(cs).flex(mode).spacing(gap);
            let (panes,gaps) = spec.split_with_spacers(Rect::new(0,0,width,1));
            for p in panes.iter().chain(gaps.iter()) { print!("{},{}|",p.x,p.width); }
            println!();
        }
    }
}
"""

K = """
import ktui from "../..";
fn number(row: const u8[:], i: i64) -> i64 {
    return 100*(row[i]-'0')+10*(row[i+1]-'0')+(row[i+2]-'0');
}
fn show(spec: ktui::Layout, area: ktui::Rect) {
    let panes,gaps = spec.split_with_spacers(area);
    var out: u8[>..] = [];
    for p in panes { format(out,p.x,",",p.width,"|"); }
    for p in gaps { format(out,p.x,",",p.width,"|"); }
    print(out);
}
fn main() {
    let modes = [ktui::Flex.SpaceBetween,ktui::Flex.SpaceEvenly,ktui::Flex.SpaceAround];
    for batch in [ROWS] {
        for i in batch.len/12 {
            let row = batch[i*12..i*12+12];
            let gap = (row[11] as i64)-'0'-1;
            let area = ktui::rect(0,0,number(row,0)+2*gap,1);
            let cs = [ktui::ratio(number(row,3),200),ktui::ratio(number(row,6),200),ktui::constraint_max(row[9]-'0')];
            let spec = ktui::horizontal(cs).with_flex(modes[row[10]-'0']).with_spacing(gap);
            show(spec,area);
            if BOTH { show(spec.with_ties(ktui::LayoutTies.Rational),area); }
        }
    }
}
"""
