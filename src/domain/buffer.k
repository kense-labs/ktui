// A two-dimensional cell buffer with Unicode-aware writes and structural diffing.
namespace ktui;

let CELL_SYMBOL_CAP = 32;

enum CellDiffOption { None, Skip, AlwaysUpdate, ForcedWidth { width: u16 } }

struct Cell {
    symbol:         u8[..CELL_SYMBOL_CAP] = " ",
    style:          Style                 = Style { .. },
    skip:           bool                  = false,
    extra:          u32                   = 0,
    chunks:         u32                   = 0,
    extended_width: u16                   = 0,
    diff_option:    CellDiffOption        = CellDiffOption.None,
}

struct Buffer {
    // Imported Rust cells use skip as a policy even for an empty symbol.
    literal_skip:  bool      = false,
    area:          Rect      = Rect { .. },
    valid:         bool      = false,
    used:          i64       = 0,
    compact_after: i64       = 0,
    content:       Cell[>..] = [],
}

struct CellUpdate { x: u16, y: u16, cell: Cell, tail: const Cell[:] }

fn buffer(area: Rect) -> Buffer {
    var out = Buffer { area: area, valid: true, .. };
    out.used = area.area();
    for i in out.used { out.content.push(Cell { .. }); }
    return out;
}

fn filled_buffer(area: Rect, value: Cell) -> Buffer {
    assert(value.chunks == 0);
    var out = Buffer { area: area, valid: true, used: area.area(), .. };
    for i in out.used { out.content.push(value); }
    out
}

fn buffer_with_lines(lines: const Line[:]) -> Buffer {
    var width = 0;
    for line in lines { if line.line_width() > width { width = line.line_width(); } }
    assert(width <= 65535 && lines.len <= 65535);
    var out = buffer(rect(0, 0, width, lines.len));
    for line, y in lines { out.set_line(0, y, line, width); }
    out
}

fn pos_of(buf: const Buffer&, index: i64) -> Position {
    assert(index >= 0 && index < buf.area.area());
    return Position { (buf.area.x + index % buf.area.width) as u16, (buf.area.y + index / buf.area.width) as u16 };
}

fn try_cell(buf: const Buffer&, p: Position) -> Cell, bool {
    if !buf.area.contains(p) { return Cell { .. }, false; }
    return buf.cell(p.x, p.y), true;
}

fn resize(buf: Buffer&, new_area: Rect) {
    let old = buf.area.area();
    let size = new_area.area();
    if buf.used > old {
        // Resize retains the linear cell prefix. Relocate the surviving tails
        // before the rectangular portion grows into their old storage.
        var resized = buffer(new_area);
        let keep = if old < size { old } else { size };
        for i in keep {
            resized.content[i] = buf.content[i];
            if buf.content[i].chunks > 0 {
                resized.content[i].extra = resized.used as u32;
                for part in buf.symbol_tail(buf.content[i]) { resized.append_chunk(part); }
            }
        }
        buf.copy_buffer(resized);
        buf.valid = false;
        return;
    }
    while buf.content.len < size { buf.content.push(Cell { .. }); }
    if size > old { for i in old..size { buf.content[i] = Cell { .. }; } }
    buf.area = new_area;
    buf.used = size;
    buf.valid = false;
}

fn reset(buf: Buffer&) {
    buf.compact_after = 0;
    let count = buf.area.area();
    buf.used = count;
    let blank = Cell { .. };
    var cells = buf.content[..count];
    for i in cells.len { cells[i] = blank; }
}

// Amortize compaction over at least one live buffer of appended chunks.
// Called only between writes so no partial tail can be relocated.
fn compact_tails(buf: Buffer&) {
    if buf.used <= buf.area.area() * 2 + 64 || buf.used <= buf.compact_after { return; }
    let valid = buf.valid;
    buf.resize(buf.area);
    buf.valid = valid;
    buf.compact_after = buf.used * 2;
}

fn append_chunk(buf: Buffer&, chunk: Cell) {
    if buf.used < buf.content.len { buf.content[buf.used] = chunk; }
    else { buf.content.push(chunk); }
    buf.used++;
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
    let idx = buf.index_of(x, y);
    buf.content[idx] = value;
    if value.chunks > 0 {
        // Values from this buffer own independent tails after assignment.
        // For values from another buffer use transfer_cell.
        let extra = value.extra as i64;
        let chunks = value.chunks as i64;
        assert(extra >= buf.area.area() && extra + chunks <= buf.used);
        buf.content[idx].extra = buf.used as u32;
        for i in chunks {
            let part = buf.content[extra + i];
            buf.append_chunk(part);
        }
        buf.compact_tails();
    }
}

// Long symbols are stored behind the rectangular prefix of the buffer.
// Offsets stay valid across reallocations and whole-buffer copies.
fn symbol_tail(buf: const Buffer&, cell: Cell) -> const Cell[:] {
    if cell.chunks == 0 { return buf.content[..0]; }
    let extra = cell.extra as i64;
    let chunks = cell.chunks as i64;
    return buf.content[extra..(extra + chunks)];
}

fn symbol_at(buf: const Buffer&, x: i64, y: i64) -> u8[>..] {
    let current = buf.cell(x, y);
    var out: u8[>..] = [];
    out.append(current.symbol);
    for chunk in buf.symbol_tail(current) { out.append(chunk.symbol); }
    return out;
}

fn store_symbol(buf: Buffer&, index: i64, symbol: const u8[:]) {
    let old = buf.content[index];
    let old_extra = old.extra as i64;
    let old_chunks = old.chunks as i64;
    if old_chunks > 0 && old_extra + old_chunks == buf.used { buf.used = old_extra; }
    let keep = utf8_truncate_len(symbol, CELL_SYMBOL_CAP);
    var inline: u8[..CELL_SYMBOL_CAP] = "";
    inline.append(symbol[..keep]);
    buf.content[index].symbol = inline;
    buf.content[index].extra = 0;
    buf.content[index].chunks = 0;
    buf.content[index].extended_width = 0;
    if keep == symbol.len { return; }
    buf.content[index].extended_width = glyph_width(symbol) as u16;
    // A non-final tail can be overwritten in place if it still fits.
    var first = buf.used;
    if old_chunks > 0 && old_extra + old_chunks <= buf.used {
        var at = keep;
        for i in old_chunks {
            at += utf8_truncate_len(symbol[at..], CELL_SYMBOL_CAP);
            if at == symbol.len { first = old_extra; break; }
        }
    }
    var chunks = 0;
    var pos = keep;
    while pos < symbol.len {
        let n = utf8_truncate_len(symbol[pos..], CELL_SYMBOL_CAP);
        var chunk = Cell { symbol: "", .. };
        chunk.symbol.append(symbol[pos..(pos + n)]);
        if first + chunks == buf.used { buf.append_chunk(chunk); }
        else { buf.content[first + chunks] = chunk; }
        chunks++;
        pos += n;
    }
    buf.content[index].extra = first as u32;
    buf.content[index].chunks = chunks as u32;
    buf.compact_tails();
}

// Install a complete glyph borrowed from a different buffer. Backend draws
// may clip at the edge. Public copies check the entire footprint first.
fn install_glyph(dst: Buffer&, x: i64, y: i64, value: Cell, tail: const Cell[:]) {
    let idx = dst.index_of(x, y);
    let old = dst.content[idx];
    let old_extra = old.extra as i64;
    let old_chunks = old.chunks as i64;
    var width = value.cell_width();
    if width < 1 { width = 1; }
    if width > dst.area.right() - x { width = dst.area.right() - x; }
    for n in width { dst.clear_wide_around(x + n, y); }
    if old_chunks > 0 && old_extra + old_chunks == dst.used { dst.used = old_extra; }
    dst.content[idx] = value;
    dst.content[idx].extra = 0;
    if tail.len > 0 {
        if old_chunks >= tail.len && old_extra + old_chunks <= dst.used {
            dst.content[idx].extra = old.extra;
            for chunk, i in tail { dst.content[old_extra + i] = chunk; }
        } else {
            dst.content[idx].extra = dst.used as u32;
            for chunk in tail { dst.append_chunk(chunk); }
        }
    }
    for n in 1..width {
        dst.content[idx + n] = Cell { symbol: "", skip: true, .. };
    }
    if tail.len > 0 { dst.compact_tails(); }
}

fn copy_glyph(dst: Buffer&, src: const Buffer&, origin: Position, target: Position) -> bool {
    if !src.area.contains(origin) || !dst.area.contains(target) { return false; }
    let value = src.cell(origin.x, origin.y);
    if value.skip && value.symbol.len == 0 { return false; }
    if value.cell_width() > dst.area.right() - target.x { return false; }
    dst.install_glyph(target.x, target.y, value, src.symbol_tail(value));
    return true;
}

// Raw cell transfer for rectangular merges, including continuation cells.
fn transfer_cell(dst: Buffer&, src: const Buffer&, x: i64, y: i64) {
    let index = dst.index_of(x, y);
    let value = src.cell(x, y);
    dst.content[index] = value;
    if value.chunks > 0 {
        dst.content[index].extra = dst.used as u32;
        for chunk in src.symbol_tail(value) { dst.append_chunk(chunk); }
        dst.compact_tails();
    }
}

fn make_update(buf: const Buffer&, x: i64, y: i64, value: Cell) -> CellUpdate {
    let result = CellUpdate { x: x as u16, y: y as u16, cell: value, tail: buf.symbol_tail(value) };
    return result;
}

fn set_symbol(buf: Buffer&, x: i64, y: i64, symbol: const u8[:]) {
    if !buf.in_bounds(x, y) { return; }
    buf.clear_wide_around(x, y);
    let index = buf.index_of(x, y);
    buf.store_symbol(index, symbol);
    buf.content[index].skip = false;
}

fn set_codepoint(buf: Buffer&, x: i64, y: i64, cp: u32, style: Style) {
    let width = unicode_width(cp);
    if width <= 0 { return; }
    var symbol: u8[>..] = [];
    push_utf8(symbol, cp);
    buf.set_stringn(x, y, symbol, width, style);
}

// Recalculate the footprint when an extension changes the width of a
// single grapheme. Preserve raw symbol concatenation for multi-glyph cells.
fn try_append_codepoint(buf: Buffer&, x: i64, y: i64, cp: u32) -> bool {
    if !buf.in_bounds(x, y) || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF) { return false; }
    let index = buf.index_of(x, y);
    let original = buf.content[index];
    if original.skip && original.symbol.len == 0 { return false; }
    var whole = buf.symbol_at(x, y);
    push_utf8(whole, cp);
    let end, width = next_grapheme(whole, 0);
    if end == whole.len && width > 0 && width != original.cell_width() &&
        (original.diff_option == CellDiffOption.None || original.diff_option == CellDiffOption.AlwaysUpdate) {
        if width > buf.area.right() - x { return false; }
        buf.set_grapheme(x, y, whole, width, style());
    } else {
        buf.store_symbol(index, whole);
    }
    return true;
}

fn append_codepoint(buf: Buffer&, x: i64, y: i64, cp: u32) {
    buf.try_append_codepoint(x, y, cp);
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
    var left = index;
    while left > index - (x - buf.area.x) && buf.content[left].skip {
        left--;
    }
    for i in left..index { buf.content[i] = Cell { style: buf.content[i].style, .. }; }
    var right = index + 1;
    let limit = index + (buf.area.right() - x);
    while right < limit && buf.content[right].skip {
        buf.content[right] = Cell { style: buf.content[right].style, .. };
        right++;
    }
}

fn set_grapheme(buf: Buffer&, x: i64, y: i64, symbol: const u8[:], width: i64, style: Style) {
    if width <= 0 || !buf.in_bounds(x, y) || width > buf.area.right() - x { return; }
    for col in x..(x + width) { buf.clear_wide_around(col, y); }
    let index = buf.index_of(x, y);
    buf.store_symbol(index, symbol);
    buf.content[index].style = buf.content[index].style.patch(style);
    buf.content[index].skip = false;
    for offset in 1..width {
        buf.content[index + offset] = Cell { symbol: "", skip: true, .. };
    }
}

fn set_stringn_checked(buf: Buffer&, x: i64, y: i64, text: const u8[:], max_width: i64, style: Style) -> i64, bool {
    if max_width <= 0 || !buf.in_bounds(x, y) { return x, text.len > 0; }
    // An ASCII byte followed by ASCII cannot start a multi-codepoint
    // grapheme. Keep the general path for combining marks and wide overlaps.
    let avail = buf.area.right() - x;
    var limit = text.len;
    if max_width < limit { limit = max_width; }
    if avail < limit { limit = avail; }
    let start = buf.index_of(x, y);
    let plain = style == Style { .. };
    var row = buf.content[start..(start + avail)];
    let src = text[..limit];
    var at = 0;
    for k in src.len {
        let byte = src[k];
        if byte < 32 || byte > 126 || (k + 1 < text.len && text[k + 1] >= 128) { break; }
        if row[k].skip || row[k].chunks != 0 ||
            (k + 1 < row.len && row[k + 1].skip) { break; }
        if row[k].symbol.len == 1 {
            row[k].symbol[0] = byte;
        } else {
            var one: u8[..CELL_SYMBOL_CAP] = "";
            one.push(byte);
            row[k].symbol = one;
        }
        if !plain { row[k].style = row[k].style.patch(style); }
        at = k + 1;
    }
    var cursor = x + at;
    if at == text.len { return cursor, false; }
    var remaining = max_width - at;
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
        // A wide grapheme may leave space for the next span.
        cursor = buf.set_stringn(cursor, y, part.content, max_width - (cursor - x), merged);
    }
    return cursor;
}

fn set_diff_option(cell: Cell&, option: CellDiffOption) {
    match option { ForcedWidth f => assert(f.width > 0), _ => {}, }
    cell.diff_option = option;
}

// A directly assigned multi-grapheme symbol (e.g. an escape sequence)
// occupies a single cell unless its width is explicitly forced.
fn glyph_width(symbol: const u8[:]) -> i64 {
    let end, width = next_grapheme(symbol, 0);
    if end == symbol.len { return width; }
    let total = width + string_width(symbol[end..]);
    return if total > 1 { 1 } else { total };
}

fn cell_width(cell: const Cell&) -> i64 {
    match cell.diff_option {
        ForcedWidth f => { if f.width > 0 { return f.width; } },
        _ => {},
    }
    if cell.chunks > 0 { return cell.extended_width; }
    if cell.symbol.len == 0 { return if cell.skip { 1 } else { 0 }; }
    if cell.symbol.len == 1 && cell.symbol[0] >= 32 && cell.symbol[0] < 127 { return 1; }
    return glyph_width(cell.symbol);
}

fn is_diff_none(option: CellDiffOption) -> bool {
    match option {
        None => true,
        _ => false,
    }
}

fn skip_update(cell: const Cell&) -> bool {
    match cell.diff_option {
        Skip => true,
        None => cell.skip,
        _ => false,
    }
}

// An independently reached continuation represents an empty cell. Preserve
// explicit diff policy even when the previous leading glyph was skipped.
fn diff_at(buf: const Buffer&, index: i64) -> Cell {
    let value = buf.content[index];
    if !buf.literal_skip && value.skip && value.symbol.len == 0 {
        return Cell { diff_option: value.diff_option, .. };
    }
    return value;
}

fn diff_cell(buf: const Buffer&, x: i64, y: i64) -> Cell {
    buf.diff_at(buf.index_of(x, y))
}

fn visible_blank(cell: const Cell&) -> bool {
    let visible = REVERSED | ALL_UNDERLINES | SLOW_BLINK | RAPID_BLINK | CROSSED_OUT;
    return cell.style.bg != Color.Reset || (cell.style.effective_modifiers() & visible) != 0;
}

fn same_symbol(a: const Buffer&, left: Cell, b: const Buffer&, right: Cell) -> bool {
    return left.symbol == right.symbol && left.chunks == right.chunks &&
        (left.chunks == 0 || a.symbol_tail(left) == b.symbol_tail(right));
}

fn same_cell_style(a: Style, b: Style) -> bool {
    a.fg == b.fg && a.bg == b.bg && a.underline_color == b.underline_color &&
        a.effective_modifiers() == b.effective_modifiers()
}

fn same_cell(a: const Buffer&, left: Cell, b: const Buffer&, right: Cell) -> bool {
    if left.chunks == 0 && left == right { return true; }
    return left.skip == right.skip && left.diff_option == right.diff_option &&
        same_cell_style(left.style, right.style) && same_symbol(a, left, b, right);
}

// Each chunk ends on a UTF-8 boundary, so VS16 cannot straddle chunks.
fn uncertain_advance(cell: Cell, tail: const Cell[:]) -> bool {
    if contains_bytes(cell.symbol, "\xEF\xB8\x8F") { return true; }
    for chunk in tail {
        if contains_bytes(chunk.symbol, "\xEF\xB8\x8F") { return true; }
    }
    return false;
}

// Previous glyphs are visited once, including updates emitted out of order
// to clear uncertain trailing cells. Adapted from ratatui-core/buffer/diff.rs.
struct DiffTracker {
    old_cursor:  i64 = 0,
    covered:     i64 = 0,
    force_until: i64 = 0,
}

fn track_write(state: DiffTracker&, previous: const Buffer&, index: i64, width: i64, value: Cell) {
    let stride = previous.area.width as i64;
    let end = index + width;
    let count = previous.area.area();
    while state.old_cursor < end && state.old_cursor < count {
        let at = state.old_cursor;
        let old = previous.diff_at(at);
        if old.skip_update() { state.old_cursor++; continue; }
        let old_width = old.cell_width();
        var next = at + (if old_width > 0 { old_width } else { 1 });
        if old_width > 1 {
            let limit = at - at % stride + stride;
            if next > limit { next = limit; }
        }
        state.old_cursor = next;
        if at >= index && next > end {
            if next > state.covered { state.covered = next; }
            if next > state.force_until && (old.visible_blank() || value.visible_blank()) {
                state.force_until = next;
            }
        }
    }
}

// Compare only the live byte of a one-byte symbol. Include even inactive
// tail metadata because a matching slot is reused in the completed frame.
fn identical_single_byte(a: const Cell&, b: const Cell&) -> bool {
    return a.symbol.len == 1 && b.symbol.len == 1 && a.symbol[0] == b.symbol[0] &&
        a.chunks == 0 && b.chunks == 0 && a.skip == b.skip &&
        a.extra == b.extra && a.extended_width == b.extended_width &&
        is_diff_none(a.diff_option) && is_diff_none(b.diff_option) &&
        a.style == b.style;
}

fn plain_ascii(cell: const Cell&) -> bool {
    return cell.symbol.len == 1 && cell.symbol[0] >= 32 && cell.symbol[0] < 127 &&
        cell.chunks == 0 && !cell.skip && is_diff_none(cell.diff_option);
}

fn skip_identical(cur: const Cell[:], prev: const Cell[:], start: i64) -> i64 {
    let a = cur[start..];
    let b = prev[start..];
    assert(a.len == b.len);
    for i in a.len {
        if !identical_single_byte(a[i], b[i]) { return start + i; }
    }
    return cur.len;
}

// Physical cell changes for a successful frame commit. Even a change
// with no visible output (e.g. an explicit style reset) must be copied.
let MAX_FRAME_EDITS = 128;
struct BufferEdits {
    full:    bool                   = true,
    indices: u32[..MAX_FRAME_EDITS] = [],
}

enum EditTracking {
    Off,
    Record { edits: BufferEdits& },
}

// Only a completed scan may authorize a partial snapshot. A failed
// callback or an interrupted scan leaves the full-copy default intact.
fn begin_tracking(tracking: EditTracking) -> bool {
    match tracking {
        Record payload => {
            var target = payload;
            target.edits.indices.clear();
            target.edits.full = true;
            return true;
        },
        Off => { return false; },
    }
}

fn record_change(tracking: EditTracking, index: i64) -> bool {
    match tracking {
        Record payload => {
            var target = payload;
            if target.edits.indices.len == MAX_FRAME_EDITS { return false; }
            target.edits.indices.push(index as u32);
            return true;
        },
        Off => { return false; },
    }
}

fn try_each_diff<F>(previous: const Buffer&, current: const Buffer&) -> bool {
    return previous.scan_diff(current, EditTracking.Off, F);
}

fn scan_diff<F>(previous: const Buffer&, current: const Buffer&, tracking: EditTracking) -> bool {
    return previous.scan_changes(current, tracking, false, reject_unexpected_run, F);
}

fn reject_unexpected_run(start: Position, cells: const Cell[:]) -> bool { false }

fn scan_changes<Run, F>(previous: const Buffer&, current: const Buffer&, tracking: EditTracking,
     combine: bool) -> bool {
    let full = !previous.valid || previous.area != current.area;
    var tracker = DiffTracker { .. };
    let count = current.area.area();
    let cur = current.content[..count];
    let prev = if full { current.content[..0] } else { previous.content[..count] };
    var sparse = tracking.begin_tracking() && !full && current.used == count && previous.used == count;
    var pos = 0;
    while pos < count {
        // force_until never exceeds covered. At an aligned boundary a
        // printable ASCII write replaces one column, advances both scanners
        // and cannot expose a wide tail. Rejoin the general path in place.
        if full || (tracker.old_cursor == pos && pos >= tracker.covered) {
            while pos < count {
                if !full {
                    pos = skip_identical(cur, prev, pos);
                    if pos == count { break; }
                }
                if !plain_ascii(cur[pos]) || (!full && !plain_ascii(prev[pos])) { break; }
                if sparse { sparse = tracking.record_change(pos); }
                if full || cur[pos].symbol[0] != prev[pos].symbol[0] ||
                    !same_cell_style(cur[pos].style, prev[pos].style) {
                    let point = current.pos_of(pos);
                    if combine {
                        let start = pos;
                        let run_style = cur[start].style;
                        let width = current.area.width as i64;
                        let end = start + (width - start % width);
                        pos++;
                        while pos < end && plain_ascii(cur[pos]) && cur[pos].style == run_style {
                            if !full && (!plain_ascii(prev[pos]) ||
                                (prev[pos].symbol[0] == cur[pos].symbol[0] &&
                                    same_cell_style(run_style, prev[pos].style))) { break; }
                            if sparse { sparse = tracking.record_change(pos); }
                            pos++;
                        }
                        if !Run(point, cur[start..pos]) { return false; }
                        continue;
                    }
                    if !F(current.make_update(point.x, point.y, cur[pos])) { return false; }
                }
                pos++;
            }
            tracker.old_cursor = pos;
            if pos == count { break; }
        }
        // The general scanner can skip or revisit continuation cells.
        // Preserve them and any glyph storage with a complete snapshot.
        sparse = false;
        let i = pos;
        let value = current.diff_at(i);
        if value.skip_update() { pos++; continue; }
        let width = value.cell_width();
        let step = if width > 0 { width } else { 1 };
        pos = i + step;
        let before = if full || i < tracker.covered { Cell { .. } } else { previous.diff_at(i) };
        if !full && i >= tracker.force_until && value.diff_option != CellDiffOption.AlwaysUpdate &&
            same_cell(current, value, previous, before) { continue; }

        let ordinary = value.diff_option == CellDiffOption.None || value.diff_option == CellDiffOption.AlwaysUpdate;
        var force = false;
        var defer_lead = false;
        if ordinary && width > 1 {
            force = before.visible_blank() && !same_cell_style(before.style, value.style) &&
                same_symbol(previous, before, current, value);
            defer_lead = force || uncertain_advance(value, current.symbol_tail(value));
        } else if ordinary && before.visible_blank() && before.cell_width() > width {
            force = true;
            pos = i + before.cell_width();
        }
        let location = current.pos_of(i);
        if !defer_lead {
            if !full {
                if tracker.old_cursor == i && step == 1 && before.cell_width() <= 1 {
                    tracker.old_cursor++;
                } else {
                    tracker.track_write(previous, i, step, value);
                }
            }
            if !F(current.make_update(location.x, location.y, value)) { return false; }
        }
        if force || defer_lead {
            var j = i + 1;
            while j < pos && j < count {
                let tail = current.diff_at(j);
                let w = tail.cell_width();
                let advance = if w > 0 { w } else { 1 };
                let next = j + advance;
                if next > pos { pos = next; }
                if !tail.skip_update() {
                    let old = if full || j < tracker.covered { Cell { .. } } else { previous.diff_at(j) };
                    if force || full || j < tracker.force_until || !same_symbol(previous, old, current, tail) {
                        if !full { tracker.track_write(previous, j, advance, tail); }
                        let p = current.pos_of(j);
                        if !F(current.make_update(p.x, p.y, tail)) { return false; }
                    }
                }
                j = next;
            }
        }
        if defer_lead {
            if !full { tracker.track_write(previous, i, step, value); }
            if !F(current.make_update(location.x, location.y, value)) { return false; }
        }
    }
    if sparse {
        match tracking {
            Record payload => {
                var target = payload;
                target.edits.full = false;
            },
            Off => {},
        }
    }
    return true;
}

fn each_diff<F>(previous: const Buffer&, current: const Buffer&) {
    previous.try_each_diff(current) { update => F(update); true };
}

fn diff(previous: const Buffer&, current: const Buffer&) -> CellUpdate[>..] {
    var updates: CellUpdate[>..] = [];
    previous.each_diff(current) { update => updates.push(update); };
    return updates;
}

fn all_updates(buf: const Buffer&) -> CellUpdate[>..] {
    let invalid = Buffer { .. };
    return invalid.diff(buf);
}

fn copy_buffer(destination: Buffer&, source: const Buffer&) {
    destination.area = source.area;
    let existing = if source.used < destination.content.len { source.used } else { destination.content.len };
    destination.content[..existing].move_from(source.content[..existing]);
    if existing < source.used { destination.content.append(source.content[existing..source.used]); }
    destination.used = source.used;
    destination.valid = true;
}

// Consume the scan result only for the same pair of unmodified buffers.
// Full snapshots also relocate the tail storage used by long graphemes.
fn copy_buffer(destination: Buffer&, source: const Buffer&, edits: const BufferEdits&) {
    if edits.full { destination.copy_buffer(source); return; }
    for index in edits.indices { destination.content[index] = source.content[index]; }
}

fn clear_cut_wide_edges(buf: Buffer&, region: Rect) {
    let x0 = region.x as i64;
    let x1 = region.right() as i64;
    for y in (region.y as i64)..(region.bottom() as i64) {
        if buf.in_bounds(x0, y) && buf.cell(x0, y).skip { buf.clear_wide_around(x0, y); }
        if buf.in_bounds(x1, y) && buf.cell(x1, y).skip {
            buf.clear_wide_around(x1, y);
            let index = buf.index_of(x1, y);
            buf.content[index] = Cell { style: buf.content[index].style, .. };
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
                expanded.transfer_cell(dst, x, y);
            }
        }
        expanded.clear_cut_wide_edges(src.area);
        for y in (src.area.y as i64)..(src.area.bottom() as i64) {
            for x in (src.area.x as i64)..(src.area.right() as i64) {
                expanded.transfer_cell(src, x, y);
            }
        }
        dst.copy_buffer(expanded);
        return;
    }
    dst.clear_cut_wide_edges(src.area);
    for y in (src.area.y as i64)..(src.area.bottom() as i64) {
        for x in (src.area.x as i64)..(src.area.right() as i64) {
            dst.transfer_cell(src, x, y);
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
            for chunk in buf.symbol_tail(current) { out.append(chunk.symbol); }
        }
        if y + 1 < buf.area.bottom() { out.push('\n'); }
    }
    return out;
}

fn reset(cell: Cell&) { cell = Cell { .. }; }

fn render_clear(buf: Buffer&, target: Rect) {
    let area = target.intersection(buf.area);
    for y in (area.y as i64)..(area.bottom() as i64) {
        for x in (area.x as i64)..(area.right() as i64) {
            buf.set_cell(x, y, Cell { .. });
        }
    }
}
