"""Run Windows console probes in isolated consoles, never a caller's input queue."""
import argparse
import os
from pathlib import Path
import shlex
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent.parent
PROGRAMS = ("windows_input", "windows_console", "windows_terminal", "windows_viewport", "windows_conpty")


def run_console(command, name):
    # An SSH session can give a ConPTY child redirected standard handles.
    # Keep the host's streams attached to its new console. A separate file
    # carries its diagnostics back to the caller even on a failed assertion.
    with tempfile.TemporaryDirectory(prefix="ktui-console-") as tmp:
        report = Path(tmp) / "conpty.log"
        if name == "windows_conpty":
            command = [*command, "--report"]
        try:
            subprocess.run(command, cwd=tmp, creationflags=subprocess.CREATE_NEW_CONSOLE,
                           check=True, timeout=60)
        finally:
            if report.exists():
                print(report.read_text(encoding="utf-8"), end="", flush=True)


def run_probes(directory, wine):
    for name in PROGRAMS:
        command = [str(directory / (name + ".exe"))]
        if name in ("windows_console","windows_viewport"):
            command.append("--isolated-console")
        if wine:
            # Linux util-linux script gives Wine a real TTY and its own console.
            inner = "stty rows 24 cols 80 && exec " + shlex.join([wine,*command])
            subprocess.run(["script","-qec",inner,"/dev/null"],check=True,timeout=60,
                           env=dict(os.environ, TERM="xterm", WINEDEBUG="-all"))
        else:
            run_console(command, name)
        print(name,"passed",flush=True)
    if not wine:
        for mode in ("--downloads", "--cancel", "--panic"):
            run_console([str(directory / "windows_conpty.exe"), mode], "windows_conpty")
            print("windows_conpty", mode, "passed", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--include",type=Path,default=os.environ.get("K_INCLUDE"),help="directory containing klang.h")
    parser.add_argument("--cc",default="clang",help="GCC-compatible C compiler or zig")
    parser.add_argument("--prebuilt",type=Path,help="directory of the Windows probes, inline.exe and errors.exe")
    parser.add_argument("--wine",help="Wine executable on Linux, requires --prebuilt")
    args = parser.parse_args()
    if os.name != "nt" and not (args.wine and args.prebuilt):
        parser.error("use Windows or provide --wine and --prebuilt on Linux")
    if args.wine and os.name == "nt":
        parser.error("--wine is for Linux hosts")
    if args.prebuilt:
        run_probes(args.prebuilt.resolve(),args.wine)
        return
    if not args.include or not (args.include / "klang.h").is_file():
        parser.error("pass --include with the klang.h directory")
    with tempfile.TemporaryDirectory(prefix="ktui-win-") as tmp:
        directory = Path(tmp)
        compiler = [args.cc]
        if Path(args.cc).stem.lower() == "zig":
            compiler.append("cc")
        for name in ("windows_console","windows_viewport","windows_conpty"):
            subprocess.run([*compiler,"-I",str(args.include.resolve()),
                            str(ROOT / "tests" / (name+".c")),"-o",str(directory / (name+".exe"))],
                           cwd=ROOT,check=True)
        subprocess.run(["k","build","tests/windows_input.k","--debug","-o",
                        str(directory / "windows_input.exe")],cwd=ROOT,check=True)
        subprocess.run(["k","build","tests/windows_terminal.k","--debug","-o",
                        str(directory / "windows_terminal.exe")],cwd=ROOT,check=True)
        subprocess.run(["k","build","examples/inline.k","--debug","-o",
                        str(directory / "inline.exe")],cwd=ROOT,check=True)
        subprocess.run([str(directory / "inline.exe"),"--snapshot"],cwd=ROOT,check=True,timeout=15)
        subprocess.run(["k","build","examples/errors.k","--debug","-o",
                        str(directory / "errors.exe")],cwd=ROOT,check=True)
        run_probes(directory,None)


if __name__ == "__main__":
    main()
