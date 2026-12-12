"""Regression for recorded non-optimal upstream frames, not a parity pass."""
import sys

from z3 import sat, unsat
import dense
import differences
import parity


def check(upstream, directory, expected, *counterexamples):
    count = 0
    rejected = []
    for _, entry, results in differences.check_pairs(upstream, directory, {"zero_runs"}):
        count += 1
        if results["ktui"] != sat:
            raise ValueError(f"K frame failed at {entry['index']}: {results}")
        if results["upstream"] == unsat:
            rejected.append(entry["index"])
        elif results["upstream"] != sat:
            raise ValueError(f"inconclusive upstream frame at {entry['index']}: {results}")
    if count != expected or rejected != list(counterexamples):
        raise ValueError(f"unexpected audit: {count} differences, rejected {rejected}")
    print(f"{count} K and {count-len(rejected)} upstream optima certified, rejected recorded upstream zero_runs indices {rejected}")


def main():
    upstream = dense.pinned_upstream(sys.argv[1])
    directory = parity.TESTS / "audits/f711172-zero-runs"
    check(upstream, directory, 18, 1356)
    check(upstream, directory / "repeat", 30, 1365)
    check(upstream, directory / "spacers", 20, 1436, 1640)
    check(upstream, directory / "full", 27, 1579, 1917)
    check(upstream, directory / "around", 22, 1407)
    check(upstream, directory / "mixed-min", 18, 1414)
    check(upstream, directory / "pairs", 20, 1724)
    check(upstream, directory / "triples", 26, 1727, 1772, 1774)
    check(upstream, directory / "mixed-fills", 24, 1603, 1911)


if __name__ == "__main__":
    main()
