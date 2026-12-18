import ktui from "..";

fn build(doc: ktui::OwnedText&) {
    var local: u8[>..] = "hello";
    ktui::raw_text(local).into_owned(doc);
    local.clear();
    local.append("other");
    doc.push_span("!");
    doc.push_line("world");
}

fn main() {
    var doc = ktui::OwnedText { .. };
    build(doc);
    doc.lines_mut()[1].style = ktui::style().bold();
    doc.line_spans_mut(0)[1].style = ktui::styled(ktui::Color.Red);
    var terminal = ktui::Terminal { .. };
    terminal.terminal(6, 2);
    var frame = terminal.get_frame();
    frame.render_widget(doc);
    assert(frame.buffer.render_to_string() == "hello!\nworld ");
    assert(frame.buffer.cell(5, 0).style.fg == ktui::Color.Red);
    assert(frame.buffer.cell(0, 1).style.has_modifier(ktui::BOLD));
    doc.with_text() { text =>
        assert(text.text_width() == 6 && text.text_height() == 2);
        assert(ktui::paragraph_from_text(text).with_wrap().line_count(6) == 2);
    };
    assert(doc.replace_span(0, 0, ktui::span("hi")));
    assert(doc.bytes == "hi!world");
    assert(doc.replace_span(0, 1, ktui::span("...")));
    assert(doc.bytes == "hi...world");
    assert(!doc.replace_span(0, 2, ktui::span("bad")));
    assert(!doc.replace_span(-1, 0, ktui::span("bad")));
    assert(!doc.replace_span(1, -1, ktui::span("bad")));
    assert(!doc.replace_span(2, 0, ktui::span("bad")));
    doc.with_text() { text => assert(text.lines[1].spans[0].content == "world"); };
    ktui::raw_line("first\r\nsecond\n").aligned_line(ktui::Alignment.Right).into_owned(doc);
    doc.with_text() { text =>
        assert(text.lines.len == 1 && text.lines[0].spans.len == 2);
        assert(text.lines[0].alignment == ktui::Alignment.Right && text.lines[0].has_alignment);
        assert(text.lines[0].spans[1].content == "second");
    };
    ktui::span("part").into_owned(doc);
    assert(doc.bytes == "part" && doc.spans.len == 1 && doc.lines.len == 1);
    doc.clear();
    doc.with_text() { text =>
        assert(text.text_height() == 0 && text.text_width() == 0);
        assert(ktui::paragraph_from_text(text).with_wrap().line_count(4) == 0);
    };
    assert(ktui::raw_text("").text_height() == 1);
    doc.push_span("start");
    doc.push_line("");
    doc.push_line("");
    assert(doc.line_spans_mut(1).len == 0 && doc.line_spans_mut(2).len == 0);
    for i in 2048 {
        var label: u8[>..] = [];
        format(label, i);
        doc.push_line(ktui::styled_line(label, ktui::style().italic()));
        doc.push_span("!");
    }
    assert(doc.replace_span(0, 0, ktui::span("")));
    doc.with_text() { text =>
        assert(text.text_height() == 2051);
        for i in 2048 {
            let line = text.lines[i + 3];
            var label: u8[>..] = [];
            format(label, i);
            assert(line.spans.len == 2 && line.spans[0].content == label && line.spans[1].content == "!");
            assert(line.style.has_modifier(ktui::ITALIC));
        }
    };
    doc.alignment = ktui::Alignment.Right;
    doc.style = ktui::style().dim();
    doc.with_text_window(2049, 9223372036854775807) { text =>
        assert(text.lines.len == 2 && text.lines[0].spans[0].content == "2046");
        assert(text.lines[1].spans[0].content == "2047" && text.lines[1].spans[1].content == "!");
        assert(text.alignment == ktui::Alignment.Right && text.style == doc.style);
    };
    doc.with_text_window(-1, 2) { text =>
        assert(text.lines.len == 2 && text.lines[0].spans.len == 1 && text.lines[1].spans.len == 0);
    };
    for start in [2051, 2052, 9223372036854775807] {
        doc.with_text_window(start, 8) { text => assert(text.text_height() == 0); };
    }
    for count in [-1, 0] {
        doc.with_text_window(1, count) { text => assert(text.text_height() == 0); };
    }
    // Snapshot an overlapping slice before repacking the same document.
    doc.clear();
    doc.push_span("abc");
    doc.push_line("de");
    let borrowed = ktui::span(doc.bytes[1..4]);
    assert(doc.replace_span(1, 0, borrowed));
    assert(doc.bytes == "abcbcd");
    let prior = ktui::raw_text(doc.bytes[1..5]);
    prior.into_owned(doc);
    assert(doc.bytes == "bcbc");
    print("owned text tests passed");
}
