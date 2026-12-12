"""Check that dense audit collection and replay cannot hide failed comparisons."""
from contextlib import redirect_stdout
from io import StringIO
import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
from unittest.mock import patch

import dense
import parity


def exercise(directory, strict, name):
    labels = ["success", "wrong row", "panic", "stalled", "slow"]
    rows = ["1,2|"]*len(labels)

    def reference(command, *, capture_output, timeout):
        index = int(command[-1])
        if index == 3 or (index == 4 and timeout == 5):
            raise subprocess.TimeoutExpired(command,timeout,output=b"1,2|")
        return subprocess.CompletedProcess(command,101 if index == 2 else 0,
                                          b"0,0|\n" if index == 1 else b"1,2|\n",
                                          b"solver failed" if index == 2 else b"")

    def replay():
        return dense.verify_live(directory,labels,rows,name)

    with redirect_stdout(StringIO()), patch.object(subprocess,"run",side_effect=reference), \
            patch.object(subprocess,"check_output",return_value="\n".join(rows)):
        failures = parity.compare_dense(directory,"probe",labels,False,strict,directory,name)
        if failures != 3 or replay() != 3:
            raise AssertionError("failed dense comparisons must remain failures")
        stalled = json.loads((directory/f"{name}.03.json").read_text())
        if [a["limit"] for a in stalled["attempts"]] != ([75] if strict else [2] if name in ("heavy_fills","mixed_fills") else [5,10,20]):
            raise AssertionError("unexpected timeout schedule")
        slow = json.loads((directory/f"{name}.04.json").read_text())
        if [a["limit"] for a in slow["attempts"]] != ([75] if strict else [2] if name in ("heavy_fills","mixed_fills") else [5,10]):
            raise AssertionError("retried a completed comparison")
        path = directory/f"{name}.01.json"
        original = path.read_text()
        for mutation in ("status","duplicate","revision","ktui","missing"):
            data = json.loads(original)
            if mutation == "status":
                data["attempts"][0]["status"] = "matched"
            elif mutation == "duplicate":
                data["attempts"] *= 2
            elif mutation != "missing":
                data[mutation] = "changed"
            path.write_text(json.dumps(data))
            if mutation == "missing":
                path.unlink()
            try:
                replay()
            except ValueError:
                continue
            raise AssertionError(f"accepted {mutation} audit")


if __name__ == "__main__":
    for strict in (True,False):
        with TemporaryDirectory() as tmp:
            for name in ("dense_layouts","heavy_fills","mixed_fills"):
                exercise(Path(tmp),strict,name)
    print("dense solver audit and rejection checks passed")
