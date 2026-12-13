"""Run the same K regressions and snapshots on POSIX and Windows."""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile

import architecture
from k_runner import run_program

ROOT = Path(__file__).resolve().parents[1]
TESTS = """core layout unicode_breaks owned_text text_display reflow long_text wide_replay wide_retry style widgets
collection_windows widget_refs backend terminal viewport calendar symbols windows_input edge_paths""".split()
OPTIMIZED = {"core", "widgets", "backend", "calendar", "symbols"}
CHECKS = ["examples/hello", "examples/dashboard", "examples/calendar",
          "tests/native_events", "tests/inline_cursor"]
SNAPSHOTS = """inline line_composer block_titles log_viewer custom_widget widget_ref_container inline_resizable constraints
demo2 gallery state input lists explorer plot errors""".split()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", choices=["run", "build"],
                        default="build" if os.name == "nt" else "run",
                        help="execute via the K JIT or build standalone executables")
    args = parser.parse_args()
    architecture.check_graph()
    for layer in architecture.DEPENDS:
        architecture.isolated(layer, args.engine)
    with tempfile.TemporaryDirectory(prefix="ktui-regression-") as tmp:
        for name in TESTS:
            execute(ROOT / "tests" / (name + ".k"), tmp, args.engine, name not in OPTIMIZED)
        for name in CHECKS:
            subprocess.run(["k", "check", str(ROOT / (name + ".k")), "--color", "never"],
                           check=True, cwd=ROOT)
        for name in SNAPSHOTS:
            # K's in-process TinyCC engine cannot run thread_fn workers.
            engine = "build" if name == "inline" else args.engine
            execute(ROOT / "examples" / (name + ".k"), tmp, engine, True, "--snapshot")
    print(f"Passed {len(TESTS)} tests, {len(CHECKS)} checks and {len(SNAPSHOTS)} snapshots")


def execute(source, directory, engine, debug, *arguments):
    print(source.relative_to(ROOT), flush=True)
    options = ["--debug"] if debug else []
    run_program(source, ROOT, directory, engine, options, arguments)


if __name__ == "__main__":
    main()
