"""Compile and run a K probe with the requested execution engine."""
import os
from pathlib import Path
import subprocess


def run_program(source, cwd, directory, engine, options, arguments):
    command = ["k", engine, str(source), *options, "--color", "never"]
    if engine == "build":
        executable = Path(directory) / (Path(source).stem + (".exe" if os.name == "nt" else ""))
        subprocess.run([*command, "-o", str(executable)], cwd=cwd, check=True)
        command = [str(executable), *arguments]
    elif arguments:
        command.extend(["--", *arguments])
    subprocess.run(command, cwd=cwd, check=True)
