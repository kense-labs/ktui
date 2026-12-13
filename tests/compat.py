"""Run identical Rust widget and core clients with ktui and the pinned Ratatui core."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

from parity import REV, TESTS, collection_navigation, collection_windows, progress


def swatch_probe():
    """Generate identical Rust field accesses from the K swatch inventory."""
    source = (TESTS.parent / "src/domain/palette.k").read_text()
    fields = []
    for family, name, body in re.findall(r"let (MATERIAL|TAILWIND)_(\w+)([^;]*);", source):
        path = f"ratatui::style::palette::{family.lower()}::{name}"
        names = re.findall(r"(\w+): Color\.Rgb", body)
        if not names and ": Color =" not in body:
            raise ValueError(f"missing palette fields in {path}")
        fields.extend([f"{path}.{field}" for field in names] or [path])
    if len(fields) != 500:
        raise ValueError(f"incomplete palette inventory: {len(fields)}")
    return '\nfn swatches(){for color in [' + ','.join(fields) + ']{println!("swatch {color}")}}\n'


def collection_probes():
    """Run the same high-cardinality clients used by the K parity harness."""
    code = []
    for probe, expected in [(collection_navigation, 250), (collection_windows, 7776)]:
        labels, source, _ = probe()
        if len(labels) != expected:
            raise ValueError(f"incomplete {probe.__name__} inventory")
        # Adapt only the crate paths and entry point. Leave all rendering,
        # navigation, serialized state and cell comparisons unchanged.
        source = source.replace("ratatui_core::", "ratatui::")
        source = source.replace("ratatui_widgets::list::", "ratatui::widgets::")
        source = source.replace("ratatui_widgets::{list::{List,ListState,ListDirection},table::{Table,Row,TableState}}",
                                "ratatui::widgets::{List,ListState,ListDirection,Table,Row,TableState}")
        source = source.replace("fn main()", "pub fn main()")
        code.append(f"mod {probe.__name__} {{\n{source}\n}}\n")
    return "".join(code)


def check(upstream):
    def git(*args):
        return subprocess.check_output(["git", "-C", upstream, *args], text=True).strip()

    if git("rev-parse", "HEAD") != REV or git("status", "--porcelain"):
        raise SystemExit(f"expected clean Ratatui checkout at {REV}")
    compat = TESTS.parent / "compat"
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        env = dict(os.environ)
        env.setdefault("CARGO_TARGET_DIR", str(root / "target"))
        with progress("Rust compatibility integration tests"):
            subprocess.run(["cargo", "test", "--locked", "--all-features"], cwd=compat, env=env, check=True)
        (root / "src").mkdir()
        (root / "src/main.rs").write_text((TESTS / "compat.rs").read_text() + swatch_probe() + collection_probes())

        cases = re.findall(r'check_breaks\("([^"]+)"', (TESTS / "unicode_breaks.k").read_text())
        if len(cases) != 766:
            raise ValueError("incomplete Unicode test inventory")
        (root / "src/clusters.txt").write_text("\n".join(case.replace("\\x","") for case in cases))

        def run(path):
            manifest = f"""[package]
name="ktui-layout-client"
version="0.0.0"
edition="2024"
[dependencies]
palette="0.7.7"
serde_json="1"
ratatui={{path={json.dumps(str(path))},default-features=false,features=["palette","serde","underline-color","macros","layout-cache","std","unstable-widget-ref","unstable-rendered-line-info"]}}
"""
            (root / "Cargo.toml").write_text(manifest)
            with progress(f"Rust compatibility client using {path.name}"):
                return subprocess.check_output(["cargo", "run", "--quiet"], cwd=root,
                                               env=env, text=True).splitlines()

        shutil.copy(upstream / "Cargo.lock", root)
        expected = run(upstream / "ratatui")
        actual = run(compat)
        if len(expected) != 33310 or len(actual) != len(expected):
            raise RuntimeError(f"incorrect output lengths {len(expected)} and {len(actual)}")
        with progress("K style mask comparison"):
            masks = subprocess.check_output(["k","run",TESTS / "compat_masks.k","--debug"],text=True).splitlines()
        if masks != expected[:8192]:
            first = next((i for i,(a,b) in enumerate(zip(masks,expected)) if a != b),None)
            raise RuntimeError(f"K style mismatch at {first}, got {len(masks)} rows")
        failures = [(i, a, b) for i, (a, b) in enumerate(zip(expected, actual), 1) if a != b]
        for i, a, b in failures[:10]:
            # Serialized screens can be thousands of characters long. Show
            # the case label and the first differing cell instead of the full frame.
            at = next((j for j, (x, y) in enumerate(zip(a, b)) if x != y), min(len(a), len(b)))
            part = slice(max(at - 60, 0), at + 100)
            print(f"row {i}, character {at}, case {a[:80]}\nupstream {a[part]}\nktui {b[part]}")
        if failures:
            raise RuntimeError(f"{len(failures)} Rust compatibility rows differed")
        print(f"{len(actual)} Rust compatibility rows matched on first run")


if __name__ == "__main__":
    check(Path(sys.argv[1]).resolve())
