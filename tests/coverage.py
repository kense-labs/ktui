#!/usr/bin/env python3
"""Collect CFG-accurate gcov line coverage for ktui K sources and enforce a minimum gate."""
from __future__ import annotations
import argparse
from concurrent.futures import ThreadPoolExecutor
import gzip
import json
import os
from pathlib import Path
import shlex
import shutil
import stat
import subprocess
import sys
import tempfile

import regression

ROOT = Path(__file__).resolve().parents[1]


def find_gcov_tool() -> tuple[list[str], str]:
    """Return (command_prefix, format_kind) for gcov on macOS/Linux/Windows."""
    compiler = shlex.split(os.environ.get("CC", "cc"))
    ver = subprocess.run([*compiler, "--version"], capture_output=True, text=True)
    is_clang = "clang" in (ver.stdout + ver.stderr).lower()
    if is_clang:
        if sys.platform == "darwin" and shutil.which("xcrun"):
            res = subprocess.run(["xcrun", "-f", "llvm-cov"], capture_output=True, text=True)
            if res.returncode == 0 and res.stdout.strip():
                return [res.stdout.strip(), "gcov", "-i"], "text"
        for name in ("llvm-cov", "llvm-cov-21", "llvm-cov-20", "llvm-cov-19", "llvm-cov-18", "llvm-cov-17"):
            if shutil.which(name):
                return [name, "gcov", "-i"], "text"
    if shutil.which("gcov"):
        return ["gcov", "-i"], "json_gz"
    for name in ("llvm-cov", "llvm-cov-21", "llvm-cov-20", "llvm-cov-19", "llvm-cov-18", "llvm-cov-17"):
        if shutil.which(name):
            return [name, "gcov", "-i"], "text"
    raise RuntimeError("cannot find llvm-cov or gcov")


def strip_repo_prefix(path_str: str, repo_prefix: str) -> str | None:
    norm = path_str.replace("\\", "/")
    if norm.startswith("src/"):
        return norm
    if norm.startswith(repo_prefix):
        return norm[len(repo_prefix):]
    if os.path.isabs(norm):
        resolved = str(Path(norm).resolve()).replace("\\", "/")
        if resolved.startswith(repo_prefix):
            return resolved[len(repo_prefix):]
    return None


def is_ktui_source(rel: str) -> bool:
    return (rel.startswith("src/") and rel.endswith(".k")) or rel == "src/infrastructure/native.c"


def merge_ranges(lines: list[int]) -> str:
    if not lines:
        return ""
    s = sorted(lines)
    ranges = []
    start = prev = s[0]
    for n in s[1:]:
        if n == prev + 1:
            prev = n
        else:
            ranges.append(f"{start}" if start == prev else f"{start}-{prev}")
            start = prev = n
    ranges.append(f"{start}" if start == prev else f"{start}-{prev}")
    return ", ".join(ranges[:12]) + (" ..." if len(ranges) > 12 else "")


def make_cc_wrapper(work: Path, gcov_dir: Path) -> Path:
    compiler = shlex.split(os.environ.get("CC", "cc"))
    quoted = " ".join(shlex.quote(p) for p in compiler)
    wrapper = work / "cc_gcov.sh"
    wrapper.write_text(
        f"#!/bin/sh\nexec {quoted} --coverage -O0 -w \"$@\"\n",
        encoding="utf-8",
    )
    wrapper.chmod(wrapper.stat().st_mode | stat.S_IXUSR)
    return wrapper


def run_suite(work: Path, include_pty: bool, jobs: int) -> Path:
    bins_dir = work / "bins"
    gcov_dir = work / "gcov"
    k_home = work / "k_home"
    bins_dir.mkdir(parents=True, exist_ok=True)
    gcov_dir.mkdir(parents=True, exist_ok=True)
    k_home.mkdir(parents=True, exist_ok=True)

    cc_wrapper = make_cc_wrapper(work, gcov_dir)

    env = dict(os.environ)
    env["K_HOME"] = str(k_home)
    env["KTUI_COVERAGE_CC"] = str(cc_wrapper)
    env["KTUI_GCOV_DIR"] = str(gcov_dir)
    env["GCOV_PREFIX"] = str(gcov_dir)
    env["GCOV_PREFIX_STRIP"] = "99"

    targets: list[tuple[str, Path, list[str]]] = []
    for name in regression.TESTS:
        targets.append((f"test_{name}", ROOT / "tests" / f"{name}.k", []))
    if os.name == "posix":
        targets.append(("test_posix_input", ROOT / "tests" / "posix_input.k", []))
    for name in regression.SNAPSHOTS:
        targets.append((f"snap_{name}", ROOT / "examples" / f"{name}.k", ["--snapshot"]))

    def build_and_run(item: tuple[str, Path, list[str]]) -> None:
        tag, src, run_args = item
        out = bins_dir / tag
        subprocess.run(
            ["k", "build", "--debug", "--cc", str(cc_wrapper), str(src), "--color", "never", "-o", str(out)],
            cwd=ROOT, env=env, check=True,
        )
        for gcno in bins_dir.glob(f"{tag}*.gcno"):
            shutil.copy2(gcno, gcov_dir / gcno.name)
        subprocess.run([str(out), *run_args], cwd=ROOT, env=env, check=True, timeout=120)

    # Warm up shared runtime and ktui native.c once before parallel fan-out.
    build_and_run(targets[0])
    # Copy native.c .gcno from K_HOME if present so native.c coverage is also collected.
    for gcno in k_home.rglob("*.gcno"):
        if "native" in gcno.name:
            shutil.copy2(gcno, gcov_dir / gcno.name)

    with ThreadPoolExecutor(max_workers=max(1, jobs)) as pool:
        list(pool.map(build_and_run, targets[1:]))

    if include_pty and os.name == "posix":
        subprocess.run([sys.executable, str(ROOT / "tests" / "native_pty.py")],
                       cwd=ROOT, env=env, check=True, timeout=900)
        subprocess.run([sys.executable, str(ROOT / "tests" / "apps_pty.py")],
                       cwd=ROOT, env=env, check=True, timeout=900)

    return gcov_dir


def parse_gcov_dir(gcov_dir: Path) -> dict[str, dict[int, int]]:
    tool_cmd, fmt = find_gcov_tool()
    repo_prefix = str(ROOT.resolve()).replace("\\", "/").rstrip("/") + "/"
    gcnos = sorted(gcov_dir.glob("*.gcno"))
    if not gcnos:
        raise RuntimeError(f"no .gcno files found in {gcov_dir}")

    merged: dict[str, dict[int, int]] = {}
    for gcno in gcnos:
        res = subprocess.run([*tool_cmd, gcno.name], cwd=gcov_dir, capture_output=True, text=True)
        if res.returncode != 0:
            continue
        if fmt == "text":
            out_file = gcov_dir / (gcno.name + ".gcov")
            if not out_file.is_file():
                continue
            cur: str | None = None
            with out_file.open(encoding="utf-8", errors="replace") as f:
                for line in f:
                    if line.startswith("file:"):
                        rel = strip_repo_prefix(line[5:].strip(), repo_prefix)
                        cur = rel if rel and is_ktui_source(rel) else None
                    elif cur and line.startswith("lcount:"):
                        parts = line[7:].strip().split(",")
                        ln = int(parts[0])
                        cnt = int(parts[1])
                        d = merged.setdefault(cur, {})
                        d[ln] = max(d.get(ln, 0), cnt)
            out_file.unlink(missing_ok=True)
        else:
            out_file = gcov_dir / (gcno.stem + ".gcov.json.gz")
            if not out_file.is_file():
                continue
            with gzip.open(out_file, "rt", encoding="utf-8", errors="replace") as f:
                data = json.load(f)
            for fl in data.get("files", []):
                rel = strip_repo_prefix(fl.get("file", ""), repo_prefix)
                if not rel or not is_ktui_source(rel):
                    continue
                d = merged.setdefault(rel, {})
                for entry in fl.get("lines", []):
                    ln = int(entry["line_number"])
                    cnt = int(entry["count"])
                    d[ln] = max(d.get(ln, 0), cnt)
            out_file.unlink(missing_ok=True)
    return merged


def write_lcov(merged: dict[str, dict[int, int]], out: Path) -> None:
    lines: list[str] = []
    for rel in sorted(merged):
        d = merged[rel]
        lines.append(f"SF:{rel}")
        for ln, hits in sorted(d.items()):
            lines.append(f"DA:{ln},{hits}")
        lines.append(f"LF:{len(d)}")
        lines.append(f"LH:{sum(1 for h in d.values() if h > 0)}")
        lines.append("end_of_record")
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--min-percent", type=float, default=100.0,
                    help="minimum required K source line coverage percentage (default: 100.0)")
    ap.add_argument("--jobs", type=int, default=4, help="parallel build/test workers")
    ap.add_argument("--no-pty", action="store_true",
                    help="skip native_pty.py and apps_pty.py for a faster inner loop")
    ap.add_argument("--lcov-out", type=Path, help="optional path to write merged LCOV report")
    ap.add_argument("--show-missed", action="store_true", help="print missed line ranges per file")
    args = ap.parse_args()

    with tempfile.TemporaryDirectory(prefix="ktui-cov-") as tmp:
        work = Path(tmp)
        gcov_dir = run_suite(work, include_pty=not args.no_pty, jobs=args.jobs)
        merged = parse_gcov_dir(gcov_dir)

    if args.lcov_out:
        write_lcov(merged, args.lcov_out)

    k_files = sorted(r for r in merged if r.endswith(".k"))
    data_files = {
        "src/presentation/world_data.k",
        "src/domain/unicode_data.k",
        "src/presentation/branding_data.k",
        "src/domain/srgb_thresholds.k",
        "src/domain/palette.k",
    }
    entry_files = {
        "src/domain.k", "src/application.k", "src/presentation.k", "src/infrastructure.k",
    }
    all_src_k = {
        p.relative_to(ROOT).as_posix()
        for p in (ROOT / "src").rglob("*.k")
        if p.relative_to(ROOT).as_posix() not in entry_files
    }
    untracked = sorted(all_src_k - set(k_files))
    total_lines = 0
    covered_lines = 0
    logic_total = 0
    logic_covered = 0
    by_layer: dict[str, list[int]] = {}

    print(f"{'File':<42} {'Covered':>8} {'Total':>8} {'Cover':>8}")
    print("-" * 70)
    rows = []
    for rel in k_files:
        d = merged[rel]
        tot = len(d)
        cov = sum(1 for h in d.values() if h > 0)
        pct = 100.0 * cov / tot if tot else 100.0
        total_lines += tot
        covered_lines += cov
        if rel not in data_files:
            logic_total += tot
            logic_covered += cov
        layer = rel.split("/")[1] if "/" in rel else "root"
        acc = by_layer.setdefault(layer, [0, 0])
        acc[0] += cov
        acc[1] += tot
        rows.append((pct, rel, cov, tot, [ln for ln, h in d.items() if h == 0]))

    for pct, rel, cov, tot, missed in sorted(rows, key=lambda r: (r[0], r[1])):
        line = f"{rel:<42} {cov:>8} {tot:>8} {pct:>7.2f}%"
        if args.show_missed and missed:
            line += f"  missed: {merge_ranges(missed)}"
        print(line)

    print("-" * 70)
    for layer in sorted(by_layer):
        cov, tot = by_layer[layer]
        pct = 100.0 * cov / tot if tot else 100.0
        print(f"Layer {layer:<36} {cov:>8} {tot:>8} {pct:>7.2f}%")
    print("=" * 70)
    k_pct = 100.0 * covered_lines / total_lines if total_lines else 0.0
    logic_pct = 100.0 * logic_covered / logic_total if logic_total else 0.0
    print(f"{'TOTAL (ktui src/**/*.k)':<42} {covered_lines:>8} {total_lines:>8} {k_pct:>7.2f}%")
    print(f"{'LOGIC ONLY (excl. data tables)':<42} {logic_covered:>8} {logic_total:>8} {logic_pct:>7.2f}%")

    if "src/infrastructure/native.c" in merged:
        d = merged["src/infrastructure/native.c"]
        ctot = len(d)
        ccov = sum(1 for h in d.values() if h > 0)
        cpct = 100.0 * ccov / ctot if ctot else 100.0
        print(f"{'OS shim (src/infrastructure/native.c)':<42} {ccov:>8} {ctot:>8} {cpct:>7.2f}%")

    if untracked:
        print(f"FAIL: untracked K source files with zero coverage data: {untracked}", file=sys.stderr)
        return 1
    if k_pct < args.min_percent or logic_pct < args.min_percent:
        print(
            f"FAIL: K coverage total={k_pct:.2f}%, logic={logic_pct:.2f}% below gate {args.min_percent:.2f}%",
            file=sys.stderr,
        )
        return 1
    print(f"PASS: K source coverage total={k_pct:.2f}%, logic={logic_pct:.2f}% >= {args.min_percent:.2f}%")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
