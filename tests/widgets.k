import ktui from "..";

fn test_positioned_titles() {
    let titles = [ktui::raw_line("one"), ktui::raw_line("two")];
    let base = ktui::new_block().with_titles(titles).with_top_title(ktui::raw_line("top"))
        .with_title_position(ktui::TitlePosition.Bottom);
    let body = ktui::paragraph("body").with_paragraph_block(base);
    let area = ktui::rect(4, 5, 11, 5);
    let nested = ktui::bordered().inner(area);
    assert(body.inner_if_some(nested) == ktui::rect(5, 7, 9, 1));
    assert(body.line_count(9) == 3);
    var buf = ktui::buffer(area);
    buf.render_block(area, ktui::bordered());
    buf.render_widget(body, nested);
    assert(buf.render_to_string() == "┌─────────┐\n│top      │\n│body     │\n│one two  │\n└─────────┘");
    let restored = base.with_title_position(ktui::TitlePosition.Top);
    assert(restored.inner(nested) == ktui::rect(5, 7, 9, 2));
    let titles2 = [ktui::block_title(ktui::raw_line("界")),
        ktui::block_title(ktui::raw_line("ab").aligned_line(ktui::Alignment.Right))];
    let row = ktui::rect(1, 2, 3, 1);
    var grid = ktui::buffer(row);
    var blank = ktui::buffer(row);
    grid.render_block(row, ktui::new_block().with_positioned_titles(titles2));
    assert(grid.symbol_at(1, 2) == "界" && grid.symbol_at(2, 2) == "a");
    assert(grid.render_to_string() == "界b");
    let updates = blank.diff(grid);
    assert(updates.len == 2 && updates[0].x == 1 && updates[1].x == 3);
    grid.set_symbol(2, 2, "x");
    assert(grid.render_to_string() == " xb");
}

fn test_block_and_paragraph() {
    var buf = ktui::buffer(ktui::rect(0, 0, 12, 3));
    let title = ktui::raw_line("Hi");
    let panel = ktui::bordered().with_border_type(ktui::BorderType.Rounded).with_title(title);
    let p = ktui::paragraph("hello").with_paragraph_block(panel);
    ktui::render_paragraph(buf, buf.area, p);
    assert(buf.render_to_string() == "╭Hi────────╮\n│hello     │\n╰──────────╯");

    var wrapped = ktui::buffer(ktui::rect(0, 0, 5, 2));
    ktui::render_paragraph(wrapped, wrapped.area, ktui::paragraph("hello world").with_wrap(true));
    assert(wrapped.render_to_string() == "hello\nworld");

    var wide = ktui::buffer(ktui::rect(0, 0, 4, 1));
    ktui::render_paragraph(wide, wide.area, ktui::paragraph("界x"));
    assert(wide.render_to_string() == "界x ");
    assert(wide.content[1].skip);

    var emoji = ktui::buffer(ktui::rect(0, 0, 3, 1));
    ktui::render_paragraph(emoji, emoji.area, ktui::paragraph("👩‍💻"));
    assert(emoji.render_to_string() == "👩‍💻 ");
    assert(emoji.content[0].symbol == "👩‍💻");
    assert(emoji.content[1].skip);

    // Paragraph word wrap (trim=false & trim=true), indentation, overlong words, narrow emoji, horizontal scroll.
    var wrap_no_trim = ktui::buffer(ktui::rect(0, 0, 6, 2));
    ktui::render_paragraph(wrap_no_trim, wrap_no_trim.area, ktui::paragraph("hi world").with_wrap(false));
    assert(wrap_no_trim.render_to_string() == "hi    \nworld ");

    var wrap_indent = ktui::buffer(ktui::rect(0, 0, 6, 2));
    ktui::render_paragraph(wrap_indent, wrap_indent.area, ktui::paragraph("  hi world").with_wrap(false));
    assert(wrap_indent.render_to_string() == "  hi  \nworld ");

    var wrap_trim_lead = ktui::buffer(ktui::rect(0, 0, 6, 2));
    ktui::render_paragraph(wrap_trim_lead, wrap_trim_lead.area, ktui::paragraph("  hi world").with_wrap(true));
    assert(wrap_trim_lead.render_to_string() == "hi    \nworld ");

    var wrap_long_word = ktui::buffer(ktui::rect(0, 0, 5, 3));
    ktui::render_paragraph(wrap_long_word, wrap_long_word.area, ktui::paragraph("hi abcdefg").with_wrap(false));
    assert(wrap_long_word.render_to_string() == "hi   \nabcde\nfg   ");

    var wrap_one_col = ktui::buffer(ktui::rect(0, 0, 1, 2));
    ktui::render_paragraph(wrap_one_col, wrap_one_col.area, ktui::paragraph("👩‍💻a").with_wrap(true));
    assert(wrap_one_col.cell(0, 0).symbol == "a");

    var scroll_emoji = ktui::buffer(ktui::rect(0, 0, 5, 1));
    ktui::render_paragraph(scroll_emoji, scroll_emoji.area, ktui::paragraph("a 👩‍💻").with_scroll(1, 0));
    assert(scroll_emoji.cell(1, 0).symbol == "👩‍💻");
    assert(scroll_emoji.cell(2, 0).skip);

    var scroll_wide = ktui::buffer(ktui::rect(0, 0, 4, 1));
    ktui::render_paragraph(scroll_wide, scroll_wide.area, ktui::paragraph("界ab").with_scroll(1, 0));
    assert(scroll_wide.render_to_string() == "界ab");

    var crlf_buf = ktui::buffer(ktui::rect(0, 0, 4, 2));
    ktui::render_paragraph(crlf_buf, crlf_buf.area, ktui::paragraph("a\r\nb"));
    assert(crlf_buf.render_to_string() == "a   \nb   ");

    // Paragraph with wrap ignores horizontal scroll; line styles inside Paragraph apply to glyphs only.
    var wrap_hscroll = ktui::buffer(ktui::rect(0, 0, 5, 2));
    ktui::render_paragraph(wrap_hscroll, wrap_hscroll.area,
        ktui::paragraph("hello world").with_wrap(true).with_scroll(3, 0));
    assert(wrap_hscroll.render_to_string() == "hello\nworld");

    var line_bg = ktui::buffer(ktui::rect(0, 0, 6, 1));
    let bg_lines = [ktui::styled_line("hi", ktui::style().on(ktui::Color.Blue))];
    ktui::render_paragraph(line_bg, line_bg.area, ktui::paragraph_from_text(ktui::text_from_lines(bg_lines)));
    assert(line_bg.cell(1, 0).style.bg == ktui::Color.Blue);
    assert(line_bg.cell(5, 0).style.bg == ktui::Color.Reset);
    ktui::render_line_widget(line_bg, line_bg.area, bg_lines[0]);
    assert(line_bg.cell(5, 0).style.bg == ktui::Color.Blue);

    // Only left-aligned lines use the horizontal scroll offset.
    var rscroll = ktui::buffer(ktui::rect(0, 0, 6, 1));
    let rscroll_lines = [ktui::raw_line("hello").aligned_line(ktui::Alignment.Right)];
    ktui::render_paragraph(rscroll, rscroll.area,
        ktui::paragraph_from_text(ktui::text_from_lines(rscroll_lines)).with_scroll(2, 0));
    assert(rscroll.render_to_string() == " hello");
    var cscroll = ktui::buffer(ktui::rect(0, 0, 6, 1));
    let cscroll_lines = [ktui::raw_line("hello").aligned_line(ktui::Alignment.Center)];
    ktui::render_paragraph(cscroll, cscroll.area,
        ktui::paragraph_from_text(ktui::text_from_lines(cscroll_lines)).with_scroll(2, 0));
    assert(cscroll.render_to_string() == " hello");

    // Paragraph::line_count with wrap, block borders, and zero/narrow widths.
    let wrapped_p = ktui::paragraph("hello world").with_wrap(true);
    assert(wrapped_p.line_count(5) == 2);
    assert(wrapped_p.with_paragraph_block(ktui::bordered()).line_count(7) == 4);
    assert(ktui::paragraph("hi").with_paragraph_block(ktui::bordered()).line_count(2) == 2);
    let titles = ktui::new_block().with_title(ktui::raw_line("top")).with_bottom_title(ktui::raw_line("bottom"));
    let titled = ktui::paragraph("hi\r\nbye\n").with_paragraph_block(titles);
    assert(titled.line_count(10) == 4 && titled.line_width() == 3);
    assert(titles.inner(ktui::rect(1, 2, 6, 1)) == ktui::rect(1, 3, 6, 0));
    assert(ktui::paragraph("hi").line_count(0) == 0);
}

fn test_list_and_table() {
    var buf = ktui::buffer(ktui::rect(0, 0, 8, 2));
    let items = [ktui::list_item("zero"), ktui::list_item("one"), ktui::list_item("two")];
    var state = ktui::ListState { selected: 2, .. };
    ktui::render_list(buf, buf.area, ktui::list(items).with_highlight("> ", ktui::style()), state);
    assert(state.offset == 1);
    assert(buf.render_to_string() == "  one   \n> two   ");

    var table_buf = ktui::buffer(ktui::rect(0, 0, 12, 2));
    let header_cells = [ktui::raw_text("name"), ktui::raw_text("value")];
    let header = ktui::text_row(header_cells);
    let row_cells = [ktui::raw_text("a"), ktui::raw_text("42")];
    let rows = [ktui::text_row(row_cells)];
    let widths = [ktui::length(5), ktui::fill()];
    let t = ktui::table(rows, widths).with_header(header);
    var table_state = ktui::TableState { .. };
    ktui::render_table(table_buf, table_buf.area, t, table_state);
    assert(table_buf.render_to_string() == "name  value \na     42    ");

    var tiny = ktui::buffer(ktui::rect(2, 1, 12, 1));
    ktui::render_table(tiny, tiny.area, t.with_footer(ktui::text_row(row_cells)), table_state);
    assert(tiny.render_to_string() == "a     42    ");

    var navigation = ktui::ListState { .. };
    navigation.select_first();
    navigation.select_next(items.len);
    assert(navigation.selected == 1);
    navigation.select_previous(items.len);
    assert(navigation.selected == 0);
    navigation.selection_mode = ktui::SelectionMode.Wrap;
    navigation.select_previous(items.len);
    assert(navigation.selected == 2);
    navigation.follow_last();
    assert(navigation.following_last && navigation.selected == 9223372036854775807);
    var reverse_buf = ktui::buffer(ktui::rect(0, 0, 8, 3));
    ktui::render_list(reverse_buf, reverse_buf.area,
        ktui::list(items).with_highlight("> ", ktui::style()).with_list_direction(ktui::ListDirection.BottomToTop), navigation);
    assert(reverse_buf.cell(2, 2).symbol == "z");
    assert(reverse_buf.cell(2, 0).symbol == "t");
    navigation.stop_following_last();
    navigation.select(1);
    var padded_buf = ktui::buffer(ktui::rect(0, 0, 8, 2));
    ktui::render_list(padded_buf, padded_buf.area, ktui::list(items).with_scroll_padding(1), navigation);
    assert(navigation.offset == 0 && navigation.selected == 1);

    // Unselected list does not reserve highlight prefix columns.
    var unselected_buf = ktui::buffer(ktui::rect(0, 0, 6, 2));
    var unselected_state = ktui::ListState { .. };
    ktui::render_list(unselected_buf, unselected_buf.area, ktui::list(items), unselected_state);
    assert(unselected_buf.render_to_string() == "zero  \none   ");

    // Pre-render navigation and upward scroll with scroll_padding.
    var pre_nav = ktui::ListState { .. };
    pre_nav.select_next();
    assert(pre_nav.selected == 0);
    pre_nav.select_previous();
    assert(pre_nav.selected == 0);

    let five_items = [ktui::list_item("0"), ktui::list_item("1"), ktui::list_item("2"), ktui::list_item("3"), ktui::list_item("4")];
    var up_pad = ktui::ListState { selected: 1, offset: 2, .. };
    var three_rows = ktui::buffer(ktui::rect(0, 0, 6, 3));
    ktui::render_list(three_rows, three_rows.area, ktui::list(five_items).with_scroll_padding(1), up_pad);
    assert(up_pad.offset == 0);

    var top_pad = ktui::ListState { selected: 2, offset: 2, .. };
    ktui::render_list(three_rows, three_rows.area, ktui::list(five_items).with_scroll_padding(1), top_pad);
    assert(top_pad.offset == 1);

    // Large scroll_padding never pushes selected item off-screen.
    var huge_pad = ktui::ListState { selected: 1, offset: 0, .. };
    ktui::render_list(padded_buf, padded_buf.area, ktui::list(five_items).with_scroll_padding(5), huge_pad);
    assert(huge_pad.offset <= 1 && huge_pad.offset + 2 > 1);

    // select() clears following_last.
    var follow_state = ktui::ListState { .. }.with_follow_last();
    follow_state.select(0);
    assert(!follow_state.following_last);

    // Table highlight style must not be overwritten by row.style; bottom_margin and scroll_padding accuracy.
    let styled_row_cells = [ktui::raw_text("row0")];
    let styled_row_cells2 = [ktui::raw_text("row1")];
    let styled_rows = [
        ktui::Row { cells: styled_row_cells, style: ktui::styled(ktui::Color.Red), bottom_margin: 1, .. },
        ktui::Row { cells: styled_row_cells2, style: ktui::styled(ktui::Color.Red), bottom_margin: 2, .. },
    ];
    let single_col = [ktui::fill()];
    var tbl = ktui::table(styled_rows, single_col).with_table_highlight("> ", ktui::styled(ktui::Color.Green));
    var t_state = ktui::TableState { selected: 1, .. };
    var t_buf = ktui::buffer(ktui::rect(0, 0, 8, 3));
    ktui::render_table(t_buf, t_buf.area, tbl, t_state);
    assert(t_state.offset == 0);
    assert(t_buf.cell(2, 2).style.fg == ktui::Color.Green);

    // Table huge scroll_padding keeps selected visible, and multi-line selected row styles prefix column.
    var t_huge = ktui::TableState { selected: 0, .. };
    var t_small = ktui::buffer(ktui::rect(0, 0, 8, 2));
    ktui::render_table(t_small, t_small.area, tbl.with_scroll_padding(5), t_huge);
    assert(t_huge.offset == 0);

    let multi_cells = [ktui::raw_text("a\nb")];
    let multi_rows = [ktui::Row { cells: multi_cells, height: 2, .. }];
    var t_multi_state = ktui::TableState { selected: 0, .. };
    var t_multi_buf = ktui::buffer(ktui::rect(0, 0, 6, 2));
    ktui::render_table(t_multi_buf, t_multi_buf.area,
        ktui::table(multi_rows, single_col).with_table_highlight("> ", ktui::style().on(ktui::Color.Blue)),
        t_multi_state);
    assert(t_multi_buf.cell(0, 1).style.bg == ktui::Color.Blue);

    // List and Table highlight_style overrides per-item Span styles; high-coordinate narrow Table does not overflow.
    let colored_list_spans = [ktui::styled_span("item", ktui::styled(ktui::Color.Red))];
    let colored_list_lines = [ktui::spanned_line(colored_list_spans)];
    let colored_list_items = [ktui::list_item_from_text(ktui::text_from_lines(colored_list_lines))];
    var cl_state = ktui::ListState { selected: 0, .. };
    var cl_buf = ktui::buffer(ktui::rect(0, 0, 8, 1));
    ktui::render_list(cl_buf, cl_buf.area,
        ktui::list(colored_list_items).with_highlight("> ", ktui::styled(ktui::Color.Yellow)),
        cl_state);
    assert(cl_buf.cell(2, 0).style.fg == ktui::Color.Yellow);

    let colored_cell_lines = [ktui::spanned_line(colored_list_spans)];
    let colored_tbl_cells = [ktui::text_from_lines(colored_cell_lines)];
    let colored_tbl_rows = [ktui::text_row(colored_tbl_cells)];
    var ct_state = ktui::TableState { selected: 0, .. };
    var ct_buf = ktui::buffer(ktui::rect(0, 0, 8, 1));
    ktui::render_table(ct_buf, ct_buf.area,
        ktui::table(colored_tbl_rows, single_col).with_table_highlight("> ", ktui::styled(ktui::Color.Yellow)),
        ct_state);
    assert(ct_buf.cell(2, 0).style.fg == ktui::Color.Yellow);

    var high_tbl_buf = ktui::buffer(ktui::rect(65533, 0, 2, 1));
    var high_tbl_state = ktui::TableState { selected: 0, .. };
    ktui::render_table(high_tbl_buf, high_tbl_buf.area,
        ktui::table(colored_tbl_rows, single_col).with_table_highlight(">>>", ktui::styled(ktui::Color.Green)),
        high_tbl_state);
    assert(high_tbl_buf.cell(65533, 0).symbol == ">");

    // BottomToTop multi-line List item clipped at top of viewport shows bottom lines.
    let multi_items = [ktui::list_item("a0\na1"), ktui::list_item("b0\nb1")];
    var btt_state = ktui::ListState { selected: 0, .. };
    var btt_buf = ktui::buffer(ktui::rect(0, 0, 6, 3));
    ktui::render_list(btt_buf, btt_buf.area,
        ktui::list(multi_items).with_highlight("> ", ktui::style()).with_partial_items().with_list_direction(ktui::ListDirection.BottomToTop), btt_state);
    assert(btt_buf.render_to_string() == "  b1  \n> a0  \n  a1  ");

    // Table preserves background in unused highlight columns on header, unselected rows, and multi-line row continuations.
    var tbl_clr = ktui::buffer(ktui::rect(0, 0, 8, 4));
    ktui::render_fill(tbl_clr, tbl_clr.area, ktui::Fill { symbol: ".", .. });
    let clr_hdr_cells = [ktui::raw_text("H")];
    let clr_r0_cells = [ktui::raw_text("a\nb")];
    let clr_r1_cells = [ktui::raw_text("c")];
    let clr_rows = [
        ktui::Row { cells: clr_r0_cells, height: 2, .. },
        ktui::Row { cells: clr_r1_cells, height: 1, .. },
    ];
    let clr_w = [ktui::fill()];
    var clr_st = ktui::TableState { selected: 0, .. };
    ktui::render_table(tbl_clr, tbl_clr.area,
        ktui::table(clr_rows, clr_w).with_table_highlight("> ", ktui::style()).with_header(ktui::text_row(clr_hdr_cells)), clr_st);
    assert(tbl_clr.cell(0, 0).symbol == "." && tbl_clr.cell(1, 0).symbol == ".");
    assert(tbl_clr.cell(0, 1).symbol == ">" && tbl_clr.cell(0, 2).symbol == "." && tbl_clr.cell(1, 2).symbol == ".");
    assert(tbl_clr.cell(0, 3).symbol == "." && tbl_clr.cell(1, 3).symbol == ".");

    // List HighlightSpacing Always / Never.
    var hs_always_buf = ktui::buffer(ktui::rect(0, 0, 6, 2));
    var hs_unselected = ktui::ListState { .. };
    ktui::render_list(hs_always_buf, hs_always_buf.area,
        ktui::list(items).with_highlight("> ", ktui::style()).with_highlight_spacing(ktui::HighlightSpacing.Always), hs_unselected);
    assert(hs_always_buf.render_to_string() == "  zero\n  one ");

    var hs_never_buf = ktui::buffer(ktui::rect(0, 0, 6, 2));
    var hs_selected = ktui::ListState { selected: 0, .. };
    ktui::render_list(hs_never_buf, hs_never_buf.area,
        ktui::list(items).with_highlight("> ", ktui::styled(ktui::Color.Green)).with_highlight_spacing(ktui::HighlightSpacing.Never),
        hs_selected);
    assert(hs_never_buf.render_to_string() == "zero  \none   " && hs_never_buf.cell(0, 0).style.fg == ktui::Color.Green);

    // Table footer + HighlightSpacing Always / Never.
    let f_hdr_cells = [ktui::raw_text("H")];
    let f_r0 = [ktui::raw_text("r0")];
    let f_r1 = [ktui::raw_text("r1")];
    let f_r2 = [ktui::raw_text("r2")];
    let f_rows = [ktui::text_row(f_r0), ktui::text_row(f_r1), ktui::text_row(f_r2)];
    let f_foot_cells = [ktui::raw_text("F")];
    let f_widths = [ktui::fill()];
    var f_state = ktui::TableState { selected: 2, .. };
    var f_buf = ktui::buffer(ktui::rect(0, 0, 6, 4));
    ktui::render_table(f_buf, f_buf.area,
        ktui::table(f_rows, f_widths).with_table_highlight("> ", ktui::style()).with_header(ktui::text_row(f_hdr_cells)).with_footer(ktui::text_row(f_foot_cells)),
        f_state);
    assert(f_state.offset == 1 && f_buf.cell(2, 1).symbol == "r" && f_buf.cell(3, 1).symbol == "1");
    assert(f_buf.cell(2, 2).symbol == "r" && f_buf.cell(3, 2).symbol == "2");
    assert(f_buf.cell(2, 3).symbol == "F");

    let empty_rows: ktui::Row[0] = [];
    var f_empty_buf = ktui::buffer(ktui::rect(0, 0, 4, 2));
    var f_empty_state = ktui::TableState { .. };
    ktui::render_table(f_empty_buf, f_empty_buf.area,
        ktui::table(empty_rows, f_widths).with_footer(ktui::text_row(f_foot_cells)),
        f_empty_state);
    assert(ktui::contains_bytes(f_empty_buf.render_to_string(), "F"));

    var tbl_never_buf = ktui::buffer(ktui::rect(0, 0, 6, 1));
    var tbl_never_st = ktui::TableState { selected: 0, .. };
    let tn_rows = [ktui::text_row(f_r0)];
    ktui::render_table(tbl_never_buf, tbl_never_buf.area,
        ktui::table(tn_rows, f_widths)
            .with_table_highlight("> ", ktui::styled(ktui::Color.Cyan))
            .with_table_highlight_spacing(ktui::HighlightSpacing.Never),
        tbl_never_st);
    assert(tbl_never_buf.cell(0, 0).symbol == "r" && tbl_never_buf.cell(0, 0).style.fg == ktui::Color.Cyan);

    // Table 2D column/cell selection & Row.top_margin on body and footer.
    let c2_r0 = [ktui::raw_text("a"), ktui::raw_text("b")];
    let c2_r1 = [ktui::raw_text("c"), ktui::raw_text("d")];
    let c2_foot = [ktui::raw_text("f1"), ktui::raw_text("f2")];
    let c2_rows = [
        ktui::text_row(c2_r0),
        ktui::Row { cells: c2_r1, height: 1, top_margin: 1, .. },
    ];
    let c2_widths = [ktui::length(3), ktui::length(3)];
    var c2_state = ktui::TableState { .. };
    c2_state.select_cell(1, 0);
    c2_state.select_next_column(2);
    assert(c2_state.selected_column == 1);
    c2_state.select_previous_column(2);
    assert(c2_state.selected_column == 0);
    c2_state.select_next_column(2);
    var c2_buf = ktui::buffer(ktui::rect(0, 0, 9, 5));
    let c2_tbl = ktui::table(c2_rows, c2_widths)
        .with_footer(ktui::Row { cells: c2_foot, height: 1, top_margin: 1, .. })
        .with_table_highlight("> ", ktui::styled(ktui::Color.Green))
        .with_column_highlight_style(ktui::styled(ktui::Color.Blue))
        .with_cell_highlight_style(ktui::styled(ktui::Color.Yellow));
    ktui::render_table(c2_buf, c2_buf.area, c2_tbl, c2_state);
    assert(c2_buf.cell(6, 0).symbol == "b" && c2_buf.cell(6, 0).style.fg == ktui::Color.Blue);
    assert(c2_buf.cell(2, 2).symbol == "c" && c2_buf.cell(2, 2).style.fg == ktui::Color.Green);
    assert(c2_buf.cell(6, 2).symbol == "d" && c2_buf.cell(6, 2).style.fg == ktui::Color.Yellow);
    assert(c2_buf.cell(2, 4).symbol == "f" && c2_buf.cell(3, 4).symbol == "1");

    // Table horizontal column_offset scrolling (manual offset & auto-scroll to selected_column).
    let hs_hdr = [ktui::raw_text("c0"), ktui::raw_text("c1"), ktui::raw_text("c2")];
    let hs_r0 = [ktui::raw_text("v0"), ktui::raw_text("v1"), ktui::raw_text("v2")];
    let hs_foot = [ktui::raw_text("f0"), ktui::raw_text("f1"), ktui::raw_text("f2")];
    let hs_rows = [ktui::text_row(hs_r0)];
    let hs_w = [ktui::length(6), ktui::length(6), ktui::fill()];
    var hs_manual_st = ktui::TableState { column_offset: 1, .. };
    var hs_buf = ktui::buffer(ktui::rect(0, 0, 8, 3));
    var hs_tbl = ktui::table(hs_rows, hs_w)
        .with_header(ktui::text_row(hs_hdr))
        .with_footer(ktui::text_row(hs_foot))
        .with_column_highlight_style(ktui::styled(ktui::Color.Magenta));
    ktui::render_table(hs_buf, hs_buf.area, hs_tbl, hs_manual_st);
    assert(hs_buf.cell(0, 0).symbol == "c" && hs_buf.cell(1, 0).symbol == "1");
    assert(hs_buf.cell(0, 1).symbol == "v" && hs_buf.cell(1, 1).symbol == "1");
    assert(hs_buf.cell(0, 2).symbol == "f" && hs_buf.cell(1, 2).symbol == "1");

    hs_tbl.auto_scroll_columns = true;
    var hs_auto_st = ktui::TableState { selected_column: 2, .. };
    var hs_auto_buf = ktui::buffer(ktui::rect(0, 0, 9, 3));
    ktui::render_table(hs_auto_buf, hs_auto_buf.area, hs_tbl, hs_auto_st);
    assert(hs_auto_st.column_offset >= 1);
    assert(ktui::contains_bytes(hs_auto_buf.render_to_string(), "v2"));
    assert(hs_auto_buf.cell(7, 1).style.fg == ktui::Color.Magenta);

    // ListState and TableState select_none & scroll_*_by navigation.
    var ls_nav = ktui::ListState { .. }.with_follow_last();
    ls_nav.item_count = 10;
    ls_nav.scroll_down_by(3);
    assert(ls_nav.selected == 9 && !ls_nav.following_last);
    ls_nav.select_none();
    ls_nav.scroll_down_by(3);
    assert(ls_nav.selected == 3 && !ls_nav.following_last);
    ls_nav.scroll_down_by(20);
    assert(ls_nav.selected == 9);
    ls_nav.scroll_up_by(4);
    assert(ls_nav.selected == 5);
    ls_nav.scroll_up_by(10);
    assert(ls_nav.selected == 0);
    ls_nav.select_none();
    assert(ls_nav.selected == -1 && !ls_nav.following_last);
    ls_nav.scroll_up_by(3);
    assert(ls_nav.selected == 0);
    ls_nav.scroll_down_by(2, 0);
    assert(ls_nav.selected == -1);

    var ts_nav = ktui::TableState { .. }.with_follow_last();
    ts_nav.item_count = 8;
    ts_nav.column_count = 5;
    ts_nav.scroll_down_by(4);
    ts_nav.scroll_right_by(3);
    assert(ts_nav.selected == 4 && ts_nav.selected_column == 3 && !ts_nav.following_last);
    ts_nav.scroll_right_by(10, 5);
    assert(ts_nav.selected_column == 4);
    ts_nav.scroll_left_by(2);
    assert(ts_nav.selected_column == 2);
    ts_nav.scroll_up_by(10);
    assert(ts_nav.selected == 0);
    ts_nav.select_none();
    assert(ts_nav.selected == -1 && ts_nav.selected_column == -1 && !ts_nav.following_last);
}

fn test_indicators() {
    var partial = ktui::buffer(ktui::rect(0, 0, 10, 1));
    partial.set_string(0, 0, "abcdefghij", ktui::style());
    ktui::render_gauge(partial, partial.area, ktui::new_gauge(0.01).with_unicode().with_label(""));
    assert(partial.render_to_string() == "▏bcdefghij");
    ktui::render_gauge(partial, partial.area, ktui::new_gauge(0.50).with_label(""));
    assert(partial.render_to_string() == "█████fghij");

    var gauge_buf = ktui::buffer(ktui::rect(0, 0, 8, 1));
    ktui::render_gauge(gauge_buf, gauge_buf.area, ktui::new_gauge(0.5));
    assert(gauge_buf.render_to_string() == "██50%   ");

    var tall_gauge = ktui::buffer(ktui::rect(0, 0, 4, 2));
    ktui::render_gauge(tall_gauge, tall_gauge.area, ktui::new_gauge(1.0));
    assert(tall_gauge.render_to_string() == "████\n100%");

    var spark_buf = ktui::buffer(ktui::rect(0, 0, 3, 1));
    ktui::render_sparkline(spark_buf, spark_buf.area, ktui::sparkline([0, 1, 8]));
    assert(spark_buf.render_to_string() == " ▁█");

    var tall_spark = ktui::buffer(ktui::rect(0, 0, 2, 2));
    let bars = [ktui::sparkline_bar(8).with_sparkline_bar_style(ktui::styled(ktui::Color.Red)),
        ktui::absent_sparkline_bar()];
    let spark = ktui::sparkline_from_bars(bars)
        .with_sparkline_direction(ktui::RenderDirection.RightToLeft)
        .with_absent_value("·", ktui::styled(ktui::Color.DarkGray));
    ktui::render_sparkline(tall_spark, tall_spark.area, spark);
    assert(tall_spark.cell(1, 0).symbol == "█");
    assert(tall_spark.cell(0, 0).symbol == "·");
    assert(tall_spark.cell(1, 0).style.fg == ktui::Color.Red);

    var tabs_buf = ktui::buffer(ktui::rect(0, 0, 9, 1));
    ktui::render_tabs(tabs_buf, tabs_buf.area, ktui::tabs([ktui::raw_line("A"), ktui::raw_line("B")]).select_tab(1));
    assert(tabs_buf.render_to_string() == " A │ B   ");
    assert(tabs_buf.content[5].style.add_modifier == ktui::REVERSED);

    // Gauge edge cases: NaN/negative/over-1, use_unicode=false rounding, contrasting label bg.
    var nan_gauge = ktui::buffer(ktui::rect(0, 0, 6, 1));
    ktui::render_gauge(nan_gauge, nan_gauge.area, ktui::new_gauge(0.0 / 0.0));
    assert(nan_gauge.render_to_string() == "  0%  ");
    nan_gauge.reset();
    ktui::render_gauge(nan_gauge, nan_gauge.area, ktui::new_gauge(-0.5));
    assert(nan_gauge.render_to_string() == "  0%  ");
    nan_gauge.reset();
    ktui::render_gauge(nan_gauge, nan_gauge.area, ktui::new_gauge(1.5));
    assert(nan_gauge.render_to_string() == "█100%█");

    var ascii_gauge = ktui::buffer(ktui::rect(0, 0, 10, 1));
    var ag = ktui::new_gauge(0.39).with_label("x");
    ag.use_unicode = false;
    ktui::render_gauge(ascii_gauge, ascii_gauge.area, ag);
    assert(ascii_gauge.render_to_string() == "████x     ");

    var contrast_gauge = ktui::buffer(ktui::rect(0, 0, 10, 1));
    ktui::render_gauge(contrast_gauge, contrast_gauge.area,
        ktui::new_gauge(1.0).with_gauge_style(ktui::styled(ktui::Color.Green)));
    assert(contrast_gauge.cell(4, 0).style.bg == ktui::Color.Green);

    // LineGauge label keeps base style instead of inheriting filled_style.
    var lg_buf = ktui::buffer(ktui::rect(0, 0, 8, 1));
    ktui::render_line_gauge(lg_buf, lg_buf.area,
        ktui::line_gauge(0.5).with_line_gauge_label(ktui::raw_line("hi")));
    assert(lg_buf.cell(0, 0).style.fg == ktui::Color.Reset);

    // Sparkline takes prefix, scales with floor, handles large u64 safely.
    var sp_prefix = ktui::buffer(ktui::rect(0, 0, 3, 1));
    ktui::render_sparkline(sp_prefix, sp_prefix.area, ktui::sparkline([88, 100, 0, 1000]));
    assert(sp_prefix.render_to_string() == "   ");

    var sp_large = ktui::buffer(ktui::rect(0, 0, 2, 2));
    let big_data: u64[2] = [9000000000000000000, 18000000000000000000];
    ktui::render_sparkline(sp_large, sp_large.area, ktui::sparkline(big_data));
    assert(sp_large.cell(1, 0).symbol == "█");

    // Tabs: highlight_style overrides title style; remaining cell fits the divider after a wide title.
    var tabs_override = ktui::buffer(ktui::rect(0, 0, 5, 1));
    let tab_titles = [
        ktui::styled_line("A", ktui::styled(ktui::Color.Red)),
        ktui::raw_line("界界"),
        ktui::raw_line("C"),
    ];
    ktui::render_tabs(tabs_override, tabs_override.area, ktui::tabs(tab_titles).select_tab(0)
        .with_tabs_padding("", "").with_tabs_highlight_style(ktui::style().bold()));
    assert(tabs_override.cell(0, 0).style.add_modifier == ktui::BOLD);
    assert(tabs_override.cell(4, 0).symbol == "│");

    var zero_max = ktui::buffer(ktui::rect(0, 0, 3, 1));
    ktui::render_sparkline(zero_max, zero_max.area, ktui::sparkline([1, 2, 3]).with_max(0));
    assert(zero_max.render_to_string() == "   ");
    let plain_bars = [ktui::bar(1, "").with_text_value(""), ktui::bar(4, "")];
    var bar_buf = ktui::buffer(ktui::rect(0, 0, 3, 2));
    ktui::render_barchart(bar_buf, bar_buf.area, ktui::bar_chart(plain_bars).with_max(0));
    assert(bar_buf.render_to_string() == "█ 4\n   ");
    // Sparkline with custom 3-level bar_set scales across levels 0..2.
    var sp_custom = ktui::buffer(ktui::rect(0, 0, 3, 1));
    let three_bars = [" ", "▄", "█"];
    ktui::render_sparkline(sp_custom, sp_custom.area,
        ktui::sparkline([0, 5, 10]).with_sparkline_bar_set(three_bars));
    assert(sp_custom.render_to_string() == " ▄█");

    // LineGauge wide-char label truncation does not break right-side progress bar styles.
    var lg_wide = ktui::buffer(ktui::rect(0, 0, 4, 1));
    ktui::render_line_gauge(lg_wide, lg_wide.area,
        ktui::line_gauge(1.0).with_line_gauge_label(ktui::raw_line("abc界")));
    assert(lg_wide.cell(3, 0).symbol == " " && lg_wide.cell(3, 0).style.fg == ktui::Color.Reset);

    // Tabs padding, divider, style, and highlight_style builders.
    var tabs_pad_buf = ktui::buffer(ktui::rect(0, 0, 12, 1));
    let pad_titles = [ktui::raw_line("A"), ktui::raw_line("B")];
    let padded_tabs = ktui::tabs(pad_titles)
        .select_tab(1)
        .with_tabs_padding("[", "]")
        .with_tabs_divider(" / ")
        .with_tabs_style(ktui::styled(ktui::Color.Gray))
        .with_tabs_highlight_style(ktui::styled(ktui::Color.Yellow).bold());
    ktui::render_tabs(tabs_pad_buf, tabs_pad_buf.area, padded_tabs);
    assert(tabs_pad_buf.render_to_string() == "[A] / [B]   ");
    assert(tabs_pad_buf.cell(6, 0).style.fg == ktui::Color.Gray &&
        tabs_pad_buf.cell(7, 0).style.fg == ktui::Color.Yellow &&
        tabs_pad_buf.cell(8, 0).style.fg == ktui::Color.Gray);
    assert(tabs_pad_buf.cell(4, 0).symbol == "/" && tabs_pad_buf.cell(4, 0).style.fg == ktui::Color.Gray);

    // Truncated padded tab still highlights its rendered prefix without drawing divider.
    var tabs_trunc_buf = ktui::buffer(ktui::rect(0, 0, 2, 1));
    ktui::render_tabs(tabs_trunc_buf, tabs_trunc_buf.area,
        ktui::tabs(pad_titles).select_tab(0).with_tabs_padding("[", "]")
            .with_tabs_highlight_style(ktui::styled(ktui::Color.Cyan)));
    assert(tabs_trunc_buf.render_to_string() == "[A");
    assert(tabs_trunc_buf.cell(0, 0).style.fg == ktui::Color.Reset &&
        tabs_trunc_buf.cell(1, 0).style.fg == ktui::Color.Cyan);

    // gauge_percent clamps 0..100.
    var gp_buf = ktui::buffer(ktui::rect(0, 0, 6, 1));
    ktui::render_gauge(gp_buf, gp_buf.area, ktui::gauge_percent(50));
    assert(gp_buf.render_to_string() == "█50%  ");
    gp_buf.reset();
    ktui::render_gauge(gp_buf, gp_buf.area, ktui::gauge_percent(-10));
    assert(gp_buf.render_to_string() == "  0%  ");
    gp_buf.reset();
    ktui::render_gauge(gp_buf, gp_buf.area, ktui::gauge_percent(150));
    assert(gp_buf.render_to_string() == "█100%█");
}

fn test_line_gauge_and_scroll_state() {
    var line_buf = ktui::buffer(ktui::rect(0, 0, 10, 1));
    let gauge = ktui::line_gauge(0.5)
        .with_line_gauge_symbols("=", "-")
        .with_line_gauge_label(ktui::raw_line("ok"));
    ktui::render_line_gauge(line_buf, line_buf.area, gauge);
    assert(line_buf.render_to_string() == "ok ===----");

    var state = ktui::scrollbar_state(20).with_scroll_viewport(5).with_scroll_position(19);
    assert(state.position == 19 && state.is_at_scroll_end());
    state.previous_scroll();
    assert(state.position == 18);
    state.next_scroll();
    assert(state.position == 15 && state.is_at_scroll_end());
    state.previous_scroll();
    assert(state.position == 14);
    state.next_scroll();
    assert(state.position == 15);
    state.first_scroll();
    assert(state.position == 0);
    state.last_scroll();
    assert(state.position == 15);

    var frame_buf = ktui::buffer(ktui::rect(0, 0, 1, 6));
    ktui::render_scrollbar_state(frame_buf, frame_buf.area, ktui::Scrollbar { .. }, state);
    var thumbs = 0;
    for cell in frame_buf.content { if cell.symbol == "█" { thumbs++; } }
    assert(thumbs == 1);
}

fn test_charts_and_canvas() {
    var bars_buf = ktui::buffer(ktui::rect(0, 0, 4, 3));
    ktui::render_barchart(bars_buf, bars_buf.area, ktui::bar_chart([ktui::bar(8, "x")]));
    assert(bars_buf.content[0].symbol == "█" && bars_buf.cell(0, 1).symbol == "8");
    assert(bars_buf.cell(0, 2).symbol == "x");

    var chart_buf = ktui::buffer(ktui::rect(0, 0, 24, 8));
    let points = [ktui::DataPoint { 0.0, 0.0 }, ktui::DataPoint { 1.0, 1.0 }];
    let datasets = [ktui::line_dataset(points, ktui::styled(ktui::Color.Cyan))];
    let x_axis = ktui::axis(0.0, 1.0);
    let y_axis = ktui::axis(0.0, 1.0);
    datasets[0] = datasets[0].named_dataset("requests");
    let titled_x = x_axis.with_axis_title(ktui::raw_line("time")).with_axis_style(ktui::styled(ktui::Color.Yellow));
    let titled_y = y_axis.with_axis_title(ktui::raw_line("load"));
    let c = ktui::chart(datasets).with_axes(titled_x, titled_y).with_legend(ktui::Alignment.Left);
    ktui::render_chart(chart_buf, chart_buf.area, c);
    var changed = 0;
    for cell in chart_buf.content { if cell.symbol != " " { changed++; } }
    assert(changed > 0);

    var canvas_buf = ktui::buffer(ktui::rect(0, 0, 4, 4));
    ktui::render_canvas(canvas_buf, canvas_buf.area, ktui::canvas(0.0, 1.0, 0.0, 1.0)) { ctx =>
        ctx.draw_line(ktui::DataPoint { 0.0, 0.0 }, ktui::DataPoint { 1.0, 1.0 }, ktui::style());
    };
    changed = 0;
    for cell in canvas_buf.content { if cell.symbol != " " { changed++; } }
    assert(changed > 0);
    assert(ktui::contains_bytes(chart_buf.render_to_string(), "requests"));
    assert(ktui::contains_bytes(chart_buf.render_to_string(), "time"));
    assert(ktui::contains_bytes(chart_buf.render_to_string(), "load"));

    var shape_buf = ktui::buffer(ktui::rect(0, 0, 12, 6));
    ktui::render_canvas(shape_buf, shape_buf.area, ktui::canvas(0.0, 10.0, 0.0, 10.0)) { ctx =>
        ctx.draw(ktui::CanvasCircle { center: ktui::DataPoint { 5.0, 5.0 }, radius: 3.0, .. });
        ctx.draw_grid(5.0, 5.0, ktui::styled(ktui::Color.DarkGray));
    };
    changed = 0;
    for cell in shape_buf.content { if cell.symbol != " " { changed++; } }
    assert(changed > 4);

    var scroll_buf = ktui::buffer(ktui::rect(0, 0, 1, 6));
    ktui::render_scrollbar(scroll_buf, scroll_buf.area, ktui::Scrollbar { content_length: 20, viewport_length: 6, .. });
    assert(scroll_buf.cell(0, 0).symbol == "▲");
    assert(scroll_buf.cell(0, 5).symbol == "▼");

    // Braille exact dot mapping (4 corners in a 1x1 cell).
    var br = ktui::buffer(ktui::rect(0, 0, 1, 1));
    ktui::draw_braille(br, 0, 0, 0, 3, ktui::style());
    assert(br.cell(0, 0).symbol == "⡀");
    br.reset();
    ktui::draw_braille(br, 0, 0, 1, 3, ktui::style());
    assert(br.cell(0, 0).symbol == "⢀");
    br.reset();
    ktui::draw_braille(br, 0, 0, 0, 0, ktui::style());
    assert(br.cell(0, 0).symbol == "⠁");
    br.reset();
    ktui::draw_braille(br, 0, 0, 1, 0, ktui::style());
    assert(br.cell(0, 0).symbol == "⠈");

    // Chart Y-axis bottom-to-top, X-axis right-aligned last label, out-of-bounds scatter, clipping, NaN break.
    var axis_chart = ktui::buffer(ktui::rect(0, 0, 14, 4));
    let x_labels = [ktui::raw_line("0"), ktui::raw_line("10")];
    let y_labels = [ktui::raw_line("lo"), ktui::raw_line("hi")];
    let empty_ds: ktui::Dataset[0] = [];
    let ch = ktui::chart(empty_ds).with_axes(
        ktui::axis(0.0, 10.0).with_axis_labels(x_labels),
        ktui::axis(0.0, 10.0).with_axis_labels(y_labels));
    ktui::render_chart(axis_chart, axis_chart.area, ch);
    assert(axis_chart.cell(0, 0).symbol == "h" && axis_chart.cell(0, 1).symbol == "l" && axis_chart.cell(2, 2).symbol == "└");
    assert(axis_chart.cell(12, 3).symbol == "1" && axis_chart.cell(13, 3).symbol == "0");

    var oob_chart = ktui::buffer(ktui::rect(0, 0, 4, 2));
    let oob_pts = [ktui::DataPoint { -0.5, 0.5 }, ktui::DataPoint { 2.0, 0.5 }];
    let oob_ds = [ktui::scatter_dataset(oob_pts, ktui::style())];
    ktui::render_chart(oob_chart, oob_chart.area,
        ktui::chart(oob_ds).with_axes(ktui::axis(0.0, 1.0), ktui::axis(0.0, 1.0)));
    for cell in oob_chart.content { assert(cell.symbol == " "); }

    var clip_chart = ktui::buffer(ktui::rect(0, 0, 4, 2));
    let clip_pts = [
        ktui::DataPoint { -1000000.0, 0.5 }, ktui::DataPoint { 1000000.0, 0.5 },
        ktui::DataPoint { 0.0 / 0.0, 0.0 }, ktui::DataPoint { 0.5, 2.0 },
    ];
    let clip_ds = [ktui::line_dataset(clip_pts, ktui::style())];
    ktui::render_chart(clip_chart, clip_chart.area,
        ktui::chart(clip_ds).with_axes(ktui::axis(0.0, 1.0), ktui::axis(0.0, 1.0)));
    assert(clip_chart.cell(0, 1).symbol != " " && clip_chart.cell(3, 1).symbol != " ");

    var nan_break_chart = ktui::buffer(ktui::rect(0, 0, 5, 1));
    let nan_pts = [
        ktui::DataPoint { 0.0, 0.5 },
        ktui::DataPoint { 0.0 / 0.0, 0.5 },
        ktui::DataPoint { 1.0, 0.5 },
    ];
    var nan_ds = [ktui::line_dataset(nan_pts, ktui::style())];
    nan_ds[0].marker = ktui::Marker.Dot;
    ktui::render_chart(nan_break_chart, nan_break_chart.area,
        ktui::chart(nan_ds).with_axes(ktui::axis(0.0, 1.0), ktui::axis(0.0, 1.0)));
    assert(nan_break_chart.cell(0, 0).symbol == "•" && nan_break_chart.cell(2, 0).symbol == " " && nan_break_chart.cell(4, 0).symbol == "•");

    var rev_chart = ktui::buffer(ktui::rect(0, 0, 4, 2));
    ktui::render_chart(rev_chart, rev_chart.area,
        ktui::chart(clip_ds).with_axes(ktui::axis(1.0, 0.0), ktui::axis(0.0, 1.0)));
    for cell in rev_chart.content { assert(cell.symbol == " "); }

    // A ratio just below one must stay at seven eighths, even above 2^53.
    var near_full_bar = ktui::buffer(ktui::rect(0, 0, 3, 2));
    var near_bar = ktui::bar(9999999999999999, "a");
    near_bar.text = "x";
    let bc_bars = [near_bar];
    var bc = ktui::bar_chart(bc_bars);
    bc.max = 10000000000000000;
    bc.bar_width = 3;
    ktui::render_barchart(near_full_bar, near_full_bar.area, bc);
    assert(near_full_bar.cell(0, 0).symbol == "▇");

    // Scrollbar thumb reaches end at max scroll_position, and 2-row scrollbar has no room for a track.
    var sb_end_buf = ktui::buffer(ktui::rect(0, 0, 1, 6));
    ktui::render_scrollbar(sb_end_buf, sb_end_buf.area,
        ktui::Scrollbar { content_length: 20, viewport_length: 5, position: 15, .. });
    assert(sb_end_buf.cell(0, 4).symbol == "█");

    var sb_short = ktui::buffer(ktui::rect(0, 0, 1, 2));
    ktui::render_scrollbar(sb_short, sb_short.area,
        ktui::Scrollbar { content_length: 10, viewport_length: 2, position: 0, .. });
    assert(sb_short.render_to_string() == " \n ");

    // BarChart: BarChart.bar_style applies to default bars, and wide value/label clip to column width.
    var bc_style_buf = ktui::buffer(ktui::rect(0, 0, 4, 3));
    let bc_items = [ktui::bar(5, "toolong"), ktui::bar(5, "b")];
    var bc_styled = ktui::bar_chart(bc_items);
    bc_styled.bar_style = ktui::styled(ktui::Color.Magenta);
    ktui::render_barchart(bc_style_buf, bc_style_buf.area, bc_styled);
    assert(bc_style_buf.cell(0, 1).style.fg == ktui::Color.Magenta);
    assert(bc_style_buf.cell(1, 2).symbol == " " && bc_style_buf.cell(2, 2).symbol == "b");

    // Canvas: circle with offscreen center crossing viewport draws arc; completely offscreen circle draws nothing;
    // reversed grid bounds draw nothing.
    var arc_buf = ktui::buffer(ktui::rect(0, 0, 6, 4));
    ktui::render_canvas(arc_buf, arc_buf.area, ktui::canvas(0.0, 10.0, 0.0, 10.0)) { ctx =>
        ctx.draw_circle(ktui::DataPoint { -2.0, 5.0 }, 5.0, ktui::style());
    };
    var arc_cells = 0;
    for cell in arc_buf.content { if cell.symbol != " " { arc_cells++; } }
    assert(arc_cells > 0);

    var off_circle = ktui::buffer(ktui::rect(0, 0, 4, 4));
    ktui::render_canvas(off_circle, off_circle.area, ktui::canvas(0.0, 10.0, 0.0, 10.0)) { ctx =>
        ctx.draw_circle(ktui::DataPoint { -10.0, 5.0 }, 2.0, ktui::style());
        ctx.draw_grid(1.0, 1.0, ktui::style());
    };
    for cell in off_circle.content { if cell.symbol != " " { /* grid only */ } }
    var off_only = ktui::buffer(ktui::rect(0, 0, 4, 4));
    ktui::render_canvas(off_only, off_only.area, ktui::canvas(0.0, 10.0, 0.0, 10.0)) { ctx =>
        ctx.draw_circle(ktui::DataPoint { -10.0, 5.0 }, 2.0, ktui::style());
    };
    for cell in off_only.content { assert(cell.symbol == " "); }

    // ScrollbarState without explicit viewport_content_length reaches end only at last_scroll(), and next_scroll clamps.
    var sb_no_vp = ktui::scrollbar_state(20).with_scroll_position(10);
    var sb_nv_buf = ktui::buffer(ktui::rect(0, 0, 1, 6));
    ktui::render_scrollbar_state(sb_nv_buf, sb_nv_buf.area, ktui::Scrollbar { .. }, sb_no_vp);
    assert(sb_nv_buf.cell(0, 4).symbol != "█");
    sb_no_vp.last_scroll();
    sb_no_vp.next_scroll();
    assert(sb_no_vp.position == 19);
    sb_nv_buf.reset();
    ktui::render_scrollbar_state(sb_nv_buf, sb_nv_buf.area, ktui::Scrollbar { .. }, sb_no_vp);
    assert(sb_nv_buf.cell(0, 4).symbol == "█");

    // Chart high-coordinate narrow rect (no u16 overflow) and right-aligned legend flush to right edge.
    var high_chart_buf = ktui::buffer(ktui::rect(65532, 65534, 3, 1));
    let high_y_labels = [ktui::raw_line("1000")];
    let high_y_axis = ktui::axis(0.0, 1.0).with_axis_labels(high_y_labels).with_axis_title(ktui::raw_line("Y"));
    ktui::render_chart(high_chart_buf, high_chart_buf.area,
        ktui::chart(empty_ds).with_axes(ktui::axis(0.0, 1.0), high_y_axis));

    var rlegend_buf = ktui::buffer(ktui::rect(0, 0, 10, 4));
    let rlegend_ds = [ktui::line_dataset(points, ktui::styled(ktui::Color.Cyan)).named_dataset("CPU")];
    ktui::render_chart(rlegend_buf, rlegend_buf.area,
        ktui::chart(rlegend_ds).with_axes(ktui::axis(0.0, 1.0), ktui::axis(0.0, 1.0)).with_legend(ktui::Alignment.Right));
    assert(rlegend_buf.cell(9, 0).symbol == "U");

    var overlay = ktui::buffer(ktui::rect(2, 3, 10, 5));
    overlay.set_style(overlay.area, ktui::style().on(ktui::Color.Yellow));
    let point = [ktui::DataPoint { 0.0, 0.0 }];
    let named = [ktui::scatter_dataset(point, ktui::styled(ktui::Color.Cyan).bold())
        .named_dataset(ktui::styled_line("CPU", ktui::styled(ktui::Color.Red)))];
    let graph = ktui::chart(named).with_axes(ktui::axis(0.0, 1.0), ktui::axis(0.0, 1.0))
        .with_hidden_legend_constraints(ktui::percentage(100), ktui::percentage(100));
    ktui::render_chart(overlay, overlay.area, graph);
    assert(overlay.cell(2, 7).style.fg == ktui::Color.Cyan && overlay.cell(2, 7).style.bg == ktui::Color.Reset);
    assert(overlay.cell(2, 7).style.effective_modifiers() == 0);
    assert(overlay.cell(8, 4).symbol == "C" && overlay.cell(8, 4).style.effective_modifiers() == ktui::BOLD);
    assert(overlay.cell(8, 4).style.bg == ktui::Color.Yellow);

    // Chart clip_segment endpoint clamping & Canvas draw_circle huge radius guard.
    var clip_prec = ktui::buffer(ktui::rect(0, 0, 4, 2));
    let clip_prec_pts = [ktui::DataPoint { -1000.0, 0.5 }, ktui::DataPoint { 1000.3, 0.5 }];
    let clip_prec_ds = [ktui::line_dataset(clip_prec_pts, ktui::style())];
    ktui::render_chart(clip_prec, clip_prec.area,
        ktui::chart(clip_prec_ds).with_axes(ktui::axis(0.1, 0.3), ktui::axis(0.0, 1.0)));
    assert(clip_prec.cell(0, 1).symbol != " " && clip_prec.cell(3, 1).symbol != " ");

    var huge_circle = ktui::buffer(ktui::rect(0, 0, 4, 4));
    ktui::render_canvas(huge_circle, huge_circle.area, ktui::canvas(0.0, 10.0, 0.0, 10.0)) { ctx =>
        ctx.draw_circle(ktui::DataPoint { -1.0e20, 5.0 }, 1.0e20 + 5.0, ktui::style());
    };

    // Chart Y-axis labels respect alignment while drawing the axis before graph.x.
    var ry_buf = ktui::buffer(ktui::rect(0, 0, 10, 4));
    let ry_labels = [ktui::raw_line("0").aligned_line(ktui::Alignment.Right), ktui::raw_line("100").aligned_line(ktui::Alignment.Right)];
    ktui::render_chart(ry_buf, ry_buf.area,
        ktui::chart(empty_ds).with_axes(ktui::axis(0.0, 1.0), ktui::axis(0.0, 100.0).with_axis_labels(ry_labels).with_labels_alignment(ktui::Alignment.Right)));
    assert(ry_buf.cell(2, 3).symbol == "0" && ry_buf.cell(3, 3).symbol == "│");

    // Scrollbar symbol sets and independent arrow styles.
    var sb_sym_buf = ktui::buffer(ktui::rect(0, 0, 1, 6));
    let sb_sym = ktui::Scrollbar { content_length: 20, viewport_length: 5, .. }
    .with_scrollbar_symbols(ktui::DOUBLE_VERTICAL_SCROLLBAR_SET)
    .with_scrollbar_arrow_styles(ktui::styled(ktui::Color.Red), ktui::styled(ktui::Color.Blue));
    ktui::render_scrollbar(sb_sym_buf, sb_sym_buf.area, sb_sym);
    assert(sb_sym_buf.cell(0, 0).symbol == "▲" && sb_sym_buf.cell(0, 0).style.fg == ktui::Color.Red);
    assert(sb_sym_buf.cell(0, 5).symbol == "▼" && sb_sym_buf.cell(0, 5).style.fg == ktui::Color.Blue);
    assert(sb_sym_buf.cell(0, 4).symbol == "║");

    // Horizontal BarChart with labels, filled bars, fractional eighths, and values.
    var hbc_buf = ktui::buffer(ktui::rect(0, 0, 12, 3));
    let hbc_bars = [ktui::bar(5, "A"), ktui::bar(10, "B")];
    ktui::render_barchart(hbc_buf, hbc_buf.area,
        ktui::bar_chart(hbc_bars).with_barchart_direction(ktui::Direction.Horizontal).with_value_at_start(false));
    assert(hbc_buf.cell(0, 0).symbol == "A" && hbc_buf.cell(2, 0).symbol == "█" && hbc_buf.cell(6, 0).symbol == "5");
    assert(hbc_buf.cell(0, 2).symbol == "B" && hbc_buf.cell(10, 2).symbol == "1" && hbc_buf.cell(11, 2).symbol == "0");

    var hbc_frac = ktui::buffer(ktui::rect(0, 0, 7, 1));
    let hbc_frac_bars = [ktui::bar(25, "A")];
    var hbc_f = ktui::bar_chart(hbc_frac_bars).with_barchart_direction(ktui::Direction.Horizontal).with_value_at_start(false);
    hbc_f.max = 100;
    ktui::render_barchart(hbc_frac, hbc_frac.area, hbc_f);
    assert(hbc_frac.cell(2, 0).symbol == "█" && hbc_frac.cell(3, 0).symbol == "▎" &&
        hbc_frac.cell(4, 0).symbol == "2" && hbc_frac.cell(5, 0).symbol == "5");

    // Grouped vertical and horizontal BarChart (BarGroup).
    let g1_bars = [ktui::bar(5, "a"), ktui::bar(10, "b")];
    let g2_bars = [ktui::bar(4, "c"), ktui::bar(8, "d")];
    let v_groups = [
        ktui::bar_group(g1_bars).with_group_label(ktui::raw_line("G1")),
        ktui::bar_group(g2_bars).with_group_label(ktui::raw_line("G2")),
    ];
    var vgrp_buf = ktui::buffer(ktui::rect(0, 0, 10, 6));
    ktui::render_barchart(vgrp_buf, vgrp_buf.area,
        ktui::bar_chart_from_groups(v_groups).with_group_gap(2));
    assert(vgrp_buf.cell(0, 4).symbol == "a" && vgrp_buf.cell(2, 4).symbol == "b");
    assert(vgrp_buf.cell(6, 4).symbol == "c" && vgrp_buf.cell(8, 4).symbol == "d");
    assert(vgrp_buf.cell(0, 5).symbol == "G" && vgrp_buf.cell(1, 5).symbol == "1");
    assert(vgrp_buf.cell(6, 5).symbol == "G" && vgrp_buf.cell(7, 5).symbol == "2");

    let hg1_bars = [ktui::bar(5, "a")];
    let hg2_bars = [ktui::bar(10, "b")];
    let h_groups = [
        ktui::bar_group(hg1_bars).with_group_label(ktui::raw_line("G1")),
        ktui::bar_group(hg2_bars).with_group_label(ktui::raw_line("G2")),
    ];
    var hgrp_buf = ktui::buffer(ktui::rect(0, 0, 10, 6));
    ktui::render_barchart(hgrp_buf, hgrp_buf.area,
        ktui::bar_chart_from_groups(h_groups)
            .with_barchart_direction(ktui::Direction.Horizontal).with_value_at_start(false)
            .with_group_gap(1));
    assert(hgrp_buf.cell(0, 0).symbol == "a" && hgrp_buf.cell(2, 0).symbol == "█");
    assert(hgrp_buf.cell(2, 1).symbol == "G" && hgrp_buf.cell(3, 1).symbol == "1");
    assert(hgrp_buf.cell(0, 3).symbol == "b" && hgrp_buf.cell(2, 3).symbol == "█");
    assert(hgrp_buf.cell(2, 4).symbol == "G" && hgrp_buf.cell(3, 4).symbol == "2");

    // Marker.HalfBlock composition on Canvas: top-only, bottom-only, same-color full block, dual-color, overwrite.
    var hb_buf = ktui::buffer(ktui::rect(0, 0, 5, 1));
    ktui::render_canvas(hb_buf, hb_buf.area,
        ktui::canvas(0.0, 4.0, 0.0, 1.0).with_canvas_marker(ktui::Marker.HalfBlock)) { ctx =>
        ctx.draw_point(0.0, 1.0, ktui::styled(ktui::Color.Red));
        ctx.draw_point(1.0, 0.0, ktui::styled(ktui::Color.Blue));
        ctx.draw_point(2.0, 1.0, ktui::styled(ktui::Color.Green));
        ctx.draw_point(2.0, 0.0, ktui::styled(ktui::Color.Green));
        ctx.draw_point(3.0, 1.0, ktui::styled(ktui::Color.Red));
        ctx.draw_point(3.0, 0.0, ktui::styled(ktui::Color.Blue));
        ctx.draw_point(4.0, 1.0, ktui::styled(ktui::Color.Yellow));
        ctx.draw_point(4.0, 0.0, ktui::styled(ktui::Color.Yellow));
        ctx.draw_point(4.0, 0.0, ktui::styled(ktui::Color.Magenta));
    };
    assert(hb_buf.cell(0, 0).symbol == "▀" && hb_buf.cell(0, 0).style.fg == ktui::Color.Red);
    assert(hb_buf.cell(1, 0).symbol == "▄" && hb_buf.cell(1, 0).style.fg == ktui::Color.Blue);
    assert(hb_buf.cell(2, 0).symbol == "█" && hb_buf.cell(2, 0).style.fg == ktui::Color.Green);
    assert(hb_buf.cell(3, 0).symbol == "▀" && hb_buf.cell(3, 0).style.fg == ktui::Color.Red &&
        hb_buf.cell(3, 0).style.bg == ktui::Color.Blue);
    assert(hb_buf.cell(4, 0).symbol == "▀" && hb_buf.cell(4, 0).style.fg == ktui::Color.Yellow &&
        hb_buf.cell(4, 0).style.bg == ktui::Color.Magenta);

    // Marker.HalfBlock on Chart (scatter + line + legend marker).
    var hb_chart = ktui::buffer(ktui::rect(0, 0, 10, 3));
    let hb_pts = [ktui::DataPoint { 0.0, 0.0 }, ktui::DataPoint { 1.0, 0.0 }];
    var hb_ds = [ktui::line_dataset(hb_pts, ktui::styled(ktui::Color.Cyan)).named_dataset("HB")];
    hb_ds[0].marker = ktui::Marker.HalfBlock;
    ktui::render_chart(hb_chart, hb_chart.area,
        ktui::chart(hb_ds).with_axes(ktui::axis(0.0, 1.0), ktui::axis(0.0, 1.0)).with_legend(ktui::Alignment.Left));
    assert(hb_chart.cell(0, 0).symbol == "▀" && hb_chart.cell(2, 0).symbol == "H");
    assert(hb_chart.cell(0, 2).symbol == "▄" && hb_chart.cell(9, 2).symbol == "▄");

    // Canvas draw_label: in-bounds text, right-edge clipping, out-of-bounds ignored.
    var lbl_buf = ktui::buffer(ktui::rect(0, 0, 6, 3));
    ktui::render_canvas(lbl_buf, lbl_buf.area, ktui::canvas(0.0, 5.0, 0.0, 2.0)) { ctx =>
        ctx.draw_label(0.0, 2.0, ktui::styled_line("hi", ktui::styled(ktui::Color.Green)));
        ctx.draw_label(4.0, 0.0, ktui::raw_line("clip"));
        ctx.draw_label(-1.0, 1.0, ktui::raw_line("no"));
    };
    assert(lbl_buf.cell(0, 0).symbol == "h" && lbl_buf.cell(1, 0).symbol == "i" &&
        lbl_buf.cell(0, 0).style.fg == ktui::Color.Green);
    assert(lbl_buf.cell(4, 2).symbol == "c" && lbl_buf.cell(5, 2).symbol == "l");
}

fn test_text_widgets() {
    var terminal = ktui::Terminal { .. };
    ktui::terminal(terminal, 10, 4);
    defer ktui::restore(terminal);
    assert(terminal.draw() { frame =>
        frame.render_widget(ktui::raw_line("R").aligned_line(ktui::Alignment.Right), ktui::rect(0, 0, 4, 1));
        frame.render_widget(ktui::styled_span("span", ktui::styled(ktui::Color.Red)), ktui::rect(0, 1, 4, 1));
        frame.render_widget(ktui::raw_text("one\ntwo"), ktui::rect(0, 2, 3, 2));
        frame.render_widget("ok", ktui::rect(8, 0, 2, 1));
        frame.render_widget(ktui::styled_span("a", ktui::style().on(ktui::Color.Green)), ktui::rect(5, 1, 4, 1));
    });
    assert(terminal.current.render_to_string() == "   R    ok\nspan a    \none       \ntwo       ");
    assert(terminal.current.cell(5, 1).style.bg == ktui::Color.Green);
    assert(terminal.current.cell(6, 1).style.bg == ktui::Color.Reset);
}

fn test_terminal() {
    var terminal = ktui::Terminal { .. };
    ktui::terminal(terminal, 8, 1);
    defer ktui::restore(terminal);
    assert(terminal.draw() { frame => frame.render_widget("hello"); });
    assert(terminal.current.render_to_string() == "hello   ");
    assert(terminal.output.len > 6);
    assert(terminal.draw() { frame => frame.render_widget("hello"); });
    assert(terminal.output.len == 0);
}

fn check_migration_helpers() {
    var cell = ktui::Cell { symbol: "x", skip: true, .. };
    cell.reset();
    assert(cell == ktui::Cell { .. });
    assert(ktui::Direction.Horizontal.perpendicular() == ktui::Direction.Vertical);
    assert(ktui::proportional_padding(5) == ktui::symmetric_padding(10, 5));
    assert(ktui::horizontal_padding(0) == ktui::zero_padding());
    assert(ktui::vertical_padding(1).top == ktui::uniform_padding(1).right);
    let line, ok = ktui::into_single_line("alpha\r\n");
    assert(ok && line == "alpha");
    let multiline, single = ktui::into_single_line("a\nb\n");
    assert(!single && multiline == "a\nb\n");
    for symbol in ["​", "　", "\r\n", " "] {
        assert(ktui::StyledGrapheme { symbol, ktui::style() }.is_whitespace());
    }
    assert(!ktui::StyledGrapheme { " ", ktui::style() }.is_whitespace());
    let palette = ktui::accented_palette([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13]);
    let neutral = ktui::non_accented_palette([0, 1, 2, 3, 4, 5, 6, 7, 8, 9]);
    assert(palette.a700 == ktui::color_from_u32(13) && neutral.c900 == palette.c900);
    assert(ktui::ScrollbarOrientation.HorizontalTop.is_horizontal());
    assert(ktui::ScrollbarOrientation.VerticalRight.is_vertical());
    var scroll = ktui::ScrollbarState { .. };
    assert(scroll.is_at_start());
    let gauge = ktui::line_gauge(0.5).with_gauge_style(ktui::styled(ktui::Color.Red).on(ktui::Color.Blue));
    assert(gauge.filled_style.fg == ktui::Color.Red && gauge.unfilled_style.fg == ktui::Color.Blue);
    var selection = ktui::TableState { .. };
    selection.select_cell(2, 1);
    let r, c, selected = selection.selected_cell();
    assert(selected && r == 2 && c == 1);
    let cells = [ktui::table_cell(ktui::raw_text("ABCDE")).with_column_span(2), ktui::table_cell(ktui::raw_text("z"))];
    let rows = [ktui::cell_row(cells)];
    let widths = [ktui::length(2), ktui::length(2), ktui::length(1)];
    var buf = ktui::buffer(ktui::rect(0, 0, 4, 1));
    var state = ktui::TableState { column_offset: 1, .. };
    ktui::render_table(buf, buf.area, ktui::table(rows, widths), state);
    assert(buf.render_to_string() == "AB z");
    let big: u64 = 18446744073709551615;
    assert(ktui::spark_ticks(ktui::sparkline_bar(big - 1), big, 524280) == 524279);
    let bars = [ktui::absent_sparkline_bar(), ktui::absent_sparkline_bar(),
        ktui::sparkline_bar(1).with_sparkline_bar_style(ktui::styled(ktui::Color.Blue)),
        ktui::sparkline_bar(0).with_sparkline_bar_style(ktui::styled(ktui::Color.Red))];
    buf.reset();
    ktui::render_sparkline(buf, buf.area, ktui::sparkline_from_bars(bars)
        .with_marker(ktui::Marker.Quadrant).with_absent_value("!", ktui::style()));
    assert(buf.render_to_string() == "!▌  " && buf.cell(1, 0).style.fg == ktui::Color.Red);
}

fn main() {
    check_migration_helpers();
    test_shadow_and_polygon();
    test_steep_fill();
    test_positioned_titles();
    test_block_and_paragraph();
    test_list_and_table();
    test_indicators();
    test_line_gauge_and_scroll_state();
    test_charts_and_canvas();
    test_text_widgets();
    test_terminal();
    print("widget tests passed");
}

fn test_shadow_and_polygon() {
    var buf = ktui::buffer(ktui::rect(0, 0, 8, 5));
    let base = ktui::rect(1, 1, 5, 2);
    buf.set_string(0, 0, "abcdefgh", ktui::style().on(ktui::color_from_u32(0x234567)));
    let shadow = ktui::Shadow { offset: ktui::Offset { -1, -1 }, dimmed: true, .. };
    buf.render_shadow_with(base, shadow) { translated, original, b =>
        assert(translated == ktui::rect(0, 0, 5, 2) && original == base);
        b.set_symbol(1, 0, "#");
    };
    assert(buf.symbol_at(0, 0) == "a" && buf.symbol_at(1, 0) == "#");
    assert(buf.cell(0, 0).style.bg == ktui::color_from_u32(0x112233));
    assert(buf.cell(0, 1).style.bg == ktui::Color.Black && buf.cell(1, 1).style.bg == ktui::Color.Reset);
    buf.reset();
    ktui::render_canvas(buf, buf.area, ktui::canvas(0.0, 7.0, 0.0, 4.0).with_canvas_marker(ktui::Marker.Block)) { ctx =>
        let pts = [ktui::DataPoint { -2.0, 1.0 }, ktui::DataPoint { 5.0, 1.0 },
                   ktui::DataPoint { 5.0, 3.0 }, ktui::DataPoint { -2.0, 3.0 }];
        ctx.draw(ktui::CanvasArea { vertices: pts, fill: true, .. });
        ctx.draw(ktui::CanvasArea { vertices: pts[..0], .. });
        ctx.draw(ktui::CanvasFilledLine { from: ktui::DataPoint { 7.0, 4.0 }, to: ktui::DataPoint { 7.0, 3.0 }, baseline: 0.0, .. });
    };
    for y in 5 {
        for x in 8 {
            let filled = (y >= 1 && y <= 3 && x < 6) || x == 7;
            assert(buf.symbol_at(x, y) == (if filled { "█" } else { " " }));
        }
    }
}

// The baseline crosses the segment at the column change. The first column
// owns the Bresenham tie, but the baseline must be painted on both sides.
fn test_steep_fill() {
    let area = ktui::rect(3, 2, 2, 7);
    let chart = ktui::canvas(0.0, 1.0, 0.0, 6.0).with_canvas_marker(ktui::Marker.Block);
    let a = ktui::DataPoint { 0.0, 6.0 };
    let b = ktui::DataPoint { 1.0, 0.0 };
    for reverse in [false, true] {
        var buf = ktui::buffer(area);
        ktui::render_canvas(buf, area, chart) { ctx =>
            let from = if reverse { b } else { a };
            let to = if reverse { a } else { b };
            ctx.draw_filled_line(from, to, 3.0, ktui::styled(ktui::Color.Red));
        };
        for y in 7 {
            assert(buf.symbol_at(3, 2 + y) == (if y <= 3 { "█" } else { " " }));
            assert(buf.symbol_at(4, 2 + y) == (if y >= 3 { "█" } else { " " }));
        }
    }
    // Multi-span Canvas label with wide grapheme clipped at right edge.
    var lbuf = ktui::buffer(ktui::rect(0, 0, 5, 1));
    ktui::render_canvas(lbuf, lbuf.area, ktui::canvas(0.0, 4.0, 0.0, 1.0)) { ctx =>
        let spans = [
            ktui::styled_span("ab", ktui::styled(ktui::Color.Red)),
            ktui::styled_span("界!", ktui::styled(ktui::Color.Green)),
            ktui::styled_span("z", ktui::styled(ktui::Color.Blue)),
        ];
        ctx.draw_label(0.0, 1.0, ktui::spanned_line(spans));
    };
    assert(lbuf.symbol_at(0, 0) == "a" && lbuf.symbol_at(1, 0) == "b" && lbuf.symbol_at(2, 0) == "界");
    assert(lbuf.cell(0, 0).style.fg == ktui::Color.Red && lbuf.cell(2, 0).style.fg == ktui::Color.Green);
}
