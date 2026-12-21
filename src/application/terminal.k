// Session state, viewport changes and committed frame history.
namespace ktui;

// State to restore when a nested terminal exits.
struct InputCapture {
    alternate: bool     = false,
    visible:   bool     = false,
    cursor:    Position = Position { .. },
    managed:   bool     = false,
    mouse:     bool     = true,
    motion:    bool     = true,
    focus:     bool     = true,
    paste:     bool     = true,
}

root struct Terminal {
    previous_capture:  InputCapture    = InputCapture { .. },
    current:           Buffer          = Buffer { .. },
    previous:          Buffer          = Buffer { .. },
    output:            u8[>..]         = [],
    cursor_position:   Position        = Position { .. },
    cursor_visible:    bool            = false,
    options:           TerminalOptions = TerminalOptions { .. },
    mouse_motion:      bool            = false,
    mouse_capture:     bool            = false,
    paste_capture:     bool            = false,
    extended_keyboard: bool            = false,
    focus_capture:     bool            = false,
    testing:           bool            = false,
    active:            bool            = false,
    cursor_known:      bool            = false,
    last_visible:      bool            = false,
    pending_position:  Position        = Position { .. },
    pending_visible:   bool            = false,
    completed_area:    Rect            = Rect { .. },
    frame_count:       u64             = 0,
    clear_requested:   bool            = false,
    old_viewport_area: Rect            = Rect { .. },
    last_known_size:   Size            = Size { .. },
}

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
    t.frame_count = 0;
    t.cursor_known = false;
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

fn reset_capture(t: Terminal&) {
    t.mouse_motion = false;
    t.mouse_capture = false;
    t.focus_capture = false;
    t.paste_capture = false;
    t.extended_keyboard = false;
}

fn terminal(t: Terminal&, width: i64, height: i64) {
    t.terminal_with_options(width, height, fullscreen_options());
}

fn terminal_with_options(t: Terminal&, width: i64, height: i64, options: TerminalOptions) {
    assert(width >= 0 && height >= 0 && width <= 65535 && height <= 65535);
    t.options = options;
    t.reset_buffers(test_viewport_area(options, width, height));
    t.last_known_size = Size { width: width as u16, height: height as u16 };
    t.reset_capture();
    t.testing = true;
    t.active = true;
}

fn resize_viewport(t: Terminal&, new_area: Rect) {
    if t.current.area == new_area { return; }
    t.old_viewport_area = if t.clear_requested { t.old_viewport_area.union(t.current.area) } else { t.current.area };
    t.current.resize(new_area);
    // A resize invalidates the delta baseline, but the last committed
    // contents remain available if the next render or submission fails.
    t.previous.valid = false;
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

fn get_frame(t: Terminal&) -> Frame {
    t.current.reset();
    t.pending_position = t.cursor_position;
    t.pending_visible = t.cursor_visible;
    let frame = Frame { count: t.frame_count, buffer: t.current,
        cursor_position: t.pending_position, cursor_visible: t.pending_visible };
    return frame;
}

fn swap_buffers(t: Terminal&) {
    t.previous.copy_buffer(t.current);
    t.complete_frame();
}

fn complete_frame(t: Terminal&) {
    t.completed_area = if t.is_fixed() { t.current.area } else {
        rect(0, 0, t.last_known_size.width, t.last_known_size.height)
    };
    t.frame_count++;
}

fn completed_frame(t: const Terminal&) -> CompletedFrame {
    assert(t.frame_count > 0);
    let frame = CompletedFrame { buffer: t.previous, area: t.completed_area, count: t.frame_count - 1 };
    return frame;
}

fn output_bytes(t: const Terminal&) -> const u8[:] { t.output[..] }

fn consume_output(t: Terminal&) -> u8[>..] {
    var out: u8[>..] = [];
    out.append(t.output);
    t.output.clear();
    return out;
}
