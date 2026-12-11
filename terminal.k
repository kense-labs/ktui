// Terminal owns two buffers. Viewports can be fullscreen, inline or fixed.
namespace ktui;

struct Frame {
    buffer:          Buffer&,
    cursor_position: Position = Position { .. },
    cursor_visible:  bool     = false,
}

enum Viewport {
    Fullscreen,
    Inline { height: u16 },
    Fixed { area: Rect },
}
struct TerminalOptions { viewport: Viewport = Viewport.Fullscreen }

root struct Terminal {
    current:           Buffer          = Buffer { .. },
    previous:          Buffer          = Buffer { .. },
    output:            u8[>..]         = [],
    cursor_position:   Position        = Position { .. },
    cursor_visible:    bool            = false,
    options:           TerminalOptions = TerminalOptions { .. },
    mouse_capture:     bool            = false,
    paste_capture:     bool            = false,
    focus_capture:     bool            = false,
    testing:           bool            = false,
    active:            bool            = false,
    frame_count:       u64             = 0,
    clear_requested:   bool            = false,
    old_viewport_area: Rect            = Rect { .. },
    last_known_size:   Size            = Size { .. },
}

fn fullscreen_options() -> TerminalOptions { TerminalOptions { .. } }
fn inline_options(height: i64) -> TerminalOptions {
    assert(height >= 0 && height <= 65535);
    return TerminalOptions { viewport: Viewport.Inline { height: height as u16 } };
}
fn fixed_options(area: Rect) -> TerminalOptions {
    return TerminalOptions { viewport: Viewport.Fixed { area: area } };
}
fn fullscreen() -> Viewport { Viewport.Fullscreen }
fn inline_viewport(height: i64) -> Viewport { Viewport.Inline { height: height as u16 } }
fn fixed_viewport(area: Rect) -> Viewport { Viewport.Fixed { area: area } }

fn area(frame: Frame&) -> Rect { frame.buffer.area }
fn size(frame: Frame&) -> Size { frame.buffer.area.size() }
fn set_cursor_position(frame: Frame&, position: Position) {
    frame.cursor_position = position;
    frame.cursor_visible = true;
}
fn hide_frame_cursor(frame: Frame&) { frame.cursor_visible = false; }

fn is_inline(t: const Terminal&) -> bool {
    match t.options.viewport {
        Inline => true,
        _ => false,
    }
}
fn is_fixed(t: const Terminal&) -> bool {
    match t.options.viewport {
        Fixed => true,
        _ => false,
    }
}
fn is_fullscreen(t: const Terminal&) -> bool { !t.is_inline() && !t.is_fixed() }
fn viewport(t: const Terminal&) -> Viewport { t.options.viewport }
fn viewport_area(t: const Terminal&) -> Rect { t.current.area }

fn reset_buffers(t: Terminal&, target: Rect) {
    t.current.resize(target);
    t.previous.resize(target);
    t.current.reset();
    t.previous.reset();
    t.cursor_position = target.position();
    t.cursor_visible = false;
    t.clear_requested = false;
    t.old_viewport_area = target;
}

fn test_viewport_area(options: TerminalOptions, width: i64, height: i64) -> Rect {
    match options.viewport {
        Fullscreen => Rect { width: width as u16, height: height as u16, .. },
        Inline inline => Rect { width: width as u16,
            height: (if inline.height < height { inline.height } else { height as u16 }), .. },
        Fixed fixed => fixed.area,
    }
}

fn terminal(t: Terminal&, width: i64, height: i64) {
    t.terminal_with_options(width, height, fullscreen_options());
}

fn terminal_with_options(t: Terminal&, width: i64, height: i64, options: TerminalOptions) {
    assert(width >= 0 && height >= 0 && width <= 65535 && height <= 65535);
    t.options = options;
    t.reset_buffers(test_viewport_area(options, width, height));
    t.last_known_size = Size { width: width as u16, height: height as u16 };
    t.testing = true;
    t.active = true;
}

fn init(t: Terminal&) -> bool { t.init_with_options(fullscreen_options()) }

fn init_with_options(t: Terminal&, options: TerminalOptions) -> bool {
    if t.active { return false; }
    let screen, ok = terminal_size();
    if !ok { return false; }
    if native_enable_raw() != 1 { return false; }
    t.options = options;
    var target = Rect { .. };
    var reserve_lines = 0;
    match options.viewport {
        Fullscreen => { target = Rect { width: screen.width, height: screen.height, .. }; },
        Inline inline => {
            let cursor, found = cursor_position();
            if !found {
                native_disable_raw();
                return false;
            }
            let viewport_height = if inline.height < screen.height { inline.height } else { screen.height };
            var origin_y = cursor.y as i64;
            if cursor.x > 0 { origin_y++; }
            if origin_y + viewport_height > screen.height {
                reserve_lines = origin_y + viewport_height - screen.height;
                origin_y = screen.height - viewport_height;
            }
            target = Rect { y: origin_y as u16, width: screen.width, height: viewport_height, .. };
        },
        Fixed fixed => { target = fixed.area; },
    }
    t.reset_buffers(target);
    t.last_known_size = screen;
    t.testing = false;
    t.active = true;
    t.mouse_capture = true;
    t.paste_capture = true;
    t.focus_capture = true;
    t.output.clear();
    if t.is_fullscreen() {
        t.output.enter_alternate_screen();
        t.output.clear_all();
    } else if reserve_lines > 0 {
        t.output.move_to(0, screen.height as i64 - 1);
        for i in reserve_lines { t.output.push('\n'); }
    }
    t.output.enable_mouse();
    t.output.enable_paste();
    t.output.enable_focus();
    t.output.hide_cursor();
    if native_write(t.output) != 1 {
        t.restore();
        return false;
    }
    return true;
}

fn restore(t: Terminal&) {
    if !t.active { return; }
    if t.testing {
        t.active = false;
        return;
    }
    t.output.clear();
    t.output.disable_focus();
    t.output.disable_paste();
    t.output.disable_mouse();
    t.output.append("\x1b[0m");
    t.output.show_cursor();
    if t.is_fullscreen() {
        t.output.leave_alternate_screen();
    } else if t.is_inline() && t.current.area.height > 0 {
        t.output.move_to(0, t.current.area.bottom() - 1);
        t.output.push('\n');
    }
    native_write(t.output);
    native_disable_raw();
    t.active = false;
}

fn resize_viewport(t: Terminal&, new_area: Rect) {
    if t.current.area == new_area { return; }
    t.old_viewport_area = if t.clear_requested { t.old_viewport_area.union(t.current.area) } else { t.current.area };
    t.current.resize(new_area);
    t.previous.resize(new_area);
    t.previous.reset();
    t.output.clear();
    t.clear_requested = true;
    if !new_area.is_empty() {
        if t.cursor_position.x < new_area.x { t.cursor_position.x = new_area.x; }
        if t.cursor_position.x >= new_area.right() { t.cursor_position.x = new_area.right() - 1; }
        if t.cursor_position.y < new_area.y { t.cursor_position.y = new_area.y; }
        if t.cursor_position.y >= new_area.bottom() { t.cursor_position.y = new_area.bottom() - 1; }
    }
}

fn resize_for_screen(t: Terminal&, screen: Size) {
    t.last_known_size = screen;
    if t.is_fullscreen() {
        t.resize_viewport(Rect { width: screen.width, height: screen.height, .. });
        return;
    }
    match t.options.viewport {
        Inline inline => {
            let height = if inline.height < screen.height { inline.height } else { screen.height };
            let requested_bottom = t.current.area.y as i64 + height;
            let y = if requested_bottom > screen.height { screen.height - height } else { t.current.area.y };
            t.resize_viewport(Rect { y: y, width: screen.width, height: height, .. });
        },
        _ => {},
    }
}

fn resize_terminal(t: Terminal&, new_size: Size) {
    if t.is_fullscreen() {
        t.last_known_size = new_size;
    } else if t.is_inline() {
        let cur_y: i64 = t.current.area.y;
        let min_height = cur_y + new_size.height;
        let next_height = if min_height > t.last_known_size.height {
            (if min_height > 65535 { 65535 } else { min_height }) as u16
        } else {
            t.last_known_size.height
        };
        t.last_known_size = Size { width: new_size.width, height: next_height };
    }
    t.resize_viewport(Rect { x: t.current.area.x, y: t.current.area.y, width: new_size.width, height: new_size.height });
}

fn autoresize(t: Terminal&) {
    if t.testing || t.is_fixed() { return; }
    let screen, ok = terminal_size();
    if !ok { return; }
    t.resize_for_screen(screen);
}

fn set_mouse_capture(t: Terminal&, enabled: bool) -> bool {
    if t.mouse_capture == enabled { return true; }
    t.mouse_capture = enabled;
    t.output.clear();
    if enabled { t.output.enable_mouse(); } else { t.output.disable_mouse(); }
    if t.testing { return true; }
    return native_write(t.output) == 1;
}
fn set_paste_capture(t: Terminal&, enabled: bool) -> bool {
    if t.paste_capture == enabled { return true; }
    t.paste_capture = enabled;
    t.output.clear();
    if enabled { t.output.enable_paste(); } else { t.output.disable_paste(); }
    if t.testing { return true; }
    return native_write(t.output) == 1;
}
fn set_focus_capture(t: Terminal&, enabled: bool) -> bool {
    if t.focus_capture == enabled { return true; }
    t.focus_capture = enabled;
    t.output.clear();
    if enabled { t.output.enable_focus(); } else { t.output.disable_focus(); }
    if t.testing { return true; }
    return native_write(t.output) == 1;
}
fn show_terminal_cursor(t: Terminal&) -> bool {
    t.cursor_visible = true;
    t.output.clear();
    t.output.show_cursor();
    if t.testing { return true; }
    return native_write(t.output) == 1;
}
fn hide_terminal_cursor(t: Terminal&) -> bool {
    t.cursor_visible = false;
    t.output.clear();
    t.output.hide_cursor();
    if t.testing { return true; }
    return native_write(t.output) == 1;
}
fn set_terminal_cursor_position(t: Terminal&, position: Position) -> bool {
    t.cursor_position = position;
    t.cursor_visible = true;
    t.output.clear();
    t.output.move_to(position.x, position.y);
    t.output.show_cursor();
    if t.testing { return true; }
    return native_write(t.output) == 1;
}

fn clear(t: Terminal&) -> bool {
    t.current.reset();
    t.previous.reset();
    t.previous.valid = false;
    t.output.clear();
    if t.is_fullscreen() {
        t.output.clear_all();
    } else if t.is_inline() {
        let clear_y = if t.clear_requested && t.old_viewport_area.y < t.current.area.y {
            t.old_viewport_area.y
        } else {
            t.current.area.y
        };
        if t.last_known_size.height > 0 && clear_y < t.last_known_size.height {
            t.output.move_to(0, clear_y);
            t.output.append("\x1b[0m\x1b[J");
        }
    } else {
        let bounds = Rect { width: t.last_known_size.width, height: t.last_known_size.height, .. };
        if t.clear_requested { t.output.clear_area(t.old_viewport_area.intersection(bounds)); }
        t.output.clear_area(t.current.area.intersection(bounds));
    }
    t.clear_requested = false;
    if t.testing { return true; }
    return native_write(t.output) == 1;
}

fn get_frame(t: Terminal&) -> Frame {
    t.current.reset();
    let frame = Frame { buffer: t.current, cursor_position: t.cursor_position, cursor_visible: t.cursor_visible };
    return frame;
}

fn flush(t: Terminal&) -> bool {
    if !t.active { return false; }
    let updates = t.previous.diff(t.current);
    t.output.clear();
    if t.clear_requested {
        if t.is_fullscreen() {
            t.output.clear_all();
        } else if t.is_inline() {
            let min_y = if t.old_viewport_area.y < t.current.area.y {
                t.old_viewport_area.y as i64
            } else {
                t.current.area.y as i64
            };
            if t.last_known_size.height > 0 && min_y < t.last_known_size.height {
                t.output.move_to(0, min_y);
                t.output.append("\x1b[0m\x1b[J");
            }
        } else {
            let bounds = Rect { width: t.last_known_size.width, height: t.last_known_size.height, .. };
            t.output.clear_area(t.old_viewport_area.intersection(bounds));
            t.output.clear_area(t.current.area.intersection(bounds));
        }
        t.clear_requested = false;
    }
    t.output.flush_updates(updates);
    if t.cursor_visible {
        t.output.move_to(t.cursor_position.x, t.cursor_position.y);
        t.output.show_cursor();
    } else {
        t.output.hide_cursor();
    }
    if t.testing { return true; }
    return native_write(t.output) == 1;
}

fn swap_buffers(t: Terminal&) {
    t.previous.copy_buffer(t.current);
    t.frame_count++;
}

fn draw<F>(t: Terminal&) -> bool {
    if !t.active { return false; }
    t.autoresize();
    var frame = t.get_frame();
    F(frame);
    t.cursor_position = frame.cursor_position;
    t.cursor_visible = frame.cursor_visible;
    let result = t.flush();
    if result { t.swap_buffers(); }
    return result;
}

fn append_inserted_lines(out: u8[>..]&, buf: const Buffer&, first_row: i64, rows: i64, y: i64, skip_empty: bool) {
    var updates: CellUpdate[>..] = [];
    for row in first_row..(first_row + rows) {
        for x in (buf.area.x as i64)..(buf.area.right() as i64) {
            let current = buf.cell(x, row);
            if current.skip || (skip_empty && current == Cell { .. }) { continue; }
            updates.push(CellUpdate { x: x as u16, y: (y + row - first_row) as u16, cell: current });
        }
    }
    out.flush_updates(updates);
}

fn finish_insertion(t: Terminal&) -> bool {
    if t.cursor_visible {
        t.output.move_to(t.cursor_position.x, t.cursor_position.y);
        t.output.show_cursor();
    } else {
        t.output.hide_cursor();
    }
    if t.testing { return true; }
    return native_write(t.output) == 1;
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
        t.previous.area = new_area;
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

fn output_bytes(t: const Terminal&) -> const u8[:] { t.output[..] }

fn consume_output(t: Terminal&) -> u8[>..] {
    var out: u8[>..] = [];
    out.append(t.output);
    t.output.clear();
    return out;
}
