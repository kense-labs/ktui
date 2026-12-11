// A two-dimensional cell buffer with Unicode-aware writes and structural diffing.
namespace ktui;

let CELL_SYMBOL_CAP = 32;

struct Cell {
    symbol: u8[..CELL_SYMBOL_CAP] = " ",
    style:  Style                 = Style { .. },
    skip:   bool                  = false,
}

struct Buffer {
    area:    Rect       = Rect { .. },
    valid:   bool       = false,
    content: Cell[>..<] = [],
}

struct CellUpdate { x: u16, y: u16, cell: Cell }

fn buffer(area: Rect) -> Buffer {
    var out = Buffer { area: area, valid: true, content: [] };
    out.content.resize(area.area(), Cell { .. });
    return out;
}

fn resize(buf: Buffer&, new_area: Rect) {
    buf.area = new_area;
    buf.valid = false;
    buf.content.resize(new_area.area(), Cell { .. });
}

fn reset(buf: Buffer&) {
    for &cell in buf.content { cell = Cell { .. }; }
}

fn in_bounds(buf: const Buffer&, x: i64, y: i64) -> bool {
    x >= buf.area.x && y >= buf.area.y &&
        x < buf.area.right() && y < buf.area.bottom()
}

fn index_of(buf: const Buffer&, x: i64, y: i64) -> i64 {
    assert(buf.in_bounds(x, y));
    return (y - buf.area.y) * buf.area.width + x - buf.area.x;
}

fn cell(buf: const Buffer&, x: i64, y: i64) -> Cell {
    return buf.content[buf.index_of(x, y)];
}

fn set_cell(buf: Buffer&, x: i64, y: i64, value: Cell) {
    if !buf.in_bounds(x, y) { return; }
    if !value.skip { buf.clear_wide_around(x, y); }
    buf.content[buf.index_of(x, y)] = value;
}

fn set_symbol(buf: Buffer&, x: i64, y: i64, symbol: const u8[:]) {
    if !buf.in_bounds(x, y) { return; }
    buf.clear_wide_around(x, y);
    let index = buf.index_of(x, y);
    buf.content[index].symbol.clear();
    let keep = utf8_truncate_len(symbol, CELL_SYMBOL_CAP);
    buf.content[index].symbol.append(symbol[..keep]);
    buf.content[index].skip = false;
}

fn set_codepoint(buf: Buffer&, x: i64, y: i64, cp: u32, style: Style) {
    let width = unicode_width(cp);
    if width <= 0 { return; }
    var symbol: u8[>..] = [];
    push_utf8(symbol, cp);
    buf.set_stringn(x, y, symbol, width, style);
}

fn append_codepoint(buf: Buffer&, x: i64, y: i64, cp: u32) {
    if !buf.in_bounds(x, y) { return; }
    let index = buf.index_of(x, y);
    var suffix: u8[>..] = [];
    push_utf8(suffix, cp);
    if suffix.len <= CELL_SYMBOL_CAP - buf.content[index].symbol.len {
        buf.content[index].symbol.append(suffix);
    }
}

fn set_style(buf: Buffer&, target: Rect, style: Style) {
    let clipped = target.intersection(buf.area);
    if clipped.is_empty() { return; }
    for y in (clipped.y as i64)..(clipped.bottom() as i64) {
        for x in (clipped.x as i64)..(clipped.right() as i64) {
            let index = buf.index_of(x, y);
            buf.content[index].style = buf.content[index].style.patch(style);
        }
    }
}

fn clear_wide_around(buf: Buffer&, x: i64, y: i64) {
    if !buf.in_bounds(x, y) { return; }
    let index = buf.index_of(x, y);
    if buf.content[index].skip && x > buf.area.x {
        let previous = index - 1;
        buf.content[previous] = Cell { style: buf.content[previous].style, .. };
    }
    if x + 1 < buf.area.right() && buf.content[index + 1].skip {
        buf.content[index + 1] = Cell { style: buf.content[index + 1].style, .. };
    }
}

fn set_grapheme(buf: Buffer&, x: i64, y: i64, symbol: const u8[:], width: i64, style: Style) {
    if width <= 0 || !buf.in_bounds(x, y) || x + width > buf.area.right() { return; }
    buf.clear_wide_around(x, y);
    let index = buf.index_of(x, y);
    buf.content[index].symbol.clear();
    let keep = utf8_truncate_len(symbol, CELL_SYMBOL_CAP);
    buf.content[index].symbol.append(symbol[..keep]);
    buf.content[index].style = buf.content[index].style.patch(style);
    buf.content[index].skip = false;
    if width == 2 {
        buf.clear_wide_around(x + 1, y);
        let continuation = buf.index_of(x + 1, y);
        buf.content[continuation].symbol.clear();
        buf.content[continuation].style = buf.content[index].style;
        buf.content[continuation].skip = true;
    }
}

fn set_stringn_checked(buf: Buffer&, x: i64, y: i64, text: const u8[:], max_width: i64, style: Style) -> i64, bool {
    if max_width <= 0 || !buf.in_bounds(x, y) { return x, text.len > 0; }
    var cursor = x;
    var remaining = max_width;
    var at = 0;
    while at < text.len {
        let end, width = next_grapheme(text, at);
        if width == 0 {
            at = end;
            continue;
        }
        if width > remaining || cursor + width > buf.area.right() {
            return cursor, true;
        }
        buf.set_grapheme(cursor, y, text[at..end], width, style);
        cursor += width;
        remaining -= width;
        at = end;
    }
    return cursor, false;
}

// Returns the first column after the written text, like Buffer::set_stringn.
fn set_stringn(buf: Buffer&, x: i64, y: i64, text: const u8[:], max_width: i64, style: Style) -> i64 {
    let cursor, _ = buf.set_stringn_checked(x, y, text, max_width, style);
    return cursor;
}

fn set_string(buf: Buffer&, x: i64, y: i64, text: const u8[:], style: Style) -> i64 {
    if !buf.in_bounds(x, y) { return x; }
    return buf.set_stringn(x, y, text, buf.area.right() - x, style);
}

fn set_span(buf: Buffer&, x: i64, y: i64, part: Span, max_width: i64) -> i64 {
    buf.set_stringn(x, y, part.content, max_width, part.style)
}

fn set_line(buf: Buffer&, x: i64, y: i64, line: Line, max_width: i64) -> i64 {
    if max_width <= 0 { return x; }
    if line.spans.len == 0 { return buf.set_stringn(x, y, line.content, max_width, line.style); }
    var cursor = x;
    for part in line.spans {
        if cursor - x >= max_width { break; }
        let merged = line.style.patch(part.style);
        let next_cursor, truncated = buf.set_stringn_checked(cursor, y, part.content, max_width - (cursor - x), merged);
        cursor = next_cursor;
        if truncated { break; }
    }
    return cursor;
}

fn diff(previous: const Buffer&, current: const Buffer&) -> CellUpdate[>..] {
    var updates: CellUpdate[>..] = [];
    if previous.area != current.area {
        for y in (current.area.y as i64)..(current.area.bottom() as i64) {
            for x in (current.area.x as i64)..(current.area.right() as i64) {
                updates.push(CellUpdate { x: x as u16, y: y as u16, cell: current.cell(x, y) });
            }
        }
        return updates;
    }
    if !previous.valid { return all_updates(current); }
    for y in (current.area.y as i64)..(current.area.bottom() as i64) {
        for x in (current.area.x as i64)..(current.area.right() as i64) {
            let index = current.index_of(x, y);
            if previous.content[index] != current.content[index] {
                updates.push(CellUpdate { x: x as u16, y: y as u16, cell: current.content[index] });
            }
        }
    }
    return updates;
}

fn all_updates(buf: const Buffer&) -> CellUpdate[>..] {
    var updates: CellUpdate[>..] = [];
    for y in (buf.area.y as i64)..(buf.area.bottom() as i64) {
        for x in (buf.area.x as i64)..(buf.area.right() as i64) {
            updates.push(CellUpdate { x: x as u16, y: y as u16, cell: buf.cell(x, y) });
        }
    }
    return updates;
}

fn copy_buffer(destination: Buffer&, source: const Buffer&) {
    destination.area = source.area;
    destination.content.resize(source.content.len, Cell { .. });
    for source_cell, i in source.content { destination.content[i] = source_cell; }
    destination.valid = true;
}

fn clear_cut_wide_edges(buf: Buffer&, region: Rect) {
    let x0 = region.x as i64;
    let x1 = region.right() as i64;
    for y in (region.y as i64)..(region.bottom() as i64) {
        if buf.in_bounds(x0, y) && buf.content[buf.index_of(x0, y)].skip && x0 > buf.area.x {
            let prev_idx = buf.index_of(x0 - 1, y);
            buf.content[prev_idx] = Cell { style: buf.content[prev_idx].style, .. };
        }
        if buf.in_bounds(x1, y) && buf.content[buf.index_of(x1, y)].skip {
            let next_idx = buf.index_of(x1, y);
            buf.content[next_idx] = Cell { style: buf.content[next_idx].style, .. };
        }
    }
}

fn merge_buffer(dst: Buffer&, src: const Buffer&) {
    if src.area.is_empty() { return; }
    if dst.area.is_empty() {
        dst.copy_buffer(src);
        return;
    }
    let merged_area = dst.area.union(src.area);
    if merged_area != dst.area {
        var expanded = buffer(merged_area);
        for y in (dst.area.y as i64)..(dst.area.bottom() as i64) {
            for x in (dst.area.x as i64)..(dst.area.right() as i64) {
                expanded.content[expanded.index_of(x, y)] = dst.cell(x, y);
            }
        }
        expanded.clear_cut_wide_edges(src.area);
        for y in (src.area.y as i64)..(src.area.bottom() as i64) {
            for x in (src.area.x as i64)..(src.area.right() as i64) {
                expanded.content[expanded.index_of(x, y)] = src.cell(x, y);
            }
        }
        dst.copy_buffer(expanded);
        return;
    }
    dst.clear_cut_wide_edges(src.area);
    for y in (src.area.y as i64)..(src.area.bottom() as i64) {
        for x in (src.area.x as i64)..(src.area.right() as i64) {
            dst.content[dst.index_of(x, y)] = src.cell(x, y);
        }
    }
}

fn render_to_string(buf: const Buffer&) -> u8[>..] {
    var out: u8[>..] = [];
    for y in (buf.area.y as i64)..(buf.area.bottom() as i64) {
        for x in (buf.area.x as i64)..(buf.area.right() as i64) {
            let current = buf.cell(x, y);
            if current.skip { continue; }
            if current.symbol.len == 0 { out.push(' '); } else { out.append(current.symbol); }
        }
        if y + 1 < buf.area.bottom() { out.push('\n'); }
    }
    return out;
}
