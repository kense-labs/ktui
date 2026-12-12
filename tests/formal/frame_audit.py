"""Check mixed audit handling without executing the upstream solver."""
from contextlib import redirect_stdout
from io import StringIO
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

from z3 import sat, unsat

import differences
import parity


def exercise(directory):
    labels = ["flex_app 0/0 2x1"]
    a, b = "|:-1,-1,0|", " :256,0,1|"
    parity.write_audit(directory, parity.long_layouts, parity.long_layouts()[0], [], [], [])
    parity.write_audit(directory, parity.long_layouts, parity.long_layouts()[0], [], [], [], {})

    def flex_app():
        return labels, "", ""

    def check(enabled, expected):
        try:
            differences.certify(None, directory, flex_replays=enabled)
        except ValueError:
            if expected:
                raise
        else:
            if not expected:
                raise AssertionError("accepted an invalid or unrequested application replay")

    with patch.object(parity, "flex_frames", return_value=flex_app()), redirect_stdout(StringIO()):
        check(True, False)
        parity.write_audit(directory, flex_app, labels, [a+b], [b+a], [0])
        parity.write_audit(directory, flex_app, labels, [a+b], [b+a], [0], {0:[a+b, b+a]})
        check(False, False)
        check(True, True)
        for key, value in (("upstream", a), ("ktui", b), ("ktui", b+a+"extra")):
            for stage in ("first", "replay"):
                path = directory / f"flex_app.{stage}.json"
                record = json.loads(path.read_text())
                row = record["differences"][0]
                row.update(upstream=a+b, ktui=b+a)
                row[key] = value
                if stage == "replay":
                    row["replays"] = [row["ktui"]]
                path.write_text(json.dumps(record))
            check(True, False)


def exercise_dual_reuse():
    # Two panes share four cells. With unit targets and equal costs every
    # split from 1+3 to 3+1 is optimal. A zero-width pane is suboptimal.
    group = """2 Start 0 4
Equal -1 0 0 1
Equal -1 -400 5 1
Equal -1 0 1 1 0 -1
Equal -1 0 3 1 2 -1
Equal -1 0 5 1 4 -1
GreaterOrEqual -1 0 2 1 1 -1
GreaterOrEqual -1 0 4 1 3 -1
Equal 1 -100 2 1 1 -1
Equal 1 -100 4 1 3 -1"""

    def frame(x):
        return f"0,{x}|{x},{4-x}|0,0|{x},0|4,0|"

    for a in range(5):
        for b in range(5):
            row = {"ktui": frame(a), "upstream": frame(b)}
            got = differences.check_entry("signed_minima", 0, row, group)
            expected = {"ktui": sat if 0 < a < 4 else unsat,
                        "upstream": sat if 0 < b < 4 else unsat}
            if got != expected:
                raise ValueError(f"incorrect dual reuse at {a}, {b}: {got}")


if __name__ == "__main__":
    exercise_dual_reuse()
    with TemporaryDirectory() as tmp:
        exercise(Path(tmp))
    print("full-frame replay and rejection checks passed")
