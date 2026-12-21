import ktui from "..";

fn main() {
    var keyboard = ktui::Terminal { .. };
    assert(!keyboard.set_extended_keyboard(true));
    keyboard.terminal(4, 1);
    assert(keyboard.set_extended_keyboard(true) && keyboard.output_bytes() == "\x1b[>11u");
    keyboard.output.clear();
    assert(keyboard.set_extended_keyboard(true) && keyboard.output_bytes().len == 0);
    assert(keyboard.set_extended_keyboard(false) && keyboard.output_bytes() == "\x1b[<1u");
    assert(keyboard.set_extended_keyboard(true));
    keyboard.restore();
    assert(!keyboard.extended_keyboard && keyboard.output_bytes() == "\x1b[<1u");
    assert(!keyboard.set_extended_keyboard(true));
    check_test_backend();
    check_capture();
    check_stream();
    check_run_stream();
    check_sparse_commit();
    check_backend_viewports();
    var t = ktui::Terminal { .. };
    ktui::terminal(t, 5, 2);
    defer t.restore();
    assert(t.draw() { frame =>
        assert(frame.count == 0);
        frame.render_widget("start");
        frame.set_cursor_position(ktui::Position { x: 2, y: 1 });
    });
    assert(!t.try_draw() { frame =>
        assert(frame.count == 1);
        frame.render_widget("abort");
        false
    });
    let saved = t.completed_frame();
    assert(saved.count == 0 && saved.area == ktui::rect(0, 0, 5, 2));
    assert(saved.buffer.render_to_string() == "start\n     ");
    assert(t.cursor_visible && t.frame_count == 1);
    var next = t.get_frame();
    next.render_widget("retry");
    var writes = 0;
    assert(!t.flush_with() { cells, bytes =>
        writes++;
        assert(cells.len == 4 && ktui::contains_bytes(bytes, "ret") && cells[3].x == 4);
        false
    });
    assert(writes == 1 && t.frame_count == 1 && !t.previous.valid);
    assert(t.flush_with() { cells, bytes =>
        writes++;
        assert(cells.len == 10);
        true
    });
    t.swap_buffers();
    assert(t.completed_frame().count == 1 && writes == 2);
    assert(t.apply_buffer() && !t.cursor_visible);
    assert(t.apply_buffer_with_cursor(ktui::Position { x: 1, y: 0 }) && t.cursor_visible);
    assert(t.set_viewport_height(1) && t.current.area.height == 2);
    var inline = ktui::Terminal { .. };
    ktui::terminal_with_options(inline, 10, 8, ktui::inline_options(2));
    defer inline.restore();
    assert(inline.insert_before_lines([ktui::raw_line("log"), ktui::raw_line("more")]));
    assert(inline.set_viewport_height(7));
    assert(inline.viewport_area() == ktui::rect(0, 1, 10, 7));
    assert(inline.set_viewport_height(0));
    assert(inline.viewport_area() == ktui::rect(0, 1, 10, 0));
    assert(inline.set_viewport_height(50));
    assert(inline.viewport_area() == ktui::rect(0, 0, 10, 8));
    print("terminal transaction tests passed");
}

fn check_test_backend() {
    var b = ktui::TestBackend { .. };
    b.with_lines([ktui::raw_line("abc")]);
    b.assert_buffer_lines([ktui::raw_line("abc")]);
    b.resize(4, 1);
    b.assert_buffer_lines([ktui::raw_line("abc ")]);
    b.assert_scrollback_empty();
    b.assert_cursor_position(ktui::Position { .. });
    assert(b.cursor_position_query_count == 1);
    b.test_backend(3, 3);
    assert(b.cursor_position_query_count == 0);
    var t = ktui::Terminal { .. };
    ktui::terminal(t, 3, 3);
    defer t.restore();
    var frame = t.get_frame();
    frame.render_widget(ktui::paragraph("123\n界a\n789"));
    assert(t.apply_buffer_to(b));
    assert(b.screen.render_to_string() == "123\n界a\n789");
    assert(b.hide_cursor_count == 1 && b.show_cursor_count == 0);
    b.scroll_region_up(0, 3, 1);
    b.assert_scrollback_lines([ktui::raw_line("123")]);
    assert(b.scrollback.render_to_string() == "123");
    assert(b.screen.render_to_string() == "界a\n789\n   ");
    b.scroll_region_down(1, 3, 1);
    assert(b.screen.render_to_string() == "界a\n   \n789");
    b.position = ktui::Position { x: 1, y: 2 };
    b.save_cursor();
    b.clear_region(ktui::ClearType.UntilNewLine);
    assert(b.screen.render_to_string() == "界a\n   \n7  ");
    b.append_lines(1);
    assert(b.position.x == 2 && b.position.y == 2);
    assert(b.scrollback.render_to_string() == "123\n界a");
    assert(b.restore_cursor() && b.position.x == 1);
    b.clear_region(ktui::ClearType.BeforeCursor);
    assert(b.screen.render_to_string() == "   \n   \n   ");
    for i in 2 {
        var next = t.get_frame();
        next.set_cursor_position(ktui::Position { x: 1, y: 1 });
        assert(t.apply_buffer_to(b));
    }
    b.assert_cursor_position(ktui::Position { x: 1, y: 1 });
    assert(b.show_cursor_count == 1 && b.visible);
    assert(b.size() == ktui::Size { 3, 3 } && b.window_size().pixels == ktui::Size { 640, 480 });
    var rejected = t.get_frame();
    rejected.render_widget("new");
    rejected.hide_frame_cursor();
    let count = t.frame_count;
    b.with_lines([ktui::raw_line("ok")]);
    assert(!t.apply_buffer_to(b));
    b.assert_buffer_lines([ktui::raw_line("ok")]);
    assert(t.cursor_visible && t.frame_count == count && b.hide_cursor_count == 0);
    b.resize(3, 3);
    assert(t.apply_buffer_to(b));
    assert(b.hide_cursor_count == 1 && t.frame_count == count + 1);
    b.clear();
    assert(b.flush());
    b.assert_buffer_lines([ktui::raw_line("   "), ktui::raw_line("   "), ktui::raw_line("   ")]);
}

struct Capture {
    extent:  ktui::Size     = ktui::Size { 4, 1 },
    accept:  bool           = true,
    frames:  u64            = 0,
    cells:   i64            = 0,
    clear:   ktui::Rect     = ktui::Rect { .. },
    visible: bool           = false,
    cursor:  ktui::Position = ktui::Position { .. },
}

fn size(b: const Capture&) -> ktui::Size { b.extent }
fn present(b: Capture&, frame: ktui::BackendFrame) -> bool {
    assert(frame.count == b.frames);
    b.cells = frame.updates.len;
    b.clear = frame.clear_current;
    b.visible = frame.visible;
    b.cursor = frame.cursor;
    if !b.accept { return false; }
    b.frames++;
    return true;
}

fn check_capture() {
    var b = Capture { .. };
    var t = ktui::Terminal { .. };
    t.terminal_for(b, ktui::fullscreen_options(), size);
    defer t.restore();
    assert(t.draw_to(b, size, present) { frame =>
        frame.render_widget("test");
        frame.set_cursor_position(ktui::Position { 2, 0 });
    });
    assert(b.frames == 1 && b.cells == 4 && b.visible && b.cursor.x == 2);
    assert(!t.try_draw_to(b, size, present) { frame => frame.render_widget("abort"); false });
    assert(t.frame_count == 1 && b.frames == 1 && t.cursor_visible);
    b.accept = false;
    assert(!t.draw_to(b, size, present) { frame => frame.render_widget("tent"); });
    assert(b.cells == 1 && !b.visible && t.cursor_visible && t.frame_count == 1);
    b.accept = true;
    assert(t.draw_to(b, size, present) { frame => frame.render_widget("tent"); });
    assert(b.cells == 4 && !t.cursor_visible && b.frames == 2);
    assert(t.draw_to(b, size, present) { frame => frame.render_widget("tent"); });
    assert(b.cells == 0 && b.frames == 3);
    b.extent = ktui::Size { 6, 2 };
    assert(t.draw_to(b, size, present) { frame => frame.render_widget("resize"); });
    assert(b.cells == 12 && b.clear == ktui::rect(0, 0, 6, 2));
}

fn check_backend_viewports() {
    var b = ktui::TestBackend { .. };
    b.with_lines([ktui::raw_line("abcdef"), ktui::raw_line("123456")]);
    var t = ktui::Terminal { .. };
    t.terminal_for(b, ktui::fixed_options(ktui::rect(1, 0, 3, 1)));
    defer t.restore();
    assert(t.draw_to(b) { frame => frame.render_widget("XYZ"); });
    b.assert_buffer_lines([ktui::raw_line("aXYZef"), ktui::raw_line("123456")]);
    t.resize_terminal(ktui::Size { 2, 1 });
    assert(t.draw_to(b) { frame => frame.render_widget("xy"); });
    b.assert_buffer_lines([ktui::raw_line("axy ef"), ktui::raw_line("123456")]);
    t.restore();
    t.terminal_for(b, ktui::inline_options(1));
    assert(!t.try_draw_to(b) { frame => frame.render_widget("aborted"); false });
    assert(t.frame_count == 0);
    assert(t.draw_to(b) { frame => frame.render_widget("inline"); });
    b.assert_buffer_lines([ktui::raw_line("inline"), ktui::raw_line("123456")]);
    b.resize(4, 2);
    assert(t.draw_to(b) { frame => frame.render_widget("new"); });
    b.assert_buffer_lines([ktui::raw_line("new "), ktui::raw_line("    ")]);
}

fn check_stream() {
    var b = ktui::TestBackend { .. };
    b.test_backend(10, 2);
    var t = ktui::Terminal { .. };
    t.terminal_for(b);
    defer t.restore();
    let glyph = "👩‍👩‍👩‍👩‍👩‍❤️";
    assert(t.draw_cells_to(b) { frame => frame.render_widget(glyph); });
    assert(b.screen.symbol_at(0, 0) == glyph && t.output.len == 0);
    assert(t.draw_cells_to(b) { frame => frame.render_widget("changed"); });
    assert(b.screen.cell(0, 0).symbol == "c");
    assert(t.cursor_position == ktui::Position { 6, 0 });
    var next = t.get_frame();
    next.render_widget("changed");
    next.set_cursor_position(ktui::Position { 3, 1 });
    // Omitting or repeating traversal invalidates even an empty delta.
    assert(!t.apply_cells_to(b) { screen, plan, stream => true });
    assert(t.frame_count == 2 && !t.cursor_visible && !t.previous.valid);
    assert(t.apply_cells_to(b) && t.cursor_visible && t.cursor_known);
    assert(t.cursor_position == ktui::Position { 3, 1 });
    assert(!t.apply_cells_to(b) { screen, plan, stream =>
        assert(stream.try_each_update() { update => false });
        assert(!stream.try_each_update() { update => true });
        true
    });
    assert(!t.previous.valid && t.frame_count == 3 && t.cursor_visible);
    assert(t.apply_cells_to(b) && t.frame_count == 4);
    assert(t.draw_to(b) { frame => frame.render_widget("ansi"); });
    assert(t.output.len > 0);
    assert(t.draw_cells_to(b) { frame => frame.render_widget("ansi"); });
    assert(t.output.len == 0 && t.frame_count == 6);
    t.restore();
    assert(!t.apply_cells_to(b));
}

fn check_sparse_commit() {
    var t = ktui::Terminal { .. };
    t.terminal(80, 4);
    defer t.restore();
    assert(t.draw() { f => f.render_widget("first"); });
    // Manual flush preserves history. A style reset changes the stored
    // description even though there is no visible change to encode.
    t.current.content[2].style = ktui::reset_style();
    assert(t.flush() && t.output.len == 0);
    assert(t.completed_frame().buffer.content[2].style == ktui::style());
    assert(t.apply_buffer() && t.output.len == 0 && t.frame_count == 2);
    assert(t.completed_frame().buffer.content[2].style == ktui::reset_style());
    // A cancelled scan must not authorize partial copying, even if
    // the same scratch list previously described a successful scan.
    var scratch = ktui::BufferEdits { .. };
    let record: ktui::EditTracking = ktui::EditTracking.Record { edits: scratch };
    assert(t.previous.scan_diff(t.current, record) { update => true });
    assert(!scratch.full && scratch.indices.len == 0);
    t.current.content[80].symbol = "*";
    assert(!t.previous.scan_diff(t.current, record) { update => false });
    assert(scratch.full);
    t.current.content[80].symbol = " ";
    assert(t.previous.scan_diff(t.current, record) { update => true });
    assert(!scratch.full && scratch.indices.len == 0);
    let cap = ktui::MAX_FRAME_EDITS;
    for n in [0, 1, cap - 1, cap, cap + 1, 320] {
        for i in n {
            if t.current.content[i].symbol == "x" { t.current.content[i].symbol = "y"; }
            else { t.current.content[i].symbol = "x"; }
        }
        var edits = ktui::BufferEdits { .. };
        let tracking: ktui::EditTracking = ktui::EditTracking.Record { edits: edits };
        assert(t.previous.scan_diff(t.current, tracking) { update => true });
        assert(edits.full == (n > cap));
        if !edits.full {
            assert(edits.indices.len == n);
            for i in n { assert(edits.indices[i] == i); }
        }
        assert(t.apply_buffer());
        assert(t.completed_frame().buffer.content[..320] == t.current.content[..320]);
    }
    let saved = t.frame_count;
    let area = t.current.area;
    var b = ktui::TestBackend { .. };
    b.test_backend(80, 4);
    b.screen.copy_buffer(t.previous);
    t.current.content[319].symbol = "!";
    assert(!t.apply_cells_to(b) { device, plan, stream =>
        assert(device.present_cells(plan, stream));
        false
    });
    assert(t.frame_count == saved && t.previous.content[319].symbol == "x" && !t.previous.valid);
    assert(t.apply_cells_to(b) && t.previous.content[319].symbol == "!");
    assert(t.frame_count == saved + 1 && t.completed_frame().area == area);
    assert(t.draw_cells_to(b) { f => f.render_widget("界👩‍👩‍👩‍👩‍👩‍❤️"); });
    assert(t.previous.used > area.area());
    assert(t.draw_cells_to(b) { f => f.render_widget("short"); });
    assert(t.previous.used == area.area() && t.previous.content[..320] == t.current.content[..320]);
}

fn check_run_stream() {
    var b = ktui::TestBackend { .. };
    b.test_backend(12, 6);
    var t = ktui::Terminal { .. };
    t.terminal_for(b, ktui::fixed_options(ktui::rect(3, 4, 8, 2)));
    defer t.restore();
    t.current.set_string(3, 4, "abc", ktui::style().bold());
    t.current.set_string(6, 4, "defgh", ktui::style());
    t.current.set_string(3, 5, "AB界CDEF", ktui::style());
    t.previous.valid = false;
    for limit in 5 {
        var calls = 0;
        fn run(start: ktui::Position, cells: const ktui::Cell[:]) -> bool {
            let starts = [3, 6, 3, 0, 7];
            let sizes = [3, 5, 2, 0, 4];
            assert(start.x == starts[calls] && cells.len == sizes[calls]);
            assert(start.y == (if calls < 2 { 4 } else { 5 }));
            for c in cells { assert(c.style == cells[0].style); }
            calls++;
            return calls <= limit;
        }
        assert(!t.apply_cells_to(b) { device, plan, stream =>
            assert(!stream.try_each_run(run) { u =>
                assert(calls == 3 && u.x == 5 && u.y == 5 && u.cell.symbol == "界");
                calls++;
                calls <= limit
            });
            true
        });
        assert(calls == limit + 1 && !t.previous.valid && t.frame_count == 0);
    }
    var total = 0;
    fn count(start: ktui::Position, cells: const ktui::Cell[:]) -> bool {
        total += cells.len;
        return true;
    }
    assert(t.apply_cells_to(b) { device, plan, stream =>
        stream.try_each_run(count) { u => total++; true }
    });
    assert(total == 15 && t.cursor_position == ktui::Position { 10, 5 });
    t.current.set_string(6, 4, "12f45", ktui::style());
    var parts = 0;
    fn split(start: ktui::Position, cells: const ktui::Cell[:]) -> bool {
        assert(start.x == 6 + 3 * parts && start.y == 4 && cells.len == 2);
        parts++;
        return true;
    }
    assert(t.apply_cells_to(b) { device, plan, stream =>
        stream.try_each_run(split) { u => false }
    });
    assert(parts == 2 && t.cursor_position == ktui::Position { 10, 4 });
    assert(!t.apply_cells_to(b) { device, plan, stream =>
        assert(stream.try_each_run(count) { u => false });
        assert(!stream.try_each_update() { u => true });
        true
    });
    assert(total == 15 && t.frame_count == 2 && !t.previous.valid);
}
