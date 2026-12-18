// Count visual rows and verify reuse of the break table. Times exclude document creation.
import ktui from "..";
import os;

fn consume(rows: ktui::LineComposer&, expected: i64) {
    var n = 0;
    loop {
        let ok = rows.next_line() { row =>
            assert(row.width == 32);
            n++;
        };
        if !ok { break; }
    }
    assert(n == expected);
}
fn main() {
    var doc = ktui::OwnedText { .. };
    for i in 10000 { doc.push_line("01234567890123456789012345678901"); }
    doc.with_text() { text =>
        var rows = ktui::word_wrapper(text, 32);
        consume(rows, 10000);
        assert(rows.ranges.len == 1);
    };
    for count in [1024, 4096, 16384, 65536, 262144] {
        var raw: u8[>..] = [];
        raw.resize(count, 'a');
        var rows = ktui::word_wrapper(ktui::raw_text(raw), 32);
        let start = clock_ns();
        consume(rows, count / 32);
        print(count, " ", clock_ns() - start);
        assert(rows.ranges.len == count / 32);
    }
}
