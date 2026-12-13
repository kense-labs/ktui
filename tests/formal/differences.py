"""Check both first-run outputs for each recorded contested layout against the same LP."""
import argparse
import json
import re
import subprocess
from pathlib import Path
import tempfile

from z3 import sat
import dense
import parity
import ties

# Reuse the live input loops, replacing just the solve with constraint
# capture. Row indices come from the audit, never from formatted labels.
PROBES = {
    "distributed_ratios": (parity.distributed_ratios, 0, "let (panes,gaps) = spec.split_with_spacers",
                           "emit(&cs,mode,gap,width)"),
    "aligned_ratios": (parity.aligned_ratios, 0, "let (panes,gaps) = spec.split_with_spacers",
                       "emit(&cs,mode,gap,extent as u16)"),
    "overlap_ratios": (parity.overlap_ratios, 0, "let (panes,gaps) = spec.split_with_spacers",
                       "emit(&cs,Flex::Start,gap,extent as u16)"),
    "fixed_ratios": (parity.fixed_ratios, 0, "let (panes,gaps) = layout.split_with_spacers",
                     "emit(cs,mode,gap,width)"),
    "wide_ratios": (parity.wide_ratios, 0, "let (panes,gaps) = layout.split_with_spacers",
                    "emit(cs,mode,gap,width)"),
    "weighted_boundaries": (parity.weighted_boundaries, 0, "let (panes,gaps) = layout.split_with_spacers",
                            "emit(cs,mode,gap,width)"),
    "signed_minima": (parity.signed_minima, 0, "let (panes,gaps) = layout.split_with_spacers",
                      "emit(cs,mode,gap,width)"),
    "isolated_lengths": (parity.isolated_lengths, 1, "let r = spec.split(",
                         "emit(cs, mode, gap as i16, w+gaps*gap.max(0) as u16)"),
    "legacy_overlaps": (parity.legacy_overlaps, 1, "let r = spec.split(",
                        "emit(cs, mode, gap as i16, w)"),
    "overlapping_minima": (parity.overlapping_minima, 1, "let r = spec.split(",
                           "emit(cs, mode, gap as i16, w)"),
    "overlapping_lengths": (parity.overlapping_lengths, 1, "let r = spec.split(",
                            "emit(cs, mode, gap as i16, w)"),
    "anchored_lengths": (parity.anchored_lengths, 1, "let r = spec.split(",
                         "emit(cs, mode, gap as i16, w+gaps*gap.max(0) as u16)"),
    "proportional_shortages": (parity.proportional_shortages, 1, "let r = spec.split(",
                               "emit(cs, mode, gap as i16, w+gaps*gap.max(0) as u16)"),
    "zero_overlaps": (parity.zero_overlaps, 1, "let r = spec.split(",
                      "emit(cs, mode, gap as i16, w)"),
    "zero_runs": (parity.zero_runs, 1, "let r = spec.split(",
                  "emit(cs, mode, gap as i16, w+gaps*gap.max(0) as u16)"),
    "zero_fills": (parity.zero_fills, 1, "let r = spec.split(",
                   "emit(cs, mode, gap as i16, w+gaps*gap.max(0) as u16)"),
    "mixed_shortages": (parity.mixed_shortages, 1, "let r = spec.split(",
                        "emit(cs, mode, gap as i16, w+gaps*gap.max(0) as u16)"),
    "length_runs": (parity.length_runs, 1, "let r = spec.split(",
                    "emit(cs, mode, gap as i16, w+gaps*gap.max(0) as u16)"),
    "flanking_lengths": (parity.flanking_lengths, 2, "for _ in 0..if replay.is_empty()",
                         "emit(&[Length(a),Min(b),Length(c)], mode, gap, w)"),
    "grid": (parity.grid, None, "for _ in 0..if replay.is_empty()",
             "emit(cs, flex, match s { Spacing::Overlap(v) => -(v as i16), Spacing::Space(v) => v as i16 }, "
             "if row%4 >= 2 { w.saturating_sub(4) } else { w })"),
    "long_layouts": (parity.long_layouts, 0, "let (panes,gaps) = layout.split_with_spacers",
                     "emit(&cs, Flex::Start, 0, width as u16)"),
}


def read_audit(directory, name, labels, *, failures=None):
    def load(stage):
        data = json.loads((directory / f"{name}.{stage}.json").read_text(encoding="utf-8"))
        if (data["revision"],data["suite"],data["total"]) != (parity.REV,name,len(labels)):
            raise ValueError(f"{name}: wrong revision, suite or case count")
        return data["differences"]

    first, replay = load("first"), load("replay")
    if len(first) != len(replay):
        raise ValueError(f"{name}: replay count mismatch")
    previous = -1
    for entry, saved in zip(first,replay):
        attempts = saved.pop("replays")
        i = entry["index"]
        if (not previous < i < len(labels) or labels[i] != entry["label"] or
                entry != saved or entry["ktui"] == entry["upstream"]):
            raise ValueError(f"{name}: inconsistent first observation at {i}")
        if not 1 <= len(attempts) <= 32:
            raise ValueError(f"{name}: invalid replay count at {i}")
        if entry["ktui"] not in attempts:
            error = f"{name}: no matching full replay at {i}"
            if failures is None:
                raise ValueError(error)
            # Report the failed replay and still check both first-run
            # frames. A replay failure must not hide an invalid optimum.
            failures.append(error)
        previous = i
    return first


def instrument(rust, indices, marker, emit):
    # Retain the original imports in a private module to avoid collisions.
    rust = rust.replace("fn main()", "pub fn run()").replace(
        "std::env::args().skip(1).map(|s| s.parse().unwrap()).collect()", f"vec!{indices}")
    if "let mut cs = vec!" in rust:
        rust = rust.replace("Layout::horizontal(cs)", "Layout::horizontal(cs.clone())")
    start = rust.index(marker)
    end = rust.index("println!();", start) + len("println!();")
    if marker.startswith("for _"):
        end = rust.index("}",end)+1
    return rust[:start]+emit+".unwrap();"+rust[end:]


def grid_frame(row, index, width):
    # Grid probes print full rectangles. Verify the transverse coordinate
    # too, then translate the split axis back to the solver's origin.
    vertical = index%2 == 1
    margin = index%4 >= 2
    start = 65535-width-2 if margin else (2 if vertical else 3)
    cross = 65530 if margin else (3 if vertical else 2)
    cells = []
    for item in row.rstrip("|").split("|"):
        x,y,w,h = map(int,item.split(","))
        if vertical:
            x,y,w,h = y,x,h,w
        if (y,h) != (cross,4) or not start <= x <= x+w <= start+width:
            raise ValueError(f"invalid grid rectangle {item}")
        cells.append(f"{x-start},{w}|")
    return "".join(cells)


def complete_frame(row, n, width, origin):
    cells = [tuple(map(int, item.split(","))) for item in row.rstrip("|").split("|")]
    if len(cells) == 2*n+1 and origin == 0:
        return row
    if len(cells) != n or origin == 0:
        raise ValueError(f"unexpected pane count: {row}")
    panes, gaps, cursor = [], [], 0
    for x,size in cells:
        start = x-origin
        if not 0 <= start <= start+size <= width:
            raise ValueError(f"invalid interval: {row}")
        gaps.append((cursor,max(0,start-cursor)))
        panes.append((start,size))
        cursor = start+size
    gaps.append((cursor,width-cursor))
    return "".join(f"{x},{size}|" for x,size in panes+gaps)


def check_rational_frames(inputs, expected):
    """Compare actual pane and spacer output with the independent rational projection."""
    labels, _, program = parity.layout_frames(inputs, rational=True)
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        root = Path(tmp)
        (root / "probe.k").write_text(program)
        frames = subprocess.check_output(["k", "run", "probe.k", "--debug"], cwd=root, text=True).splitlines()
    if not labels or len(labels) != len(frames) or len(frames) != len(expected):
        raise ValueError("incomplete rational frame capture")
    for i, (label, actual, model) in enumerate(zip(labels, frames, expected)):
        if actual != model:
            raise ValueError(f"rational tie case {i} {label}: K {actual} != model {model}")
    print(f"checked {len(frames)} native rational frames")


def capture_current(upstream, name):
    """Collect the full native probe and upstream rules, including matching rows."""
    suite, origin, marker, emit = PROBES[name]
    return capture_probe(upstream, name, suite(), origin, marker, emit)


def capture_probe(upstream, name, probe, origin, marker, emit):
    labels, rust, k = probe
    body = instrument(rust, [], marker, emit)
    program = ("#[allow(unused_variables,unused_imports)] mod probe { use super::emit; "
               + body + "} fn main() { probe::run(); }")
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        root = Path(tmp)
        groups = dense.capture_program(upstream, root, program).split("case ")[1:]
        (root / "probe.k").write_text(k)
        outputs = subprocess.check_output(["k", "run", "probe.k", "--debug"], cwd=root, text=True).splitlines()
    if not labels or len(groups) != len(labels) or len(outputs) != len(labels):
        raise ValueError(f"incomplete {name} capture")
    cases, frames = [], []
    for group, output in zip(groups, outputs):
        n, mode, gap, width = group.splitlines()[0].split()
        cases.append((int(n), mode, int(gap), int(width)))
        frames.append(complete_frame(output, int(n), int(width), origin))
    return cases, groups, frames


def certify(upstream, directory, *, flex_replays=False):
    # Refuse to silently omit unsupported mismatches in a mixed report.
    first = {p.name.removesuffix(".first.json") for p in directory.glob("*.first.json")}
    replay = {p.name.removesuffix(".replay.json") for p in directory.glob("*.replay.json")}
    if first != replay:
        raise ValueError("incomplete first-run or replay records")
    if flex_replays:
        if "flex_app" not in first:
            raise ValueError("missing flex_app records")
        labels, _, _ = parity.flex_frames(upstream)
        frames = read_audit(directory, "flex_app", labels)
        for frame in frames:
            width, height = map(int,frame["label"].split()[-1].split("x"))
            for key in ("ktui", "upstream"):
                # A cell symbol can itself contain '|'. Count only complete
                # style suffixes and require the entire row to be consumed.
                cells = re.split(r":-?\d+,-?\d+,\d+\|", frame[key])
                if len(cells) != width*height+1 or cells[-1] or not all(cells[:-1]):
                    raise ValueError(f"incomplete {key} frame for {frame['label']}")
        print(f"matched {len(frames)} flex_app full-frame replays (outside layout proofs)")
        first.remove("flex_app")
    for name in first - PROBES.keys():
        for stage in ("first", "replay"):
            report = json.loads((directory / f"{name}.{stage}.json").read_text(encoding="utf-8"))
            if report["differences"]:
                raise ValueError(f"{name}: unsupported differences in the audit")
    failures = []
    count = 0
    for name, entry, results in check_pairs(upstream, directory, first, failures=failures):
        count += 1
        for side, status in results.items():
            if status != sat:
                failures.append(f"{name} {entry['label']} {side}: {status}")
        if count % 25 == 0:
            print(f"checked {count} pairs",flush=True)
    if failures:
        raise ValueError("\n".join(failures))
    if count:
        print(f"certified both optima and matched replay for {count} first-run differences")
    else:
        print("No first-run differences in the audited layout suites")


def check_pairs(upstream, directory, first, *, failures=None):
    items, modules, calls = [], [], []
    for name,(suite,origin,marker,emit) in PROBES.items():
        if name not in first:
            continue
        labels,rust,_ = suite()
        rows = read_audit(directory, name, labels, failures=failures)
        if not rows:
            continue
        body = instrument(rust, [row["index"] for row in rows], marker, emit)
        modules.append(f"#[allow(unused_variables,unused_imports)] mod {name} {{ use super::emit; {body} }}")
        calls.append(f"{name}::run();")
        items.extend((name,origin,row) for row in rows)
    if not first.intersection(PROBES):
        raise ValueError("no supported audit records found")
    if not items:
        return
    program = "\n".join(modules)+"\nfn main() {"+"".join(calls)+"}"
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        groups = dense.capture_program(upstream,Path(tmp),program).split("case ")[1:]
    if len(groups) != len(items):
        raise ValueError("captured constraint count mismatch")
    for (name,origin,entry),group in zip(items,groups):
        yield name, entry, check_entry(name, origin, entry, group)


def check_entry(name, origin, entry, group):
    header, *rules = group.splitlines()
    n, _, _, width = header.split()
    n, width = int(n), int(width)

    def frame(side):
        if name == "grid":
            return grid_frame(entry[side], entry["index"], width)
        return complete_frame(entry[side], n, width, origin)

    native, reference = ties.check_pair(rules, n, width, frame("ktui"), frame("upstream"))
    return {"ktui": native, "upstream": reference}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--flex-replays", action="store_true",
                        help="also check flex_app frame replays in a mixed audit")
    args = parser.parse_args()
    certify(dense.pinned_upstream(args.upstream), args.directory, flex_replays=args.flex_replays)
