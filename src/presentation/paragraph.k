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
    symbol:        const u8[:] = "",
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
        if width > limit || control_cluster(s,at) {
            at = end;
            continue;
        }
        var g = Glyph { style: style, width: width, is_whitespace: ws, .. };
        g.symbol = cluster;
        out.push(g);
        at = end;
    }
}

fn glyphs(line: Line, base: Style, limit: i64 = 65535) -> Glyph[>..] {
    var out: Glyph[>..] = [];
    let inherited = base.patch(line.style);
    if line.spans.len == 0 {
        push_slice_glyphs(out, line.content, inherited, limit);
        return out;
    }
    for part in line.spans {
        let part_style = inherited.patch(part.style);
        push_slice_glyphs(out, part.content, part_style, limit);
    }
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
    if !do_wrap || width <= 0 {
        ranges.push(TextRange { 0,items.len });
        return ranges;
    }
    // The count bounds the work of this check even for a very long word.
    // A pending leading separator may still need trimming on short rows.
    if items.len <= width && (!trim || items.len == 0 || !items[0].is_whitespace) {
        let all = TextRange { 0,items.len };
        if glyph_width(items,all) <= width {
            ranges.push(all);
            return ranges;
        }
    }
    var start = 0;
    var end = 0;
    var word = 0;
    var used = 0;
    var spaces = 0;
    var pending = 0;
    var after_word = false;
    for glyph,i in items {
        let ws = glyph.is_whitespace;
        let size = glyph.width;
        let overflow = if trim { pending+size > width || spaces+size > width }
                       else { pending+spaces+size > width };
        if (after_word && ws) || (used == 0 && overflow) {
            if used == 0 && trim { start = word; }
            else { used += spaces; }
            end = i;
            word = i;
            used += pending;
            spaces = 0;
            pending = 0;
        }
        if used >= width || (size > 0 && used+spaces+pending+size > width) {
            ranges.push(TextRange { start,end });
            // Consume only the separators that fit on the previous row.
            while end < word && used+items[end].width <= width {
                spaces -= items[end].width;
                used += items[end].width;
                end++;
            }
            start = end;
            used = 0;
            if ws && end == word {
                start = i+1;
                end = start;
                word = start;
                continue;
            }
            if pending > 0 && pending+size > width {
                ranges.push(TextRange { word,i });
                start = i;
                end = i;
                word = i;
                spaces = 0;
                pending = 0;
            }
        }
        if ws { spaces += size; word = i+1; }
        else { pending += size; }
        after_word = !ws;
    }
    if start == end && trim {
        if end < word && word == items.len { ranges.push(TextRange { word,word }); }
        start = word;
    }
    if start < items.len { ranges.push(TextRange { start,items.len }); }
    if ranges.len == 0 { ranges.push(TextRange { 0,0 }); }
    return ranges;
}

fn paragraph_offset(alignment: Alignment, columns: i64, visible: i64) -> i64 {
    // Paragraph centers the two midpoints independently, unlike Line.
    return if alignment == Alignment.Center { columns/2 - visible/2 }
                 else { aligned_offset(alignment,columns,visible) };
}

fn render_glyph_range(buf: Buffer&, target: Rect, y: i64, items: const Glyph[:], range: TextRange,
    alignment: Alignment, horizontal_scroll: i64) {
    if y < target.y || y >= target.bottom() { return; }
    var first = range.start;
    var skip = if alignment == Alignment.Left { horizontal_scroll } else { 0 };
    // Scrolling into a wide symbol retains the entire grapheme.
    while first < range.end && skip >= items[first].width {
        skip -= items[first].width;
        first++;
    }
    var last = first;
    var visible = 0;
    while last < range.end && visible+items[last].width <= target.width {
        visible += items[last].width;
        last++;
    }
    let offset = paragraph_offset(alignment,target.width,visible);
    var cursor = target.x+offset;
    for i in first..last {
        let glyph = items[i];
        if glyph.width <= 0 { continue; }
        buf.set_grapheme(cursor,y,glyph.symbol,glyph.width,glyph.style);
        cursor += glyph.width;
    }
}

// Unwrapped lines only need their visible prefix. Left alignment paints
// directly. Center and right alignment first measure the same prefix.
fn clipped_line_pass(buf: Buffer&, target: Rect, line: Line, base: Style, y: i64,
    scroll: i64, offset: i64, stop_at_newline: bool) -> i64 {
    var skip = scroll;
    var visible = 0;
    fn visit(content: const u8[:], style: Style) -> bool {
        var at = 0;
        while at < content.len {
            let end, width = next_grapheme(content,at);
            if stop_at_newline && content[end-1] == '\n' { return false; }
            if width > 0 && width <= target.width && !control_cluster(content,at) {
                if skip >= width { skip -= width; }
                else {
                    // A partial horizontal skip keeps the entire cluster.
                    skip = 0;
                    if visible+width > target.width { return false; }
                    if offset >= 0 {
                        buf.set_grapheme(target.x+offset+visible,y,content[at..end],width,style);
                    }
                    visible += width;
                    if visible == target.width { return false; }
                }
            }
            at = end;
        }
        true
    }
    let inherited = base.patch(line.style);
    if line.spans.len == 0 { visit(line.content,inherited); }
    else {
        for part in line.spans {
            if !visit(part.content,inherited.patch(part.style)) { break; }
        }
    }
    visible
}

fn render_clipped_line(buf: Buffer&, target: Rect, line: Line, base: Style, y: i64,
    alignment: Alignment, scroll: i64, stop_at_newline: bool) {
    var offset = 0;
    if alignment != Alignment.Left {
        let width = clipped_line_pass(buf,target,line,base,y,0,-1,stop_at_newline);
        offset = paragraph_offset(alignment,target.width,width);
    }
    clipped_line_pass(buf,target,line,base,y,if alignment == Alignment.Left { scroll } else { 0 },
        offset,stop_at_newline);
}

fn render_paragraph_line(buf: Buffer&, target: Rect, line: Line, p: Paragraph,
    visual_row: i64&, base: Style) {
    if visual_row >= p.scroll.y as i64 + target.height { return; }
    let alignment = if line.has_alignment { line.alignment } else { p.text.alignment };
    if !p.wrap {
        if visual_row >= p.scroll.y {
            render_clipped_line(buf,target,line,base,target.y+visual_row-p.scroll.y,alignment,p.scroll.x,false);
        }
        visual_row++;
        return;
    }
    let items = line.glyphs(base,target.width);
    let ranges = wrap_glyphs(items,target.width,p.trim,true);
    for range in ranges {
        let screen_row = visual_row - p.scroll.y;
        if screen_row >= 0 && screen_row < target.height {
            let y = target.y + screen_row;
            render_glyph_range(buf, target, y, items, range, alignment, 0);
        }
        visual_row++;
    }
}

fn render_paragraph(buf: Buffer&, target: Rect, p: Paragraph) {
    var area = target.intersection(buf.area);
    if p.has_block {
        buf.set_style(area,p.style);
        render_block(buf, area, p.container);
        area = p.container.inner(area);
    }
    if area.is_empty() { return; }
    buf.set_style(area, p.style);
    let base = p.style.patch(p.text.style);
    var visual_row = 0;
    let stop = p.scroll.y as i64 + area.height;
    if p.text.lines.len > 0 {
        let first = if p.wrap { 0 } else { p.scroll.y as i64 };
        if first >= p.text.lines.len { return; }
        visual_row = first;
        for i in first..p.text.lines.len {
            if visual_row >= stop { break; }
            render_paragraph_line(buf,area,p.text.lines[i],p,visual_row,base);
        }
        return;
    }
    let content = p.text.content;
    var start = 0;
    while start < content.len && visual_row < stop {
        // The final visible unwrapped row never needs the next line's
        // starting byte. Let the truncator stop at the viewport edge.
        if !p.wrap && visual_row+1 == stop {
            render_clipped_line(buf,area,raw_line(content[start..]),base,area.bottom() as i64-1,
                p.text.alignment,p.scroll.x,true);
            break;
        }
        var end = start;
        while end < content.len && content[end] != '\n' { end++; }
        let last = if end < content.len && end > start && content[end-1] == '\r' { end-1 } else { end };
        render_paragraph_line(buf,area,raw_line(content[start..last]),p,visual_row,base);
        start = end+1;
    }
}

fn line_width(p: Paragraph) -> i64 {
    let width = p.text.text_width();
    if !p.has_block { return width; }
    let left,right = p.container.horizontal_space();
    return width+left+right;
}

fn line_count(p: Paragraph, width: i64) -> i64 {
    if width <= 0 { return 0; }
    var inner_width = width;
    var vertical_extra = 0;
    if p.has_block {
        let left,right = p.container.horizontal_space();
        let top,bottom = p.container.vertical_space();
        inner_width -= left+right;
        vertical_extra = top+bottom;
    }
    if inner_width <= 0 { return vertical_extra; }
    if !p.wrap { return p.text.text_height()+vertical_extra; }
    let base = p.style.patch(p.text.style);
    var count = 0;
    if p.text.lines.len == 0 && !p.text.explicit_lines {
        each_text_line(p.text.content) { content =>
            let items = raw_line(content).glyphs(base,inner_width);
            let ranges = wrap_glyphs(items, inner_width, p.trim, p.wrap);
            count += ranges.len;
        };
        return count + vertical_extra;
    }
    for line in p.text.lines {
        let items = line.glyphs(base,inner_width);
        let ranges = wrap_glyphs(items, inner_width, p.trim, p.wrap);
        count += ranges.len;
    }
    return count + vertical_extra;
}

fn render_widget(frame: Frame&, p: Paragraph) { render_paragraph(frame.buffer, frame.buffer.area, p); }
fn render_widget(frame: Frame&, p: Paragraph, area: Rect) { render_paragraph(frame.buffer, area, p); }
// Ratatui's string widget writes one clipped row. Use Paragraph or Text
// when newline characters should begin additional rows.
fn render_widget(frame: Frame&, content: const u8[:]) {
    frame.render_widget(content,frame.area());
}
fn render_widget(frame: Frame&, content: const u8[:], area: Rect) {
    frame.buffer.render_widget(content,area);
}
fn render_widget(buf: Buffer&, content: const u8[:], area: Rect) {
    let clipped = area.intersection(buf.area);
    if clipped.is_empty() { return; }
    buf.set_stringn(clipped.x,clipped.y,content,clipped.width,style());
}
fn render_span_widget(buf: Buffer&, target: Rect, part: Span) {
    let area = target.intersection(buf.area);
    if area.is_empty() { return; }
    if printable_ascii(part.content) {
        buf.set_span(area.x,area.y,part,area.width);
        return;
    }
    var x: i64 = area.x;
    let y: i64 = area.y;
    var at = 0;
    var first = true;
    while at < part.content.len {
        let end,width = next_grapheme(part.content,at);
        if control_cluster(part.content,at) { at = end; continue; }
        if x+width > area.right() { break; }
        let symbol = part.content[at..end];
        if !first && (x == area.x || width == 0) {
            let col = if x == area.x { x } else { x-1 };
            let index = buf.index_of(col,y);
            var combined = buf.symbol_at(col,y);
            combined.append(symbol);
            buf.store_symbol(index,combined);
            buf.content[index].style = buf.content[index].style.patch(part.style);
        } else if width == 0 {
            buf.set_symbol(x,y,symbol);
            buf.set_style(rect(x,y,1,1),part.style);
        } else {
            buf.set_grapheme(x,y,symbol,width,part.style);
        }
        for offset in 1..width {
            let index = buf.index_of(x+offset,y);
            buf.content[index] = Cell { symbol: "", skip: true, .. };
        }
        x += width;
        first = false;
        at = end;
    }
}

fn render_line_widget(buf: Buffer&, target: Rect, line: Line, inherited: Alignment = Alignment.Left) {
    let area = target.intersection(buf.area);
    if area.is_empty() { return; }
    let total = line.line_width();
    if total == 0 { return; }
    buf.set_style(rect(area.x,area.y,area.width,1),line.style);
    let alignment = if line.has_alignment { line.alignment } else { inherited };
    var x = area.x + aligned_offset(alignment,area.width,total);
    var skip = aligned_offset(alignment,total,area.width);
    fn draw_part(part: Span) {
        if x >= area.right() { return; }
        let width = part.span_width();
        if skip >= width { skip -= width; return; }
        var at = 0;
        var removed = 0;
        while removed < skip && at < part.content.len {
            let end,w = next_grapheme(part.content,at);
            removed += if control_cluster(part.content,at) { 1 } else { w };
            at = end;
        }
        x += removed-skip;
        skip = 0;
        if x < area.right() {
            render_span_widget(buf,rect(x,area.y,area.right()-x,1),styled_span(part.content[at..],part.style));
        }
        x += width-removed;
    }
    if line.spans.len == 0 { each_text_line(line.content) { s => draw_part(span(s)); }; }
    for part in line.spans { draw_part(part); }
}

fn render_text_widget(buf: Buffer&, target: Rect, text: Text) {
    let area = target.intersection(buf.area);
    if area.is_empty() { return; }
    buf.set_style(area,text.style);
    var y: i64 = area.y;
    fn draw_line(line: Line) {
        render_line_widget(buf,rect(area.x,y,area.width,1),line,text.alignment);
        y++;
    }
    if text.lines.len == 0 && !text.explicit_lines {
        each_text_line(text.content,area.height) { s => draw_line(raw_line(s)); };
    }
    for line in text.lines {
        if y >= area.bottom() { break; }
        draw_line(line);
    }
}
fn render_widget(frame: Frame&, text: Text) { render_text_widget(frame.buffer, frame.buffer.area, text); }
fn render_widget(frame: Frame&, text: Text, area: Rect) { render_text_widget(frame.buffer, area, text); }
fn render_widget(frame: Frame&, line: Line) { render_line_widget(frame.buffer, frame.buffer.area, line); }
fn render_widget(frame: Frame&, line: Line, area: Rect) { render_line_widget(frame.buffer, area, line); }
fn render_widget(frame: Frame&, part: Span) { render_span_widget(frame.buffer,frame.buffer.area,part); }
fn render_widget(frame: Frame&, part: Span, area: Rect) { render_span_widget(frame.buffer,area,part); }

fn render_widget(buf: Buffer&, doc: const OwnedText&, area: Rect) {
    let visible = area.intersection(buf.area);
    if visible.is_empty() { return; }
    doc.with_text_window(0,visible.height) { text => buf.render_text_widget(visible,text); };
}
fn render_widget(frame: Frame&, doc: const OwnedText&, area: Rect) {
    frame.buffer.render_widget(doc,area);
}
fn render_widget(frame: Frame&, doc: const OwnedText&) { frame.render_widget(doc,frame.area()); }
