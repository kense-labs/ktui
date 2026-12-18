import ktui from "..";

fn test_ansi_diff() {
    var previous = ktui::buffer(ktui::rect(0, 0, 2, 1));
    var current = ktui::buffer(ktui::rect(0, 0, 2, 1));
    current.set_string(0, 0, "A", ktui::styled(ktui::Color.Green).bold());
    let updates = previous.diff(current);
    assert(updates.len == 1);
    var out: u8[>..] = [];
    ktui::flush_updates(out, updates);
    assert(out == "\x1b[1;1H\x1b[0;1;32mA\x1b[0m");

    out.clear();
    ktui::push_sgr(out, ktui::Style {
        fg: ktui::Color.Rgb { r: 1, g: 2, b: 3 }, bg: ktui::Color.Indexed { index: 42 }, ..
    });
    assert(out == "\x1b[0;38;2;1;2;3;48;5;42m");

    out.clear();
    ktui::push_sgr(out, ktui::Style { underline_color: ktui::Color.Red, .. });
    assert(out == "\x1b[0;58;5;1m");

    out.clear();
    ktui::push_sgr(out, ktui::style().remove_modifier(ktui::UNDERLINED).underline(ktui::Color.Red));
    assert(out == "\x1b[0;4;58;5;1m");

    var wide_prev = ktui::buffer(ktui::rect(0, 0, 3, 1));
    var wide_cur = ktui::buffer(ktui::rect(0, 0, 3, 1));
    wide_cur.set_string(0, 0, "界a", ktui::style());
    out.clear();
    ktui::flush_updates(out, wide_prev.diff(wide_cur));
    assert(out == "\x1b[1;1H\x1b[0m界a\x1b[0m");

    let non_skip_updates = [
        ktui::CellUpdate { x: 0, y: 0, cell: ktui::Cell { symbol: "界", .. }, .. },
        ktui::CellUpdate { x: 1, y: 0, cell: ktui::Cell { symbol: "x", .. }, .. },
    ];
    out.clear();
    ktui::flush_updates(out, non_skip_updates);
    assert(out == "\x1b[1;1H\x1b[0m界\x1b[1;2Hx\x1b[0m");

    previous.copy_buffer(current);
    assert(previous.diff(current).len == 0);
}

fn test_events() {
    let enter = ktui::key(ktui::KeyCode.Enter);
    assert(ktui::is_key(enter, ktui::KeyCode.Enter));
    let q = ktui::char_key('q', ktui::CONTROL);
    match q {
        Key key_event => {
            assert(ktui::is_char(key_event.key.code, 'q'));
            assert(key_event.key.modifiers == ktui::CONTROL);
        },
        _ => assert(false),
    }
    assert(ktui::is_char(ktui::key_code_from_native(24, 0x754C), 0x754C));
    assert(ktui::mouse_button_from_native(2) == ktui::MouseButton.Middle);
}

fn test_resize_and_fill() {
    var terminal = ktui::Terminal { .. };
    ktui::terminal(terminal, 4, 1);
    defer ktui::restore(terminal);
    assert(terminal.draw() { frame => frame.render_widget("a"); });
    ktui::resize_terminal(terminal, ktui::Size { width: 5, height: 1 });
    assert(terminal.clear_requested);
    assert(terminal.draw() { frame => frame.render_widget("b"); });
    assert(terminal.output[..4] == "\x1b[2J");
    assert(terminal.current.render_to_string() == "b    ");

    var fill_buf = ktui::buffer(ktui::rect(0, 0, 3, 1));
    ktui::render_fill(fill_buf, fill_buf.area, ktui::Fill { symbol: ".", .. });
    assert(fill_buf.render_to_string() == "...");

    var wide_fill4 = ktui::buffer(ktui::rect(0, 0, 4, 1));
    wide_fill4.set_string(0, 0, "abcd", ktui::style());
    ktui::render_fill(wide_fill4, wide_fill4.area, ktui::Fill { symbol: "界", .. });
    assert(wide_fill4.render_to_string() == "界界");

    var wide_fill5 = ktui::buffer(ktui::rect(0, 0, 5, 1));
    wide_fill5.set_string(0, 0, "abcde", ktui::style());
    ktui::render_fill(wide_fill5, wide_fill5.area, ktui::Fill { symbol: "界", .. });
    assert(wide_fill5.render_to_string() == "界界 ");
}

fn test_viewports() {
    var fixed = ktui::Terminal { .. };
    ktui::terminal_with_options(fixed, 80, 24, ktui::fixed_options(ktui::rect(3, 4, 5, 2)));
    defer ktui::restore(fixed);
    assert(fixed.is_fixed());
    assert(fixed.viewport_area() == ktui::rect(3, 4, 5, 2));
    assert(fixed.draw() { frame => frame.render_widget("x"); });
    assert(fixed.output[..6] == "\x1b[5;4H");

    var inline = ktui::Terminal { .. };
    ktui::terminal_with_options(inline, 80, 24, ktui::inline_options(3));
    defer ktui::restore(inline);
    assert(inline.is_inline());
    assert(inline.viewport_area() == ktui::rect(0, 0, 80, 3));
    ktui::resize_terminal(inline, ktui::Size { width: 60, height: 2 });
    assert(inline.viewport_area() == ktui::rect(0, 0, 60, 2));
    assert(inline.clear_requested);
}

fn test_insert_before() {
    var inline = ktui::Terminal { .. };
    ktui::terminal_with_options(inline, 10, 8, ktui::inline_options(2));
    defer ktui::restore(inline);
    assert(inline.draw() { frame => frame.render_widget("ui"); });
    assert(inline.insert_before(2) { inserted =>
        inserted.set_string(0, 0, "first", ktui::style());
        inserted.set_string(0, 1, "界", ktui::style());
    });
    assert(inline.viewport_area() == ktui::rect(0, 2, 10, 2));
    assert(ktui::contains_bytes(inline.output, "\x1b[1;4r"));
    assert(ktui::contains_bytes(inline.output, "first"));
    assert(inline.draw() { frame => frame.render_widget("ui"); });
    assert(inline.output.len == 0);

    var fullscreen = ktui::Terminal { .. };
    ktui::terminal_with_options(fullscreen, 10, 8, ktui::fullscreen_options());
    defer ktui::restore(fullscreen);
    assert(fullscreen.insert_before(1) { inserted => assert(false); });
    assert(fullscreen.output.len == 0);

    var full_inline = ktui::Terminal { .. };
    ktui::terminal_with_options(full_inline, 10, 2, ktui::inline_options(2));
    defer ktui::restore(full_inline);
    assert(full_inline.draw() { frame => frame.render_widget(ktui::paragraph("top\nbottom")); });
    assert(full_inline.insert_before_lines([ktui::raw_line("log")]));
    assert(full_inline.viewport_area() == ktui::rect(0, 0, 10, 2));
    assert(ktui::contains_bytes(full_inline.output, "log"));
    assert(ktui::contains_bytes(full_inline.output, "top"));
    assert(full_inline.draw() { frame => frame.render_widget(ktui::paragraph("top\nbottom")); });
    assert(full_inline.output.len == 0);

    // Fullscreen inline never emits invalid \x1b[1;1r, and restores all viewport rows.
    assert(full_inline.insert_before_lines([ktui::raw_line("log2")]));
    assert(!ktui::contains_bytes(full_inline.output, "\x1b[1;1r"));
    assert(ktui::contains_bytes(full_inline.output, "top"));
    assert(ktui::contains_bytes(full_inline.output, "bottom"));

    // Inline(0) insert_before writes directly without invalid scroll regions.
    var zero_inline = ktui::Terminal { .. };
    ktui::terminal_with_options(zero_inline, 8, 5, ktui::inline_options(0));
    defer ktui::restore(zero_inline);
    assert(zero_inline.insert_before_lines([ktui::raw_line("zero")]));
    assert(zero_inline.viewport_area() == ktui::rect(0, 1, 8, 0));
    assert(ktui::contains_bytes(zero_inline.output, "zero"));
    assert(!ktui::contains_bytes(zero_inline.output, "T"));

    // Inline top == 1 avoids invalid \x1b[1;1r and preserves top viewport row.
    var top1 = ktui::Terminal { .. };
    ktui::terminal_with_options(top1, 8, 3, ktui::inline_options(2));
    defer ktui::restore(top1);
    assert(top1.draw() { frame => frame.render_widget(ktui::paragraph("rowA\nrowB")); });
    assert(top1.insert_before_lines([ktui::raw_line("a"), ktui::raw_line("b"), ktui::raw_line("c")]));
    assert(!ktui::contains_bytes(top1.output, "\x1b[1;1r"));
    assert(ktui::contains_bytes(top1.output, "\x1b[1;2r"));
    assert(ktui::contains_bytes(top1.output, "rowA"));

    // Cursor y shifts down when inline viewport shifts down, and resize emits \x1b[J and updates width.
    var shift_cur = ktui::Terminal { .. };
    ktui::terminal_with_options(shift_cur, 10, 6, ktui::inline_options(2));
    defer ktui::restore(shift_cur);
    assert(shift_cur.draw() { frame =>
        frame.render_widget("ui");
        frame.set_cursor_position(ktui::Position { x: 1, y: 0 });
    });
    assert(shift_cur.insert_before_lines([ktui::raw_line("x")]));
    assert(shift_cur.cursor_position.y == 1);
    shift_cur.resize_for_screen(ktui::Size { width: 6, height: 4 });
    assert(shift_cur.draw() { frame => frame.render_widget("new"); });
    assert(ktui::contains_bytes(shift_cur.output, "\x1b[J"));
    assert(shift_cur.insert_before_lines([ktui::raw_line("123456789")]));
    assert(!ktui::contains_bytes(shift_cur.output, "789"));

    // Inline clear() emits \x1b[0m\x1b[J instead of fullscreen \x1b[2J.
    assert(shift_cur.clear());
    assert(ktui::contains_bytes(shift_cur.output, "\x1b[0m\x1b[J"));
    assert(!ktui::contains_bytes(shift_cur.output, "\x1b[2J"));

    // Inline(0) on 1-row screen inserts multiple lines without invalid \x1b[1;1r.
    var one_row_zero = ktui::Terminal { .. };
    ktui::terminal_with_options(one_row_zero, 8, 1, ktui::inline_options(0));
    defer ktui::restore(one_row_zero);
    assert(one_row_zero.insert_before_lines([ktui::raw_line("a"), ktui::raw_line("b")]));
    assert(ktui::contains_bytes(one_row_zero.output, "a"));
    assert(ktui::contains_bytes(one_row_zero.output, "b"));
    assert(!ktui::contains_bytes(one_row_zero.output, "\x1b[1;1r"));

    // Inline clear() respects pending old_viewport_area.y when resize moved viewport downward.
    var clr_move = ktui::Terminal { .. };
    ktui::terminal_with_options(clr_move, 10, 6, ktui::inline_options(2));
    defer ktui::restore(clr_move);
    assert(clr_move.insert_before_lines([ktui::raw_line("0")]));
    clr_move.resize_viewport(ktui::rect(0, 3, 10, 2));
    assert(clr_move.clear());
    assert(ktui::contains_bytes(clr_move.output, "\x1b[2;1H\x1b[0m\x1b[J"));

    // Resize followed by insert_before_lines preserves inserted rows on next draw(); cursor clamps on shrink.
    var res_ins = ktui::Terminal { .. };
    ktui::terminal_with_options(res_ins, 10, 6, ktui::inline_options(2));
    defer ktui::restore(res_ins);
    assert(res_ins.draw() { frame => frame.render_widget("ui"); });
    res_ins.resize_for_screen(ktui::Size { width: 8, height: 6 });
    assert(res_ins.insert_before_lines([ktui::raw_line("log")]));
    assert(res_ins.draw() { frame => frame.render_widget("ui"); });
    assert(ktui::contains_bytes(res_ins.output, "\x1b[2;1H\x1b[0m\x1b[J"));
    assert(!ktui::contains_bytes(res_ins.output, "\x1b[1;1H\x1b[0m\x1b[J"));

    var cur_clamp = ktui::Terminal { .. };
    ktui::terminal_with_options(cur_clamp, 10, 6, ktui::inline_options(6));
    defer ktui::restore(cur_clamp);
    cur_clamp.cursor_position = ktui::Position { x: 5, y: 5 };
    cur_clamp.resize_for_screen(ktui::Size { width: 4, height: 3 });
    assert(cur_clamp.cursor_position.x < 4 && cur_clamp.cursor_position.y < 3);
}

fn test_terminal_controls() {
    var terminal = ktui::Terminal { .. };
    assert(!terminal.set_mouse_capture(true) && !terminal.set_mouse_motion(true));
    assert(!terminal.set_paste_capture(true) && !terminal.set_focus_capture(true));
    assert(terminal.output.len == 0);
    terminal.terminal(4, 2);
    assert(terminal.set_mouse_motion(true) && terminal.set_focus_capture(true));
    assert(terminal.set_paste_capture(true));
    terminal.restore();
    assert(!terminal.mouse_capture && !terminal.mouse_motion);
    assert(!terminal.focus_capture && !terminal.paste_capture);
    assert(!terminal.set_focus_capture(true) && !terminal.set_mouse_motion(true));
    ktui::terminal(terminal, 5, 2);
    defer ktui::restore(terminal);
    assert(terminal.set_mouse_capture(true));
    terminal.consume_output();
    assert(terminal.set_mouse_capture(false));
    assert(terminal.output == "\x1b[?1006l\x1b[?1002l\x1b[?1000l");
    assert(terminal.set_mouse_motion(true));
    assert(terminal.mouse_capture && terminal.mouse_motion && terminal.output == "\x1b[?1000h\x1b[?1002h\x1b[?1006h\x1b[?1003h");
    assert(terminal.set_mouse_motion(false));
    assert(terminal.mouse_capture && !terminal.mouse_motion && terminal.output == "\x1b[?1003l\x1b[?1002h");
    assert(terminal.set_mouse_motion(true));
    assert(terminal.set_mouse_capture(false));
    assert(!terminal.mouse_motion && terminal.output == "\x1b[?1003l\x1b[?1006l\x1b[?1002l\x1b[?1000l");
    assert(terminal.set_paste_capture(true));
    terminal.consume_output();
    assert(terminal.set_paste_capture(false));
    assert(terminal.output == "\x1b[?2004l");
    assert(terminal.set_focus_capture(true));
    terminal.consume_output();
    assert(terminal.set_focus_capture(false));
    assert(terminal.output == "\x1b[?1004l");
    assert(terminal.set_terminal_cursor_position(ktui::Position { x: 2, y: 1 }));
    assert(terminal.output == "\x1b[2;3H\x1b[?25h");
    assert(terminal.hide_terminal_cursor());
    assert(terminal.output == "\x1b[?25l");
}

fn test_manual_render() {
    var terminal = ktui::Terminal { .. };
    ktui::terminal(terminal, 8, 1);
    defer ktui::restore(terminal);
    var frame = terminal.get_frame();
    frame.render_widget("manual");
    frame.set_cursor_position(ktui::Position { x: 3, y: 0 });
    terminal.cursor_position = frame.cursor_position;
    terminal.cursor_visible = frame.cursor_visible;
    assert(terminal.flush());
    assert(ktui::contains_bytes(terminal.output, "manual"));
    terminal.swap_buffers();
    assert(terminal.previous.render_to_string() == "manual  ");
    assert(terminal.frame_count == 1);
    var next = terminal.get_frame();
    next.render_widget("manual");
    terminal.cursor_visible = next.cursor_visible;
    assert(terminal.flush());
    assert(terminal.output == "\x1b[1;4H");
}

fn test_cell_options() {
    var a = ktui::buffer(ktui::rect(2, 3, 4, 1));
    var b = ktui::buffer(a.area);
    b.set_string(2, 3, "abcd", ktui::style());
    b.content[0].set_diff_option(ktui::CellDiffOption.Skip);
    assert(a.diff(b).len == 3 && b.all_updates().len == 3);
    b.content[0].set_diff_option(ktui::CellDiffOption.AlwaysUpdate);
    a.copy_buffer(b);
    assert(a.diff(b).len == 1 && a.diff(b)[0].x == 2);
    b.content[0].set_diff_option(ktui::CellDiffOption.ForcedWidth { width: 3 });
    b.set_symbol(5, 3, "x");
    let changes = a.diff(b);
    assert(changes.len == 2 && changes[0].x == 2 && changes[1].x == 5);
    var output: u8[>..] = [];
    ktui::flush_updates(output, changes);
    assert(output == "\x1b[4;3H\x1b[0max\x1b[0m");
    a.reset();
    b.reset();
    a.set_string(2, 3, "abcd", ktui::style());
    b.set_string(2, 3, "❤️cd", ktui::style());
    let emoji = a.diff(b);
    assert(emoji.len == 2 && emoji[0].x == 3 && emoji[1].x == 2);
    let mask = ktui::masked("中é😊", 0x2022);
    assert(mask.value() == "••••");
    var t = ktui::Terminal { .. };
    ktui::terminal(t, 4, 1);
    defer ktui::restore(t);
    assert(t.draw() { frame => frame.render_widget(mask); });
    assert(t.current.render_to_string() == "••••");
}

fn main() {
    test_cell_options();
    test_ansi_diff();
    test_events();
    test_resize_and_fill();
    test_viewports();
    test_insert_before();
    test_terminal_controls();
    test_manual_render();
    print("backend tests passed");
}
