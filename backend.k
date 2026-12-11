// ANSI backend: style serialization, cursor commands and incremental cell drawing.
namespace ktui;

extern fn native_size(width: i32&, height: i32&) -> i32 = "ktui_native_size";
extern fn native_enable_raw() -> i32 = "ktui_native_enable_raw";
extern fn native_disable_raw() -> i32 = "ktui_native_disable_raw";
extern fn native_is_tty() -> i32 = "ktui_native_is_tty";
extern fn native_write(bytes: const u8[:]) -> i32 = "ktui_native_write";
extern fn native_cursor_position(x: i32&, y: i32&) -> i32 = "ktui_native_cursor_position";

fn cursor_position() -> Position, bool {
    var x: i32 = 0;
    var y: i32 = 0;
    if native_cursor_position(x, y) != 1 || x < 0 || y < 0 || x > 65535 || y > 65535 {
        return Position { .. }, false;
    }
    return Position { x: x as u16, y: y as u16 }, true;
}

fn terminal_size() -> Size, bool {
    var width:  i32 = 0;
    var height: i32 = 0;
    if native_size(width, height) != 1 || width <= 0 || height <= 0 || width > 65535 || height > 65535 {
        return Size { .. }, false;
    }
    return Size { width: width as u16, height: height as u16 }, true;
}

fn move_to(out: u8[>..]&, x: i64, y: i64) {
    format(out, "\x1b[", y + 1, ";", x + 1, "H");
}
fn hide_cursor(out: u8[>..]&) { out.append("\x1b[?25l"); }
fn show_cursor(out: u8[>..]&) { out.append("\x1b[?25h"); }
fn clear_all(out: u8[>..]&) { out.append("\x1b[2J\x1b[H"); }
fn clear_area(out: u8[>..]&, target: Rect) {
    if target.is_empty() { return; }
    out.append("\x1b[0m");
    var blanks: u8[>..] = [];
    for i in target.width { blanks.push(' '); }
    for y in (target.y as i64)..(target.bottom() as i64) {
        out.move_to(target.x, y);
        out.append(blanks);
    }
}
fn enter_alternate_screen(out: u8[>..]&) { out.append("\x1b[?1049h"); }
fn leave_alternate_screen(out: u8[>..]&) { out.append("\x1b[?1049l"); }
fn enable_mouse(out: u8[>..]&) { out.append("\x1b[?1000h\x1b[?1002h\x1b[?1006h"); }
fn disable_mouse(out: u8[>..]&) { out.append("\x1b[?1006l\x1b[?1002l\x1b[?1000l"); }
fn enable_paste(out: u8[>..]&) { out.append("\x1b[?2004h"); }
fn disable_paste(out: u8[>..]&) { out.append("\x1b[?2004l"); }
fn enable_focus(out: u8[>..]&) { out.append("\x1b[?1004h"); }
fn disable_focus(out: u8[>..]&) { out.append("\x1b[?1004l"); }
fn save_cursor(out: u8[>..]&) { out.append("\x1b7"); }
fn restore_cursor(out: u8[>..]&) { out.append("\x1b8"); }
fn reset_scroll_region(out: u8[>..]&) { out.append("\x1b[r"); }
fn set_scroll_region(out: u8[>..]&, top: i64, bottom: i64) {
    format(out, "\x1b[", top + 1, ";", bottom, "r");
}
fn scroll_up(out: u8[>..]&, lines: i64) { format(out, "\x1b[", lines, "S"); }
fn scroll_down(out: u8[>..]&, lines: i64) { format(out, "\x1b[", lines, "T"); }

fn scroll_region_up(out: u8[>..]&, top: i64, bottom: i64, lines: i64) {
    if lines <= 0 || bottom <= top { return; }
    out.save_cursor();
    out.set_scroll_region(top, bottom);
    out.move_to(0, top);
    out.scroll_up(lines);
    out.reset_scroll_region();
    out.restore_cursor();
}
fn scroll_region_down(out: u8[>..]&, top: i64, bottom: i64, lines: i64) {
    if lines <= 0 || bottom <= top { return; }
    out.save_cursor();
    out.set_scroll_region(top, bottom);
    out.move_to(0, top);
    out.scroll_down(lines);
    out.reset_scroll_region();
    out.restore_cursor();
}

fn push_ansi_color(out: u8[>..]&, color: Color, background: bool) {
    let base = if background { 40 } else { 30 };
    let bright = if background { 100 } else { 90 };
    match color {
        Reset => format(out, ";", if background { 49 } else { 39 }),
        Black => format(out, ";", base),
        Red => format(out, ";", base + 1),
        Green => format(out, ";", base + 2),
        Yellow => format(out, ";", base + 3),
        Blue => format(out, ";", base + 4),
        Magenta => format(out, ";", base + 5),
        Cyan => format(out, ";", base + 6),
        Gray => format(out, ";", base + 7),
        DarkGray => format(out, ";", bright),
        LightRed => format(out, ";", bright + 1),
        LightGreen => format(out, ";", bright + 2),
        LightYellow => format(out, ";", bright + 3),
        LightBlue => format(out, ";", bright + 4),
        LightMagenta => format(out, ";", bright + 5),
        LightCyan => format(out, ";", bright + 6),
        White => format(out, ";", bright + 7),
        Rgb rgb => format(out, ";", if background { 48 } else { 38 }, ";2;", rgb.r, ";", rgb.g, ";", rgb.b),
        Indexed indexed => format(out, ";", if background { 48 } else { 38 }, ";5;", indexed.index),
    }
}

fn push_underline_ansi_color(out: u8[>..]&, color: Color) {
    match color {
        Reset => out.append(";59"),
        Black => out.append(";58;5;0"),
        Red => out.append(";58;5;1"),
        Green => out.append(";58;5;2"),
        Yellow => out.append(";58;5;3"),
        Blue => out.append(";58;5;4"),
        Magenta => out.append(";58;5;5"),
        Cyan => out.append(";58;5;6"),
        Gray => out.append(";58;5;7"),
        DarkGray => out.append(";58;5;8"),
        LightRed => out.append(";58;5;9"),
        LightGreen => out.append(";58;5;10"),
        LightYellow => out.append(";58;5;11"),
        LightBlue => out.append(";58;5;12"),
        LightMagenta => out.append(";58;5;13"),
        LightCyan => out.append(";58;5;14"),
        White => out.append(";58;5;15"),
        Rgb rgb => format(out, ";58;2;", rgb.r, ";", rgb.g, ";", rgb.b),
        Indexed indexed => format(out, ";58;5;", indexed.index),
    }
}

fn push_sgr(out: u8[>..]&, style: Style) {
    out.append("\x1b[0");
    let modifiers = style.effective_modifiers();
    if modifiers & BOLD != 0 { out.append(";1"); }
    if modifiers & DIM != 0 { out.append(";2"); }
    if modifiers & ITALIC != 0 { out.append(";3"); }
    if modifiers & UNDERLINED != 0 { out.append(";4"); }
    if modifiers & SLOW_BLINK != 0 { out.append(";5"); }
    if modifiers & RAPID_BLINK != 0 { out.append(";6"); }
    if modifiers & REVERSED != 0 { out.append(";7"); }
    if modifiers & HIDDEN != 0 { out.append(";8"); }
    if modifiers & CROSSED_OUT != 0 { out.append(";9"); }
    if style.fg != Color.Reset { out.push_ansi_color(style.fg, false); }
    if style.bg != Color.Reset { out.push_ansi_color(style.bg, true); }
    if style.underline_color != Color.Reset { out.push_underline_ansi_color(style.underline_color); }
    out.push('m');
}

fn flush_updates(out: u8[>..]&, updates: const CellUpdate[:]) {
    var has_position = false;
    var has_style = false;
    var cursor_x = 0;
    var last_y = 0;
    var current_style = Style { .. };
    for update in updates {
        if update.cell.skip { continue; }
        let x = update.x as i64;
        let y = update.y as i64;
        if !has_position || y != last_y || x != cursor_x {
            out.move_to(x, y);
            has_position = true;
        }
        if !has_style || update.cell.style != current_style {
            out.push_sgr(update.cell.style);
            current_style = update.cell.style;
            has_style = true;
        }
        if update.cell.symbol.len == 0 { out.push(' '); } else { out.append(update.cell.symbol); }
        let sym_w = if update.cell.symbol.len == 0 { 1 } else { string_width(update.cell.symbol) };
        if sym_w > 0 {
            cursor_x = x + sym_w;
        } else {
            has_position = false;
        }
        last_y = y;
    }
    if has_style { out.append("\x1b[0m"); }
}
