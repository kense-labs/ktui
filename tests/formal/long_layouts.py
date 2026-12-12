"""Certify a real optimal layout rounding to each K frame, allowing ties."""
from fractions import Fraction
from pathlib import Path
import subprocess
import sys
import tempfile

import dense
import parity


def candidate(n, pattern, width, row):
    # Recover integral widths from K. Reconstruct fractional runs where the
    # adjacent equal-size penalties can share a deficit or split a surplus.
    sizes = [int(pair.split(",")[1]) for pair in row.split("|")[:n]]
    extra = width - n
    if pattern == 3 and extra <= 7:
        sizes = [6, 2, 2, 2] + [Fraction(width-12, n-4)]*(n-4)
    elif pattern == 2 and extra == 2:
        left = n//2
        right = n-left-1
        if left > right:
            sizes = [Fraction(left-3, left)]*left + [6] + [1]*right
        else:
            sizes = [1]*left + [6] + [Fraction(right-3, right)]*right
    elif extra == 2:
        sizes = [6] + [Fraction(width-6, n-1)]*(n-1)
    elif (pattern == 0 and extra == 16) or (pattern == 2 and extra >= 12):
        i = 1 if pattern == 0 else 0
        sizes[i] = sizes[i+1] = Fraction(sizes[i]+sizes[i+1], 2)
    points = [0, 0]
    for size in sizes:
        points.extend([points[-1]+100*size]*2)
    return points


def main():
    upstream = dense.pinned_upstream(sys.argv[1])
    labels, rust, k = parity.long_layouts()
    # Capture the original three nested loops just before the live split.
    cases = rust[rust.index("fn main()"):rust.index("let (panes,gaps) = layout.split_with_spacers")]
    cases = cases.replace("let layout = Layout::horizontal(cs).flex(Flex::Start);",
                          "let flex = Flex::Start; let spacing = 0;")
    cases += "let width = width as u16;"
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        root = Path(tmp)
        captured = dense.capture(upstream,root,cases).split("case ")[1:]
        (root / "probe.k").write_text(k)
        rows = subprocess.check_output(["k","run","probe.k","--debug"],cwd=root,text=True).splitlines()
    if len(captured) != len(labels) or len(rows) != len(labels):
        raise ValueError("case counts disagree")
    for i, (label, group, row) in enumerate(zip(labels, captured, rows)):
        header, *rules = group.splitlines()
        n, mode, spacing, width = header.split()
        n, width, pattern = int(n), int(width), i//4 % 4
        if (mode, spacing) != ("Start", "0") or not rules or label != f"{n} panes pattern={pattern} width={width}":
            raise ValueError(f"unexpected case {label} {header}")
        points = candidate(n, pattern, width, row)
        if dense.frame(points) != row:
            raise ValueError(f"{label}: ktui did not render the candidate")
        dense.certify(points, rules, unique=False)
        print(f"certified optimum {label}", flush=True)


if __name__ == "__main__":
    main()
