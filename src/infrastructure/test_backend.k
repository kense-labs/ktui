// In-memory backend. Coordinates are absolute and scroll regions are half-open.
namespace ktui;

root struct TestBackend {
    screen:                      Buffer   = Buffer { .. },
    scrollback:                  Buffer   = Buffer { .. },
    position:                    Position = Position { .. },
    saved:                       Position = Position { .. },
    cursor_position_query_count: i64      = 0,
    show_cursor_count:           i64      = 0,
    hide_cursor_count:           i64      = 0,
    visible:                     bool     = false,
    has_saved:                   bool     = false,
}

fn test_backend(b: TestBackend&, width: i64, height: i64) {
    assert(width >= 0 && height >= 0 && width <= 65535 && height <= 65535);
    b.screen.resize(rect(0, 0, width, height));
    b.screen.reset();
    b.screen.valid = true;
    b.scrollback.resize(rect(0, 0, width, 0));
    b.scrollback.valid = true;
    b.position = Position { .. };
    b.has_saved = false;
    b.cursor_position_query_count = 0;
    b.show_cursor_count = 0;
    b.hide_cursor_count = 0;
    b.visible = false;
}

fn save_cursor(b: TestBackend&) {
    b.saved = b.position;
    b.has_saved = true;
}

fn restore_cursor(b: TestBackend&) -> bool {
    if !b.has_saved { return false; }
    b.position = b.saved;
    return true;
}

fn clear_region(b: TestBackend&, kind: ClearType) {
    if kind == ClearType.All { b.screen.reset(); return; }
    if !b.screen.area.contains(b.position) { return; }
    let x = b.position.x as i64;
    let y = b.position.y as i64;
    let w = b.screen.area.width as i64;
    let h = b.screen.area.height as i64;
    match kind {
        All => {},
        CurrentLine => render_clear(b.screen, rect(0, y, w, 1)),
        UntilNewLine => render_clear(b.screen, rect(x, y, w - x, 1)),
        BeforeCursor => {
            render_clear(b.screen, rect(0, 0, w, y));
            render_clear(b.screen, rect(0, y, x + 1, 1));
        },
        AfterCursor => {
            render_clear(b.screen, rect(x, y, w - x, 1));
            render_clear(b.screen, rect(0, y + 1, w, h - y - 1));
        },
    }
}

fn copy_row(dst: Buffer&, row: i64, src: const Buffer&, source_row: i64) {
    let count = if dst.area.width < src.area.width { dst.area.width } else { src.area.width };
    for x in count {
        let value = src.cell(x, source_row);
        let index = dst.index_of(x, row);
        dst.content[index] = value;
        if value.chunks > 0 {
            dst.content[index].extra = dst.used as u32;
            for chunk in src.symbol_tail(value) { dst.append_chunk(chunk); }
        }
    }
}

// Retain the newest 65535 rows. A source shorter than the scroll
// distance contributes blank rows after its last line.
fn append_history(history: Buffer&, source: const Buffer&, first: i64, available: i64, lines: i64) {
    if lines <= 0 || source.area.width == 0 { return; }
    let old = history.area.height as i64;
    let rows = if lines > 65535 { 65535 } else { lines };
    let keep = if old + rows > 65535 { 65535 - rows } else { old };
    let target = rect(0, 0, source.area.width, keep + rows);
    if keep < old {
        var compact = buffer(target);
        for y in keep { compact.copy_row(y, history, old - keep + y); }
        history.copy_buffer(compact);
    } else {
        // Growing ordinary history should only initialize the new rows.
        history.resize(target);
        history.valid = true;
    }
    let skip = lines - rows;
    if skip < available {
        for y in skip..available { history.copy_row(keep + y - skip, source, first + y); }
    }
}

fn scroll_region_up(b: TestBackend&, top: i64, bottom: i64, lines: i64) {
    let area = b.screen.area;
    let end = if bottom > area.height { area.height as i64 } else { bottom };
    if top < 0 || top >= end || lines <= 0 || area.width == 0 { return; }
    let shift = if lines > end - top { end - top } else { lines };
    if top == 0 { b.scrollback.append_history(b.screen, 0, shift, lines); }
    let width = area.width as i64;
    for y in top..(end - shift) {
        for x in width { b.screen.content[y * width + x] = b.screen.content[(y + shift) * width + x]; }
    }
    render_clear(b.screen, rect(0, end - shift, width, shift));
}

fn scroll_region_down(b: TestBackend&, top: i64, bottom: i64, lines: i64) {
    let area = b.screen.area;
    let end = if bottom > area.height { area.height as i64 } else { bottom };
    if top < 0 || top >= end || lines <= 0 || area.width == 0 { return; }
    let shift = if lines > end - top { end - top } else { lines };
    let width = area.width as i64;
    for i in (end - top - shift) {
        let y = end - 1 - i;
        for x in width { b.screen.content[y * width + x] = b.screen.content[(y - shift) * width + x]; }
    }
    render_clear(b.screen, rect(0, top, width, shift));
}

fn append_lines(b: TestBackend&, lines: i64) {
    let area = b.screen.area;
    if lines < 0 || lines > 65535 { return; }
    let current = b.get_cursor_position();
    let max_x = if area.width > 0 { area.width - 1 } else { 0 };
    let max_y = if area.height > 0 { area.height - 1 } else { 0 };
    let remaining = if current.y < max_y { max_y - current.y } else { 0 };
    if lines > remaining { b.scroll_region_up(0, area.height, lines - remaining); }
    b.position.y = if lines >= remaining { max_y } else { (current.y + lines) as u16 };
    b.position.x = if current.x >= max_x { max_x } else { current.x + 1 };
}

fn size(b: const TestBackend&) -> Size { b.screen.area.as_size() }
fn window_size(b: const TestBackend&) -> WindowSize { WindowSize { b.size(), Size { 640, 480 } } }
fn clear(b: TestBackend&) { b.screen.reset(); }
fn flush(b: TestBackend&) -> bool { return true; }

fn draw_updates(b: TestBackend&, updates: const CellUpdate[:]) -> bool {
    for update in updates {
        if !b.screen.in_bounds(update.x, update.y) || update.cell.chunks != update.tail.len { return false; }
    }
    for update in updates {
        let cell = update.cell;
        if cell.skip_update() { continue; }
        b.screen.install_glyph(update.x, update.y, cell, update.tail);
    }
    return true;
}

fn with_lines(b: TestBackend&, lines: const Line[:]) {
    let value = buffer_with_lines(lines);
    b.test_backend(value.area.width, value.area.height);
    b.screen.copy_buffer(value);
}

fn resize(b: TestBackend&, width: i64, height: i64) {
    b.screen.resize(rect(0, 0, width, height));
    b.scrollback.resize(rect(0, 0, width, b.scrollback.area.height));
    b.screen.valid = true;
    b.scrollback.valid = true;
}

fn get_cursor_position(b: TestBackend&) -> Position {
    b.cursor_position_query_count += 1;
    return b.position;
}
fn set_cursor_position(b: TestBackend&, pos: Position) { b.position = pos; }
fn show_cursor(b: TestBackend&) { b.show_cursor_count += 1; b.visible = true; }
fn hide_cursor(b: TestBackend&) { b.hide_cursor_count += 1; b.visible = false; }

fn assert_cells(actual: const Buffer&, expected: const Buffer&) {
    assert(actual.area == expected.area);
    for i in expected.area.area() {
        assert(same_cell(actual, actual.content[i], expected, expected.content[i]));
    }
}
fn assert_buffer(b: const TestBackend&, expected: const Buffer&) { assert_cells(b.screen, expected); }
fn assert_scrollback(b: const TestBackend&, expected: const Buffer&) { assert_cells(b.scrollback, expected); }
fn assert_scrollback_empty(b: const TestBackend&) { assert(b.scrollback.area.height == 0); }
fn assert_buffer_lines(b: const TestBackend&, lines: const Line[:]) {
    let expected = buffer_with_lines(lines);
    b.assert_buffer(expected);
}
fn assert_scrollback_lines(b: const TestBackend&, lines: const Line[:]) {
    let expected = buffer_with_lines(lines);
    b.assert_scrollback(expected);
}
fn assert_cursor_position(b: TestBackend&, pos: Position) { assert(b.get_cursor_position() == pos); }

// Direct cell writes may leave raw text behind a wide symbol. Materialize
// continuations before copying rows into the screen or its history.
fn prepare_inserted_rows(rows: Buffer&) {
    let stride = rows.area.width as i64;
    for y in rows.area.height {
        var at = y * stride;
        let end = at + stride;
        while at < end {
            let cell = rows.content[at];
            let width = cell.cell_width();
            var next = at + (if width > 0 { width } else { 1 });
            if next > end { next = end; }
            for i in (at + 1)..next {
                rows.content[i] = Cell { symbol: "", style: cell.style, skip: true, .. };
            }
            at = next;
        }
    }
}
