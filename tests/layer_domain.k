import ktui from "..";

fn height(value: i64) -> i64, i64 { return value, value; }

fn main() {
    ktui::to_text(-42) { text => assert(text.display() == "-42"); };
    let cs = [ktui::length(3), ktui::constraint_min(0), ktui::length(5)];
    let parts = ktui::horizontal(cs).solve_layout(ktui::rect(0, 0, 10, 1));
    assert(parts[1].width == 2);
    var state = ktui::ListState { .. };
    state.follow_last();
    state.reconcile(4);
    assert(state.selected == 3);
    let lo, hi = ktui::measured_bounds([1, 2, 1, 1], state.selected, 0, 2, 0, false, false, height);
    assert(lo == 2 && hi == 4);
    state.reconcile(0);
    assert(state.selected == -1 && state.offset == 0);
    var table = ktui::TableState { selected: 8, selected_column: 7, column_offset: 5, .. };
    table.reconcile(3, 2, 1);
    assert(table.selected == 2 && table.selected_column == 1 && table.column_offset == 0);
    var doc = ktui::OwnedText { .. };
    doc.push_line("A");
    doc.push_span("B");
    doc.with_text() { view => assert(view.text_height() == 1 && view.text_width() == 2); };
    var rows = ktui::word_wrapper(ktui::raw_text("one two"), 4, true);
    let ok = rows.next_line() { row => assert(row.width == 3); };
    assert(ok);
    let today = ktui::date(2024, 2, 28);
    assert(today.add_days(1).day == 29);
    assert(ktui::string_width("界") == 2);
}
