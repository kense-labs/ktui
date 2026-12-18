// Inline viewport management and ANSI line insertion.
namespace ktui;

fn set_viewport_height(t: Terminal&, height: i64) -> bool {
    if !t.active || height < 0 || height > 65535 { return false; }
    match t.options.viewport {
        Inline inline => { if inline.height == height { return true; } },
        _ => { return true; },
    }
    if !t.clear() { return false; }
    let screen = t.last_known_size;
    let actual = if height > screen.height { screen.height as i64 } else { height };
    var origin = t.current.area.y as i64;
    let overflow = origin + actual - screen.height;
    if overflow > 0 && screen.height > 0 {
        t.output.clear();
        t.output.move_to(0, screen.height as i64 - 1);
        for i in overflow { t.output.push('\n'); }
        if !t.testing && native_write(t.output) != 1 { return false; }
        origin -= overflow;
    }
    t.options.viewport = inline_viewport(height);
    t.resize_viewport(rect(0, origin, screen.width, actual));
    return t.clear();
}

fn append_inserted_lines(out: u8[>..]&, buf: const Buffer&, first_row: i64, rows: i64, y: i64, skip_empty: bool) {
    var updates: CellUpdate[>..] = [];
    for row in first_row..(first_row + rows) {
        var x = buf.area.x as i64;
        while x < buf.area.right() {
            let current = buf.cell(x, row);
            if !current.skip_update() && (!skip_empty || current != Cell { .. }) {
                updates.push(buf.make_update(x, y + row - first_row, current));
            }
            let width = current.cell_width();
            x += if width > 0 { width } else { 1 };
        }
    }
    out.flush_updates(updates);
}

fn finish_insertion_with<Write, WriteCursor>(t: Terminal&) -> bool {
    if t.cursor_visible {
        t.output.move_to(t.cursor_position.x, t.cursor_position.y);
        t.output.show_cursor();
    } else {
        t.output.hide_cursor();
    }
    if t.testing { return true; }
    let wrote = if t.cursor_visible {
        WriteCursor(t.output, t.cursor_position.x, t.cursor_position.y)
    } else { Write(t.output) };
    if wrote != 1 {
        t.previous.valid = false;
        t.cursor_known = false;
        return false;
    }
    return true;
}

fn finish_insertion(t: Terminal&) -> bool {
    return finish_insertion_with(t, native_write, native_write_cursor);
}

// Insert styled rows above an inline viewport using terminal scrolling regions.
fn insert_before<F>(t: Terminal&, height: i64) -> bool {
    if !t.active || !t.is_inline() || height <= 0 { return true; }
    t.autoresize();
    if t.last_known_size.height == 0 || t.last_known_size.width == 0 { return true; }
    let height = if height > 65535 { 65535 } else { height };
    let width = t.last_known_size.width;
    var inserted = buffer(Rect { width: width, height: height as u16, .. });
    F(inserted);
    let screen_height = t.last_known_size.height as i64;
    t.output.clear();
    var consumed = 0;
    if t.current.area.height >= t.last_known_size.height {
        // Borrow the full screen for output, then restore the previous viewport contents.
        while consumed < height {
            let remaining = height - consumed;
            let rows = if remaining < screen_height { remaining } else { screen_height };
            t.output.append_inserted_lines(inserted, consumed, rows, 0, false);
            t.output.scroll_up(rows);
            consumed += rows;
        }
        if t.previous.valid && t.previous.area.height > 0 {
            let restore_rows = if t.previous.area.height < screen_height {
                t.previous.area.height as i64
            } else { screen_height };
            append_inserted_lines(t.output, t.previous, t.previous.area.y, restore_rows, 0, false);
        }
        return t.finish_insertion();
    }
    let free_below = screen_height - t.current.area.bottom();
    if free_below > 0 {
        let rows = if height < free_below { height } else { free_below };
        if t.current.area.height > 0 {
            t.output.scroll_region_down(t.current.area.y, t.current.area.bottom() + rows, rows);
            t.output.append_inserted_lines(inserted, consumed, rows, t.current.area.y, true);
        } else {
            t.output.append_inserted_lines(inserted, consumed, rows, t.current.area.y, false);
        }
        let new_area = Rect { y: t.current.area.y + rows as u16, width: t.current.area.width,
            height: t.current.area.height, .. };
        t.current.area = new_area;
        if t.previous.valid { t.previous.area = new_area; }
        if !t.clear_requested {
            t.old_viewport_area = new_area;
        } else {
            let shifted_old_y = if t.current.area.height > 0 {
                t.old_viewport_area.y as i64 + rows
            } else {
                t.old_viewport_area.y as i64
            };
            var next_old_y = if shifted_old_y > screen_height { screen_height } else { shifted_old_y };
            if next_old_y < new_area.y { next_old_y = new_area.y; }
            t.old_viewport_area.y = next_old_y as u16;
        }
        let next_cy = t.cursor_position.y as i64 + rows;
        let max_cy = screen_height - 1;
        t.cursor_position.y = (if next_cy > max_cy { max_cy } else { next_cy }) as u16;
        consumed += rows;
    }
    while consumed < height {
        let top = t.current.area.y as i64;
        if top <= 0 { break; }
        if top == 1 && screen_height >= 2 {
            while consumed < height {
                t.output.scroll_region_up(0, 2, 1);
                t.output.append_inserted_lines(inserted, consumed, 1, 0, false);
                consumed++;
            }
            if t.previous.valid && t.previous.area.height > 0 {
                append_inserted_lines(t.output, t.previous, t.previous.area.y, 1, 1, false);
            }
            break;
        }
        if top == 1 && screen_height == 1 {
            while consumed < height {
                t.output.scroll_up(1);
                t.output.append_inserted_lines(inserted, consumed, 1, 0, false);
                consumed++;
            }
            break;
        }
        let remaining = height - consumed;
        let rows = if remaining < top { remaining } else { top };
        t.output.scroll_region_up(0, top, rows);
        t.output.append_inserted_lines(inserted, consumed, rows, top - rows, true);
        consumed += rows;
    }
    return t.finish_insertion();
}

fn insert_before_lines(t: Terminal&, lines: const Line[:]) -> bool {
    t.insert_before(lines.len) { inserted =>
        for line, row in lines { inserted.set_line(0, row, line, inserted.area.width); }
    }
}
