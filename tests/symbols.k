import ktui from "..";

fn test_merge_symbols() {
    assert(ktui::merge_symbols("│", "━", ktui::MergeStrategy.Replace) == "━");
    assert(ktui::merge_symbols("│", "─", ktui::MergeStrategy.Exact) == "┼");
    assert(ktui::merge_symbols("│", "━", ktui::MergeStrategy.Exact) == "┿");
    assert(ktui::merge_symbols("┌", "┐", ktui::MergeStrategy.Fuzzy) == "┬");
    assert(ktui::merge_symbols("┘", "╔", ktui::MergeStrategy.Fuzzy) == "╬");
    assert(ktui::merge_symbols("┐", "╔", ktui::MergeStrategy.Fuzzy) == "╦");
    assert(ktui::merge_symbols("╎", "╍", ktui::MergeStrategy.Fuzzy) == "┿");
    assert(ktui::merge_symbols("┘", "╭", ktui::MergeStrategy.Fuzzy) == "┼");
    assert(ktui::merge_symbols("x", "─", ktui::MergeStrategy.Exact) == "x");
    assert(ktui::merge_symbols("│", "x", ktui::MergeStrategy.Exact) == "x");
    assert(ktui::merge_symbols("┘", "╔", ktui::MergeStrategy.Exact) == "╔");
}

fn test_merged_blocks() {
    var buf = ktui::buffer(ktui::rect(0, 0, 5, 3));
    let merging = ktui::MergeStrategy.Exact;
    ktui::render_block(buf, ktui::rect(0, 0, 3, 3), ktui::bordered().with_border_merging(merging));
    ktui::render_block(buf, ktui::rect(2, 0, 3, 3), ktui::bordered().with_border_merging(merging));
    assert(buf.render_to_string() == "┌─┬─┐\n│ │ │\n└─┴─┘");
    var target = ktui::Cell { .. };
    target.merge_cell_symbol("│", ktui::MergeStrategy.Exact);
    target.merge_cell_symbol("─", ktui::MergeStrategy.Exact);
    assert(target.symbol == "┼");

    // Border merging & Block edge regressions:
    // 1. 0x2570 ('╰') lookup in codepoint_for_border
    let cp_rounded_bl, ok_rounded_bl = ktui::codepoint_for_border(ktui::BorderParts { 2, 2, 0, 0 });
    assert(ok_rounded_bl && cp_rounded_bl == 0x2570);

    // 2. Empty symbol guard & wide-cell clearing on merge_buffer_symbol
    target.merge_cell_symbol("", ktui::MergeStrategy.Exact);
    assert(target.symbol == "┼");
    var wide_merge = ktui::buffer(ktui::rect(0, 0, 4, 1));
    wide_merge.set_string(0, 0, "界a", ktui::style());
    wide_merge.merge_buffer_symbol(1, 0, "│", ktui::MergeStrategy.Exact);
    assert(wide_merge.content[0].symbol == " " && wide_merge.content[1].symbol == "│" && !wide_merge.content[1].skip);

    // 3. Vertically adjacent merged blocks + Rounded Fuzzy merge + merge_strategy-only block
    var vmerge = ktui::buffer(ktui::rect(0, 0, 3, 5));
    ktui::render_block(vmerge, ktui::rect(0, 0, 3, 3), ktui::bordered().with_border_merging(ktui::MergeStrategy.Exact));
    ktui::render_block(vmerge, ktui::rect(0, 2, 3, 3), ktui::bordered().with_border_merging(ktui::MergeStrategy.Exact));
    assert(vmerge.render_to_string() == "┌─┐\n│ │\n├─┤\n│ │\n└─┘");

    var rmerge = ktui::buffer(ktui::rect(0, 0, 5, 3));
    ktui::render_block(rmerge, ktui::rect(0, 0, 3, 3),
        ktui::bordered().with_border_type(ktui::BorderType.Rounded).with_border_merging(ktui::MergeStrategy.Fuzzy));
    ktui::render_block(rmerge, ktui::rect(2, 0, 3, 3),
        ktui::bordered().with_border_type(ktui::BorderType.Rounded).with_border_merging(ktui::MergeStrategy.Fuzzy));
    assert(rmerge.render_to_string() == "╭─┬─╮\n│ │ │\n╰─┴─╯");

    var strat_only = ktui::buffer(ktui::rect(0, 0, 5, 3));
    ktui::render_block(strat_only, ktui::rect(0, 0, 3, 3),
        ktui::Block { borders: ktui::BORDER_ALL, merge_strategy: ktui::MergeStrategy.Exact, .. });
    ktui::render_block(strat_only, ktui::rect(2, 0, 3, 3),
        ktui::Block { borders: ktui::BORDER_ALL, merge_strategy: ktui::MergeStrategy.Exact, .. });
    assert(strat_only.render_to_string() == "┌─┬─┐\n│ │ │\n└─┴─┘");

    // 4. 1-row BORDER_BOTTOM, 1-col BORDER_RIGHT, and BORDER_NONE title padding
    var b1 = ktui::buffer(ktui::rect(0, 0, 3, 1));
    ktui::render_block(b1, b1.area, ktui::new_block().with_borders(ktui::BORDER_BOTTOM));
    assert(b1.render_to_string() == "───");

    var r1 = ktui::buffer(ktui::rect(0, 0, 1, 2));
    ktui::render_block(r1, r1.area, ktui::new_block().with_borders(ktui::BORDER_RIGHT));
    assert(r1.render_to_string() == "│\n│");

    var no_border_title = ktui::buffer(ktui::rect(0, 0, 4, 1));
    ktui::render_block(no_border_title, no_border_title.area, ktui::new_block().with_title(ktui::raw_line("Hi")));
    assert(no_border_title.render_to_string() == "Hi  ");

    // 1-row Block with both title and bottom_title draws bottom title last; bottom_title alone still renders.
    var both_titles = ktui::buffer(ktui::rect(0, 0, 5, 1));
    ktui::render_block(both_titles, both_titles.area,
        ktui::bordered().with_title(ktui::raw_line("Top")).with_bottom_title(ktui::raw_line("Bot")));
    assert(both_titles.render_to_string() == "┌Bot┐");

    var only_bottom = ktui::buffer(ktui::rect(0, 0, 5, 1));
    ktui::render_block(only_bottom, only_bottom.area,
        ktui::bordered().with_bottom_title(ktui::raw_line("Bot")));
    assert(only_bottom.render_to_string() == "┌Bot┐");

    // Block with_title_style patches the border style.
    var ts_buf = ktui::buffer(ktui::rect(0, 0, 6, 3));
    ktui::render_block(ts_buf, ts_buf.area,
        ktui::bordered()
            .with_border_style(ktui::styled(ktui::Color.Red).bold())
            .with_title_style(ktui::styled(ktui::Color.Green))
            .with_title(ktui::raw_line("Hi")));
    assert(ts_buf.cell(0, 0).style.fg == ktui::Color.Red && ts_buf.cell(0, 0).style.add_modifier == ktui::BOLD);
    assert(ts_buf.cell(1, 0).symbol == "H" && ts_buf.cell(1, 0).style.fg == ktui::Color.Green &&
        ts_buf.cell(1, 0).style.add_modifier == ktui::BOLD);

    // Layout with_overlap(1) + Exact border merging + Block multiple top/bottom titles.
    let panes = ktui::horizontal([ktui::fill(), ktui::fill()]).with_overlap(1).split(ktui::rect(0, 0, 5, 3));
    var ov_buf = ktui::buffer(ktui::rect(0, 0, 5, 3));
    let merged_b = ktui::bordered().with_border_merging(ktui::MergeStrategy.Exact);
    ktui::render_block(ov_buf, panes[0], merged_b);
    ktui::render_block(ov_buf, panes[1], merged_b);
    assert(ov_buf.render_to_string() == "┌─┬─┐\n│ │ │\n└─┴─┘");

    var multi_t_buf = ktui::buffer(ktui::rect(0, 0, 6, 3));
    let top_titles = [
        ktui::raw_line("L").aligned_line(ktui::Alignment.Left),
        ktui::raw_line("R").aligned_line(ktui::Alignment.Right),
    ];
    let bot_titles = [ktui::raw_line("B").aligned_line(ktui::Alignment.Center)];
    ktui::render_block(multi_t_buf, multi_t_buf.area,
        ktui::bordered().with_titles(top_titles).with_bottom_titles(bot_titles));
    assert(multi_t_buf.render_to_string() == "┌L──R┐\n│    │\n└─B──┘");
}

fn main() {
    var backing = ktui::buffer(ktui::rect(0, 0, 30, 16));
    backing.set_style(backing.area, ktui::style().on(ktui::Color.Blue));
    ktui::render_mascot(backing, backing.area, ktui::RatatuiMascot { .. });
    assert(backing.cell(13, 0).symbol == "▄" && backing.cell(13, 0).style.bg == ktui::Color.Blue);
    let quadrants = ktui::bordered().with_border_type(ktui::BorderType.QuadrantOutside);
    var narrow = ktui::buffer(ktui::rect(2, 3, 1, 4));
    ktui::render_block(narrow, narrow.area, quadrants);
    assert(narrow.render_to_string() == "▛\n▐\n▐\n▙");
    var short = ktui::buffer(ktui::rect(2, 3, 4, 1));
    ktui::render_block(short, short.area, quadrants);
    assert(short.render_to_string() == "▛▄▄▜");

    assert(ktui::border_set(ktui::BorderType.HeavyTripleDashed).top == "┅");
    assert(ktui::border_set(ktui::BorderType.QuadrantInside).bottom_right == "▘");
    assert(ktui::QUADRANTS[15] == 0x2588 && ktui::SEXTANTS[63] == 0x2588 && ktui::OCTANTS[255] == 0x2588);
    test_merge_symbols();
    test_merged_blocks();
    print("symbol tests passed");
}
