"""Sample a fixed-ratio case in independent processes and certify each distinct frame."""
import argparse
from collections import Counter
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import differences
import parity


def sample(upstream, index, count):
    suite, origin, marker, emit = differences.PROBES["fixed_ratios"]
    labels, rust, native = suite()
    if not 0 <= index < len(labels) or count < 1:
        raise ValueError("expected a valid zero-based index and positive sample count")
    if (subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=upstream, text=True).strip() != parity.REV
            or subprocess.check_output(["git", "status", "--porcelain"], cwd=upstream)):
        raise ValueError(f"expected clean Ratatui checkout at {parity.REV}")
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        root = Path(tmp)
        probe = parity.build_probe(root, "ratios", native)
        frames = subprocess.check_output([root / probe], text=True).splitlines()
        if len(frames) != len(labels):
            raise ValueError("unexpected native frame count")
        actual = frames[index]
        (root / "src").mkdir()
        (root / "src/main.rs").write_text(rust)
        shutil.copy(upstream / "Cargo.lock", root)
        core = json.dumps(str(upstream / "ratatui-core"))
        (root / "Cargo.toml").write_text(f'''[package]
name="ratio_sample"
version="0.1.0"
edition="2024"
[dependencies]
ratatui-core={{path={core}}}
''')
        subprocess.run(["cargo", "build", "--quiet", "--target-dir", "target"], cwd=root, check=True)
        counts = Counter()
        for _ in range(count):
            row, = subprocess.check_output([root / "target/debug/ratio_sample", str(index)],
                                           text=True, timeout=10).splitlines()
            counts[row] += 1
    body = differences.instrument(rust, [index], marker, emit)
    program = ("#[allow(unused_variables,unused_imports)] mod ratios { use super::emit; "
               + body + " } fn main() { ratios::run(); }")
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        _, group = differences.dense.capture_program(upstream, Path(tmp), program).split("case ")
    results = []
    for frame, hits in counts.most_common():
        pair = {"ktui": actual, "upstream": frame, "index": index}
        status = differences.check_entry("fixed_ratios", origin, pair, group)
        results.append(dict(frame=frame, hits=hits, decimal=str(status["upstream"])))
        if status["ktui"] != differences.sat:
            raise ValueError(f"native frame failed decimal certification: {status['ktui']}")
    return dict(revision=parity.REV, index=index, label=labels[index], ktui=actual,
                samples=count, matches=counts[actual], upstream=results)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    parser.add_argument("--index", type=int, default=220)
    parser.add_argument("--samples", type=int, default=512)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    result = sample(args.upstream.resolve(), args.index, args.samples)
    report = json.dumps(result, indent=2) + "\n"
    print(report, end="")
    if args.output:
        with args.output.open("x") as f:
            f.write(report)
    if not result["matches"]:
        raise SystemExit("no complete native frame observed")
