// Measure selection jumps over single-line entries on a 12-row viewport.
import ktui from "..";
import os;

fn measure(count: i64) {
    var items: ktui::ListItem[>..] = [];
    for i in count { items.push(ktui::list_item("item")); }
    let list = ktui::list(items).with_highlight("> ", ktui::style());
    var buf = ktui::buffer(ktui::rect(0, 0, 12, 12));
    let runs = if count > 1000 { 10 } else { 1000 };
    var start = clock_ns();
    for i in (runs + 2) {
        var state = ktui::ListState { selected: count - 1, .. };
        if i == 2 { start = clock_ns(); }
        ktui::render_list(buf, buf.area, list, state);
        assert(state.offset == count - 12 && buf.cell(0, 11).symbol == ">");
    }
    print(count, " items ns/frame=", (clock_ns() - start) / runs);
}

fn main() {
    for count in [16, 256, 4096] { measure(count); }
    for count in [16, 256, 1024] { measure_columns(count); }
}

// Jump from offset zero to the last column. Report retained layout parts
// as well as elapsed time, excluding row and constraint construction.
fn measure_columns(count: i64) {
    var items: ktui::Text[>..]       = [];
    var sizes: ktui::Constraint[>..] = [];
    items.resize(count, ktui::raw_text("x"));
    items[count - 1] = ktui::raw_text("Z");
    sizes.resize(count, ktui::length(1));
    let rows = [ktui::text_row(items)];
    var table = ktui::table(rows, sizes);
    table.auto_scroll_columns = true;
    var grid = ktui::buffer(ktui::rect(0, 0, 3, 1));
    ktui::init_layout_cache();
    var runs = 2;
    var elapsed = 0;
    while elapsed < 10000000 && runs < 1048576 {
        runs *= 2;
        let start = clock_ns();
        for i in runs {
            var state = ktui::TableState { selected_column: count - 1, .. };
            grid.reset();
            ktui::render_table(grid, grid.area, table, state);
            assert(grid.cell(2, 0).symbol == "Z" && state.column_offset == count - 2);
        }
        elapsed = clock_ns() - start;
    }
    print(count, " columns ns/frame=", elapsed / runs, " parts=", ktui::layout_parts.len);
}
