// Session operations on the in-memory backend.
namespace ktui;

fn begin_present<F>(b: TestBackend&, frame: F) -> bool {
    if !frame.area.is_empty() && frame.area.intersection(b.screen.area) != frame.area {
        return false;
    }
    render_clear(b.screen, frame.clear_previous);
    render_clear(b.screen, frame.clear_current);
    return true;
}

fn end_present<F>(b: TestBackend&, frame: F) -> bool {
    if frame.visible { b.set_cursor_position(frame.cursor); }
    // Ratatui hides on every cursorless submission, and coalesces shows.
    if !frame.visible { b.hide_cursor(); }
    else if frame.change_visibility { b.show_cursor(); }
    return b.flush();
}

fn present(b: TestBackend&, frame: BackendFrame) -> bool {
    return b.begin_present(frame) && b.draw_updates(frame.updates) && b.end_present(frame);
}

fn present_cells(b: TestBackend&, plan: FramePlan, stream: CellStream&) -> bool {
    if !b.begin_present(plan) { return false; }
    let ok = stream.try_each_update() { update =>
        let valid = b.screen.in_bounds(update.x, update.y) && update.cell.chunks == update.tail.len;
        if valid { b.screen.install_glyph(update.x, update.y, update.cell, update.tail); }
        valid
    };
    return ok && b.end_present(plan);
}

fn apply_cells_to(t: Terminal&, b: TestBackend&) -> bool {
    return t.apply_cells_to(b, present_cells);
}

fn try_draw_cells_to<F>(t: Terminal&, b: TestBackend&) -> bool {
    if !t.prepare_memory_frame(b, F) { return false; }
    return t.apply_cells_to(b);
}

fn draw_cells_to<F>(t: Terminal&, b: TestBackend&) -> bool {
    return t.try_draw_cells_to(b) { frame => F(frame); true };
}

fn apply_buffer_to(t: Terminal&, b: TestBackend&) -> bool {
    return t.apply_buffer_to(b, present);
}

fn test_backend_size(b: const TestBackend&) -> Size { b.size() }
fn terminal_for(t: Terminal&, b: TestBackend&, options: TerminalOptions = TerminalOptions { .. }) {
    match options.viewport {
        Inline _ => {
            let position = b.get_cursor_position();
            t.terminal_for_with_cursor(b, options, position);
        },
        _ => t.terminal_for_with_cursor(b, options, Position { .. }),
    }
}
fn try_draw_to<F>(t: Terminal&, b: TestBackend&) -> bool {
    if !t.prepare_memory_frame(b, F) { return false; }
    return t.apply_buffer_to(b);
}
fn prepare_memory_frame<F>(t: Terminal&, b: TestBackend&) -> bool {
    if !t.active { return false; }
    t.autoresize_to(b);
    var frame = t.get_frame();
    frame.cursor_visible = false;
    return F(frame);
}
fn draw_to<F>(t: Terminal&, b: TestBackend&) -> bool {
    return t.try_draw_to(b) { frame => F(frame); true };
}

fn reserve_inline(b: TestBackend&, position: Position, requested: i64, offset: i64) -> Rect {
    let area, lines, _ = inline_reservation(b.size(), position, requested, offset);
    b.append_lines(lines);
    return area;
}

fn terminal_for_with_cursor(t: Terminal&, b: TestBackend&, options: TerminalOptions, position: Position) {
    t.terminal_for(b, options, test_backend_size);
    match options.viewport {
        Inline inline => {
            let area = b.reserve_inline(position, inline.height, 0);
            t.current.area = area;
            t.previous.area = area;
            t.old_viewport_area = area;
            t.cursor_position = position;
        },
        _ => {},
    }
    // TestBackend starts with the same empty diff baseline as Ratatui.
    t.previous.valid = true;
}

fn autoresize_to(t: Terminal&, b: TestBackend&) {
    let screen = b.size();
    if !t.active || t.is_fixed() || screen == t.last_known_size { return; }
    match t.options.viewport {
        Inline inline => {
            let origin = t.current.area.y;
            let offset = if t.cursor_position.y > origin { t.cursor_position.y - origin } else { 0 };
            let pos = b.get_cursor_position();
            let area = b.reserve_inline(pos, inline.height, offset);
            t.last_known_size = screen;
            t.resize_viewport(area);
            // Explicit backend resize clears the new viewport immediately,
            // even when a taller screen leaves the inline area unchanged.
            if b.screen.in_bounds(0, area.y) {
                b.set_cursor_position(area.position());
                b.clear_region(ClearType.AfterCursor);
            }
            b.set_cursor_position(pos);
        },
        _ => {
            t.resize_for_screen(screen);
            b.clear();
        },
    }
    t.clear_requested = false;
    t.previous.valid = false;
}

// Explicit clear preserves the device cursor and the last completed frame.
fn clear_to(t: Terminal&, b: TestBackend&) -> bool {
    if !t.active || !t.testing { return false; }
    let area = t.current.area;
    if t.is_fullscreen() { b.clear(); }
    else if t.is_inline() {
        let top = if t.clear_requested && t.old_viewport_area.y < area.y { t.old_viewport_area.y } else { area.y };
        if top < b.screen.area.height {
            render_clear(b.screen, rect(0, top, b.screen.area.width, b.screen.area.height - top));
        }
    } else {
        if t.clear_requested { render_clear(b.screen, t.old_viewport_area); }
        render_clear(b.screen, area);
    }
    t.previous.valid = false;
    t.clear_requested = false;
    return true;
}

fn set_viewport_height_to(t: Terminal&, b: TestBackend&, height: i64) -> bool {
    if !t.active || !t.testing || height < 0 || height > 65535 { return false; }
    match t.options.viewport {
        Inline inline => { if inline.height == height { return true; } },
        _ => { return true; },
    }
    t.autoresize_to(b);
    if !t.clear_to(b) { return false; }
    let screen = b.size();
    let actual = if height > screen.height { screen.height as i64 } else { height };
    var y = t.current.area.y as i64;
    let overflow = y + actual - screen.height;
    if overflow > 0 && screen.height > 0 {
        t.cursor_position = Position { 0, screen.height - 1 };
        b.set_cursor_position(t.cursor_position);
        b.append_lines(overflow);
        y -= overflow;
    }
    t.options.viewport = inline_viewport(height);
    t.resize_viewport(rect(0, y, screen.width, actual));
    return t.clear_to(b);
}

fn insert_before_to<F>(t: Terminal&, b: TestBackend&, height: i64) -> bool {
    if !t.active || !t.testing || height < 0 || height > 65535 { return false; }
    if !t.is_inline() || height == 0 { return true; }
    t.autoresize_to(b);
    let screen = b.size();
    if screen.width == 0 || screen.height == 0 { return true; }
    if t.clear_requested && !t.clear_to(b) { return false; }
    let area = t.current.area;
    if area.bottom() > screen.height { return false; }
    var rows = buffer(rect(0, 0, screen.width, height));
    F(rows);
    rows.prepare_inserted_rows();
    if area.height == screen.height {
        // Inserting into a full-height viewport only changes scrollback.
        b.scrollback.append_history(rows, 0, height, height);
        return true;
    }
    let free = screen.height - area.bottom();
    let shift = if height < free { height } else { free as i64 };
    let top = area.y + shift;
    if shift > 0 {
        b.scroll_region_down(area.y, area.bottom() + shift, shift);
        t.current.area.y = top as u16;
        if t.previous.valid { t.previous.area.y = top as u16; }
        t.old_viewport_area = t.current.area;
    }
    // The prefix above the new viewport contains the last 'top' rows
    // of (old prefix ++ inserted lines). Append any excess in one batch.
    let excess = height - shift;
    let discard = if excess < area.y { excess } else { area.y as i64 };
    if discard > 0 { b.scroll_region_up(0, area.y, discard); }
    let skip = excess - discard;
    if skip > 0 { b.scrollback.append_history(rows, 0, skip, skip); }
    let start = area.y - discard;
    for i in skip..height { b.screen.copy_row(start + i - skip, rows, i); }
    b.screen.compact_tails();
    return true;
}
