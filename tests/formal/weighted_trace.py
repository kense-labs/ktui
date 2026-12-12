"""Diagnose live upstream rounding without modifying the pinned checkout."""
import argparse
from collections import Counter
import json
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile

import dense
import parity


def build(upstream, root, rust):
    copy = root / "upstream"
    subprocess.run(["git", "checkout-index", "-a", f"--prefix={copy.as_posix()}/"],
                   cwd=upstream, check=True)
    layout = copy / "ratatui-core/src/layout/layout.rs"
    source = layout.read_text(encoding="utf-8")
    marker = "let start = round(round(*start)"
    if source.count(marker) != 1:
        raise ValueError("upstream projection changed")
    trace = '''extern crate std;
            std::print!("{:016x},{:016x}|", start.to_bits(), end.to_bits());
            '''
    layout.write_text(source.replace(marker, trace + marker), encoding="utf-8")
    shutil.copy(copy / "Cargo.lock", root)
    core = json.dumps(str(copy / "ratatui-core"))
    (root / "Cargo.toml").write_text(f'''[package]
name="weighted_trace"
version="0.1.0"
edition="2024"
[dependencies]
ratatui-core={{path={core}}}
[profile.dev.package.kasuari]
opt-level=3
''')
    (root / "src").mkdir()
    (root / "src/main.rs").write_text(rust)
    output = subprocess.check_output(["cargo", "build", "--quiet", "--message-format=json"],
                                     cwd=root, text=True)
    return next(Path(item["executable"]) for item in map(json.loads, output.splitlines())
                if item.get("executable") and item["target"]["name"] == "weighted_trace")


def decode(token):
    return struct.unpack(">d", bytes.fromhex(token))[0]


def cell(value):
    # Independent integer rounding of the recorded binary64 bit pattern.
    num, den = value.as_integer_ratio()
    return max(0, min(65535, ((2*num + den)//(2*den) + 50)//100))


def verify(line, n):
    pairs = line.split("|")
    count = 2*n+1
    if len(pairs) != 2*count+1 or pairs[-1]:
        raise ValueError("incomplete trace")
    coordinates = []
    for token, rect in zip(pairs[:count], pairs[count:-1]):
        start, end = map(decode, token.split(","))
        coordinates.append((start, end))
        x = cell(start)
        if rect != f"{x},{max(0,cell(end)-x)}":
            raise ValueError(f"projection differs for {token}: {rect}")
    return coordinates, "|".join(pairs[count:])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    suites = {"weighted_boundaries": (parity.weighted_boundaries, parity.weighted_inputs),
              "fixed_ratios": (parity.fixed_ratios, parity.fixed_ratio_inputs),
              "wide_ratios": (parity.wide_ratios, parity.wide_ratio_inputs)}
    parser.add_argument("--suite", choices=suites, default="weighted_boundaries")
    parser.add_argument("--audit-dir", type=Path, help="directory with a saved replay for this suite")
    args = parser.parse_args()
    suite, inputs = suites[args.suite]
    upstream = dense.pinned_upstream(args.upstream)
    tag = args.suite.replace("_", "-")
    directory = args.audit_dir or parity.TESTS / "audits" / f"f711172-{tag}"
    path = directory / f"{args.suite}.replay.json"
    audit = json.loads(path.read_text())
    pending = {r["index"]:r for r in audit["differences"] if r["ktui"] not in r["replays"]}
    labels, rust, _ = suite()
    cases = list(inputs())
    if (audit["revision"], audit["suite"], audit["total"]) != (parity.REV, args.suite, len(cases)):
        raise ValueError("trace suite does not match the pinned audit")
    if not pending or any(labels[i] != r["label"] for i,r in pending.items()):
        raise ValueError("recorded inputs changed")
    with tempfile.TemporaryDirectory() as tmp:
        binary = build(upstream, Path(tmp), rust)
        rows = subprocess.check_output([binary], text=True).splitlines()
        if len(rows) != len(cases):
            raise ValueError("incomplete suite")
        for row, (cs, *_) in zip(rows, cases):
            verify(row, len(cs))
        print(f"verified upstream bit patterns against {len(rows)} full frames")
        counts = {i:Counter() for i in pending}
        for _ in range(32):
            rows = subprocess.check_output([binary, *map(str, pending)], text=True).splitlines()
            if len(rows) != len(pending):
                raise ValueError("incomplete replay")
            for i, line in zip(pending, rows):
                coordinates, frame = verify(line, len(cases[i][0]))
                # The fixed suite checks the cumulative end of the two
                # Ratio panes. Weighted suites may have a fixed prefix.
                cs = cases[i][0]
                edge = 1 if args.suite == "fixed_ratios" else next(
                    k for k,c in enumerate(cs) if str(c).startswith("Fill("))
                counts[i][coordinates[edge][1], coordinates[edge+1][0], frame] += 1
        field = "ratio_pair_end" if args.suite == "fixed_ratios" else "first_fill_end"
        for i, variants in counts.items():
            for (end, start, frame), count in variants.items():
                print(f"case {i} count={count} {field}={end!r} next_start={start!r} frame={frame}")


if __name__ == "__main__":
    main()
