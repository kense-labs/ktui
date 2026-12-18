// Reflow operates on styled graphemes without a terminal or buffer.
namespace ktui;

struct Glyph {
    symbol:        const u8[:] = "",
    style:         Style       = Style { .. },
    width:         i64         = 0,
    is_whitespace: bool        = false,
}
struct TextRange { start: i64, end: i64 }

fn is_breakable_whitespace(s: const u8[:]) -> bool {
    if s.len == 0 { return false; }
    let cp, len = utf8_decode(s, 0);
    if len != s.len { return false; }
    cp == ' ' || (cp >= 9 && cp <= 13) || cp == 0x85 || cp == 0x1680 || cp == 0x200B || cp == 0x202F ||
    (cp >= 0x2000 && cp <= 0x200A) || cp == 0x2028 || cp == 0x2029 ||
    cp == 0x205F || cp == 0x3000
}

fn push_slice_glyphs(out: Glyph[>..]&, s: const u8[:], style: Style, limit: i64 = 65535) {
    var at = 0;
    while at < s.len {
        let end, width = next_grapheme(s, at);
        let cluster = s[at..end];
        let ws = is_breakable_whitespace(cluster);
        // Controls are removed by Span::styled_graphemes upstream.
        // Keep other zero-cell clusters: they affect word boundaries
        // even though the painter emits no cells for them.
        if width > limit || control_cluster(s, at) {
            at = end;
            continue;
        }
        var g = Glyph { style: style, width: width, is_whitespace: ws, .. };
        g.symbol = cluster;
        out.push(g);
        at = end;
    }
}

fn append_line_glyphs(out: Glyph[>..]&, line: Line, inherited: Style, limit: i64) {
    if line.spans.len == 0 {
        push_slice_glyphs(out, line.content, inherited, limit);
        return;
    }
    for part in line.spans {
        let part_style = inherited.patch(part.style);
        push_slice_glyphs(out, part.content, part_style, limit);
    }
}

fn glyphs(line: Line, base: Style, limit: i64 = 65535) -> Glyph[>..] {
    var out: Glyph[>..] = [];
    append_line_glyphs(out, line, base.patch(line.style), limit);
    return out;
}

fn glyph_width(items: const Glyph[:], range: TextRange) -> i64 {
    var width = 0;
    for i in range.start..range.end { width += items[i].width; }
    return width;
}

// Adjacent ranges hold committed glyphs [start,end), pending whitespace
// [end,word) and the unfinished word [word,i). Each input is scanned once.
fn wrap_glyphs(items: const Glyph[:], width: i64, trim: bool, do_wrap: bool) -> TextRange[>..] {
    var ranges: TextRange[>..] = [];
    plan_ranges(ranges, items, width, trim, do_wrap);
    return ranges;
}

fn plan_ranges(ranges: TextRange[>..]&, items: const Glyph[:], width: i64, trim: bool, do_wrap: bool) -> i64 {
    var count = 0;
    fn emit(range: TextRange) {
        if count == ranges.len { ranges.push(range); }
        else { ranges[count] = range; }
        count++;
    }
    if !do_wrap || width <= 0 {
        emit(TextRange { 0, items.len });
        return count;
    }
    // The count bounds the work of this check even for a very long word.
    // A pending leading separator may still need trimming on short rows.
    if items.len <= width && (!trim || items.len == 0 || !items[0].is_whitespace) {
        let all = TextRange { 0, items.len };
        // At an exact fit a final zero-width separator can still commit
        // a full word and consume a break. Let the state machine decide.
        let used = glyph_width(items, all);
        if used < width || (used == width && items[items.len - 1].width > 0) {
            emit(all);
            return count;
        }
    }
    var start = 0;
    var end = 0;
    var word = 0;
    var used = 0;
    var spaces = 0;
    var pending = 0;
    var after_word = false;
    for glyph, i in items {
        let ws = glyph.is_whitespace;
        let size = glyph.width;
        let overflow = if trim { pending + size > width || spaces + size > width }
                       else { pending + spaces + size > width };
        if (after_word && ws) || (used == 0 && overflow) {
            if used == 0 && trim { start = word; }
            else { used += spaces; }
            end = i;
            word = i;
            used += pending;
            spaces = 0;
            pending = 0;
        }
        if used >= width || (size > 0 && used + spaces + pending + size > width) {
            emit(TextRange { start, end });
            // Consume only the separators that fit on the previous row.
            while end < word && used + items[end].width <= width {
                spaces -= items[end].width;
                used += items[end].width;
                end++;
            }
            start = end;
            used = 0;
            if ws && end == word {
                start = i + 1;
                end = start;
                word = start;
                continue;
            }
            if pending > 0 && pending + size > width {
                emit(TextRange { word, i });
                start = i;
                end = i;
                word = i;
                spaces = 0;
                pending = 0;
            }
        }
        if ws { spaces += size; word = i + 1; }
        else { pending += size; }
        after_word = !ws;
    }
    if start == end && trim {
        if end < word && word == items.len { emit(TextRange { word, word }); }
        start = word;
    }
    if start < items.len { emit(TextRange { start, items.len }); }
    if count == 0 { emit(TextRange { 0, 0 }); }
    return count;
}

struct WrappedLine {
    graphemes: const Glyph[:],
    width:     i64,
    alignment: Alignment,
}

struct GlyphCursor {
    part:  i64 = 0,
    byte:  i64 = 0,
    index: i64 = 0,
}

// Only the current logical line's break indices survive between calls.
// No descriptor retains a reference into the composer's growable storage.
struct LineComposer {
    text:   Text,
    limit:  i64,
    wrap:   bool,
    trim:   bool           = false,
    offset: i64            = 0,
    row:    i64            = 0,
    start:  i64            = 0,
    end:    i64            = 0,
    next:   i64            = 0,
    count:  i64            = 0,
    cursor: GlyphCursor    = GlyphCursor { .. },
    ranges: TextRange[>..] = [],
}

fn word_wrapper(text: Text, width: i64, trim: bool = false) -> LineComposer {
    LineComposer { text: text, limit: grid_coordinate(width), wrap: true, trim: trim, .. }
}
fn line_truncator(text: Text, width: i64) -> LineComposer {
    LineComposer { text: text, limit: grid_coordinate(width), wrap: false, .. }
}
fn set_horizontal_offset(c: LineComposer&, offset: i64) {
    c.offset = if offset < 0 { 0 } else { offset };
}

fn next_glyph(it: GlyphCursor&, line: Line, base: Style, limit: i64) -> Glyph, bool {
    let single = line.spans.len == 0;
    while it.part < (if single { 1 } else { line.spans.len }) {
        let part = if single { span(line.content) } else { line.spans[it.part] };
        while it.byte < part.content.len {
            let start = it.byte;
            let end, width = next_grapheme(part.content, start);
            it.byte = end;
            if width > limit || control_cluster(part.content, start) { continue; }
            let symbol = part.content[start..end];
            it.index++;
            return Glyph { symbol, base.patch(part.style), width, is_breakable_whitespace(symbol) }, true;
        }
        it.part++;
        it.byte = 0;
    }
    return Glyph { .. }, false;
}

fn prepare_row(c: LineComposer&) -> bool {
    if c.limit == 0 { return false; }
    if c.next < c.count { return true; }
    if c.text.explicit_lines || c.text.lines.len > 0 {
        if c.row >= c.text.lines.len { return false; }
    } else {
        if c.row > 0 && c.end >= c.text.content.len - 1 { return false; }
        c.start = if c.row == 0 { 0 } else { c.end + 1 };
        c.end = c.start;
        while c.end < c.text.content.len && c.text.content[c.end] != '\n' { c.end++; }
    }
    c.row++;
    c.next = 0;
    c.count = 0;
    c.cursor = GlyphCursor { .. };
    return true;
}

fn composer_line(text: Text, row: i64, start: i64, end: i64) -> Line {
    if text.lines.len > 0 { return text.lines[row - 1]; }
    let bytes = text.content;
    let last = if end < bytes.len && end > start && bytes[end - 1] == '\r' { end - 1 } else { end };
    return raw_line(bytes[start..last]);
}

// The callback borrows a single visual row. False means exhausted, including
// the zero-column case. Empty logical lines still yield a successful call.
fn next_line<F>(c: LineComposer&) -> bool {
    if !c.prepare_row() { return false; }
    let line = composer_line(c.text, c.row, c.start, c.end);
    let alignment = if line.has_alignment { line.alignment } else { c.text.alignment };
    let base = c.text.style.patch(line.style);
    var items: Glyph[>..] = [];
    var width = 0;
    if !c.wrap {
        var skip = if alignment == Alignment.Left { c.offset } else { 0 };
        var it = GlyphCursor { .. };
        loop {
            let g, ok = it.next_glyph(line, base, c.limit);
            if !ok || width + g.width > c.limit { break; }
            if skip > 0 && skip >= g.width {
                skip -= g.width;
                items.push(Glyph { style: g.style, .. });
            } else {
                skip = 0;
                items.push(g);
                width += g.width;
            }
        }
    } else {
        if c.next == 0 {
            append_line_glyphs(items, line, base, c.limit);
            c.count = plan_ranges(c.ranges, items, c.limit, c.trim, true);
            let first = c.ranges[0];
            c.next = 1;
            F(WrappedLine { items[first.start..first.end], glyph_width(items, first), alignment });
            return true;
        }
        let range = c.ranges[c.next];
        c.next++;
        while c.cursor.index < range.end {
            let g, ok = c.cursor.next_glyph(line, base, c.limit);
            assert(ok);
            if c.cursor.index > range.start {
                items.push(g);
                width += g.width;
            }
        }
    }
    F(WrappedLine { items, width, alignment });
    return true;
}
