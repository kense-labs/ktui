"""Reproduce full Ratatui frames rejected by the exact decimal LP."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

import dense
import parity

SUITES = {f.__name__: f for f in (parity.weighted_boundaries, parity.wide_ratios, parity.fixed_ratios)}
ARCHIVE = parity.TESTS / "audits/f711172-decimal-witnesses.json"


def check(name, rejected, frames):
    data = json.loads(ARCHIVE.read_text(encoding="utf-8"))
    if data["revision"] != parity.REV or data["suites"].keys() != SUITES.keys():
        raise ValueError("wrong upstream revision for decimal witnesses")
    rows = data["suites"][name]
    labels = SUITES[name]()[0]
    if not rejected or [r["index"] for r in rows] != rejected:
        raise ValueError(f"{name}: decimal counterexamples changed")
    for row in rows:
        i = row["index"]
        attempts = row["upstream"]
        if (row["label"] != labels[i] or not 1 <= len(attempts) <= 33
                or frames[i] != attempts[-1] or frames[i] in attempts[:-1]):
            raise ValueError(f"{name}: bad upstream witness at {i}")
    print(f"{name}: all {len(rows)} decimal rejections observed in Ratatui")


def replay(upstream, name, indices):
    return replay_probe(upstream, name, indices, SUITES[name]())


def replay_probe(upstream, name, indices, probe):
    labels, rust, native = probe
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        root = Path(tmp)
        (root / "src").mkdir()
        (root / "src/main.rs").write_text(rust)
        shutil.copy(upstream / "Cargo.lock", root)
        manifest = f"""[package]
name="witness_{name}"
version="0.1.0"
edition="2024"
[dependencies]
ratatui-core={{path={json.dumps(str(upstream / "ratatui-core"))}}}
"""
        (root / "Cargo.toml").write_text(manifest)
        (root / "native.k").write_text(native)
        frames = subprocess.check_output(["k","run","native.k","--debug"],cwd=root,text=True).splitlines()
        if len(frames) != len(labels):
            raise ValueError("incomplete native output")
        subprocess.run(["cargo","build","--quiet"],cwd=root,check=True)
        observations = {i: [] for i in indices}
        pending = indices
        for _ in range(33):
            command = ["cargo","run","--quiet","--",*map(str,pending)]
            rows = subprocess.check_output(command,cwd=root,text=True,timeout=75).splitlines()
            if len(rows) != len(pending):
                raise ValueError("incomplete Ratatui output")
            for i, row in zip(pending,rows):
                observations[i].append(row)
            pending = [i for i in pending if observations[i][-1] != frames[i]]
            if not pending:
                break
        print(f"{name}: {len(indices)} cases, unmatched {pending}")
        return [{"index": i, "label": labels[i], "upstream": observations[i]} for i in indices], pending


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    upstream = dense.pinned_upstream(args.upstream)
    archive = json.loads(ARCHIVE.read_text(encoding="utf-8"))
    if archive["revision"] != parity.REV or archive["suites"].keys() != SUITES.keys():
        raise ValueError("wrong upstream revision or suite list")
    if args.output.exists():
        parser.error("use a new output file to preserve the previous observations")
    results = {"revision": parity.REV, "suites": {}}
    failures = 0
    for name, rows in archive["suites"].items():
        indices = [r["index"] for r in rows]
        results["suites"][name], pending = replay(upstream, name, indices)
        failures += len(pending)
    with args.output.open("x",encoding="utf-8") as output:
        json.dump(results,output,indent=2)
        output.write("\n")
    if failures:
        raise SystemExit(f"{failures} full frames not observed")


if __name__ == "__main__":
    main()
