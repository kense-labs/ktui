#!/usr/bin/env python3
"""Exercise the real POSIX TTY adapter through a pseudo-terminal."""
import os
import pathlib
import re
import select
import shutil
import signal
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


def k_build_exe(source, out, debug=True, tag="native"):
    cmd = ["k", "build"]
    if debug:
        cmd.append("--debug")
    cov_cc = os.environ.get("KTUI_COVERAGE_CC")
    if cov_cc:
        cmd.extend(["--cc", cov_cc])
    cmd.extend([str(source), "--color", "never", "-o", str(out)])
    subprocess.run(cmd, check=True)
    gcov_dir = os.environ.get("KTUI_GCOV_DIR")
    if gcov_dir:
        dest_dir = pathlib.Path(gcov_dir)
        for gcno in out.parent.glob(f"{out.name}*.gcno"):
            shutil.copy2(gcno, dest_dir / gcno.name)


def write_burst(master, data):
    pending = memoryview(data)
    blocking = os.get_blocking(master)
    os.set_blocking(master, False)
    try:
        deadline = time.monotonic()+3
        while pending:
            _,ready,_ = select.select([], [master], [], max(0,deadline-time.monotonic()))
            assert ready and time.monotonic() < deadline
            pending = pending[os.write(master,pending):]
    finally:
        os.set_blocking(master, blocking)


def read_until(master, process, predicate, timeout=10.0):
    data = bytearray()
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if predicate(data):
            return bytes(data)
        # A process can exit with multiple PTY chunks still in the kernel.
        ready, _, _ = select.select([master], [], [], 0.1)
        if not ready and process.poll() is not None:
            ready, _, _ = select.select([master], [], [], 0)
            if not ready:
                break
        if ready:
            try:
                chunk = os.read(master, 65536)
            except OSError:
                break
            if not chunk:
                break
            data.extend(chunk)
    raise AssertionError(f"terminal output did not satisfy predicate ({len(data)} bytes), tail {bytes(data[-512:])!r}")


def capture_events(directory):
    exe = pathlib.Path(directory) / "capture"
    k_build_exe(ROOT / "tests/capture_events.k", exe)
    master,slave = pty.openpty()
    fcntl.ioctl(slave,termios.TIOCSWINSZ,struct.pack("HHHH",24,80,0,0))
    original = termios.tcgetattr(slave)
    process = subprocess.Popen([str(exe)],stdin=slave,stdout=slave,stderr=slave)
    move = b"\x1b[<35;3;4M"
    down = b"\x1b[<0;3;4M"
    ignored = b"\x1b[I\x1b[O"+move+down+b"\x1b[<0;3;4m\x1b[<64;3;4M"
    try:
        read_until(master,process,lambda data: b"READY" in data)
        payload = (move+b"\x1b[<32;3;4M"+move+ignored+b"a"+down+b"\x1b[I"+
                   ignored+b"b"+move+b"\x1b[O"+move+b"\x1b[<64;3;4M")
        assert os.write(master,payload) == len(payload)
        out = read_until(master,process,lambda data: b"DRAIN" in data)
        nested, resumed = out.split(b"NEST")[1].split(b"RESUME")
        assert b"INNER" in nested and b"\x1b[?1049" not in nested
        assert b"\x1b[?1003l" in nested and b"\x1b[?1003h" in nested
        assert nested.rfind(b"\x1b[?25l") > nested.rfind(b"\x1b[?25h")
        assert resumed.count(b"PARENT") == 1 and b"\x1b[?25l" in resumed
        assert out.count(b"\x1b[?1003h") == 4 and out.count(b"\x1b[?1003l") == 4
        os.write(master,ignored*4)
        read_until(master,process,lambda data: b"TIMEOUT" in data,timeout=2)
        os.write(master,ignored+b"q")
        read_until(master,process,lambda data: b"DONE" in data)
        assert process.wait(timeout=2) == 0
        assert termios.tcgetattr(slave) == original
        print("session capture PTY passed")
    finally:
        if process.poll() is None:
            process.kill()
            process.wait()
        os.close(master)
        os.close(slave)


def fragmented_events(directory):
    exe = pathlib.Path(directory) / "fragments"
    k_build_exe(ROOT / "tests/fragmented_events.k", exe)
    master,slave = pty.openpty()
    fcntl.ioctl(slave,termios.TIOCSWINSZ,struct.pack("HHHH",24,80,0,0))
    original = termios.tcgetattr(slave)
    process = subprocess.Popen([str(exe)],stdin=slave,stdout=slave,stderr=slave)
    try:
        read_until(master,process,lambda data: b"READY" in data)
        for fragment,ack in [
            (b"s\xe7",b"UTF8"),
            (b"\x95\x8c\x1b\xf0\x9f",b"ALT"),
            (b"\x98\x80\x1b[1;",b"CSI"),
            (b"5A\x1b[M #",b"MOUSE"),
            (b"$\x1b[200~hello\x1b[201!\x1b[20",b"PASTE"),
            ("\x1b世界".encode()+b"\x1b[20",b"TAIL"),
            (b"1~z\xe2a\x1b[200~cancelled",b"RESET"),
            (b"q\x1b[200~ab",b"PARTIAL"),
        ]:
            assert os.write(master,fragment) == len(fragment)
            read_until(master,process,lambda data: ack in data,timeout=3)
        fcntl.ioctl(slave,termios.TIOCSWINSZ,struct.pack("HHHH",11,42,0,0))
        read_until(master,process,lambda data: b"RESIZED" in data)
        write_burst(master,b"ab"*8191+b"\x1b[201~\x1b[200~\x1b[201~x")
        read_until(master,process,lambda data: b"DONE" in data)
        assert process.wait(timeout=2) == 0
        assert termios.tcgetattr(slave) == original
        print("fragmented input PTY passed")
    finally:
        if process.poll() is None:
            process.kill()
            process.wait()
        os.close(master)
        os.close(slave)


def session_panics(exe):
    for inline in (False, True):
        master, slave = pty.openpty()
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 12, 40, 0, 0))
        original = termios.tcgetattr(slave)
        command = [str(exe)] + (["--inline"] if inline else [])
        process = subprocess.Popen(command, stdin=slave, stdout=slave, stderr=slave)
        try:
            output = b""
            if inline:
                output = read_until(master, process, lambda data: b"\x1b[6n" in data)
                os.write(master, b"\x1b[3;1R")
            diagnostic = b"klang runtime error: nested failure at width 40"
            output += read_until(master, process, lambda data: diagnostic in data)
            assert process.wait(timeout=5) == 1 and termios.tcgetattr(slave) == original
            assert b"uncommitted frame" not in output and b"unexpected return" not in output
            assert output.count(b"\x1b[?1049l") == int(not inline)
            markers = [b"helper scope released", b"session callback released",
                       b"\x1b[?1004l", b"\x1b[?2004l", b"\x1b[?1000l", b"\x1b[?25h",
                       b"\x1b[4;1H\n" if inline else b"\x1b[?1049l", diagnostic]
            start = 0
            for marker in markers:
                assert output.count(marker) == 1 and marker in output[start:], output
                start = output.index(marker, start) + len(marker)
            print("nested panic PTY passed", "inline" if inline else "fullscreen")
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
            os.close(master)
            os.close(slave)


def main():
    with tempfile.TemporaryDirectory(prefix="ktui-pty-") as directory:
        panic = pathlib.Path(directory) / "session_panic"
        k_build_exe(ROOT / "tests/session_panic.k", panic, debug=False)
        session_panics(panic)
        executable = pathlib.Path(directory) / "inline"
        k_build_exe(ROOT / "examples" / "inline.k", executable)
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
            [str(executable), "--basic"], stdin=slave, stdout=slave, stderr=slave, close_fds=True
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

        for cancel in (b"q", b"\x03", None):
            master, slave = pty.openpty()
            fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))
            original = termios.tcgetattr(slave)
            process = subprocess.Popen([str(executable), "--quick"], stdin=slave, stdout=slave, stderr=slave)
            try:
                read_until(master, process, lambda data: b"\x1b[6n" in data)
                os.write(master, b"\x1b[8;1R")
                output = read_until(master, process, lambda data: b"worker 3" in data)
                assert b"0/10" in output and b"\x1b[?1049h" not in output
                if cancel:
                    os.write(master, cancel)
                output += read_until(master, process, lambda data: b"\x1b[?1000l" in data)
                assert process.wait(timeout=5) == 0
                assert termios.tcgetattr(slave) == original
                # Inline insertions skip blank cells using absolute cursor moves.
                output = re.sub(rb"\x1b\[[0-9;]*m", b"", output)
                output = re.sub(rb"\x1b\[[0-9]+;[0-9]+H", b" ", output)
                if cancel:
                    assert b"Cancelled" in output and b" with 0/10 finished and 4 running" in output
                else:
                    assert b"Done!" in output and output.count(b" finished ") == 10
                    for i in range(10):
                        assert output.count(f"download {i}".encode()) == 1
                print("inline downloads PTY passed", cancel or "complete")
            finally:
                if process.poll() is None:
                    process.kill()
                    process.wait()
                os.close(slave)
                os.close(master)

        dynamic = pathlib.Path(directory) / "inline_resizable"
        k_build_exe(ROOT / "examples/inline_resizable.k", dynamic)
        master, slave = pty.openpty()
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 16, 80, 0, 0))
        original = termios.tcgetattr(slave)
        process = subprocess.Popen([str(dynamic)], stdin=slave, stdout=slave, stderr=slave)
        try:
            read_until(master, process, lambda data: b"\x1b[6n" in data)
            os.write(master, b"\x1b[13;1R")
            first = read_until(master, process, lambda data: b"Viewport (Height: 6)" in data)
            assert b"\x1b[?1049h" not in first
            for key, expected in [(b"+", b"Viewport (Height: 7)"), (b"i", b"Inserted line #1"),
                                  (b"-", b"Viewport (Height: 6)"), (b"-", b"Viewport (Height: 5)"),
                                  (b"r", b"Viewport (Height: 6)")]:
                os.write(master, key)
                response = read_until(master, process, lambda data: expected in data)
                if key != b"i":
                    # Both clears around a height change save and restore the cursor.
                    assert response.count(b"\x1b7") >= 2 and response.count(b"\x1b8") >= 2, response
                    assert b"\x1b[0m\x1b[J\x1b8" in response, response
            os.write(master, b"q")
            read_until(master, process, lambda data: b"\x1b[?25h" in data)
            assert process.wait(timeout=3) == 0
            assert termios.tcgetattr(slave) == original
            print("dynamic inline resize, insertion and reset passed")
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
            os.close(slave)
            os.close(master)

        cursor = pathlib.Path(directory) / "inline_cursor"
        k_build_exe(ROOT / "tests/inline_cursor.k", cursor)
        for mode in ("queried", "known", "burst"):
            known = mode == "known"
            master, slave = pty.openpty()
            fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 6, 20, 0, 0))
            original = termios.tcgetattr(slave)
            command = [str(cursor)] + ([] if mode == "queried" else ["--"+mode])
            process = subprocess.Popen(command, stdin=slave, stdout=slave, stderr=slave)
            try:
                output = b""
                if not known:
                    output = read_until(master, process, lambda data: b"\x1b[6n" in data)
                    if mode == "burst":
                        write_burst(master, b"\x1b[200~"+b"x"*16384+b"\x1b[1;1R"+b"y"*16384+
                                    b"\x1b[201~a\x1b[3;8Rb")
                    else:
                        os.write(master, b"\x1b[3;8R")
                output += read_until(master, process, lambda data: b"inline cursor restored" in data)
                assert process.wait(timeout=3) == 0
                assert output.count(b"\x1b[6n") == int(not known), output
                assert b"\x1b[?1049h" not in output
                assert b"\x1b[3;1H\x1b[0mfirst frame" in output
                assert b"\x1b7\x1b[3;1H\x1b[0m\x1b[J\x1b8" in output
                assert b"\x1b[3;1H\x1b[0msecond frame" in output
                assert "界a".encode() in output and b"!" not in output
                assert "界\x1b[4;1Hb".encode() in output, output
                assert termios.tcgetattr(slave) == original
                print("inline cursor PTY passed", mode)
            finally:
                if process.poll() is None:
                    process.kill()
                    process.wait()
                os.close(slave)
                os.close(master)

        blocking = pathlib.Path(directory) / "blocking"
        k_build_exe(ROOT / "tests/blocking_resize.k", blocking)
        master, slave = pty.openpty()
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 640, 480))
        original = termios.tcgetattr(slave)
        process = subprocess.Popen([str(blocking)], stdin=slave, stdout=slave, stderr=slave)
        try:
            read_until(master, process, lambda data: b"ready for resize" in data)
            time.sleep(0.12)
            fcntl.ioctl(master, termios.TIOCSWINSZ, struct.pack("HHHH", 12, 42, 336, 240))
            resized = read_until(master, process, lambda data: b"\x1b[?1049l" in data, timeout=2)
            assert b"resize delivered" in resized
            assert process.wait(timeout=2) == 0
            assert termios.tcgetattr(slave) == original
            print("blocking resize, pixel size and termios restoration passed")
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
            os.close(slave)
            os.close(master)

        for name, marker, key in [("custom_widget", b"Space: toggle", b"q"),
                                  ("widget_ref_container", b"Goodbye", b"q"),
                                  ("constraints", b"Percentage(100)", b"q"),
                                  ("demo2", b"cooking up", b"q")]:
            app = pathlib.Path(directory) / name
            k_build_exe(ROOT / "examples" / (name + ".k"), app)
            master, slave = pty.openpty()
            size = (30, 90) if name == "demo2" else (12, 40)
            fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", *size, 0, 0))
            original = termios.tcgetattr(slave)
            process = subprocess.Popen([str(app)], stdin=slave, stdout=slave, stderr=slave)
            try:
                first = read_until(master, process, lambda data: marker in data)
                assert b"\x1b[?1049h" in first
                if name == "custom_widget":
                    assert b"\x1b[?1003h" in first and b"48;2;192;64;64" in first
                    # Select green, depress it, hover blue, then click.
                    for action, color in [(b"\x1b[C", b"48;2;64;192;64"),
                                          (b" ", b"48;2;48;144;48"),
                                          (b"\x1b[<35;34;3M", b"48;2;64;96;192"),
                                          (b"\x1b[<0;34;3M", b"48;2;48;72;144")]:
                        os.write(master, action)
                        read_until(master, process, lambda data: color in data)
                if name == "demo2":
                    for page in (b"Ingredient", b"Inbox", b"bad.horse", b"Downloading:"):
                        os.write(master, b"l")
                        read_until(master, process, lambda data: page in data)
                    os.write(master, b"j")
                    read_until(master, process, lambda data: b"H3" in data or b"m3" in data)
                if name == "constraints":
                    os.write(master, b"lGgl")
                    read_until(master, process, lambda data: b"Length(20)" in data)
                os.write(master, key)
                # demo2 manually leaves the alternate screen before its fixed
                # viewport restores terminal modes. Drain both writes so that
                # tcsetattr(TCSAFLUSH) can finish even on a slow PTY host.
                finish = b"\x1b[?1049l"
                if name == "demo2":
                    finish += (b"\x1b[?1004l\x1b[?2004l\x1b[?1006l\x1b[?1002l"
                               b"\x1b[?1000l\x1b[0m\x1b[?25h")
                restored = read_until(master, process, lambda data: finish in data)
                if name == "custom_widget":
                    assert b"\x1b[?1003l" in restored
                assert process.wait(timeout=2) == 0
                assert termios.tcgetattr(slave) == original
                print(name, "PTY passed")
            finally:
                if process.poll() is None:
                    process.kill()
                    process.wait()
                os.close(slave)
                os.close(master)

        capture_events(directory)
        fragmented_events(directory)
        events = pathlib.Path(directory) / "events"
        k_build_exe(ROOT / "tests" / "native_events.k", events)
        master, slave = pty.openpty()
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))
        process = subprocess.Popen([str(events)], stdin=slave, stdout=slave, stderr=slave, close_fds=True)
        os.close(slave)
        try:
            output = read_until(master, process, lambda data: b"\x1b[6n" in data)
            assert output.count(b"\x1b[>11u") == 1, output
            assert "❤️\x1b[1;3Hbc".encode() in output, output
            assert "👩‍👩‍👩‍👩‍👩‍❤️\x1b[1;7Hde".encode() in output, output
            os.write(
                master,
                b"p\x1b[A\x1b[200~a\x1b[2;3Rb\x1b[201~\x1b[20;1R"
                b"\x1b[?11u\x1b[55296u"  # mode reply and invalid Unicode scalar
                b"\x1b[57398;65:2u\x1b[57403;129u"
                b"\x1b[57439;1:3u\x1b[57448;1:3u"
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
            assert output.count(b"\x1b[<1u") == 1, output
            assert output.index(b"\x1b[<1u") < output.index(b"\x1b[?1049l")
            print("native event PTY test passed")
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
            os.close(master)

        # SIGTERM during fullscreen raw session must restore termios and leave alternate screen.
        master, slave = pty.openpty()
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 640, 480))
        original = termios.tcgetattr(slave)
        process = subprocess.Popen([str(blocking)], stdin=slave, stdout=slave, stderr=slave)
        try:
            read_until(master, process, lambda data: b"ready for resize" in data)
            process.terminate()
            term_out = read_until(master, process, lambda data: b"\x1b[?1049l" in data, timeout=2)
            assert b"\x1b[?25h" in term_out and b"\x1b[?1000l" in term_out
            assert process.wait(timeout=2) == -signal.SIGTERM
            assert termios.tcgetattr(slave) == original
            print("SIGTERM emergency terminal restoration PTY passed")
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
            os.close(slave)
            os.close(master)


if __name__ == "__main__":
    main()
