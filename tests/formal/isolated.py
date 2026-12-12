"""Certify each isolated-length and capped-minimum split and its spacers against captured Ratatui rules."""
import sys

from z3 import unsat
import dense
import parity
import ties


def programs(patterns,spacings,around,widths=12):
    specs, calls = [], []
    for pattern in patterns:
        rust,k = parity.length_constraints(pattern)
        specs.extend(f"(vec![{rust}],Flex::{mode})" for mode in parity.FLEX)
        calls.append(f"probe([{k}]);")
    rust = """
fn main() {
    for (cs,flex) in [%s] {
        let n = cs.len() as u16;
        let gaps = match flex {Flex::SpaceAround=>%d*n, Flex::SpaceEvenly=>n+1, _=>n-1};
        for spacing in %s {
            let base = (spacing as i16).max(0) as u16*gaps;
            for width in base..base+%d {
""" % (",\n".join(specs),around,spacings,widths)
    k = """
import ktui from "../..";
fn probe(cs: const ktui::Constraint[:]) {
    for mode in [%s] {
        let n = cs.len;
        let gaps = if mode == ktui::Flex.SpaceAround { %d*n }
            else if mode == ktui::Flex.SpaceEvenly { n+1 } else { n-1 };
        for spacing in %s {
            let spec = ktui::horizontal(cs).with_flex(mode).with_spacing(spacing);
            for budget in %d {
                let panes,spaces = spec.split_with_spacers(ktui::rect(0,0,budget+(if spacing > 0 { spacing*gaps } else { 0 }),1));
                var out: u8[>..] = [];
                for p in panes {format(out,p.x,",",p.width,"|");}
                for p in spaces {format(out,p.x,",",p.width,"|");}
                print(out);
            }
        }
    }
}
fn main() { %s }
""" % (",".join("ktui::Flex."+m for m in parity.FLEX), around, spacings, widths, "\n".join(calls))
    return rust,k


def certify(upstream,patterns,spacings,around,widths=12):
    groups,rows = ties.capture_frames(upstream,*programs(patterns,spacings,around,widths))
    cases = []
    for p in patterns:
        n = len(p)
        for mode in parity.FLEX:
            gaps = around*n if mode=="SpaceAround" else n+1 if mode=="SpaceEvenly" else n-1
            cases.extend((n,mode,gap,max(0,gap)*gaps+budget) for gap in spacings for budget in range(widths))
    problem = ties.certify(cases,groups,rows,progress=240)
    # Assign the entire width to the first pane regardless of its target.
    n,_,_,width = cases[-1]
    bad = [(0,width)] + [(width,0)]*(n-1) + [(0,0)] + [(width,0)]*n
    if ties.check(problem,width,"".join(f"{x},{w}|" for x,w in bad)) != unsat:
        raise ValueError("suboptimal layout frame accepted")
    return len(rows)


def main():
    upstream = dense.pinned_upstream(sys.argv[1])
    isolated = certify(upstream,parity.ISOLATED_PATTERNS,[0,2],2)
    capped = certify(upstream,parity.CAPPED_PATTERNS,[0,1,2],1)
    runs = certify(upstream,parity.LENGTH_RUNS,[0,2],2)
    anchored = certify(upstream,parity.ANCHORED_LENGTHS,[0,2],2)
    overlap = certify(upstream,parity.OVERLAPPING_LENGTHS,[-1,-2],0,20)
    pressure = certify(upstream,parity.OVERLAPPING_MINIMA,[-1,-2],0)
    secondary = certify(upstream,parity.MIXED_SHORTAGES,[0,1],2,18)
    proportional = certify(upstream,parity.PROPORTIONAL_SHORTAGES,[-1,0,1],2,21)
    zero = certify(upstream,parity.ZERO_FILLS,[0,1],2,24)
    groups = certify(upstream,parity.ZERO_RUNS,[0,1],2,24)
    zero_overlap = certify(upstream,parity.ZERO_OVERLAPS,[-1,-2],0,20)
    print(f"certified {isolated} isolated, {capped} capped {runs} fixed-length and {anchored} mixed {overlap} overlapping and {pressure} minimum overlap, {secondary} mixed-priority, {proportional} proportional, {zero} zero-fill, {groups} zero-run, {zero_overlap} zero-overlap frames and rejected eleven suboptimal frames")


if __name__ == "__main__":
    main()
