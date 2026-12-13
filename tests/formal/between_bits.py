"""Compare raw coordinates of the native tableau to an independent sparse solve."""
from pathlib import Path
import struct
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import parity


def native_points(inputs):
    calls = []
    for cs, mode, gap, width in inputs:
        if mode not in ("SpaceBetween", "SpaceAround", "SpaceEvenly", "Start", "Center", "End") or not 2 <= len(cs) <= 12:
            raise ValueError(f"unsupported native tableau: {mode} {cs}")
        _, native = parity.length_constraints(cs)
        calls.append(f"probe([{native}],ktui::Flex.{mode},{gap},{width});")
    source = """
import ktui from "../..";
import binary;
fn probe(cs: const ktui::Constraint[:], mode: ktui::Flex, gap: i64, width: i64) {
    let layout = ktui::horizontal(cs).with_flex(mode).with_spacing(gap);
    let n = cs.len;
    let points = 2*n+2;
    var weighted = false;
    for c in cs { match c { Fill => { weighted = true; }, _ => {}, } }
    let rules = ktui::between_rules(n,mode,weighted);
    let m = points+5*n+2*rules+1;
    var t = ktui::BetweenTableau { stride: m, points: points, used: points+5*n, .. };
    t.init_between(n,width);
    assert(t.between_constraints(layout,gap));
    var out: u8[>..] = [];
    for i in points { format(out,binary::bits_of_f64(t.data[(i+1)*m])," "); }
    print(out);
}
fn main() { %s }
""" % "\n".join(calls)
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        (Path(tmp)/"probe.k").write_text(source)
        rows = subprocess.check_output(["k","run","probe.k","--debug"], cwd=tmp, text=True)
    return [[struct.unpack(">d",int(x).to_bytes(8,"big"))[0] for x in line.split()]
            for line in rows.splitlines()]


def check_coordinates(inputs, expected):
    observed = native_points(inputs)
    if not len(inputs) == len(expected) == len(observed) or not inputs:
        raise ValueError("incomplete native coordinate capture")
    signed_zeros = 0
    for case, model, actual in zip(inputs, expected, observed):
        if len(model) != 2*len(case[0])+2 or len(model) != len(actual):
            raise ValueError(f"wrong coordinate count for {case}")
        if actual != model:
            raise ValueError(f"binary64 coordinates differ for {case}: {model} vs {actual}")
        # Solving 1*x = 0 by multiplying by -1 can produce -0 where
        # the native elimination starts with +0. Only final coordinates
        # are compared numerically. Intermediate signs remain intact.
        for a, b in zip(actual, model):
            if struct.pack(">d",a) != struct.pack(">d",b):
                if a != 0 or b != 0:
                    raise ValueError(f"binary64 bits differ for {case}")
                signed_zeros += 1
    print(f"Z3 IEEE 754: {sum(map(len, observed))} native coordinates agree, "
          f"{signed_zeros} differ only in the sign of zero")
