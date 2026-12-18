// Isolate the wrapping pass on a long unbroken word. Exclude UTF-8 decoding.
import ktui from "..";
import os;

fn main() {
    // Include decoding and drawing for a fixed viewport with a growing suffix.
    let area = ktui::rect(0, 0, 32, 1);
    var buf = ktui::buffer(area);
    for count in [32, 4096, 131072] {
        var content: u8[>..] = [];
        content.resize(count, 'x');
        let p = ktui::paragraph(content);
        ktui::render_paragraph(buf, area, p);
        let started = clock_ns();
        var n = 0;
        while clock_ns() - started < 30000000 {
            ktui::render_paragraph(buf, area, p);
            n++;
        }
        assert(buf.symbol_at(31, 0) == "x");
        print("clip ", count, " ", (clock_ns() - started) / n);
    }
    for count in [32, 1024, 8192, 32768] {
        var glyphs: ktui::Glyph[>..] = [];
        glyphs.resize(count, ktui::Glyph { symbol: "x", width: 1, is_whitespace: false, .. });
        let runs = if count == 32 { 10000 } else if count < 2000 { 200 } else if count < 10000 { 8 } else { 2 };
        var start = clock_ns();
        for i in (runs + 2) {
            if i == 2 { start = clock_ns(); }
            let rows = ktui::wrap_glyphs(glyphs, 32, false, true);
            assert(rows.len == count / 32 && rows[rows.len - 1].end == count);
        }
        print(count, " ", (clock_ns() - start) / runs);
    }
}
