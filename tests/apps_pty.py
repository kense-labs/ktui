"""Replay interactions in a fresh POSIX terminal per example, reusing builds."""
import json
import pyte
from native_pty import (ROOT, fcntl, os, pathlib, pty, read_until, struct,
                        subprocess, tempfile, termios)


def play(exe, args, marker, inputs=(), quit_key=b"q", after=None, env=None, cwd=None, height=28, expected_exit=0, width=88):
    master, slave = pty.openpty()
    fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", height, width, 0, 0))
    before = termios.tcgetattr(slave)
    proc = subprocess.Popen([str(exe), *args], stdin=slave, stdout=slave, stderr=slave, env=env, cwd=cwd)
    screen = pyte.Screen(width,height)
    stream = pyte.ByteStream(screen)

    def wait(expected):
        seen = 0
        def matched(data):
            nonlocal seen
            stream.feed(data[seen:])
            seen = len(data)
            if isinstance(expected,str):
                return expected in "\n".join(screen.display)
            if callable(expected):
                return expected(screen)
            return expected in data
        try:
            return read_until(master,proc,matched)
        except AssertionError as error:
            raise AssertionError(f"{args} waiting for {expected!r}\n" + "\n".join(screen.display)) from error

    try:
        start = wait(marker)
        assert b"\x1b[?1049h" in start
        for data, expected in inputs:
            os.write(master, data)
            wait(expected)
        os.write(master, quit_key)
        end = read_until(master, proc, lambda b: b"\x1b[?1049l" in b and (after is None or after in b))
        assert b"\x1b[?25h" in end
        assert proc.wait(timeout=5) == expected_exit and before == termios.tcgetattr(slave)
        if expected_exit:
            assert end.count(b"\x1b[?1049l") == 1
            assert end.index(b"\x1b[?25h") < end.index(b"\x1b[?1049l") < end.index(after)
        print(exe.name, *args, "PTY passed", flush=True)
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()
        os.close(slave)
        os.close(master)


def line_composer(exe):
    # pyte.display indexes the empty continuation after erasing a wide lead.
    # Inspect all 80 cells instead. Require both old leads to be blank before
    # accepting stale stubs in the two cells they used to cover.
    def frame(offset=None):
        wrap = offset is None
        title = "Wrap" if wrap else f"Clip {offset}"
        word = "alpha beta" if wrap else "alpha beta gamma"[offset:offset+13]
        expected = [(title+"  w toggle  h/l scroll")[:16], "1  "+word]
        if wrap:
            expected.append("2  gamma")
        expected.extend([("3" if wrap else "2")+"  界面", ("4" if wrap else "3")+" "*12+"end"])
        if not wrap:
            expected.append("")

        def matches(screen):
            for y, text in enumerate(expected):
                cells = []
                for ch in text:
                    cells.append(ch)
                    if ch in "界面":
                        cells.append("")
                cells.extend([" "] * (16-len(cells)))
                for x, value in enumerate(cells):
                    actual = screen.buffer[y][x].data
                    if not wrap and y == 3 and x in (4, 6) and actual == "":
                        if screen.buffer[y][x-1].data == " ":
                            continue
                    if actual != value:
                        return False
            return screen.buffer[2 if wrap else 1][3 if wrap else 14-offset].bold
        return matches

    play(exe, [], frame(), [(b"w", frame(0)), (b"l", frame(1)),
                            (b"h", frame(0)), (b"w", frame())], width=16, height=5)


def block_titles(exe):
    def framed(row):
        def match(screen):
            lines = screen.display
            return ("Build" in lines[0] and "Ready" in lines[row] and "Ready" not in lines[3-row]
                    and lines[1][1:].startswith("m move") and lines[2][1:].startswith("All jobs"))
        return match

    def plain(screen):
        return (screen.display[0].startswith("m move") and screen.display[1].startswith("All jobs")
                and all(not line.strip() for line in screen.display[2:]))

    play(exe, [], framed(0), [(b"m", framed(3)), (b"b", plain), (b"b", framed(3)),
                              (b"m", framed(0))], width=28, height=4)


def log_viewer(exe):
    def rows(count, first):
        return lambda screen: (screen.display[0].startswith(f"{count} entries")
                               and all(screen.display[i+1].strip() == f"Entry {first+i}  ready"
                                       for i in range(3)))
    play(exe, [], rows(4096, 1), [
        (b"j", rows(4096, 2)), (b"G", rows(4096, 4094)),
        (b"a", rows(4097, 4095)), (b"k", rows(4097, 4094)),
        (b"a", rows(4098, 4094)), (b"g", rows(4098, 1))], width=24, height=4)


def narrow_table(exe):
    # The row marker leaves exactly one cell for the selected column.
    def column(header):
        return lambda screen: screen.display[0][3] == header
    play(exe,["table","--offline","--scroll-columns"],column("N"),[
        (b"l",column("A")),(b"l",column("E")),(b"h",column("A")),(b"h",column("N"))],
        width=4, height=13)


def github_cases(exe):
    play(exe,["async-github","--offline"],">>102",[(b"j",">>103"),(b"k",">>102")])
    # A real child process exercises the nonblocking pipes and cancellation.
    # Only this example's PATH changes. No network access is needed in CI.
    with tempfile.TemporaryDirectory(prefix="ktui-curl-") as tmp:
        stub = pathlib.Path(tmp) / "curl"
        stub.write_text(r'''#!/usr/bin/env python3
import json, os, pathlib, sys, time
root = pathlib.Path(__file__).parent
assert sys.argv[1] == "--disable"
assert sys.argv[-1] == "https://api.github.com/repos/ratatui/ratatui/pulls?sort=updated&direction=desc&per_page=30"
state = root / "attempt"
n = int(state.read_text()) if state.exists() else 0
state.write_text(str(n+1))
if os.getenv("KTUI_HOLD"):
    (root/"pid").write_text(str(os.getpid()))
    time.sleep(30)
elif n == 0:
    sys.exit(22)
elif n == 2:
    print('[{"number":1,"title":"partial","html_url":"url"},')
elif n == 1:
    print('[]')
else:
    # Span multiple pipe reads. Missing fields must not shift the selection.
    encoded = json.dumps([{"title":None},{"number":41,"title":"wide 界","html_url":"https://example.com/41",
                           "nested":{"data":["s"*150000]}},
                          {"number":42,"title":"second\nline","html_url":"https://example.com/42"}])
    sys.stdout.write(encoded[:64])
    sys.stdout.flush()
    time.sleep(0.1)
    sys.stdout.write(encoded[64:])
''')
        stub.chmod(0o700)
        env = dict(os.environ, PATH=tmp+os.pathsep+os.environ["PATH"])
        env.pop("KTUI_HOLD",None)
        play(exe,["async-github"],"Load failed",[(b"r","No open pull requests.")],env=env)
        play(exe,["async-github"],"Load failed",[(b"r","wide 界"),(b"j",">>42"),
             (b"k",">>41")],env=env)
        assert (stub.parent/"attempt").read_text() == "4"
        pid_file = stub.parent / "pid"
        def started(screen):
            return pid_file.exists() and "Loading pull requests" in "\n".join(screen.display)
        play(exe,["async-github"],started,env=dict(env,KTUI_HOLD="yes"))
        try:
            os.kill(int(pid_file.read_text()),0)
        except ProcessLookupError:
            pass
        else:
            raise AssertionError("curl still running after quit")


def mirror_backend(exe):
    master, slave = pty.openpty()
    fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 8, 40, 0, 0))
    before = termios.tcgetattr(slave)
    proc = subprocess.Popen([str(exe)], stdin=slave, stdout=slave, stderr=slave)
    try:
        first = read_until(master,proc,lambda data: b"version 2" in data and b"\x1b[?25h" in data)
        assert first.index(b"version 1") < first.index(b"partial failure") < first.index(b"version 2")
        screen = pyte.Screen(40,8)
        stream = pyte.ByteStream(screen)
        stream.feed(first)
        assert screen.display[0].rstrip() == "version 2", screen.display
        assert not screen.cursor.hidden and (screen.cursor.x,screen.cursor.y) == (9,0)
        fcntl.ioctl(master, termios.TIOCSWINSZ, struct.pack("HHHH", 4, 30, 0, 0))
        last = read_until(master,proc,lambda data: b"\x1b[?1049l" in data)
        screen.resize(lines=4,columns=30)
        stream.feed(last.split(b"\x1b[?25h")[0])
        assert screen.display[0].rstrip() == "mirror resized" and screen.cursor.hidden, screen.display
        assert proc.wait(timeout=3) == 0
        assert termios.tcgetattr(slave) == before
        print("custom backend partial write, retry and resize PTY passed")
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()
        os.close(slave)
        os.close(master)


def main():
    with tempfile.TemporaryDirectory(prefix="ktui-apps-") as tmp:
        def build(app):
            exe = pathlib.Path(tmp) / app
            subprocess.run(["k","build",str(ROOT / "examples" / (app + ".k")),
                            "--debug","-o",str(exe)], check=True)
            return exe

        mirror = pathlib.Path(tmp) / "mirror"
        subprocess.run(["k","build",str(ROOT / "tests/custom_backend.k"),
                        "--debug","-o",str(mirror)],check=True)
        mirror_backend(mirror)
        errors = build("errors")
        play(errors,["tracing","--log"],"Tracing example.",[
            (b"w","Char('w')"),
            (b"\x1b[57403;193:2u","Char('4')"),
            (b"\x1b[57439;1:3u","Media(RaiseVolume)"),
            (b"\x1b[57448;1u","Modifier(RightControl)"),
            (b"1234567890",lambda s:"Char('0')" in s.display[1] and
             "Char('1')" in s.display[10] and "Char('w')" not in "\n".join(s.display))
        ],after=b"See the tracing.log",cwd=tmp)
        log = (pathlib.Path(tmp)/"tracing.log").read_text()
        assert "Repeat, state: KeyEventState(KEYPAD | CAPS_LOCK | NUM_LOCK)" in log
        assert "Media(RaiseVolume), modifiers: KeyModifiers(0x0), kind: Release" in log
        assert "Modifier(RightControl), modifiers: KeyModifiers(CONTROL)" in log
        assert log.startswith("INFO Starting") and "Char('w')" in log and log.endswith("INFO Exiting tracing example\n")
        play(errors,["panic"],"currently: Enabled",quit_key=b"p",after=b"klang runtime error: intentional demo panic",expected_exit=1)
        play(errors,["panic"],"currently: Enabled",[(b"h","currently: Disabled")],
             quit_key=b"p",after=b"unhandled demo exception: intentional demo panic",expected_exit=1)
        play(errors,["panic"],"currently: Enabled",quit_key=b"q")
        play(errors,["panic"],"currently: Enabled",[(b"h","currently: Disabled")],quit_key=b"e",after=b"intentional demo error",expected_exit=1)
        plot = build("plot")
        play(plot,["canvas"],"You are here",[
            (b"\r", lambda s:any(any(0x2801 <= ord(c) <= 0x28ff for c in row) for row in s.display)),
            (b"\x1b[<0;10;5M\x1b[<32;11;6M",lambda s:any(
                any(0x2801 <= ord(c) <= 0x28ff for c in row[1:42]) for row in s.display[3:12]))])
        play(plot,["chart"],"Scatter chart",[(b" ","Paused"),(b" ",lambda s:"Paused" not in s.display[0])])
        play(plot,["demo"],"Crossterm Demo",[
            (b"j","> Item1"),(b"k","> Item24"),
            (b"t",lambda s:"Chart" not in "\n".join(s.display) and "List" in "\n".join(s.display)),
            (b"l","Servers"),(b"l","Foreground"),(b"l","Graphs")])
        play(plot,["demo","--unicode","false","--tick-rate","100"],"0.10%",[
            (b"h","Colors"),(b"h","World"),(b"h","LineGauge:")])
        play(plot,["mouse-drawing"],"Mouse Example",[
            (b"\x1b[<35;8;5M",lambda s:s.display[4][7]=="╳"),
            (b" ",b"48;2;"),(b"\x1b[<0;10;5M",lambda s:s.display[4][9]=="╳"),
            (b"\x1b[<32;20;5M","██████████╳"),(b"\x1b[<35;25;6M","███████████")])
        play(plot,["volatility-surface"],"Live, Palette: plasma",[
            (b" ","Paused, Palette: plasma"),(b"hjzkxlp","Paused, Palette: phosphor"),
            (b"p","Palette: fear"),(b"p","Palette: calm"),(b"p","Palette: inferno"),
            (b"p","Palette: viridis"),(b"\x12p","Paused, Palette: plasma"),(b" ","Live, Palette: plasma")])
        constraints = build("constraints")
        play(constraints,[],"Percentage(100)",[
            (b"l","Max(20)"),(b"G",lambda s:"Max(80)" in s.display[7]),
            (b"gl","Length(20)")])
        explorer = build("explorer")
        play(explorer,["constraint-explorer"],"Length(20)",[(b"k","Length(21)"),(b"5","Ratio(1, 5)"),(b"-","overlap: 1 px"),(b"++","gap: 1 px")],height=60)
        play(explorer,["flex"],"Flex Layouts",[
            (b"l",lambda s:s.buffer[1][10].reverse and not s.buffer[1][1].reverse),
            (b"+","gap: 1 px"),(b"G","collapses"),(b"g","Min(u16) takes")])
        play(explorer,["gauge"],"Press ENTER",[(b"\r","40.0%")])
        lists = build("lists")
        play(lists,["todo-list"],"Nothing selected...",[
            (b"j","☐ TODO: I can't hold"),(b"\r","✓ DONE: I can't hold"),
            (b"t","clamp/wrap (wrap)"),(b"k","✓ DONE: If you see"),(b"h","Nothing selected...")])
        play(lists,["table"],"next color",[(b"k","Zoe "),(b"j","Ada ")])
        narrow_table(lists)
        play(lists,["table","--offline"],"[no address or email address is available for this person]",[
            (b"j",lambda s:s.buffer[6][3].reverse and not s.buffer[2][3].reverse),
            (b"l",lambda s:s.buffer[6][3].fg=="2563eb"),
            (b"\x1b[1;2C",lambda s:s.buffer[0][3].bg=="064e3b"),
            (b"\x1b[1;2D",lambda s:s.buffer[0][3].bg=="1e3a8a"),
            (b"k","Ada Rivera"),(b"k","Zoe King"),(b"j","Ada Rivera")])
        play(lists,["table-detail-tea"],"Loading the tea menu",[
            (b"r","Brew at 75 °C"),(b"j","Shaded"),(b"j"*15,"caffeine-free"),
            (b"r","Loading the tea menu"),(b"k","Brew at 75 °C")])
        github_cases(lists)
        play(lists,["scrollbar"],"Horizontal scrollbar without arrows",[
            (b"jjjj",lambda s:s.display[2][1:].startswith("Veee") and "Masked text: ********" in s.display[4]),
            (b"l",lambda s:any("│his is a line" in line for line in s.display)),
            (b"hkkkk",lambda s:s.display[2][1:].startswith("This is a line"))])
        gallery = build("gallery")
        for name, marker in [
            ("minimal",b"Hello World!"), ("hello-world",b"press 'q'"), ("popup",b"Content"),
            ("hyperlink",b"\x1b]8;;https://example.com\x07Ex\x1b]8;;\x07"),
            ("advanced-widget-impl",b"Green square"), ("color-explorer",b"Indexed colors"),
            ("modifiers",b"Strikethrough"), ("weather",b"Weather demo"),
            ("release-header",b"Bryndza"),
        ]:
            steps = [(b"p",b"Lorem ipsum")] if name == "popup" else []
            if name == "modifiers":
                steps = [(b"\t",b";100m")]
            play(gallery,[name],marker,steps)
        play(gallery,["colors-rgb"]," fps",quit_key=b"x")
        state = build("state")
        for name in ("immutable-function","immutable-consuming","immutable-shared-ref",
                     "mutable-function","mutable-widget","nested-mutable-widget","stateful-widget",
                     "nested-stateful-widget","component-trait","widget-with-mutable-ref","refcell"):
            initial = 0 if name.startswith("immutable") else 1
            play(state,[name],f"Counter: {initial}".encode(),[(b"n",f"Counter: {initial+1}")])
        line_composer(build("line_composer"))
        block_titles(build("block_titles"))
        log_viewer(build("log_viewer"))
        editor = build("input")
        play(editor,[],b"Messages",[(b"e",b"\x1b[?25h"),("界".encode(),"界".encode()),
                                   (b"\r","0: 界"), (b"\x1b",b"\x1b[?25l")])
        for first,last,age in [("Ada","Lovelace",36), ('A"界', "B\\",130)]:
            submission = {"first_name":{"value":first}, "last_name":{"value":last}, "age":{"value":age}}
            expected = json.dumps(submission,ensure_ascii=False,indent=2).replace("\n","\r\n").encode()
            play(editor,["--form"],"Age: 0",[(first.encode(),"First Name: "+first),
                (b"\t"+last.encode(),"Last Name: "+last), (f"\t{age}".encode(),f"Age: {age}")],
                quit_key=b"\r",after=expected)
        play(editor,["--form"],"Age: 0",quit_key=b"\x1b",after=b"Canceled")


if __name__ == "__main__":
    main()
