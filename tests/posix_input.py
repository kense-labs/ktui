"""Build and run the pure-K POSIX input decoder checks."""
import argparse
import os
from pathlib import Path
import shlex
import stat
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--include", type=Path, default=os.environ.get("K_INCLUDE"),
                        help="accepted for CLI compatibility; ignored by pure-K build")
    parser.add_argument("--sanitize", action="store_true", help="enable ASan and UBSan")
    args = parser.parse_args()
    if os.name != "posix":
        print("POSIX input checks skipped on this platform")
        return
    with tempfile.TemporaryDirectory(prefix="ktui-posix-") as tmp:
        directory = Path(tmp)
        binary = directory / "posix_input"
        cmd = ["k", "build", "--debug", "tests/posix_input.k", "-o", str(binary)]
        env = dict(os.environ)
        if args.sanitize:
            compiler = shlex.split(os.environ.get("CC", "cc"))
            wrapper = directory / "cc_san.sh"
            quoted = " ".join(shlex.quote(part) for part in compiler)
            wrapper.write_text(
                f"#!/bin/sh\nexec {quoted} -fsanitize=address,undefined -fno-sanitize-recover=all \"$@\"\n",
                encoding="utf-8",
            )
            wrapper.chmod(wrapper.stat().st_mode | stat.S_IXUSR)
            cmd.extend(["--cc", str(wrapper)])
            env["K_HOME"] = str(directory / "home")
        subprocess.run(cmd, cwd=ROOT, env=env, check=True)
        subprocess.run([str(binary)], timeout=60, check=True)


if __name__ == "__main__":
    main()
