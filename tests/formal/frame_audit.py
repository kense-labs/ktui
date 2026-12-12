"""Check mixed audit handling without executing the upstream solver."""
from contextlib import redirect_stdout
from io import StringIO
import json
import math
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

from z3 import sat, unsat

import between_bits
import decimal_witnesses
import differences
import ieee64
import ties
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

    # Both unit targets cannot be tight at width four. A restricted
    # search must fall back to the complete problem and leave no state
    # behind for the next frame. Forcing a bad frame cannot certify it.
    rules = group.replace("Equal 1 -100", "Equal 10000000 -100").splitlines()[1:]
    tight = []
    problem = ties.prepare(rules, 2, tight=tight)
    solver, points, _, _ = problem
    if len(tight) != 2:
        raise AssertionError("missing strong target hints")
    for x, hint, expected in [(2,tight,sat), (0,[points[2] == 0],unsat),
                              (3,[points[2] == 300],sat), (1,tight,sat)]:
        witness = []
        status = ties.check(problem, 4, frame(x), witnesses=witness, tight=hint)
        if status != expected or len(witness) != int(expected == sat) or solver.num_scopes():
            raise AssertionError(f"incorrect restricted certificate at {x}: {status}")

    for a in range(5):
        for b in range(5):
            row = {"ktui": frame(a), "upstream": frame(b)}
            got = differences.check_entry("signed_minima", 0, row, group)
            expected = {"ktui": sat if 0 < a < 4 else unsat,
                        "upstream": sat if 0 < b < 4 else unsat}
            if got != expected:
                raise ValueError(f"incorrect dual reuse at {a}, {b}: {got}")


def exercise_ieee(directory):
    def reject(check, error=ValueError):
        try:
            check()
        except error:
            return
        raise AssertionError("invalid floating-point evidence accepted")

    # Check both sides of a cell threshold, including ties to even. The
    # predecessor and the threshold differ by one ULP at this magnitude.
    threshold = 2849.5
    below = math.nextafter(threshold, -math.inf)
    half = (threshold-below)/2
    if (ieee64.plus(below, half) != threshold or
            ieee64.plus(threshold, -2*half) != below or
            math.copysign(1, ieee64.rounded("-0")) != -1):
        raise AssertionError("binary64 rounding or sign lost")
    reject(lambda: ieee64.divide(1.0, 0.0), ArithmeticError)
    reject(lambda: ieee64.divide(0.0, 0.0), ArithmeticError)

    points = [0.0, 0.0, threshold, threshold, 4100.0, 4100.0]
    case = (["Fill(139)", "Fill(61)"], "SpaceBetween", 0, 41)
    with patch.object(between_bits, "native_points", return_value=[points]):
        reject(lambda: between_bits.check_coordinates([case], [points[:-1]]))
        reject(lambda: between_bits.check_coordinates([case], [points[:2]+[below]+points[3:]]))

    name = "wide_ratios"
    data = json.loads(decimal_witnesses.ARCHIVE.read_text())
    rows = data["suites"][name]
    indices = [r["index"] for r in rows]
    frames = {r["index"]: r["upstream"][-1] for r in rows}
    path = directory / "decimal.json"
    with patch.object(decimal_witnesses, "ARCHIVE", path):
        for key, value in (("label", ""), ("upstream", []), ("upstream", ["partial"]),
                           ("upstream", [frames[indices[0]]]*2)):
            original = rows[0][key]
            rows[0][key] = value
            path.write_text(json.dumps(data))
            reject(lambda: decimal_witnesses.check(name, indices, frames))
            rows[0][key] = original


if __name__ == "__main__":
    exercise_dual_reuse()
    with TemporaryDirectory() as tmp:
        exercise(Path(tmp))
        exercise_ieee(Path(tmp))
    print("full-frame replay and rejection checks passed")
