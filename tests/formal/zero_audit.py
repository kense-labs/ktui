"""Regression for recorded non-optimal upstream frames, not a parity pass."""
import sys

from z3 import sat, unsat
import dense
import differences
import parity
import ties


def check(groups, directory, expected, *counterexamples):
    count = 0
    rejected = []
    suite, origin, _, _ = differences.PROBES["zero_runs"]
    labels, _, _ = suite()
    for entry in differences.read_audit(directory, "zero_runs", labels):
        group = groups[entry["index"]]
        results = differences.check_entry("zero_runs", origin, entry, group)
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


def certify_current(upstream):
    # The archived first runs contain only mismatches. Check every
    # current K output independently, including rows where both agree.
    cases, groups, frames = differences.capture_current(upstream, "zero_runs")
    ties.certify(cases, groups, frames, progress=240)
    print(f"certified all {len(frames)} current zero_runs frames")
    return groups


def main():
    upstream = dense.pinned_upstream(sys.argv[1])
    groups = certify_current(upstream)
    directory = parity.TESTS / "audits/f711172-zero-runs"
    check(groups, directory, 18, 1356)
    check(groups, directory / "repeat", 30, 1365)
    check(groups, directory / "spacers", 20, 1436, 1640)
    check(groups, directory / "full", 27, 1579, 1917)
    check(groups, directory / "around", 22, 1407)
    check(groups, directory / "mixed-min", 18, 1414)
    check(groups, directory / "pairs", 20, 1724)
    check(groups, directory / "triples", 26, 1727, 1772, 1774)
    check(groups, directory / "mixed-fills", 24, 1603, 1911)
    check(groups, directory / "signed-minima", 27, 1385, 1402, 1665)
    check(groups, directory / "weighted-boundaries", 25, 1726)


if __name__ == "__main__":
    main()
