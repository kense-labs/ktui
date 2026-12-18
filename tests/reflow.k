import ktui from "..";

fn compare(c: ktui::LineComposer&, p: ktui::Paragraph) {
    let area = ktui::rect(2, 3, c.limit, 48);
    var actual = ktui::buffer(area);
    var expected = ktui::buffer(area);
    expected.render_paragraph(area, p);
    var n = 0;
    loop {
        let ok = c.next_line() { row =>
            var width = 0;
            for g in row.graphemes { width += g.width; }
            assert(width == row.width && width <= c.limit);
            actual.render_widget(row, ktui::rect(area.x, area.y + n, c.limit, 1));
            n++;
        };
        if !ok { break; }
    }
    assert(n == p.line_count(c.limit) && n < area.height);
    assert(actual.render_to_string() == expected.render_to_string());
    for cell, i in actual.content {
        if i < area.area() { assert(cell == expected.content[i]); }
    }
}

fn test_rows() {
    let samples = ["", "a\n", "\n\n", "   ", "ab\r\ncd", "   x  y", "aa ab  cd", "hello world",
        "a\tb", "é x", "界a界", "👩‍💻 ok", "a\xE2\x80\x8Bb", "a   b c", "1\n2\n3\n4"];
    for s in samples {
        let spans = [ktui::styled_span(s, ktui::style().bold()), ktui::span(" end")];
        let lines = [ktui::spanned_line(spans).patch_style(ktui::style().dim()),
            ktui::raw_line("right").aligned_line(ktui::Alignment.Right), ktui::raw_line("")];
        for source in [ktui::raw_text(s), ktui::text_from_lines(lines)] {
            for a in [ktui::Alignment.Left, ktui::Alignment.Center, ktui::Alignment.Right] {
                let text = source.aligned_text(a).styled_text(ktui::style().italic());
                let p = ktui::paragraph_from_text(text);
                for width in [0, 1, 2, 3, 5, 8, 16] {
                    for trim in [false, true] {
                        var c = ktui::word_wrapper(text, width, trim);
                        compare(c, p.with_wrap(trim));
                    }
                    for offset in [0, 1, 2, 8] {
                        var c = ktui::line_truncator(text, width);
                        c.set_horizontal_offset(offset);
                        compare(c, p.with_scroll(offset, 0));
                    }
                }
            }
        }
    }
}

fn main() {
    test_rows();
    // A zero-cell separator after a full word can create another row.
    let boundary = ktui::raw_text("界界\xE2\x80\x8B\xE2\x80\x8B");
    for trim in [false, true] {
        var edge = ktui::word_wrapper(boundary, 4, trim);
        let a = edge.next_line() { row => assert(row.width == 4 && row.graphemes.len == 2); };
        let b = edge.next_line() { row =>
            assert(row.width == 0 && row.graphemes.len == (if trim { 0 } else { 1 }));
        };
        assert(a && b && ktui::paragraph_from_text(boundary).with_wrap(trim).line_count(4) == 2);
    }
    let no_lines: ktui::Line[0] = [];
    let empty = ktui::text_from_lines(no_lines);
    var c = ktui::word_wrapper(empty, 5);
    let more = c.next_line() { row => assert(false); };
    assert(!more);
    var t = ktui::line_truncator(ktui::raw_text("ab\n界x\nab"), 2);
    t.set_horizontal_offset(1);
    let first = t.next_line() { row =>
        assert(row.width == 1 && row.graphemes.len == 2);
        assert(row.graphemes[0].symbol == "" && row.graphemes[1].symbol == "b");
    };
    let second = t.next_line() { row =>
        assert(row.width == 2 && row.graphemes[0].symbol == "界");
    };
    t.set_horizontal_offset(-1);
    let third = t.next_line() { row => assert(row.width == 2 && row.graphemes[0].symbol == "a"); };
    assert(first && second && third);
    // Long word exceeding wrap width after a prior word splits inside reflow.
    var lw = ktui::word_wrapper(ktui::raw_text("a 123456"), 4, true);
    var lw_rows = 0;
    loop {
        let got = lw.next_line() { row => lw_rows++; };
        if !got { break; }
    }
    assert(lw_rows == 3);
    print("3780 reflow and paragraph comparisons passed");
}
