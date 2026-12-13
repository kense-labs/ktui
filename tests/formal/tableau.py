"""Check the packed solver against the pre-compaction binary64 transcript."""
from hashlib import sha256
from pathlib import Path
import struct
import subprocess

# Same inputs and output format on 00bbfa7, with the previous
# BetweenTableau initializer. Include the pivot counts and signed zeros.
BASELINE = "cbcc79ec305dd027ce5e0cbdba39027db72a6edcb7f9b7ec1c80407fe8c4cfc9"
WIDTHS = (1, 3, 9, 23, 41, 47, 97, 99, 199, 4096, 65535)


def check(transcript):
    rows = transcript.replace(b"\r\n", b"\n")
    lines = rows.splitlines()
    if len(lines) != 11*len(WIDTHS)*5*7:
        raise ValueError("incomplete tableau transcript")
    pivots = coordinates = 0
    for i, line in enumerate(lines):
        n = i//(len(WIDTHS)*5*7)+2
        width = WIDTHS[i//(5*7) % len(WIDTHS)]
        ok, count, *bits = line.split()
        if ok != b"true" or len(bits) != 2*n+2:
            raise ValueError(f"missing solution at {i}")
        values = [struct.unpack(">d", int(v).to_bytes(8,"big"))[0] for v in bits]
        if values[0] != 0 or values[-1] != width*100:
            raise ValueError(f"viewport shifted at {i}")
        for start, end in zip(values[1::2], values[2::2]):
            if not (-1e-8 <= start <= end+1e-8 and end <= width*100+1e-8):
                raise ValueError(f"infeasible pane at {i}: {start}, {end}")
        pivots += int(count)
        coordinates += len(values)
    digest = sha256(rows).hexdigest()
    if digest != BASELINE:
        raise ValueError(f"tableau pivot counts or binary64 coordinates changed: {digest}")
    print(f"{len(lines)} solves matched, {pivots} pivots and {coordinates} binary64 coordinates")


if __name__ == "__main__":
    probe = Path(__file__).with_name("tableau_probe.k")
    check(subprocess.check_output(["k", "run", probe, "--debug"]))
