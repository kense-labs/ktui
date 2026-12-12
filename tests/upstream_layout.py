"""Run pinned ratatui layout.rs rstest expectations directly against K."""
import argparse
import json
from pathlib import Path
import re
import subprocess
import tempfile

from parity import FLEX, REV, TESTS

MODES = FLEX + ["Legacy"]
KINDS = ["Length", "Min", "Max", "Percentage", "Fill", "Ratio"]


def extract(source):
    pending = []
    for number, line in enumerate(source.splitlines(), 1):
        if re.match(r"\s*#\[case[( :]", line):
            body = re.fullmatch(r"\s*#\[case(?:::\w+)?\((.*)\)\]\s*(?://.*)?", line)
            if not body:
                raise ValueError(f"unrecognized case at {number}")
            pending.append((number,body[1].replace("u16::MAX","65535")))
        fn = re.match(r"\s*fn (\w+)\(",line)
        if fn and pending:
            for start,case in pending:
                yield from parse(fn[1],start,case)
            pending.clear()
    if pending:
        raise ValueError("unassigned layout cases")


def parse(name,number,body):
    flex = re.search(r"Flex::(\w+)",body)
    modes = [flex[1] if flex else "Legacy"]
    spacing = 0
    width = 50 if name == "fixed_with_50_width" else 100
    if name == "table_length":
        width = int(body.split(",")[0])
        modes,spacing = ["Start"],1
    if name == "ratio_and_percentage_account_for_spacing":
        width,modes = 11,["Start"]
    trailing = re.search(r",\s*(-?\d+)\s*$",body)
    if trailing:
        spacing = int(trailing[1])
    vectors = re.findall(r"(?:vec!|&)\[([^\]]*)\]", body)
    spec = next(v for v in vectors if re.search("[A-Za-z]",v))
    token = r"(\w+)\(\s*(\d+)\s*(?:,\s*(\d+))?\)"
    if re.sub(token,"",spec).strip(", "):
        raise ValueError(f"unsupported constraint at {number}")
    constraints = [(KINDS.index(k),int(a),int(b or 0)) for k,a,b in re.findall(token,spec)]
    if len(vectors) == 1:
        width = int(body.split(",")[1])
        expected = re.search(r'"([^"]*)"',body)[1]
        if len(expected) != width:
            raise ValueError(f"letter width at {number}")
        kind = "letters"
    else:
        expected = vectors[1-vectors.index(spec)]
        if name == "length_is_higher_priority_in_flex":
            modes,kind = FLEX,"widths"
            expected = [int(x) for x in expected.split(",")]
        elif ".." in expected:
            kind = "parts"
            expected = [(int(x),int(end)-int(x)) for x,end in re.findall(r"(\d+)\s*\.\.\s*(\d+)",expected)]
        else:
            kind = "gaps" if name.startswith("split_with_spacers") else "parts"
            expected = [(int(x),int(w)) for x,w in re.findall(r"\(\s*(\d+)\s*,\s*(\d+)\s*\)",expected)]
        if len(expected) != len(constraints)+(kind == "gaps"):
            raise ValueError(f"invalid expectation at {number}: {body}")
    for mode in modes:
        yield (number,name,mode,width,spacing,constraints,kind,expected)


def probe(cases):
    # Use one flat numeric stream to avoid generating hundreds of specializations.
    rows = []
    for _,_,mode,width,spacing,cs,kind,_ in cases:
        rows.extend([MODES.index(mode),width,spacing,int(kind=="gaps"),len(cs)])
        for c in cs:
            rows.extend(c)
    return """
import ktui from "../..";
let DATA = %s;
let MODES = [%s];
fn main() {
    var i = 0;
    while i < DATA.len {
        let mode = MODES[DATA[i]];
        let width = DATA[i+1];
        let spacing = DATA[i+2];
        let gaps = DATA[i+3] == 1;
        let count = DATA[i+4];
        i += 5;
        var constraints: ktui::Constraint[>..] = [];
        for j in count {
            let a = DATA[i+1];
            let c = match DATA[i] {
                0 => ktui::length(a), 1 => ktui::constraint_min(a), 2 => ktui::constraint_max(a),
                3 => ktui::percentage(a), 4 => ktui::fill(a), _ => ktui::ratio(a,DATA[i+2]),
            };
            constraints.push(c);
            i += 3;
        }
        let spec = ktui::horizontal(constraints).with_flex(mode).with_spacing(spacing);
        let area = ktui::rect(0,0,width,1);
        let parts,spacers = spec.split_with_spacers(area);
        var out: u8[>..] = [];
        if gaps { for r in spacers { format(out,r.x,",",r.width,"|"); } }
        else { for r in parts { format(out,r.x,",",r.width,"|"); } }
        print(out);
    }
}
""" % (json.dumps(rows),",".join("ktui::Flex."+m for m in MODES))


def compare(cases,lines):
    if len(cases) != len(lines):
        raise ValueError(f"got {len(lines)} rows for {len(cases)} cases")
    errors = 0
    for (number,name,mode,width,spacing,cs,kind,expected),line in zip(cases,lines):
        result = [tuple(map(int,p.split(","))) for p in line.rstrip("|").split("|")]
        if len(result) != len(cs)+(kind=="gaps") or any(x<0 or w<0 or x+w>width for x,w in result):
            raise ValueError(f"invalid coordinates at {number}: {result}")
        if kind == "letters":
            cells = [" "]*width
            for i,(x,w) in enumerate(result):
                cells[x:x+w] = [chr(97+i)]*w
            result = "".join(cells)
        elif kind == "widths":
            result = [w for x,w in result]
        if expected != result:
            print(f"layout.rs:{number} {name} {mode} {spacing} {cs} expected {expected!r} got {result!r}")
            errors += 1
    print(f"upstream layout fixtures: {len(cases)-errors}/{len(cases)} matched")
    return errors


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("upstream",type=Path)
    repo = parser.parse_args().upstream
    file = "ratatui-core/src/layout/layout.rs"
    source = subprocess.check_output(["git","-C",repo,"show",f"{REV}:{file}"],text=True)
    cases = list(extract(source))
    if len({row[0] for row in cases}) != 685 or len(cases) != 760:
        raise ValueError("expected 685 pinned #[case] attributes and 760 layout checks")
    with tempfile.TemporaryDirectory(dir=TESTS) as tmp:
        path = Path(tmp)/"fixtures.k"
        path.write_text(probe(cases))
        lines = subprocess.check_output(["k","run",path,"--debug"],text=True).splitlines()
    return int(compare(cases,lines)>0)


if __name__ == "__main__":
    raise SystemExit(main())
