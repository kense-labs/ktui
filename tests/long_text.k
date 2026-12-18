import ktui from "..";

fn main() {
    test_iteration();
    test_paragraph_window();
    var text: u8[>..] = [];
    text.append("e");
    for i in 90 { text.append("\xCC\x81"); }
    assert(ktui::string_width(text) == 1);
    let area = ktui::rect(0, 0, 2, 1);
    var b = ktui::buffer(area);
    ktui::render_paragraph(b, area, ktui::paragraph(text));
    assert(b.symbol_at(0, 0) == text);
    var pair = ktui::buffer(area);
    pair.set_string(0, 0, text, ktui::style());
    pair.set_string(1, 0, text, ktui::style());
    var reversed = ktui::buffer(area);
    reversed.set_string(1, 0, text, ktui::style());
    reversed.set_cell(0, 0, reversed.cell(1, 0));
    assert(pair.diff(reversed).len == 0);
    for i in 1000 {
        reversed.set_string(0, 0, "a", ktui::style());
        reversed.set_string(0, 0, text, ktui::style());
        reversed.set_string(1, 0, "b", ktui::style());
        reversed.set_string(1, 0, text, ktui::style());
        assert(reversed.used < 100 && reversed.diff(pair).len == 0);
    }
    let limit = pair.used;
    for i in 100 {
        pair.set_string(i % 2, 0, text, ktui::style());
        assert(pair.used == limit);
    }
    pair.resize(ktui::rect(0, 0, 10, 2));
    assert(pair.symbol_at(0, 0) == text && pair.symbol_at(1, 0) == text);
    pair.resize(ktui::rect(0, 0, 1, 1));
    assert(pair.symbol_at(0, 0) == text);
    var saved = ktui::buffer(area);
    saved.copy_buffer(b);
    for i in 100 { b.set_string(0, 0, text, ktui::style()); }
    assert(b.used == saved.used);
    assert(saved.diff(b).len == 0);
    b.append_codepoint(0, 0, 0x300);
    text.append("\xCC\x80");
    assert(b.symbol_at(0, 0) == text);
    let changes = saved.diff(b);
    assert(changes.len == 1);
    var ansi: u8[>..] = [];
    ktui::flush_updates(ansi, changes);
    assert(ktui::contains_bytes(ansi, text));
    var merged = ktui::buffer(ktui::rect(2, 0, 2, 1));
    merged.merge_buffer(b);
    assert(merged.symbol_at(0, 0) == text);
    assert(ktui::contains_bytes(merged.render_to_string(), text));
    merged.reset();
    assert(merged.used == 4 && merged.render_to_string() == "    ");
    merged.set_string(0, 0, "ᄀ가", ktui::style());
    assert(merged.render_to_string() == "ᄀ가");
    merged.set_symbol(2, 0, "x");
    assert(merged.render_to_string() == "  x ");
    merged.reset();
    merged.set_string(0, 0, "❤界❤", ktui::style().bold());
    assert(merged.try_append_codepoint(0, 0, 0xFE0F));
    assert(merged.cell(1, 0).skip && !merged.cell(2, 0).skip);
    assert(!merged.try_append_codepoint(1, 0, 0x301));
    assert(!merged.try_append_codepoint(3, 0, 0xFE0F));
    assert(!merged.try_append_codepoint(3, 0, 0xD800));
    assert(merged.render_to_string() == "❤️ ❤");
    let emoji = "👩‍👩‍👩‍👩‍👩‍❤️";
    var source = ktui::buffer(ktui::rect(4, 3, 4, 1));
    source.set_string(4, 3, emoji, ktui::style().bold());
    source.set_string(6, 3, "de", ktui::style());
    assert(!ktui::contains_bytes(source.cell(4, 3).symbol, "️"));
    let blank = ktui::buffer(source.area);
    ansi.clear();
    ktui::flush_updates(ansi, blank.diff(source));
    assert(ktui::contains_bytes(ansi, "❤️\x1b[4;7H"));
    let origin = ktui::Position { 4, 3 };
    let target = ktui::Position { 1, 0 };
    merged.set_string(0, 0, "界界", ktui::style());
    assert(!merged.copy_glyph(source, origin, ktui::Position { 3, 0 }));
    assert(!merged.copy_glyph(source, ktui::Position { 5, 3 }, target));
    assert(merged.render_to_string() == "界界");
    for i in 500 { assert(merged.copy_glyph(source, origin, target)); }
    source.reset();
    assert(merged.used < 10 && merged.symbol_at(1, 0) == emoji);
    assert(merged.cell(1, 0).style.effective_modifiers() == ktui::BOLD);
    assert(merged.cell(2, 0).skip && merged.cell(0, 0).symbol == " " && !merged.cell(3, 0).skip);
    print("long text tests passed");
}

fn test_iteration() {
    let r = ktui::rect(2, 3, 4, 3);
    let b = ktui::filled_buffer(r, ktui::Cell { symbol: ".", .. });
    var count = 0;
    r.each_position() { pos =>
        assert(b.pos_of(count) == pos);
        let c, ok = b.try_cell(pos);
        assert(ok && c.symbol == ".");
        count++;
    };
    assert(count == 12);
    let lines = [ktui::raw_line("中"), ktui::raw_line("ab")];
    let next = ktui::buffer_with_lines(lines);
    let prev = ktui::buffer(next.area);
    var n = 0;
    prev.each_diff(next) { u => n++; };
    assert(n == 3 && prev.diff(next).len == n);
    let parts = [ktui::span("e\xCC\x81"), ktui::span("👩‍💻")];
    var seen = 0;
    ktui::spanned_line(parts).each_styled_grapheme(ktui::style().bold()) { g =>
        assert(g.style.effective_modifiers() == ktui::BOLD && g.symbol == parts[seen].content);
        seen++;
    };
    assert(seen == 2);
}

fn test_paragraph_window() {
    var b = ktui::buffer(ktui::rect(4, 7, 2, 2));
    let tabs = ktui::paragraph("a\tbcd").with_wrap(false);
    assert(tabs.line_count(2) == 2);
    ktui::render_paragraph(b, b.area, tabs);
    assert(b.render_to_string() == "ab\ncd");
    assert(ktui::paragraph("a\xE2\x80\x8B\xE2\x81\xA0").with_wrap(false).line_count(1) == 2);
    b.reset();
    ktui::render_paragraph(b, b.area, ktui::paragraph("first\n12\nx\r\nlast").with_scroll(0, 1));
    assert(b.render_to_string() == "12\nx ");
    let parts = [ktui::span("a"), ktui::styled_span("界", ktui::style().bold()), ktui::span("b")];
    let lines = [ktui::raw_line("first"), ktui::spanned_line(parts), ktui::raw_line("abc")];
    let p = ktui::paragraph_from_text(ktui::text_from_lines(lines));
    b.reset();
    ktui::render_paragraph(b, b.area, p.with_scroll(2, 1));
    assert(b.render_to_string() == "界\nc ");
    assert(b.cell(4, 7).style.effective_modifiers() == ktui::BOLD);
    b.reset();
    ktui::render_paragraph(b, b.area, p.with_scroll(0, 65535));
    assert(b.render_to_string() == "  \n  ");
    var long: u8[>..] = [];
    long.resize(131072, 'x');
    long[65535] = 'A';
    ktui::render_paragraph(b, ktui::rect(4, 7, 2, 1), ktui::paragraph(long).with_scroll(65535, 0));
    assert(b.render_to_string() == "Ax\n  ");
}
