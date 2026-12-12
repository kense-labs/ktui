"""Fail early on dependencies required by the full verification run."""
from importlib import import_module
import subprocess
import sys


def check(upstream):
    for module in ("wcwidth", "pyte", "z3"):
        try:
            import_module(module)
        except (ImportError, OSError) as error:
            raise SystemExit(
                f"Cannot load {module} with {sys.executable} ({error}). "
                "Activate the test environment or run python3 -m pip install -r tests/requirements.txt"
            ) from error

    from formal.dense import pinned_upstream
    try:
        pinned_upstream(upstream)
        for command in (["k", "version"], ["cargo", "--version"], ["rustc", "--version"]):
            subprocess.run(command, check=True, stdout=subprocess.DEVNULL)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        raise SystemExit(f"Cannot start ktui verification ({error})") from error
    print("Verification dependencies and pinned Ratatui checkout ready")


if __name__ == "__main__":
    check(sys.argv[1])
