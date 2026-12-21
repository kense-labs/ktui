// In-memory render, diff, ANSI encode and frame commit. No terminal I/O.
import ktui from "..";
import os;

fn bench(mode: i64, frames: i64) {
    var t = ktui::Terminal { .. };
    ktui::terminal(t, 120, 40);
    defer t.restore();
    var a: u8[>..] = [];
    var b: u8[>..] = [];
    for i in 120 { a.push('a'); b.push('b'); }
    var bytes = 0;
    var started = time_ns();
    for n in frames + 10 {
        if n == 10 { started = time_ns(); }
        assert(t.draw() { frame =>
            for y in 40 {
                let line = if mode == 2 && n % 2 == 1 { b[..] } else { a[..] };
                frame.buffer.set_string(0, y, line, ktui::style());
                if mode == 1 {
                    var number: u8[>..] = [];
                    format_int(number, n + y, 10, 5, '0');
                    frame.buffer.set_string(0, y, number, ktui::style());
                }
            }
        });
        if n >= 10 { bytes += t.output.len; }
    }
    let elapsed = time_ns() - started;
    if mode == 0 { assert(bytes == 0); } else { assert(bytes > 0); }
    let names = ["static", "scroll", "full"];
    print(names[mode], " ns/frame=", elapsed / frames, " bytes/frame=", bytes / frames);
}

fn main() {
    var frames = 200;
    for arg in args() { if arg == "--long" { frames = 2500; } }
    for mode in 3 { bench(mode, frames); }
}
