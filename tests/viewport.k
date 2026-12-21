import ktui from "..";

fn check_resize_rollback() {
    var device = ktui::TestBackend { .. };
    device.test_backend(6, 2);
    var t = ktui::Terminal { .. };
    t.terminal_for(device);
    defer t.restore();
    let glyph = "👩‍👩‍👩‍👩‍👩‍❤️";
    assert(t.draw_to(device) { f =>
        f.render_widget(glyph);
        f.set_cursor_position(ktui::Position { 1, 0 });
    });
    device.resize(4, 1);
    assert(!t.try_draw_to(device) { f => f.render_widget("lost"); false });
    assert(t.frame_count == 1 && !t.previous.valid);
    assert(device.screen.render_to_string() == "    ");
    assert(t.completed_frame().area == ktui::rect(0, 0, 6, 2));
    assert(t.completed_frame().buffer.symbol_at(0, 0) == glyph);
    var next = t.get_frame();
    next.render_widget("done");
    next.hide_frame_cursor();
    assert(!t.apply_buffer_with() { cells, bytes => false });
    assert(t.frame_count == 1 && !t.previous.valid && t.cursor_visible);
    assert(t.completed_frame().buffer.symbol_at(0, 0) == glyph);
    assert(t.apply_buffer_to(device));
    assert(t.completed_frame().area == ktui::rect(0, 0, 4, 1));
    assert(t.completed_frame().buffer.render_to_string() == "done");
    assert(t.frame_count == 2 && !t.clear_requested && !device.visible);
    assert(t.clear());
    assert(t.completed_frame().buffer.render_to_string() == "done");
}

fn main() {
    check_resize_rollback();
    check_empty_bottom();
    check_long_history();
    check_history_limit();
    check_cursor_clear();
    check_hidden_rows();
    print("viewport transactions passed");
}

fn check_empty_bottom() {
    var b = ktui::TestBackend { .. };
    b.test_backend(3, 2);
    var t = ktui::Terminal { .. };
    t.terminal_for(b, ktui::inline_options(0));
    defer t.restore();
    assert(t.insert_before_to(b, 3) { rows =>
        rows.set_string(0, 0, "one", ktui::style());
        rows.set_string(0, 1, "two", ktui::style());
        rows.set_string(0, 2, "end", ktui::style());
    });
    assert(t.viewport_area() == ktui::rect(0, 2, 3, 0));
    assert(t.clear_to(b) && b.screen.render_to_string() == "two\nend");
    assert(t.set_viewport_height_to(b, 1));
    assert(t.draw_to(b) { f => f.render_widget("ui!"); });
    assert(b.screen.render_to_string() == "end\nui!");
    assert(b.scrollback.render_to_string() == "one\ntwo");
    assert(t.completed_frame().area == b.screen.area);
    assert(t.completed_frame().buffer.area == ktui::rect(0, 1, 3, 1));
    b.test_backend(3, 0);
    t.autoresize_to(b);
    assert(t.insert_before_to(b, 3) { rows => assert(false); });
    assert(t.clear_to(b));
}

fn check_long_history() {
    let glyph = "👩‍👩‍👩‍👩‍👩‍❤️";
    var b = ktui::TestBackend { .. };
    b.test_backend(4, 3);
    var t = ktui::Terminal { .. };
    t.terminal_for(b, ktui::inline_options(1));
    defer t.restore();
    assert(t.draw_to(b) { f => f.render_widget("界面"); });
    assert(t.insert_before_to(b, 5) { rows =>
        for y in 5 { rows.set_string(0, y, glyph, ktui::style().bold()); }
    });
    assert(b.scrollback.area.height == 3 && b.scrollback.symbol_at(0, 2) == glyph);
    assert(b.screen.symbol_at(0, 0) == glyph && b.screen.cell(1, 1).skip);
    assert(b.screen.symbol_at(0, 2) == "界");
    assert(t.draw_to(b) { f => f.render_widget("界面"); });
    assert(t.output.len == 0);
    assert(t.insert_before_to(b, 1) { rows => rows.set_string(0, 0, "next", ktui::style()); });
    for y in 4 {
        assert(b.scrollback.symbol_at(0, y) == glyph);
        assert(b.scrollback.cell(0, y).style.effective_modifiers() == ktui::BOLD);
    }
    assert(t.set_viewport_height_to(b, 3));
    let before = b.screen.render_to_string();
    assert(t.insert_before_to(b, 2) { rows =>
        rows.set_string(0, 0, glyph, ktui::style());
        rows.set_string(0, 1, "last", ktui::style());
    });
    assert(b.screen.render_to_string() == before);
    let n = b.scrollback.area.height;
    assert(b.scrollback.symbol_at(0, n - 2) == glyph && b.scrollback.symbol_at(0, n - 1) == "l");
}

fn check_history_limit() {
    var b = ktui::TestBackend { .. };
    b.test_backend(1, 1);
    b.screen.set_symbol(0, 0, "a");
    for i in 65535 {
        if i == 1 { b.screen.set_symbol(0, 0, "b"); }
        b.scroll_region_up(0, 1, 1);
    }
    assert(b.scrollback.area.height == 65535 && b.scrollback.cell(0, 0).symbol == "a");
    b.screen.set_symbol(0, 0, "z");
    b.scroll_region_up(0, 1, 1);
    assert(b.scrollback.area.height == 65535 && b.scrollback.cell(0, 0).symbol == "b");
    assert(b.scrollback.cell(0, 65534).symbol == "z");
}

fn check_cursor_clear() {
    var t = ktui::Terminal { .. };
    t.terminal_with_options(8, 3, ktui::fixed_options(ktui::rect(1, 1, 3, 1)));
    defer t.restore();
    assert(t.draw() { f =>
        f.render_widget("old");
        f.set_cursor_position(ktui::Position { 2, 1 });
    });
    var pending = t.get_frame();
    pending.render_widget("new");
    assert(t.clear());
    assert(t.output[..2] == "\x1b7" && t.output[(t.output.len - 2)..] == "\x1b8");
    assert(t.completed_frame().buffer.render_to_string() == "old");
    assert(t.apply_buffer());
    assert(t.completed_frame().buffer.render_to_string() == "new");
}

// Port the hidden-cell cases in ratatui-core/src/terminal/insert.rs.
// A hand-built buffer need not have set_string's continuation markers.
fn hidden_rows(rows: ktui::Buffer&) {
    rows.set_symbol(0, 0, "界");
    rows.set_symbol(1, 0, "x");
    rows.set_symbol(2, 0, "界");
    rows.set_symbol(0, 1, "b");
    rows.set_symbol(1, 1, "界");
    rows.set_symbol(2, 1, "x");
}

fn check_hidden_rows() {
    for height in [1, 4] {
        var b = ktui::TestBackend { .. };
        b.test_backend(3, 4);
        var t = ktui::Terminal { .. };
        t.terminal_for(b, ktui::inline_options(height));
        defer t.restore();
        assert(t.insert_before_to(b, 2, hidden_rows));
        if height == 1 {
            assert(b.screen.cell(1, 0).skip && b.screen.cell(0, 1).symbol == "b" && b.screen.cell(2, 1).skip);
            assert(!ktui::contains_bytes(b.screen.render_to_string(), "x"));
        } else {
            assert(b.scrollback.cell(1, 0).skip && b.scrollback.cell(0, 1).symbol == "b" && b.scrollback.cell(2, 1).skip);
            assert(!ktui::contains_bytes(b.scrollback.render_to_string(), "x"));
        }
        var ansi = ktui::Terminal { .. };
        ansi.terminal_with_options(3, 4, ktui::inline_options(height));
        defer ansi.restore();
        assert(ansi.insert_before(2, hidden_rows));
        assert(!ktui::contains_bytes(ansi.output, "x") && ktui::contains_bytes(ansi.output, "b"));
    }
}
