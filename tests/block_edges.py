"""Compare title frames at original coordinates, recording upstream panics separately."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

import parity


def check(upstream):
    if (subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=upstream, text=True).strip() != parity.REV
            or subprocess.check_output(["git", "status", "--porcelain"], cwd=upstream)):
        raise ValueError(f"expected clean Ratatui checkout at {parity.REV}")
    labels, rust, native = parity.block_titles(direct=True)
    # Only a known out-of-bounds panic from the pinned renderer can be
    # classified as such. Any other panic still fails the test.
    rust = rust.replace("b.render(area,&mut buf);", """
        let attempt = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| b.render(area,&mut buf)));
        if let Err(error) = attempt {
            let message = error.downcast_ref::<String>().map(String::as_str).unwrap_or("");
            if area == Rect::new(65530,65530,5,4) && message.starts_with("index outside of buffer:")
                && message.ends_with("but index is (65535, 65533)") {
                println!("UPSTREAM_PANIC");
                continue;
            }
            std::panic::resume_unwind(error);
        }""")
    with tempfile.TemporaryDirectory(dir=parity.TESTS) as tmp:
        root = Path(tmp)
        probe = parity.build_probe(root, "edge", native)
        actual = subprocess.check_output([root / probe], text=True, timeout=60).splitlines()
        (root / "src").mkdir()
        (root / "src/main.rs").write_text(rust)
        shutil.copy(upstream / "Cargo.lock", root)
        deps = "".join(f"{crate}={{path={json.dumps(str(upstream / crate))}}}\n"
                       for crate in ("ratatui-core", "ratatui-widgets"))
        (root / "Cargo.toml").write_text('[package]\nname="block_edges"\nversion="0.1.0"\n'
                                         'edition="2024"\n[dependencies]\n' + deps)
        subprocess.run(["cargo", "build", "--quiet", "--target-dir", "target"], cwd=root, check=True)
        result = subprocess.run([root / "target/debug/block_edges"], text=True, capture_output=True, timeout=60)
        if result.returncode:
            raise RuntimeError(result.stderr)
        expected = result.stdout.splitlines()
    if len(labels) != len(expected) or len(actual) != len(labels):
        raise ValueError("unexpected frame count")
    panics = []
    for i, (label, reference, frame) in enumerate(zip(labels, expected, actual)):
        if reference == "UPSTREAM_PANIC":
            panics.append(i)
        elif reference != frame:
            raise ValueError(f"{label} upstream={reference!r} ktui={frame!r}")
    print(f"{len(labels)-len(panics)} direct matches, {len(panics)} upstream panics, "
          f"{len(actual)} native frames")
    print("Upstream panic indices", panics)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    check(parser.parse_args().upstream.resolve())
