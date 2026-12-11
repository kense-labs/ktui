#!/usr/bin/env python3
"""Exercise the real POSIX TTY adapter through a pseudo-terminal."""
import os
import pathlib
import select
import struct
import subprocess
import sys
import tempfile
import time

if sys.platform == "win32":
    print("native PTY test skipped on Windows")
    raise SystemExit(0)

import fcntl
import pty
import termios

ROOT = pathlib.Path(__file__).resolve().parent.parent


def read_until(master, process, predicate, timeout=10.0):
    data = bytearray()
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if predicate(data):
            return bytes(data)
        if process.poll() is not None:
            break
        ready, _, _ = select.select([master], [], [], 0.1)
        if ready:
            try:
                chunk = os.read(master, 65536)
            except OSError:
                break
            if not chunk:
                break
            data.extend(chunk)
    raise AssertionError(f"terminal output did not satisfy predicate: {bytes(data)!r}")


def main():
    with tempfile.TemporaryDirectory(prefix="ktui-pty-") as directory:
        executable = pathlib.Path(directory) / "inline"
        subprocess.run(
            ["k", "build", str(ROOT / "examples" / "inline.k"), "--color", "never", "-o", str(executable)],
            check=True,
        )
        master, slave = pty.openpty()
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))
        process = subprocess.Popen(
            [str(executable), "--insert"], stdin=slave, stdout=slave, stderr=slave, close_fds=True
        )
        os.close(slave)
        try:
            output = read_until(master, process, lambda data: b"\x1b[6n" in data)
            assert b"before the inline UI" in output
            os.write(master, b"\x1b[20;1R")
            output += read_until(master, process, lambda data: b"Inline viewport" in data)
            assert b"\x1b[20;1H" in output, output
            assert b"\x1b[?1049h" not in output, output
            if b"inserted-two" not in output:
                output += read_until(master, process, lambda data: b"inserted-two" in data)
            assert b"inserted-one" in output
            assert b"\x1b[1;19r" in output, output
            assert b"\x1b[2S" in output, output
            fcntl.ioctl(master, termios.TIOCSWINSZ, struct.pack("HHHH", 10, 40, 0, 0))
            resized = read_until(master, process, lambda data: b"\x1b[J" in data)
            assert b"Inline viewport" in resized, resized
            os.write(master, b"q")
            output += read_until(master, process, lambda data: b"after the inline UI" in data)
            assert process.wait(timeout=5) == 0
            assert b"\x1b[?25h" in output
            assert b"\x1b[?1000l" in output
            print("native PTY test passed")
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
            os.close(master)

        master, slave = pty.openpty()
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))
        process = subprocess.Popen(
            [str(executable)], stdin=slave, stdout=slave, stderr=slave, close_fds=True
        )
        os.close(slave)
        try:
            read_until(master, process, lambda data: b"\x1b[6n" in data)
            os.write(master, b"\x1b[23;1R")
            bottom_out = read_until(master, process, lambda data: b"Inline viewport" in data)
            assert b"\x1b[24;1H\n\n\n" in bottom_out, bottom_out
            os.write(master, b"q")
            read_until(master, process, lambda data: b"after the inline UI" in data)
            assert process.wait(timeout=5) == 0
            print("native PTY bottom reserve test passed")
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
            os.close(master)

        events = pathlib.Path(directory) / "events"
        subprocess.run(
            ["k", "build", str(ROOT / "tests" / "native_events.k"), "--color", "never", "-o", str(events)],
            check=True,
        )
        master, slave = pty.openpty()
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))
        process = subprocess.Popen([str(events)], stdin=slave, stdout=slave, stderr=slave, close_fds=True)
        os.close(slave)
        try:
            read_until(master, process, lambda data: b"\x1b[6n" in data)
            os.write(
                master,
                b"p\x1b[A\x1b[20;1R"
                b"\x1b[97;5u"  # kitty: Ctrl+A
                b"\x1b[27;5;120~"  # xterm modifyOtherKeys: Ctrl+X
                b"\x1b[1;5:2A"  # kitty event type: repeated Ctrl+Up
                b"\x1b[<64;3;4M"  # SGR wheel up
                b"\x1b[<66;4;5M"  # SGR wheel left
                b"\x1b[<35;5;6M"  # SGR motion without a button
                b"\x1b[<0;5;6m"  # SGR left-button release
                b"\x1b[200~hello\n\x1b[201~"
                b"\x1b[17~"
                b"\x1b[24~"
                b"\x1b\r"
                b"\x1b\x7f"
                b"\x1b\x01"
                b"\x00"
                b"\x1b[47:33;2u"
                b"\x1b[M#!!"
                b"\x1b[?1;2c"
                b"\x1b[20;5R"
                b"\x1b[99~"
                b"\x1b[27;5~"
                b"\x1b[1\x1b[B"
                b"\x1b[<1;3;4M"
                b"\x1b[<2;3;4M"
                + "界".encode(),
            )
            os.write(master, b"\x1bO")
            time.sleep(0.08)
            os.write(master, b"\x1b[")
            time.sleep(0.08)
            os.write(master, b"\x1bO\x1b[C\x1b[\x1b[Dq")
            output = read_until(master, process, lambda data: b"native event probe passed" in data)
            assert process.wait(timeout=5) == 0
            print("native event PTY test passed")
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
            os.close(master)


if __name__ == "__main__":
    main()
