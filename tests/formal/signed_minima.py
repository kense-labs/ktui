"""Certify contested splits across the signed Min boundary with upstream rules."""
import argparse
from pathlib import Path

import dense
import differences
import parity
import ties


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    upstream = dense.pinned_upstream(parser.parse_args().upstream)
    cases, groups, rows = differences.capture_current(upstream, "signed_minima")
    expected = [(len(cs), mode, gap, width) for cs, mode, gap, width in parity.signed_minimum_inputs()]
    if cases != expected or len(cases) != 4*len(parity.SIGNED_MINIMA):
        raise ValueError("signed minimum case order or count changed")
    ties.certify(cases, groups, rows)
    for i in range(0, len(rows), 4):
        if rows[i] != rows[i+1] or rows[i] != rows[i+2]:
            raise ValueError(f"wrapped minimum changed the frame for {parity.SIGNED_MINIMA[i//4]}")
    print(f"certified {len(rows)} signed minimum layouts")


if __name__ == "__main__":
    main()
