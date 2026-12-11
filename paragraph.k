// Paragraph with styled spans, alignment, horizontal/vertical scroll and word wrap.
namespace ktui;

struct Paragraph {
    text:      Text     = Text { .. },
    container: Block    = Block { .. },
    has_block: bool     = false,
    style:     Style    = Style { .. },
    wrap:      bool     = false,
    trim:      bool     = false,
    scroll:    Position = Position { .. },
}

struct Glyph {
    symbol:        u8[..CELL_SYMBOL_CAP] = "",
    style:         Style                 = Style { .. },
    width:         i64                   = 0,
    is_whitespace: bool                  = false,
}
struct TextRange { start: i64, end: i64 }

fn paragraph(content: const u8[:]) -> Paragraph {
    let text = raw_text(content);
    let out = Paragraph { text: text, .. };
    return out;
}
fn paragraph_from_text(text: Text) -> Paragraph {
    let out = Paragraph { text: text, .. };
    return out;
}
fn with_paragraph_block(p: Paragraph, b: Block) -> Paragraph {
    var out = p;
    out.container = b;
    out.has_block = true;
    return out;
}
fn with_wrap(p: Paragraph, trim: bool = false) -> Paragraph {
    var out = p;
    out.wrap = true;
    out.trim = trim;
    return out;
}
fn with_scroll(p: Paragraph, x: i64, y: i64) -> Paragraph {
    var out = p;
    out.scroll = Position { x: x as u16, y: y as u16 };
    return out;
}
fn with_paragraph_style(p: Paragraph, style: Style) -> Paragraph {
    var out = p;
    out.style = style;
    return out;
}

fn is_breakable_whitespace(s: const u8[:]) -> bool {
    if s.len == 0 { return false; }
    let cp, len = utf8_decode(s, 0);
    if len != s.len { return false; }
    cp == ' ' || cp == '\t' || cp == 0x1680 ||
    (cp >= 0x2000 && cp <= 0x200A) || cp == 0x2028 || cp == 0x2029 ||
    cp == 0x205F || cp == 0x3000
}

fn push_slice_glyphs(out: Glyph[>..]&, s: const u8[:], style: Style) {
    var at = 0;
    while at < s.len {
        let end, width = next_grapheme(s, at);
        let cluster = s[at..end];
        let ws = is_breakable_whitespace(cluster);
        if width == 0 && !ws {
            at = end;
            continue;
        }
        var g = Glyph { style: style, width: width, is_whitespace: ws, .. };
        let keep = utf8_truncate_len(cluster, CELL_SYMBOL_CAP);
        g.symbol.append(cluster[..keep]);
        out.push(g);
        at = end;
    }
}

fn glyphs(line: Line, base: Style) -> Glyph[>..] {
    var out: Glyph[>..] = [];
    let inherited = base.patch(line.style);
    if line.spans.len == 0 {
        push_slice_glyphs(out, line.content, inherited);
        return out;
    }
    for part in line.spans {
        let part_style = inherited.patch(part.style);
        push_slice_glyphs(out, part.content, part_style);
    }
    return out;
}

fn glyph_width(items: const Glyph[:], range: TextRange) -> i64 {
    var width = 0;
    for i in range.start..range.end { width += items[i].width; }
    return width;
}

fn wrap_glyphs(items: const Glyph[:], width: i64, trim: bool, do_wrap: bool) -> TextRange[>..] {
    var ranges: TextRange[>..] = [];
    if items.len == 0 {
        ranges.push(TextRange { 0, 0 });
        return ranges;
    }
    if !do_wrap || width <= 0 {
        ranges.push(TextRange { 0, items.len });
        return ranges;
    }
    var pos = 0;
    while pos < items.len {
        if trim {
            while pos < items.len && items[pos].is_whitespace { pos++; }
            if pos >= items.len { break; }
        }
        let line_start = pos;
        var line_end = pos;
        var current_width = 0;
        var pending_ws_start = pos;
        var has_committed = false;
        var broke_early = false;

        while pos < items.len {
            if items[pos].is_whitespace {
                if !has_committed {
                    if current_width + items[pos].width > width {
                        broke_early = true;
                        break;
                    }
                    current_width += items[pos].width;
                    pos++;
                    line_end = pos;
                    pending_ws_start = pos;
                    continue;
                }
                pos++;
                continue;
            }
            let word_start = pos;
            var word_end = pos;
            var word_width = 0;
            while word_end < items.len && !items[word_end].is_whitespace {
                word_width += items[word_end].width;
                word_end++;
            }
            var ws_width = 0;
            if has_committed {
                for k in pending_ws_start..word_start { ws_width += items[k].width; }
            }
            if current_width + ws_width + word_width <= width {
                current_width += ws_width + word_width;
                line_end = word_end;
                pending_ws_start = word_end;
                has_committed = true;
                pos = word_end;
                continue;
            }
            if !has_committed && word_width > width {
                // Break an overlong word along whole grapheme boundaries.
                var k = word_start;
                while k < word_end {
                    let gw = items[k].width;
                    if current_width + gw > width {
                        if k == line_start {
                            k++;
                        }
                        break;
                    }
                    current_width += gw;
                    k++;
                }
                line_end = k;
                pos = k;
                broke_early = true;
                break;
            }
            // Word does not fit on the current line; emit current line and retry on next line.
            if !trim && has_committed && pending_ws_start < word_start {
                // Consume one breakable whitespace between wrapped words when trim is false.
                pos = pending_ws_start + 1;
            } else {
                pos = word_start;
            }
            broke_early = true;
            break;
        }

        if !broke_early {
            // Reached items.len; handle trailing whitespace after last committed word.
            if !trim && has_committed && line_end < items.len {
                var ws_end = line_end;
                var w = current_width;
                while ws_end < items.len && w + items[ws_end].width <= width {
                    w += items[ws_end].width;
                    ws_end++;
                }
                if ws_end == items.len {
                    line_end = items.len;
                    pos = items.len;
                } else {
                    if ws_end > line_end { line_end = ws_end; }
                    pos = line_end;
                }
            } else {
                pos = items.len;
            }
        }

        if line_end > line_start {
            ranges.push(TextRange { line_start, line_end });
        } else if pos == line_start {
            // Safety progress guard: consume at least one glyph if width was smaller than leading ws.
            ranges.push(TextRange { line_start, line_start + 1 });
            pos = line_start + 1;
        }
    }
    if ranges.len == 0 { ranges.push(TextRange { 0, 0 }); }
    return ranges;
}

fn render_glyph_range(buf: Buffer&, target: Rect, y: i64, items: const Glyph[:], range: TextRange,
    alignment: Alignment, horizontal_scroll: i64) {
    if y < target.y || y >= target.bottom() { return; }
    let content_width = glyph_width(items, range);
    let visible_width = if content_width > horizontal_scroll { content_width - horizontal_scroll } else { 0 };
    var cursor = target.x + aligned_offset(alignment, target.width, visible_width);
    var skipped = 0;
    for i in range.start..range.end {
        let glyph = items[i];
        let width = glyph.width;
        if width <= 0 { continue; }
        if skipped + width <= horizontal_scroll {
            skipped += width;
            continue;
        }
        if skipped < horizontal_scroll {
            let overlap = skipped + width - horizontal_scroll;
            skipped += width;
            cursor += overlap;
            continue;
        }
        if cursor + width > target.right() { break; }
        buf.set_grapheme(cursor, y, glyph.symbol, width, glyph.style);
        cursor += width;
    }
}

fn render_paragraph_line(buf: Buffer&, target: Rect, line: Line, p: Paragraph,
    visual_row: i64&, base: Style) {
    let items = line.glyphs(base);
    let alignment = if line.has_alignment { line.alignment } else { p.text.alignment };
    let ranges = wrap_glyphs(items, target.width, p.trim, p.wrap);
    let row_style = base.patch(line.style);
    let horizontal_scroll = if p.wrap { 0 } else { p.scroll.x as i64 };
    for range in ranges {
        let screen_row = visual_row - p.scroll.y;
        if screen_row >= 0 && screen_row < target.height {
            let y = target.y + screen_row;
            buf.set_style(Rect { x: target.x, y: y as u16, width: target.width, height: 1 }, row_style);
            render_glyph_range(buf, target, y, items, range, alignment, horizontal_scroll);
        }
        visual_row++;
    }
}

fn render_paragraph(buf: Buffer&, target: Rect, p: Paragraph) {
    var area = target.intersection(buf.area);
    if p.has_block {
        render_block(buf, area, p.container);
        area = p.container.inner(area);
    }
    if area.is_empty() { return; }
    buf.set_style(area, p.style);
    let base = p.style.patch(p.text.style);
    var visual_row = 0;
    if p.text.lines.len == 0 {
        each_split(p.text.content, '\n') { content =>
            let line = raw_line(content);
            render_paragraph_line(buf, area, line, p, visual_row, base);
        };
        return;
    }
    for line in p.text.lines { render_paragraph_line(buf, area, line, p, visual_row, base); }
}

fn line_count(p: Paragraph, width: i64) -> i64 {
    if width <= 0 { return 0; }
    var inner_width = width;
    var vertical_extra = 0;
    if p.has_block {
        if p.container.borders & BORDER_LEFT != 0 { inner_width--; }
        if p.container.borders & BORDER_RIGHT != 0 { inner_width--; }
        var horiz_pad: i64 = p.container.padding.left;
        horiz_pad += p.container.padding.right;
        inner_width -= horiz_pad;
        if p.container.borders & BORDER_TOP != 0 { vertical_extra++; }
        if p.container.borders & BORDER_BOTTOM != 0 { vertical_extra++; }
        vertical_extra += p.container.padding.top;
        vertical_extra += p.container.padding.bottom;
    }
    if inner_width <= 0 { return 0; }
    let base = p.style.patch(p.text.style);
    var count = 0;
    if p.text.lines.len == 0 {
        each_split(p.text.content, '\n') { content =>
            let items = raw_line(content).glyphs(base);
            let ranges = wrap_glyphs(items, inner_width, p.trim, p.wrap);
            count += ranges.len;
        };
        return count + vertical_extra;
    }
    for line in p.text.lines {
        let items = line.glyphs(base);
        let ranges = wrap_glyphs(items, inner_width, p.trim, p.wrap);
        count += ranges.len;
    }
    return count + vertical_extra;
}

fn render_widget(frame: Frame&, p: Paragraph) { render_paragraph(frame.buffer, frame.buffer.area, p); }
fn render_widget(frame: Frame&, p: Paragraph, area: Rect) { render_paragraph(frame.buffer, area, p); }
fn render_widget(frame: Frame&, content: const u8[:]) {
    let p = paragraph(content);
    render_paragraph(frame.buffer, frame.buffer.area, p);
}
fn render_widget(frame: Frame&, content: const u8[:], area: Rect) {
    let p = paragraph(content);
    render_paragraph(frame.buffer, area, p);
}
fn render_widget(frame: Frame&, text: Text) {
    let p = paragraph_from_text(text);
    render_paragraph(frame.buffer, frame.buffer.area, p);
}
fn render_widget(frame: Frame&, text: Text, area: Rect) {
    let p = paragraph_from_text(text);
    render_paragraph(frame.buffer, area, p);
}

fn render_line_widget(buf: Buffer&, target: Rect, line: Line) {
    let area = target.intersection(buf.area);
    if area.is_empty() { return; }
    buf.set_style(Rect { x: area.x, y: area.y, width: area.width, height: 1 }, line.style);
    let alignment = if line.has_alignment { line.alignment } else { Alignment.Left };
    let width = if line.line_width() < area.width { line.line_width() } else { area.width };
    let x = area.x + aligned_offset(alignment, area.width, width);
    buf.set_line(x, area.y, line, width);
}
fn render_widget(frame: Frame&, line: Line) { render_line_widget(frame.buffer, frame.buffer.area, line); }
fn render_widget(frame: Frame&, line: Line, area: Rect) { render_line_widget(frame.buffer, area, line); }
fn render_widget(frame: Frame&, part: Span) {
    let area = frame.buffer.area;
    if area.is_empty() { return; }
    frame.buffer.set_span(area.x, area.y, part, area.width);
}
fn render_widget(frame: Frame&, part: Span, area: Rect) {
    let clipped = area.intersection(frame.buffer.area);
    if clipped.is_empty() { return; }
    frame.buffer.set_span(clipped.x, clipped.y, part, clipped.width);
}
