// Targeted edge-case tests closing every remaining branch across all 4 DDD layers.
import ktui from "..";

var fake_clock: i64 = 0;
fn edge_now() -> i64 {
    fake_clock += 20;
    return fake_clock;
}
fn edge_menu_read(rec: ktui::WinRawRecord&, timeout_ms: i32) -> i32 {
    rec = ktui::WinRawRecord { event_type: 8 };
    return 1;
}
fn edge_no_size() -> ktui::Size, bool { return ktui::Size { .. }, false; }
fn edge_ok_size() -> ktui::Size, bool { return ktui::Size { width: 80, height: 24 }, true; }
fn edge_ok_cursor() -> ktui::Position, bool { return ktui::Position { x: 2, y: 3 }, true; }
fn edge_fail_cursor() -> ktui::Position, bool { return ktui::Position { .. }, false; }
fn edge_ok_pos_i32(x: i32&, y: i32&) -> i32 { x = 4; y = 5; return 1; }
fn edge_bad_pos_i32(x: i32&, y: i32&) -> i32 { x = -1; y = 0; return 0; }
fn edge_ok_size_i32(w: i32&, h: i32&) -> i32 { w = 80; h = 24; return 1; }
fn edge_bad_size_i32(w: i32&, h: i32&) -> i32 { w = 0; h = 0; return 0; }
fn edge_bad_pixels_i32(w: i32&, h: i32&) -> i32 { w = -1; h = -1; return 0; }
fn edge_raw_ok() -> i32 { return 1; }
fn edge_write_fail(bytes: const u8[:]) -> i32 { return 0; }
fn edge_write_cursor_fail(bytes: const u8[:], x: i32, y: i32) -> i32 { return 0; }
fn edge_posix_read(buf: u8[:], timeout_ms: i32) -> i32 { return 0; }

fn test_infrastructure_edges() {
    // native.k checked converters (valid, invalid, non-VT cursor, pixel fallback).
    let p_ok, ok1 = ktui::cursor_position_with(false, edge_ok_pos_i32);
    assert(ok1 && p_ok.x == 4 && p_ok.y == 5);
    let _, ok2 = ktui::cursor_position_with(false, edge_bad_pos_i32);
    assert(!ok2);
    let _, ok3 = ktui::terminal_size_with(edge_bad_size_i32);
    assert(!ok3);
    let ws, ok4 = ktui::window_size_with(edge_ok_size_i32, edge_bad_pixels_i32);
    assert(ok4 && ws.columns_rows.width == 80 && ws.pixels.width == 0 && ws.pixels.height == 0);

    // input.k non-VT dispatch (non-received + received via repeat buffer) & invalid outcome kind.
    let _, st_err = ktui::poll_event_checked_with(false, 0);
    assert(st_err == ktui::ReadStatus.InputError || st_err == ktui::ReadStatus.Timeout);
    ktui::win_input.repeat_remaining = 1;
    ktui::win_input.repeat_code = 24;
    ktui::win_input.repeat_value = 'z';
    let ev_win, st_win = ktui::poll_event_checked_with(false, 0);
    assert(st_win == ktui::ReadStatus.Received);
    var empty_paste: u8[>..] = [];
    let _, st_bad = ktui::event_from_outcome(ktui::PosixOutcome { kind: 99, .. }, 0, 0, empty_paste);
    assert(st_bad == ktui::ReadStatus.InputError);

    // windows_input.k VK_RWIN (0x5C) & MENU_EVENT deadline timeout.
    let k_rwin, v_rwin = ktui::win_key_code(0x5C);
    assert(k_rwin == 26 && v_rwin == 9);
    var wi = ktui::WinInput { .. };
    fake_clock = 0;
    let _, _, _, st_to = ktui::win_poll_raw_with(wi, 10, true, true, true, edge_menu_read, edge_no_size, edge_now);
    assert(st_to == ktui::ReadStatus.Timeout);

    // posix_input.k F3 (ESC O R), Ctrl+\..Ctrl+_ (0x1C..0x1F), and full-ring invalid UTF-8 error.
    var pi = ktui::PosixInput { .. };
    var paste: u8[>..] = [];
    assert(ktui::posix_feed_byte(pi, 0x1B, 0, paste).status == ktui::PosixStep.NeedMore);
    assert(ktui::posix_feed_byte(pi, 'O', 0, paste).status == ktui::PosixStep.NeedMore);
    let f3 = ktui::posix_feed_byte(pi, 'R', 0, paste);
    assert(f3.status == ktui::PosixStep.Emitted && f3.code == 14 && f3.value == 3);
    for b in [0x1C as u8, 0x1D, 0x1E, 0x1F] {
        let cs = ktui::posix_feed_byte(pi, b, 0, paste);
        assert(cs.status == ktui::PosixStep.Emitted && cs.code == 24 && cs.modifiers == 2);
    }
    var pi2 = ktui::PosixInput { ring_limit: ktui::POSIX_RING_INLINE, .. };
    var full_bytes: u8[>..] = [];
    full_bytes.resize(ktui::POSIX_RING_INLINE, 'a');
    assert(ktui::posix_ring_append(pi2, full_bytes));
    assert(ktui::posix_feed_byte(pi2, 0xC2, 0, paste).status == ktui::PosixStep.NeedMore);
    let utf_err = ktui::posix_feed_byte(pi2, 'x', 0, paste);
    assert(utf_err.status == ktui::PosixStep.Error);
    // posix_input.k immediate pre-poll resize emission (line 689).
    var pi_rs = ktui::PosixInput { last_width: 40, last_height: 12, .. };
    let rs_out, rs_w, rs_h, rs_st = ktui::posix_poll_raw_with(
        pi_rs, 0, false, false, false, paste, edge_posix_read, edge_ok_size, edge_now);
    assert(rs_st == ktui::ReadStatus.Received && rs_out.kind == 2 && rs_w == 80 && rs_h == 24);

    // ansi.k 256-byte ASCII staging flush (>256 same-style ASCII cells) + submission.k apply_encoded.
    var wide_tb = ktui::TestBackend { .. };
    wide_tb.test_backend(300, 1);
    var wide_t = ktui::Terminal { .. };
    wide_t.terminal_for(wide_tb, ktui::fullscreen_options());
    for i in 300 { wide_t.current.set_string(i, 0, "A", ktui::style()); }
    var ansi_ok = wide_t.apply_cells_to(wide_tb) { b, plan, stream =>
        var out: u8[>..] = [];
        ktui::encode_ansi_stream(out, plan, stream) && out.len >= 300
    };
    assert(ansi_ok);

    // memory.k Fixed clear_requested & set_viewport_height_to on Fullscreen.
    var tb = ktui::TestBackend { .. };
    tb.test_backend(10, 4);
    var mt = ktui::Terminal { .. };
    mt.terminal_for(tb, ktui::fixed_options(ktui::rect(1, 1, 4, 2)));
    mt.clear_requested = true;
    mt.old_viewport_area = ktui::rect(0, 0, 2, 1);
    assert(mt.clear_to(tb));
    var ft = ktui::Terminal { .. };
    ft.terminal_for(tb, ktui::fullscreen_options());
    assert(ft.set_viewport_height_to(tb, 2));

    // inline.k finish_insertion_with write failure rollback.
    var it = ktui::Terminal { previous: ktui::buffer(ktui::rect(0, 0, 4, 1)), testing: false, cursor_known: true, .. };
    it.previous.valid = true;
    assert(!ktui::finish_insertion_with(it, edge_write_fail, edge_write_cursor_fail));
    assert(!it.previous.valid && !it.cursor_known);

    // terminal.k init_native_with failures, clear_with failure, nested parent.visible restore, session_body panic.
    var nt1 = ktui::Terminal { .. };
    assert(!ktui::init_native_with(nt1, ktui::inline_options(4), ktui::Position { .. }, false,
        edge_ok_size, edge_fail_cursor, edge_raw_ok, edge_raw_ok, edge_write_fail));
    var nt2 = ktui::Terminal { .. };
    assert(!ktui::init_native_with(nt2, ktui::fullscreen_options(), ktui::Position { .. }, true,
        edge_ok_size, edge_ok_cursor, edge_raw_ok, edge_raw_ok, edge_write_fail));
    var nt3 = ktui::Terminal {
        current:         ktui::buffer(ktui::rect(0, 0, 4, 2)),
        options:         ktui::fixed_options(ktui::rect(0, 0, 4, 2)),
        testing:         false, active: true,
        last_known_size: ktui::Size { width: 10, height: 4 }, ..
    };
    assert(!ktui::clear_with(nt3, edge_write_fail));
    assert(nt3.clear_requested && !nt3.cursor_known);
    // Nested parent.visible restoration path.
    var nt4 = ktui::Terminal {
        previous_capture: ktui::InputCapture { managed: true, visible: true, cursor: ktui::Position { x: 1, y: 1 }, .. },
        current:          ktui::buffer(ktui::rect(0, 0, 4, 2)),
        options:          ktui::fixed_options(ktui::rect(0, 0, 4, 2)),
        testing:          false, active: true, ..
    };
    nt4.try_restore();
    // session_body + panic + finish_session_outcome.
    let outcome = ktui::session_body(ft) { s => if true { ktui::panic("edge-panic"); } true };
    let ok_s, panicked_s, msg_s = ktui::finish_session_outcome(outcome, true);
    assert(!ok_s && panicked_s && msg_s == "edge-panic");

    // submission.k apply_encoded success path.
    var st_t = ktui::Terminal { .. };
    var sb = ktui::TestBackend { .. };
    sb.test_backend(6, 2);
    st_t.terminal_for(sb, ktui::fullscreen_options());
    st_t.current.set_string(0, 0, "ok", ktui::style());
    let enc_ok = st_t.apply_encoded(ktui::encode_ansi) { plan, updates, bytes => bytes.len > 0 };
    assert(enc_ok);
}

fn test_domain_edges() {
    // unicode.k invalid lead byte -> 0xFFFD, 1.
    let cp, n = ktui::utf8_decode("\xFF", 0);
    assert(cp == 0xFFFD && n == 1);

    // text.k each_styled_grapheme(raw_line) & is_whitespace(U+202F, U+3000).
    var gcount = 0;
    ktui::raw_line("ab").each_styled_grapheme(ktui::style()) { g => gcount++; };
    assert(gcount == 2);
    assert(ktui::is_whitespace(ktui::StyledGrapheme { symbol: "\xE2\x80\xAF", style: ktui::style() }));
    assert(ktui::is_whitespace(ktui::StyledGrapheme { symbol: "\xE3\x80\x80", style: ktui::style() }));
    assert(!ktui::is_whitespace(ktui::StyledGrapheme { symbol: "世", style: ktui::style() }));

    // symbol_merge.k Thick+Double both orders (Fuzzy), unrepresentable Double+Plain (line 210), & long-symbol path.
    let m1 = ktui::merge_symbols("━", "║", ktui::MergeStrategy.Fuzzy);
    let m2 = ktui::merge_symbols("║", "━", ktui::MergeStrategy.Fuzzy);
    let m3 = ktui::merge_symbols("╚", "┐", ktui::MergeStrategy.Fuzzy);
    assert(m1.len > 0 && m2.len > 0 && m3.len > 0);
    var mb = ktui::buffer(ktui::rect(0, 0, 2, 1));
    mb.set_string(0, 0, "─", ktui::style());
    ktui::merge_buffer_symbol(mb, 0, 0, "0123456789012345678901234567890123456789", ktui::MergeStrategy.Exact);
    assert(mb.symbol_at(0, 0).len == 40);

    // reflow.k wrap_glyphs(do_wrap=false) & pending+size>width split via zero-width space.
    let gs = [ktui::Glyph { symbol: "h", width: 1, .. }, ktui::Glyph { symbol: "i", width: 1, .. }];
    let nw = ktui::wrap_glyphs(gs, 4, true, false);
    assert(nw.len == 1);
    var zw = ktui::word_wrapper(ktui::raw_text("a\xE2\x80\x8Bbc界"), 3, true);
    var zw_rows = 0;
    loop {
        let got = zw.next_line() { row => zw_rows++; };
        if !got { break; }
    }
    assert(zw_rows >= 3);

    // buffer.k EditTracking.Off.record_change, reject_unexpected_run, copy_committed sparse overflow.
    assert(!ktui::EditTracking.Off.record_change(0));
    var b1 = ktui::buffer(ktui::rect(0, 0, 20, 10));
    assert(!ktui::reject_unexpected_run(ktui::Position { 0, 0 }, b1.content[..0]));
    var b2 = ktui::buffer(ktui::rect(0, 0, 20, 10));
    for y in 10 {
        for x in 20 { b2.set_string(x, y, "X", ktui::style()); }
    }
    var edits = ktui::BufferEdits { .. };
    let ok_diff = b1.scan_diff(b2, ktui::EditTracking.Record { edits: edits }) { u => true };
    assert(ok_diff);
    b1.copy_buffer(b2, edits);
    assert(b1.symbol_at(19, 9) == "X");
    var empty_dst = ktui::buffer(ktui::rect(0, 0, 0, 0));
    empty_dst.merge_buffer(b2);
    assert(empty_dst.area == b2.area);

    // layout.k allocate_legacy_overlap exhausting ranks & overlap solver overflow fallback (line 526).
    var shares: ktui::LayoutShare[>..<] = [];
    shares.push(ktui::LayoutShare { size: 0.0, target: 0.0, priority: 9, .. });
    shares.push(ktui::LayoutShare { size: 0.0, target: 0.0, priority: 9, .. });
    shares.push(ktui::LayoutShare { size: 0.0, target: 0.0, priority: 9, .. });
    assert(ktui::allocate_legacy_overlap(shares, 5, 1));
    var many_ov: ktui::Constraint[>..] = [];
    for i in 400 { many_ov.push(ktui::Constraint.Max { value: 1 }); }
    many_ov.push(ktui::length(1));
    let ov_res = ktui::horizontal(many_ov).with_overlap(2).with_flex(ktui::Flex.End)
        .split(ktui::rect(0, 0, 50, 1));
    assert(ov_res.len == 401);

    // layout_between.k between_optimize limit, between_constraints outer-tie overflow (line 185), between_ties Min & zero anchor (lines 279-280).
    var bt_lim = ktui::BetweenTableau { pivots: 10, stride: 1, .. };
    assert(!bt_lim.between_optimize());
    var bt_small = ktui::BetweenTableau { stride: 1, cols: 1, .. };
    assert(!bt_small.between_rule(0, 1.0));
    let sb_c = [ktui::fill(1), ktui::fill(1)];
    var bt_tight = ktui::BetweenTableau { .. };
    bt_tight.init_between(2, 20, ktui::Flex.SpaceBetween, true);
    bt_tight.cols = bt_tight.stride - 3;
    assert(!bt_tight.between_constraints(ktui::horizontal(sb_c).with_flex(ktui::Flex.SpaceBetween), 0));
    let min_c: ktui::Constraint[2] = [ktui::Constraint.Min { value: 2 }, ktui::fill(1)];
    var min_p = ktui::horizontal(min_c).split(ktui::rect(0, 0, 20, 1));
    let ties: i64[2] = [0, 0];
    ktui::between_ties(ktui::horizontal(min_c), ktui::rect(0, 0, 20, 1), 20, 0, ties, min_p);
    // Distributed fixed zero-width anchor moving start (between_ties lines 279-280).
    let dist_c: ktui::Constraint[3] = [ktui::ratio(131, 200), ktui::Constraint.Max { value: 0 }, ktui::ratio(69, 200)];
    var dist_p = ktui::horizontal(dist_c).with_flex(ktui::Flex.SpaceAround).split(ktui::rect(0, 0, 129, 1));
    let zero_ties: i64[2] = [2, 3];
    dist_p[1] = ktui::rect(85, 0, 0, 1);
    ktui::between_ties(ktui::horizontal(dist_c).with_flex(ktui::Flex.SpaceAround), ktui::rect(0, 0, 129, 1), 129, 0, zero_ties, dist_p);

    // layout_solver.k minimize limit, fixed_hundredths, scaled_peak_certificate empty, heavy/mixed fills, distribute_runs, solve_secondary, project_overlap_targets.
    var lt0 = ktui::LayoutTableau { height: 0, .. };
    assert(!lt0.minimize(0));
    assert(ktui::fixed_hundredths(ktui::percentage(50), 100) == 5000.0);
    assert(ktui::fixed_hundredths(ktui::length(12), 100) == 1200.0);
    assert(ktui::fixed_hundredths(ktui::fill(), 100) == 0.0);
    let empty_c: ktui::Constraint[0] = [];
    let empty_s: i64[0]              = [];
    assert(!ktui::scaled_peak_certificate(ktui::horizontal(empty_c), empty_s, 0, 1));
    // Heavy fills SpaceAround reserved >= extent (lines 757-759).
    var hf_c: ktui::Constraint[>..] = [ktui::Constraint.Min { value: 1 }];
    for i in 16 { hf_c.push(ktui::fill(65535)); }
    let hf_p = ktui::horizontal(hf_c).with_flex(ktui::Flex.SpaceAround).with_spacing(1).split(ktui::rect(0, 0, 20, 1));
    assert(hf_p.len == 17);
    // Mixed fills counts[best] > 1 && left < limits[best] (line 657).
    var mf_c: ktui::Constraint[>..] = [ktui::length(10), ktui::length(10), ktui::Constraint.Min { value: 1 }];
    for i in 16 { mf_c.push(ktui::fill(65535)); }
    let mf_p = ktui::horizontal(mf_c).with_flex(ktui::Flex.Start).split(ktui::rect(0, 0, 15, 1));
    assert(mf_p.len == 19);
    // distribute_runs returning 0,0 when budget exceeds all run capacities (line 1024).
    var dr_sizes: i64[1] = [1];
    let dr_c = [ktui::length(1)];
    let dr_num, dr_den = ktui::distribute_runs(dr_sizes, 10, dr_c, 1);
    assert(dr_num == 0 && dr_den == 0);
    // Direct solve_secondary guard branches (rank<2, SpaceAround large n, overlap multiple fills, target < depth line 1345).
    var sh3: ktui::LayoutShare[>..] = [];
    for i in 3 { sh3.push(ktui::LayoutShare { priority: 2, target: 5.0, .. }); }
    let comp_c = [ktui::length(10), ktui::length(10), ktui::fill(1)];
    assert(ktui::solve_secondary(ktui::horizontal(comp_c), ktui::rect(0, 0, 10, 1), sh3, 1, 10, 10, 0).len == 0);
    var big_c:  ktui::Constraint[>..]  = [];
    var big_sh: ktui::LayoutShare[>..] = [];
    for i in 120 { big_c.push(ktui::length(2)); big_sh.push(ktui::LayoutShare { priority: 2, target: 2.0, .. }); }
    assert(ktui::solve_secondary(ktui::horizontal(big_c).with_flex(ktui::Flex.SpaceAround),
        ktui::rect(0, 0, 100, 1), big_sh, 2, 100, 100, 1).len == 0);
    let ov_f_c = [ktui::fill(1), ktui::percentage(60), ktui::fill(1)];
    var ov_f_sh: ktui::LayoutShare[>..] = [
        ktui::LayoutShare { priority: 5, target: 0.0, .. },
        ktui::LayoutShare { priority: 2, target: 6.0, .. },
        ktui::LayoutShare { priority: 5, target: 0.0, .. },
    ];
    assert(ktui::solve_secondary(ktui::horizontal(ov_f_c), ktui::rect(0, 0, 10, 1), ov_f_sh, 2, 10, 10, -2).len == 0);
    let ov_max_c: ktui::Constraint[3] = [ktui::Constraint.Max { value: 1 }, ktui::percentage(60), ktui::length(2)];
    var ov_max_sh: ktui::LayoutShare[>..] = [
        ktui::LayoutShare { priority: 4, target: 1.0, .. },
        ktui::LayoutShare { priority: 2, target: 6.0, .. },
        ktui::LayoutShare { priority: 1, target: 2.0, .. },
    ];
    assert(ktui::solve_secondary(ktui::horizontal(ov_max_c), ktui::rect(0, 0, 10, 1), ov_max_sh, 2, 10, 10, -2).len == 0);
    // project_overlap_targets out-of-bounds return empty (lines 1436-1437).
    let pot_c = [ktui::length(20), ktui::length(20)];
    assert(ktui::project_overlap_targets(ktui::horizontal(pot_c), ktui::rect(0, 0, 10, 1), 10, 5, false).len == 0);
}

fn test_presentation_edges() {
    // barchart.k horizontal value_at_start.
    var bb = ktui::buffer(ktui::rect(0, 0, 20, 3));
    let bars = [ktui::bar(50, "A")];
    var bc = ktui::horizontal_bar_chart(bars).with_max(100);
    bc.value_at_start = true;
    ktui::render_barchart(bb, bb.area, bc);

    // blocks.k positioned_titles & centered title truncation with skip > 0.
    var blkb = ktui::buffer(ktui::rect(0, 0, 8, 3));
    let pt = [ktui::block_title(ktui::raw_line("bottom"), ktui::TitlePosition.Bottom)];
    let ct = [ktui::raw_line("abcdef"), ktui::raw_line("ghijkl")];
    let blk = ktui::Block {
        positioned_titles: pt, titles: ct, title_alignment: ktui::Alignment.Center,
        borders:           ktui::BORDER_ALL, ..
    };
    assert(blk.has_title_at(ktui::TitlePosition.Bottom));
    ktui::render_block(blkb, blkb.area, blk);

    // canvas.k degenerate bounds in draw_grid & render_canvas, MapResolution.Low, concave crossing sort.
    var cb = ktui::buffer(ktui::rect(0, 0, 12, 6));
    ktui::render_canvas(cb, cb.area, ktui::canvas(5.0, 5.0, 0.0, 4.0)) { ctx => };
    var deg_ctx = ktui::CanvasContext { buffer: cb, area: cb.area, x_bounds: [5.0, 5.0], y_bounds: [0.0, 4.0], .. };
    deg_ctx.draw_grid(1.0, 1.0, ktui::style());
    ktui::render_canvas(cb, cb.area, ktui::canvas(-180.0, 180.0, -90.0, 90.0)) { ctx =>
        ctx.draw(ktui::CanvasMap { resolution: ktui::MapResolution.Low, .. });
        let bowtie = [
            ktui::DataPoint { 100.0, 0.0 }, ktui::DataPoint { 100.0, 120.0 },
            ktui::DataPoint { -100.0, 120.0 }, ktui::DataPoint { -100.0, 0.0 },
        ];
        ctx.draw(ktui::CanvasArea { vertices: bowtie, fill: true, .. });
    };

    // charts.k GraphType.Area, LegendPosition.Left with y-title (line 351), compact legend overflow (lines 393-394), X-axis label alignments.
    var chb = ktui::buffer(ktui::rect(0, 0, 40, 14));
    let pts = [ktui::DataPoint { 0.0, 1.0 }, ktui::DataPoint { 5.0, 4.0 }, ktui::DataPoint { 10.0, 2.0 }];
    let d1 = ktui::Dataset { name: "A", data: pts, graph_type: ktui::GraphType.Area, .. };
    let d2 = ktui::Dataset { name: "B", data: pts, graph_type: ktui::GraphType.Line, .. };
    let d3 = ktui::Dataset { name: "CCCC", data: pts, graph_type: ktui::GraphType.Line, .. };
    let dsets = [d1, d2, d3];
    let xlabs = [ktui::raw_line("0"), ktui::raw_line("10")];
    let ylabs = [ktui::raw_line("0"), ktui::raw_line("5")];
    var ch = ktui::chart(dsets)
        .with_axes(ktui::axis(0.0, 10.0).with_axis_labels(xlabs).with_axis_title(ktui::raw_line("X")),
                   ktui::axis(0.0, 5.0).with_axis_labels(ylabs).with_axis_title(ktui::raw_line("Y")))
        .with_legend_position(ktui::LegendPosition.Left);
    ch.legend_height = ktui::percentage(100);
    ktui::render_chart(chb, chb.area, ch);
    ch.compact_legend = true;
    ch.x_axis.labels_alignment = ktui::Alignment.Center;
    ktui::render_chart(chb, ktui::rect(0, 0, 9, 6), ch);
    ch.x_axis.labels_alignment = ktui::Alignment.Right;
    ktui::render_chart(chb, ktui::rect(0, 0, 12, 6), ch);

    // indicators.k Sparkline Dot + HalfBlock + zero tick.
    var sb = ktui::buffer(ktui::rect(0, 0, 6, 3));
    let svals: u64[3] = [0, 5, 10];
    var sp1 = ktui::sparkline(svals).with_max(10);
    sp1.marker = ktui::Marker.Dot;
    ktui::render_sparkline(sb, sb.area, sp1);
    sp1.marker = ktui::Marker.HalfBlock;
    ktui::render_sparkline(sb, sb.area, sp1);

    // paragraph.k render_span_widget leading & trailing zero-width grapheme merge (lines 270-274, 277-278).
    var pb = ktui::buffer(ktui::rect(0, 0, 6, 2));
    ktui::render_span_widget(pb, pb.area, ktui::span("\xE2\x80\x8Ba\xE2\x80\x8B"));
}

fn main() {
    test_infrastructure_edges();
    test_domain_edges();
    test_presentation_edges();
    print("edge paths tests passed");
}
