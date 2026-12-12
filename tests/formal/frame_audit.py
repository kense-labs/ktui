"""Check mixed audit handling without executing the upstream solver."""
from contextlib import redirect_stdout
from io import StringIO
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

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


if __name__ == "__main__":
    with TemporaryDirectory() as tmp:
        exercise(Path(tmp))
    print("full-frame replay and rejection checks passed")
