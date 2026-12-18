// Separate the cost of preparing a fresh frame, scanning it and committing it.
import ktui from "..";
import os;

fn measure(mode: i64, frames: i64) {
    var t = ktui::Terminal { .. };
    t.terminal(120, 40);
    defer t.restore();
    var line: u8[>..] = [];
    line.resize(120, 'a');
    var render = 0;
    var scan = 0;
    var commit = 0;
    var bytes = 0;
    for n in (frames + 10) {
        if mode == 2 {
            for i in 120 { line[i] = (if n % 2 == 0 { 'a' } else { 'b' }) as u8; }
        }
        let start = clock_ns();
        var frame = t.get_frame();
        for y in 40 {
            frame.buffer.set_string(0, y, line, ktui::style());
            if mode == 1 {
                var number: u8[>..] = [];
                format_int(number, n + y, 10, 5, '0');
                frame.buffer.set_string(0, y, number, ktui::style());
            }
        }
        let painted = clock_ns();
        assert(t.flush());
        let flushed = clock_ns();
        t.swap_buffers();
        let done = clock_ns();
        if n >= 10 {
            render += painted - start;
            scan += flushed - painted;
            commit += done - flushed;
            bytes += t.output.len;
        }
    }
    assert((bytes == 0) == (mode == 0));
    let names = ["static", "scroll", "full"];
    print(names[mode], " render_ns=", render / frames, " diff_ansi_ns=", scan / frames,
        " commit_ns=", commit / frames, " bytes/frame=", bytes / frames);
}

fn main() { for mode in 3 { measure(mode, 2500); } }
