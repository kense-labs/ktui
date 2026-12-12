// Isolate the wrapping pass on a long unbroken word. Exclude UTF-8 decoding.
import ktui from "..";
import os;

fn main() {
    for count in [32,1024,8192,32768] {
        var glyphs: ktui::Glyph[>..] = [];
        glyphs.resize(count,ktui::Glyph { symbol: "x", width: 1, is_whitespace: false, .. });
        let runs = if count == 32 { 10000 } else if count < 2000 { 200 } else if count < 10000 { 8 } else { 2 };
        var start = clock_ns();
        for i in (runs+2) {
            if i == 2 { start = clock_ns(); }
            let rows = ktui::wrap_glyphs(glyphs,32,false,true);
            assert(rows.len == count/32 && rows[rows.len-1].end == count);
        }
        print(count," ",(clock_ns()-start)/runs);
    }
}
