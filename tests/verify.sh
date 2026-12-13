#!/bin/sh
set -eu
export PYTHONUNBUFFERED=1
cd "$(dirname "$0")/.."
if [ "$#" -lt 1 ]; then
    echo "usage: tests/verify.sh path/to/ratatui [--jobs N] [--strict] [--verbose] [--live-dense] [--audit-dir DIR]" >&2
    exit 2
fi
# Parse the whole sequence before running the first long-lived check.
verify_ktui() {
    python3 tests/preflight.py "$1"
    echo "K regressions and snapshots"
    ./tests/run.sh
    python3 tests/widget_lifetimes.py
    echo "Native and application PTY tests"
    python3 tests/posix_input.py
    python3 tests/native_pty.py
    python3 tests/apps_pty.py
    echo "Z3 invariants and optimality certificates"
    python3 tests/formal/layout.py
    python3 tests/formal/tableau.py
    python3 tests/formal/render.py
    python3 tests/formal/widgets.py
    python3 tests/formal/scrolling.py
    python3 tests/formal/plot_calendar.py
    python3 tests/formal/terminal.py
    python3 tests/formal/downloads.py
    python3 tests/formal/dense_audit.py
    python3 tests/formal/frame_audit.py
    python3 tests/formal/dense.py "$1"
    python3 tests/formal/heavy_fills.py "$1"
    python3 tests/formal/mixed_fills.py "$1"
    python3 tests/formal/signed_minima.py "$1"
    python3 tests/formal/weighted_boundaries.py "$1"
    python3 tests/formal/wide_ratios.py "$1"
    python3 tests/formal/fixed_ratios.py "$1"
    python3 tests/formal/overlap_ratios.py "$1"
    python3 tests/formal/aligned_projection.py "$1"
    k run tests/formal/distributed_spans.k --debug
    python3 tests/formal/distributed_projection.py "$1"
    python3 tests/fixed_ratio_edges.py "$1"
    python3 tests/block_edges.py "$1"
    python3 tests/formal/peaks.py "$1"
    python3 tests/formal/long_layouts.py "$1"
    python3 tests/formal/ties.py "$1"
    python3 tests/formal/isolated.py "$1"
    python3 tests/formal/differences.py "$1" tests/audits/f711172
    python3 tests/formal/differences.py "$1" tests/audits/f711172-mixed
    python3 tests/formal/differences.py "$1" tests/audits/f711172-overlap
    python3 tests/formal/differences.py "$1" tests/audits/f711172-secondary
    python3 tests/formal/differences.py "$1" tests/audits/f711172-proportional
    python3 tests/formal/differences.py "$1" tests/audits/f711172-zero-fills
    python3 tests/formal/differences.py "$1" tests/audits/f711172-zero-overlaps
    python3 tests/formal/zero_audit.py "$1"
    python3 tests/interop.py "$1"
    python3 tests/compat.py "$1"
    echo "Migration inventory and layout fixtures"
    python3 tests/inventory.py "$1"
    python3 tests/methods.py "$1"
    python3 tests/upstream_layout.py "$1"
    python3 tests/parity.py "$@"
}
verify_ktui "$@"; exit $?
