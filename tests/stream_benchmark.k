// Run each mode in a separate process to compare peak resident memory.
// Both modes generate ANSI in memory and commit the same 153,600 cells.
import ktui from "..";
import os;

fn main() {
    var batch = false;
    for arg in args() { if arg == "--batch" { batch = true; } }
    let width = 640;
    let height = 240;
    var t = ktui::Terminal { .. };
    t.terminal(width, height);
    defer t.restore();
    var line: u8[>..] = [];
    line.resize(width, 'a');
    let frames = 20;
    var total = 0;
    var elapsed = 0;
    for i in (frames + 2) {
        let symbol = if i % 2 == 0 { 'a' } else { 'b' };
        for j in width { line[j] = symbol as u8; }
        var frame = t.get_frame();
        for y in height { frame.buffer.set_string(0, y, line, ktui::style()); }
        let start = clock_ns();
        if batch {
            assert(t.apply_buffer_with() { updates, bytes => updates.len == width * height });
        } else {
            assert(t.apply_buffer());
        }
        if i >= 2 {
            elapsed += clock_ns() - start;
            total += t.output.len;
        }
        assert(t.output.len > width * height && t.frame_count == (i + 1) as u64);
    }
    print("batch=", batch, " ns/frame=", elapsed / frames, " bytes/frame=", total / frames);
}
