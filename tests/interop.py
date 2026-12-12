"""Verify the optional Rust adapters against the pinned backends and the K codec."""
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from parity import REV, TESTS, progress


def check(upstream):
    def git(*args):
        return subprocess.check_output(["git","-C",upstream,*args], text=True).strip()
    if git("rev-parse","HEAD") != REV or git("status","--porcelain"):
        raise SystemExit(f"expected clean Ratatui checkout at {REV}")
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        shutil.copy(upstream / "Cargo.lock", root)
        (root / "src").mkdir()
        shutil.copy(TESTS / "interop.rs", root / "src/main.rs")
        manifest = ['[package]','name="ktui-backend-check"','version="0.0.0"','edition="2024"',
                    '[dependencies]', 'anstyle="1.0.3"']
        for crate in ("core","crossterm","termina","termwiz","termion"):
            name = "ratatui-" + crate
            path = json.dumps(str(upstream / name))
            flags = '' if crate == "termion" else ',features=["underline-color"]'
            if crate == "core":
                flags = ',features=["underline-color","anstyle"]'
            manifest.append(f'{name}={{path={path}{flags}}}')
        bridge = json.dumps(str(TESTS.parent / "interop"))
        manifest.append(f'ktui-style={{path={bridge},features=["termion","termwiz","termina","crossterm","crossterm-0-28","anstyle"]}}')
        (root / "Cargo.toml").write_text("\n".join(manifest))
        with progress("Rust backend conversions"):
            records = subprocess.check_output(["cargo","run","--quiet"],cwd=root)
        if len(records) != 8192*16:
            raise RuntimeError("missing Rust style records")
        probe = root / "style_records"
        subprocess.run(["k","build",TESTS / "style_records.k","--debug","-o",probe],check=True)
        restored = subprocess.check_output([probe],input=records)
        if restored != records:
            raise RuntimeError("style record changed on round trip")
        print(f"{len(records)//16} Rust / K style records matched")


if __name__ == "__main__":
    check(Path(sys.argv[1]).resolve())
