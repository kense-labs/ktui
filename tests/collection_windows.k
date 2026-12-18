import ktui from "..";

fn check_column_windows() {
    let values = [ktui::raw_text("A"), ktui::raw_text("B"), ktui::raw_text("C"),
                  ktui::raw_text("D"), ktui::raw_text("E")];
    let rows = [ktui::text_row(values)];
    let one = ktui::length(1);
    let fixed = [one, one, one, one, one];
    let mixed = [ktui::fill(), ktui::length(8), ktui::fill(2), ktui::constraint_min(4), one];
    var table = ktui::table(rows, fixed);
    var manual = ktui::TableState { column_offset: 2, selected_column: 0, .. };
    var small = ktui::buffer(ktui::rect(3, 2, 3, 1));
    ktui::render_table(small, small.area, table, manual);
    assert(small.render_to_string() == "C D" && manual.column_offset == 2);
    table.auto_scroll_columns = true;
    var checks = 0;
    for mode in [ktui::Flex.Start, ktui::Flex.End, ktui::Flex.Center, ktui::Flex.SpaceBetween,
                 ktui::Flex.SpaceAround, ktui::Flex.SpaceEvenly, ktui::Flex.Legacy] {
        table.flex = mode;
        for spacing in [0, 1, 3, 65535] {
            table.column_spacing = spacing as u16;
            for variant in 3 {
                table.widths = if variant == 0 { fixed[..] } else if variant == 1 { mixed[..] } else { fixed[..0] };
                for width in 1..12 {
                    var state = ktui::TableState { .. };
                    var grid = ktui::buffer(ktui::rect(65535 - width, 2, width, 1));
                    for selected in [0, 4, 2, 3, 1, 0] {
                        state.select_column(selected);
                        grid.reset();
                        ktui::render_table(grid, grid.area, table, state);
                        let before = grid.render_to_string();
                        assert(ktui::contains_bytes(before, "ABCDE"[selected..selected + 1]));
                        let offset = state.column_offset;
                        grid.reset();
                        ktui::render_table(grid, grid.area, table, state);
                        assert(offset == state.column_offset && before == grid.render_to_string());
                        checks++;
                    }
                }
            }
        }
    }
    print(checks, " column selection and repaint cases passed");
}

fn check_wide_table() {
    let span = ktui::table_cell(ktui::raw_text("X")).with_column_span(65535);
    let zero = ktui::table_cell(ktui::raw_text("!")).with_column_span(0);
    let cells = [zero, span, ktui::table_cell(ktui::raw_text("Z"))];
    let rows = [ktui::cell_row(cells)];
    let widths: ktui::Constraint[0] = [];
    var table = ktui::table(rows, widths).with_header(rows[0]).with_footer(rows[0])
        .with_column_highlight_style(ktui::style().bold());
    table.auto_scroll_columns = true;
    var state = ktui::TableState { selected_column: 65535, .. };
    var grid = ktui::buffer(ktui::rect(3, 2, 3, 3));
    ktui::init_layout_cache();
    ktui::render_table(grid, grid.area, table, state);
    assert(grid.render_to_string() == "X Z\nX Z\nX Z");
    assert(state.column_count == 65536 && state.column_offset == 65534);
    assert(grid.cell(5, 3).style.effective_modifiers() == ktui::BOLD);
    assert(ktui::layout_parts.len == 2);
    let values = [ktui::raw_text("A"), ktui::raw_text("B"), ktui::raw_text("C")];
    let plain = [ktui::text_row(values)];
    let short = [ktui::length(1), ktui::length(1)];
    var reduced = ktui::table(plain, short);
    reduced.auto_scroll_columns = true;
    grid.reset();
    ktui::render_table(grid, grid.area, reduced, state);
    assert(state.column_count == 2 && state.selected_column == 1 && state.column_offset == 1);
    assert(grid.cell(3, 2).symbol == "B");
    reduced.highlight_symbol = ">>>";
    state.select(0);
    grid.reset();
    ktui::render_table(grid, grid.area, reduced, state);
    assert(grid.cell(3, 2).symbol == ">" && state.column_offset == 1);
    let hidden = [ktui::length(0), ktui::length(1)];
    var explicit = ktui::table(plain, hidden);
    explicit.auto_scroll_columns = true;
    state.select_column(0);
    grid.reset();
    ktui::render_table(grid, grid.area, explicit, state);
    assert(grid.cell(3, 2).symbol == " " && grid.cell(4, 2).symbol == "B");
}

fn main() {
    check_wide_table();
    check_column_windows();
    let items = [ktui::list_item("a\nb"), ktui::list_item("c\nd")];
    var buf = ktui::buffer(ktui::rect(0, 0, 4, 3));
    var state = ktui::ListState { selected: 0, .. };
    let list = ktui::list(items).with_list_direction(ktui::ListDirection.BottomToTop);
    ktui::render_list(buf, buf.area, list, state);
    assert(buf.render_to_string() == "    \na   \nb   ");
    let marker = ktui::styled_line(">", ktui::styled(ktui::Color.Green));
    let styled = list.with_highlight(marker, ktui::styled(ktui::Color.Blue)).with_repeat_highlight();
    ktui::render_list(buf, buf.area, styled.with_partial_items(), state);
    assert(buf.render_to_string() == " d  \n>a  \n>b  ");
    assert(buf.cell(0, 2).style.fg == ktui::Color.Green && buf.cell(1, 2).style.fg == ktui::Color.Blue);
    state.offset = 7;
    state.select_none();
    assert(state.offset == 0);
    state.selection_mode = ktui::SelectionMode.Wrap;
    state.scroll_up_by(65535);
    assert(state.selected == 1);
    state.scroll_down_by(65535);
    assert(state.selected == 0);
    state.select(99);
    state.select_next();
    assert(state.selected == 0);
    state.item_count = 0;
    state.select_first();
    assert(state.selected == -1);
    state.follow_last();
    ktui::render_list(buf, buf.area, list, state);
    assert(state.selected == 1 && state.offset == 1 && state.following_last);
    let cells = [ktui::raw_text("A\nB"), ktui::raw_text("z")];
    let rows = [ktui::Row { cells: cells, height: 2, .. }];
    let widths: ktui::Constraint[0] = [];
    let t = ktui::table(rows, widths).with_table_highlight(ktui::raw_text(">\n+"), ktui::style())
        .with_column_highlight_style(ktui::style().bold());
    var table_state = ktui::TableState { selected: 0, selected_column: 99, .. };
    var grid = ktui::buffer(ktui::rect(0, 0, 8, 3));
    ktui::render_table(grid, grid.area, t, table_state);
    assert(table_state.column_count == 2 && table_state.selected_column == 1);
    assert(grid.cell(0, 0).symbol == ">" && grid.cell(0, 1).symbol == "+");
    assert(grid.cell(1, 0).symbol == "A" && grid.cell(1, 1).symbol == "B");
    assert(grid.cell(7, 2).style.effective_modifiers() == ktui::BOLD);
    table_state.offset = 2;
    table_state.select_none();
    assert(table_state.offset == 0 && table_state.selected_column == -1);
    let empty = [ktui::Row { .. }];
    ktui::render_table(grid, grid.area, ktui::table(empty, widths), table_state);
    assert(table_state.column_count == 0);
    // Unbounded count navigation & out-of-range scroll_selection_up.
    assert(ktui::next_selection(5, -1, ktui::SelectionMode.Clamp) == 6);
    assert(ktui::previous_selection(-1, -1, ktui::SelectionMode.Wrap) == 9223372036854775807);
    assert(ktui::previous_selection(3, -1, ktui::SelectionMode.Clamp) == 2);
    assert(ktui::previous_selection(0, -1, ktui::SelectionMode.Wrap) == 9223372036854775807);
    assert(ktui::previous_selection(0, -1, ktui::SelectionMode.Clamp) == 0);
    assert(ktui::previous_selection(0, 4, ktui::SelectionMode.Wrap) == 3);
    assert(ktui::previous_selection(0, 4, ktui::SelectionMode.Clamp) == 0);
    assert(ktui::scroll_selection_up(10, 2, 5) == 2);
    print("collection windows passed");
}
