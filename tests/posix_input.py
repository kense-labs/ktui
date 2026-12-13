"""Build and run the standalone POSIX decoder checks with the local K ABI."""
import argparse
import os
from pathlib import Path
import shlex
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def generated_include(directory):
    # A fresh build isolates this compiler's klang.h from other K versions.
    home = directory / "home"
    subprocess.run(["k", "build", "--debug", "tests/inline_cursor.k",
                    "-o", directory / "cursor"], cwd=ROOT, check=True,
                   env=dict(os.environ, K_HOME=str(home)))
    headers = list(home.rglob("klang.h"))
    if len(headers) != 1:
        raise RuntimeError(f"expected one generated klang.h, found {headers}")
    return headers[0].parent


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--include", type=Path, default=os.environ.get("K_INCLUDE"),
                        help="reuse a local K build's klang.h directory")
    parser.add_argument("--sanitize", action="store_true", help="enable ASan and UBSan")
    args = parser.parse_args()
    if os.name != "posix":
        print("POSIX input checks skipped on this platform")
        return
    with tempfile.TemporaryDirectory(prefix="ktui-posix-") as tmp:
        directory = Path(tmp)
        include = args.include or generated_include(directory)
        if not (include / "klang.h").is_file():
            parser.error(f"no klang.h in {include}")
        flags = ["-O1", "-g", "-Wall", "-Wextra"]
        if args.sanitize:
            flags.extend(["-fsanitize=address,undefined", "-fno-sanitize-recover=all"])
        compiler = shlex.split(os.environ.get("CC", "cc"))
        binary = directory / "input"
        subprocess.run([*compiler, *flags, "-I", include, ROOT / "tests/posix_input.c",
                        "-o", binary], check=True)
        subprocess.run([binary], timeout=30, check=True)


if __name__ == "__main__":
    main()
