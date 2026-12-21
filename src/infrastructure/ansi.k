// Encode terminal commands, styles and cell changes.
namespace ktui;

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
    match color {
        Reset => out.append(if background { ";49" } else { ";39" }),
        Black => out.append(if background { ";40" } else { ";30" }),
        Red => out.append(if background { ";41" } else { ";31" }),
        Green => out.append(if background { ";42" } else { ";32" }),
        Yellow => out.append(if background { ";43" } else { ";33" }),
        Blue => out.append(if background { ";44" } else { ";34" }),
        Magenta => out.append(if background { ";45" } else { ";35" }),
        Cyan => out.append(if background { ";46" } else { ";36" }),
        Gray => out.append(if background { ";47" } else { ";37" }),
        DarkGray => out.append(if background { ";100" } else { ";90" }),
        LightRed => out.append(if background { ";101" } else { ";91" }),
        LightGreen => out.append(if background { ";102" } else { ";92" }),
        LightYellow => out.append(if background { ";103" } else { ";93" }),
        LightBlue => out.append(if background { ";104" } else { ";94" }),
        LightMagenta => out.append(if background { ";105" } else { ";95" }),
        LightCyan => out.append(if background { ";106" } else { ";96" }),
        White => out.append(if background { ";107" } else { ";97" }),
        Rgb rgb => format(out, if background { ";48;2;" } else { ";38;2;" }, rgb.r, ";", rgb.g, ";", rgb.b),
        Indexed indexed => format(out, if background { ";48;5;" } else { ";38;5;" }, indexed.index),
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
    if modifiers & UNDER_CURLED != 0 { out.append(";4:3"); }
    if modifiers & DOUBLE_UNDERLINED != 0 { out.append(";4:2"); }
    if modifiers & UNDER_DOTTED != 0 { out.append(";4:4"); }
    if modifiers & UNDER_DASHED != 0 { out.append(";4:5"); }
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

struct AnsiState {
    has_position:  bool  = false,
    has_style:     bool  = false,
    cursor_x:      i64   = 0,
    last_y:        i64   = 0,
    current_style: Style = Style { .. },
}

fn begin_update(out: u8[>..]&, state: AnsiState&, x: i64, y: i64, style: Style) {
    if !state.has_position || y != state.last_y || x != state.cursor_x {
        out.move_to(x, y);
        state.has_position = true;
    }
    if !state.has_style || style != state.current_style {
        out.push_sgr(style);
        state.current_style = style;
        state.has_style = true;
    }
}

fn push_update(out: u8[>..]&, state: AnsiState&, update: CellUpdate) {
    if update.cell.skip_update() { return; }
    let x = update.x as i64;
    let y = update.y as i64;
    out.begin_update(state, x, y, update.cell.style);
    if update.cell.symbol.len == 0 { out.push(' '); } else { out.append(update.cell.symbol); }
    for chunk in update.tail { out.append(chunk.symbol); }
    let sym_w = update.cell.cell_width();
    // Terminals disagree on VS16 advance. Reposition the next write.
    if sym_w > 0 && !(sym_w > 1 && uncertain_advance(update.cell, update.tail)) {
        state.cursor_x = x + sym_w;
    } else {
        state.has_position = false;
    }
    state.last_y = y;
}

fn flush_updates(out: u8[>..]&, updates: const CellUpdate[:]) {
    var state = AnsiState { .. };
    for update in updates { out.push_update(state, update); }
    if state.has_style { out.append("\x1b[0m"); }
}

fn clear_region(out: u8[>..]&, kind: ClearType) {
    match kind {
        All => out.append("\x1b[2J"),
        AfterCursor => out.append("\x1b[J"),
        BeforeCursor => out.append("\x1b[1J"),
        CurrentLine => out.append("\x1b[2K"),
        UntilNewLine => out.append("\x1b[K"),
    }
}

fn begin_ansi(out: u8[>..]&, plan: FramePlan) {
    if plan.clear_requested {
        match plan.viewport {
            Fullscreen => out.clear_all(),
            Inline => {
                if plan.clear_current.height > 0 {
                    out.move_to(0, plan.clear_current.y);
                    out.append("\x1b[0m\x1b[J");
                }
            },
            Fixed => {
                out.clear_area(plan.clear_previous);
                out.clear_area(plan.clear_current);
            },
        }
    }
}

fn end_ansi(out: u8[>..]&, plan: FramePlan) {
    if plan.visible {
        out.move_to(plan.cursor.x, plan.cursor.y);
        if plan.change_visibility { out.show_cursor(); }
    } else if plan.change_visibility { out.hide_cursor(); }
}

fn encode_ansi(out: u8[>..]&, plan: FramePlan, updates: const CellUpdate[:]) {
    out.begin_ansi(plan);
    out.flush_updates(updates);
    out.end_ansi(plan);
}

fn encode_ansi_stream(out: u8[>..]&, plan: FramePlan, stream: CellStream&) -> bool {
    out.begin_ansi(plan);
    var state = AnsiState { .. };
    fn run(start: Position, cells: const Cell[:]) -> bool {
        out.begin_update(state, start.x, start.y, cells[0].style);
        var stage: u8[..256] = "";
        for i in cells.len {
            if stage.len == 256 {
                out.append(stage);
                stage.clear();
            }
            stage.push(cells[i].symbol[0]);
        }
        if stage.len > 0 { out.append(stage); }
        state.cursor_x = start.x + cells.len;
        state.last_y = start.y;
        return true;
    }
    let ok = stream.try_each_run(run) { update =>
        out.push_update(state, update);
        true
    };
    if !ok { return false; }
    if state.has_style { out.append("\x1b[0m"); }
    out.end_ansi(plan);
    return true;
}

fn encode_frame(t: Terminal&, updates: const CellUpdate[:]) {
    let plan = t.frame_plan();
    t.output.clear();
    t.output.encode_ansi(plan, updates);
}
