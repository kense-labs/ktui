// Selection and follow-last rules depend on collection dimensions, not widgets.
namespace ktui;

enum SelectionMode { Clamp, Wrap }

fn next_selection(selected: i64, count: i64, mode: SelectionMode) -> i64 {
    if count == 0 { return -1; }
    if selected < 0 { return 0; }
    if count < 0 {
        return if selected < 9223372036854775807 { selected + 1 } else { selected };
    }
    if selected < count - 1 { return selected + 1; }
    if mode == SelectionMode.Wrap { return 0; }
    return count - 1;
}
fn previous_selection(selected: i64, count: i64, mode: SelectionMode) -> i64 {
    if count == 0 { return -1; }
    if count < 0 {
        if selected < 0 { return 9223372036854775807; }
        if selected > 0 { return selected - 1; }
        return if mode == SelectionMode.Wrap { 9223372036854775807 } else { 0 };
    }
    if selected < 0 { return count - 1; }
    if selected > 0 { return selected - 1; }
    if mode == SelectionMode.Wrap { return count - 1; }
    return 0;
}

fn scroll_selection_down(selected: i64, amount: i64, count: i64) -> i64 {
    if count == 0 { return -1; }
    let step = if amount < 0 { 0 } else { amount };
    let base = if selected < 0 { 0 } else { selected };
    if count < 0 {
        return if base <= 9223372036854775807 - step { base + step } else { 9223372036854775807 };
    }
    let last = count - 1;
    if step >= last - base { return last; }
    return base + step;
}

fn scroll_selection_up(selected: i64, amount: i64, count: i64) -> i64 {
    if count == 0 { return -1; }
    let step = if amount < 0 { 0 } else { amount };
    if selected < 0 { return 0; }
    if count > 0 && selected >= count {
        let last = count - 1;
        return if step >= last { 0 } else { last - step };
    }
    return if step >= selected { 0 } else { selected - step };
}

struct ListState {
    selected:       i64           = -1,
    offset:         i64           = 0,
    item_count:     i64           = -1,
    selection_mode: SelectionMode = SelectionMode.Clamp,
    following_last: bool          = false,
}

fn select(state: ListState&, selected: i64) {
    state.selected = selected;
    if selected < 0 { state.offset = 0; }
    state.following_last = false;
}
fn select_none(state: ListState&) { state.select(-1); }

fn move_list_selection(state: ListState&, amount: i64, count: i64, down: bool) {
    let total = if count < 0 { state.item_count } else { count };
    if total == 0 { state.select_none(); return; }
    if total > 0 && state.selection_mode == SelectionMode.Wrap {
        let base = if state.selected < 0 { 0 } else if state.selected >= total { total - 1 } else { state.selected };
        let step = if amount > 0 { amount % total } else { 0 };
        if down {
            let remaining = total - base;
            state.select(if step >= remaining { step - remaining } else { base + step });
        } else {
            state.select(if step > base { total - (step - base) } else { base - step });
        }
    } else if down {
        state.select(scroll_selection_down(state.selected, amount, total));
    } else {
        state.select(scroll_selection_up(state.selected, amount, total));
    }
}
fn scroll_down_by(state: ListState&, amount: i64, count: i64 = -1) {
    state.move_list_selection(amount, count, true);
}
fn scroll_up_by(state: ListState&, amount: i64, count: i64 = -1) {
    state.move_list_selection(amount, count, false);
}
fn select_next(state: ListState&, count: i64 = -1) {
    state.scroll_down_by(if state.selected < 0 { 0 } else { 1 }, count);
}
fn select_previous(state: ListState&, count: i64 = -1) {
    if state.selected < 0 { state.select_last(count); }
    else { state.scroll_up_by(1, count); }
}
fn select_first(state: ListState&) { state.select(if state.item_count == 0 { -1 } else { 0 }); }
fn select_last(state: ListState&, count: i64 = -1) {
    let total = if count < 0 { state.item_count } else { count };
    state.select(if total >= 0 { total - 1 } else { 9223372036854775807 });
}
fn follow_last(state: ListState&) {
    state.select_last();
    state.following_last = true;
}
fn stop_following_last(state: ListState&) { state.following_last = false; }
fn with_item_count(state: ListState, count: i64) -> ListState {
    var out = state;
    out.item_count = count;
    return out;
}
fn with_selection_mode(state: ListState, mode: SelectionMode) -> ListState {
    var out = state;
    out.selection_mode = mode;
    return out;
}
fn with_follow_last(state: ListState) -> ListState {
    var out = state;
    out.follow_last();
    return out;
}

fn reconcile(state: ListState&, count: i64) {
    assert(count >= 0);
    state.item_count = count;
    if state.following_last { state.selected = if count > 0 { count - 1 } else { -1 }; }
    if count == 0 { state.selected = -1; state.offset = 0; return; }
    if state.selected >= count { state.selected = count - 1; }
    if state.selected < -1 { state.selected = -1; }
    if state.offset < 0 { state.offset = 0; }
}

struct TableState {
    selected:        i64           = -1,
    selected_column: i64           = -1,
    offset:          i64           = 0,
    column_offset:   i64           = 0,
    item_count:      i64           = -1,
    column_count:    i64           = -1,
    selection_mode:  SelectionMode = SelectionMode.Clamp,
    following_last:  bool          = false,
}

fn selected_cell(state: TableState) -> i64, i64, bool {
    return state.selected, state.selected_column, state.selected >= 0 && state.selected_column >= 0;
}

fn select(state: TableState&, selected: i64) {
    if selected < 0 { state.offset = 0; }
    state.selected = selected;
    state.following_last = false;
}
fn select_none(state: TableState&) {
    state.offset = 0;
    state.selected = -1;
    state.selected_column = -1;
    state.following_last = false;
}
fn scroll_down_by(state: TableState&, amount: i64, count: i64 = -1) {
    let total = if count < 0 && state.selection_mode == SelectionMode.Wrap { state.item_count } else { count };
    state.selected = scroll_selection_down(state.selected, amount, total);
    state.following_last = false;
}
fn scroll_up_by(state: TableState&, amount: i64, count: i64 = -1) {
    let total = if count < 0 && state.selection_mode == SelectionMode.Wrap { state.item_count } else { count };
    state.selected = scroll_selection_up(state.selected, amount, total);
    state.following_last = false;
}
fn select_next(state: TableState&, count: i64 = -1) {
    let count = if count < 0 && state.selection_mode == SelectionMode.Wrap { state.item_count } else { count };
    state.selected = next_selection(state.selected, count, state.selection_mode);
    state.following_last = false;
}
fn select_previous(state: TableState&, count: i64 = -1) {
    let count = if count < 0 && state.selection_mode == SelectionMode.Wrap { state.item_count } else { count };
    state.selected = previous_selection(state.selected, count, state.selection_mode);
    state.following_last = false;
}
fn select_first(state: TableState&) { state.selected = 0; state.following_last = false; }
fn select_last(state: TableState&, count: i64 = -1) {
    let count = if count < 0 && state.selection_mode == SelectionMode.Wrap { state.item_count } else { count };
    state.selected = if count > 0 { count - 1 } else if count == 0 { -1 } else { 9223372036854775807 };
    state.following_last = false;
}
fn follow_last(state: TableState&) {
    state.following_last = true;
    if state.item_count > 0 { state.selected = state.item_count - 1; }
}
fn stop_following_last(state: TableState&) { state.following_last = false; }
fn select_column(state: TableState&, column: i64) { state.selected_column = column; }
fn select_next_column(state: TableState&, count: i64 = -1) {
    let count = if count < 0 && state.selection_mode == SelectionMode.Wrap { state.column_count } else { count };
    state.selected_column = next_selection(state.selected_column, count, state.selection_mode);
}
fn select_previous_column(state: TableState&, count: i64 = -1) {
    let count = if count < 0 && state.selection_mode == SelectionMode.Wrap { state.column_count } else { count };
    state.selected_column = previous_selection(state.selected_column, count, state.selection_mode);
}
fn select_first_column(state: TableState&) { state.selected_column = 0; }
fn select_last_column(state: TableState&, count: i64 = -1) {
    let count = if count < 0 && state.selection_mode == SelectionMode.Wrap { state.column_count } else { count };
    state.selected_column = if count > 0 { count - 1 } else if count == 0 { -1 } else { 9223372036854775807 };
}
fn select_cell(state: TableState&, row: i64, column: i64) {
    state.selected = row;
    state.selected_column = column;
    state.following_last = false;
}
fn scroll_right_by(state: TableState&, amount: i64, count: i64 = -1) {
    let total = if count < 0 && state.selection_mode == SelectionMode.Wrap { state.column_count } else { count };
    state.selected_column = scroll_selection_down(state.selected_column, amount, total);
}
fn scroll_left_by(state: TableState&, amount: i64, count: i64 = -1) {
    let total = if count < 0 && state.selection_mode == SelectionMode.Wrap { state.column_count } else { count };
    state.selected_column = scroll_selection_up(state.selected_column, amount, total);
}
fn with_selection_mode(state: TableState, mode: SelectionMode) -> TableState {
    var out = state;
    out.selection_mode = mode;
    return out;
}
fn with_follow_last(state: TableState) -> TableState {
    var out = state;
    out.follow_last();
    return out;
}

fn reconcile(state: TableState&, rows: i64, count: i64, columns: i64) {
    assert(rows >= 0 && count >= 0 && columns >= 0);
    state.item_count = rows;
    state.column_count = count;
    if state.selected_column >= count { state.selected_column = count - 1; }
    if state.selected_column < -1 { state.selected_column = -1; }
    let widths = if columns > 0 { columns } else { count };
    if state.column_offset >= widths { state.column_offset = widths - 1; }
    if state.column_offset < 0 { state.column_offset = 0; }
    if state.following_last || state.selected >= rows { state.selected = rows - 1; }
    if state.selected < -1 { state.selected = -1; }
    if rows == 0 || state.offset < 0 { state.offset = 0; }
}
