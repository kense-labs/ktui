// Stateful List and Table widgets.
namespace ktui;

enum SelectionMode { Clamp, Wrap }
enum ListDirection { TopToBottom, BottomToTop }

fn next_selection(selected: i64, count: i64, mode: SelectionMode) -> i64 {
    if count == 0 { return -1; }
    if selected < 0 { return 0; }
    if count < 0 {
        return if selected < 9223372036854775807 { selected + 1 } else { selected };
    }
    if selected + 1 < count { return selected + 1; }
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

fn items_span_height(heights: const i64[:], margins: const i64[:], start: i64, end: i64) -> i64 {
    if start > end || heights.len == 0 { return 0; }
    var total = 0;
    for i in start..(end + 1) {
        total += heights[i];
        if i < end && i < margins.len { total += margins[i]; }
    }
    return total;
}

fn compute_scroll_offset(heights: const i64[:], margins: const i64[:], selected: i64,
    current_offset: i64, max_height: i64, scroll_padding: i64) -> i64 {
    let count = heights.len;
    if count == 0 { return 0; }
    var offset = current_offset;
    if offset < 0 { offset = 0; }
    if offset >= count { offset = count - 1; }
    if selected < 0 || max_height <= 0 { return offset; }
    let sel = if selected >= count { count - 1 } else { selected };
    // Step 1: ensure selected item itself fits in the viewport.
    if sel < offset { offset = sel; }
    while offset < sel && items_span_height(heights, margins, offset, sel) > max_height {
        offset++;
    }
    // Step 2: apply scroll_padding without pushing selected out of bounds.
    if scroll_padding > 0 {
        if sel < offset + scroll_padding {
            let desired_top = if sel > scroll_padding { sel - scroll_padding } else { 0 };
            while offset > desired_top && items_span_height(heights, margins, offset - 1, sel) <= max_height {
                offset--;
            }
        } else {
            let desired_bottom = if sel + scroll_padding < count { sel + scroll_padding } else { count - 1 };
            while offset < sel && items_span_height(heights, margins, offset, desired_bottom) > max_height {
                offset++;
            }
        }
    }
    return offset;
}

enum HighlightSpacing { Always, WhenSelected, Never }

fn should_render_highlight_spacing(spacing: HighlightSpacing, has_selection: bool) -> bool {
    match spacing {
        Always => true,
        WhenSelected => has_selection,
        Never => false,
    }
}

struct ListItem { text: Text = Text { .. }, style: Style = Style { .. } }
struct List {
    items:                   const ListItem[:],
    container:               Block            = Block { .. },
    has_block:               bool             = false,
    style:                   Style            = Style { .. },
    highlight_style:         Style            = Style { .. },
    highlight_symbol:        const u8[:]      = "> ",
    highlight_spacing:       HighlightSpacing = HighlightSpacing.WhenSelected,
    direction:               ListDirection    = ListDirection.TopToBottom,
    scroll_padding:          u16              = 0,
    repeat_highlight_symbol: bool             = false,
}
struct ListState {
    selected:       i64           = -1,
    offset:         i64           = 0,
    item_count:     i64           = -1,
    selection_mode: SelectionMode = SelectionMode.Clamp,
    following_last: bool          = false,
}

fn list_item(content: const u8[:]) -> ListItem {
    let text = raw_text(content);
    let out = ListItem { text: text, .. };
    return out;
}
fn list_item_from_text(text: Text) -> ListItem {
    let out = ListItem { text: text, .. };
    return out;
}
fn list(items: const ListItem[:]) -> List {
    let out = List { items: items, .. };
    return out;
}
fn with_list_block(l: List, b: Block) -> List {
    var out = l;
    out.container = b;
    out.has_block = true;
    return out;
}
fn with_highlight(l: List, symbol: const u8[:], style: Style) -> List {
    var out = l;
    out.highlight_symbol = symbol;
    out.highlight_style = style;
    return out;
}
fn select(state: ListState&, selected: i64) {
    state.selected = selected;
    state.following_last = false;
}
fn select_none(state: ListState&) {
    state.selected = -1;
    state.following_last = false;
}
fn scroll_down_by(state: ListState&, amount: i64, count: i64 = -1) {
    let total = if count < 0 { state.item_count } else { count };
    state.selected = scroll_selection_down(state.selected, amount, total);
    state.following_last = false;
}
fn scroll_up_by(state: ListState&, amount: i64, count: i64 = -1) {
    let total = if count < 0 { state.item_count } else { count };
    state.selected = scroll_selection_up(state.selected, amount, total);
    state.following_last = false;
}
fn select_next(state: ListState&, count: i64 = -1) {
    let count = if count < 0 { state.item_count } else { count };
    state.selected = next_selection(state.selected, count, state.selection_mode);
    state.following_last = false;
}
fn select_previous(state: ListState&, count: i64 = -1) {
    let count = if count < 0 { state.item_count } else { count };
    state.selected = previous_selection(state.selected, count, state.selection_mode);
    state.following_last = false;
}
fn select_first(state: ListState&) { state.selected = 0; state.following_last = false; }
fn select_last(state: ListState&, count: i64 = -1) {
    let count = if count < 0 { state.item_count } else { count };
    state.selected = if count > 0 { count - 1 } else if count == 0 { -1 } else { 9223372036854775807 };
    state.following_last = false;
}
fn follow_last(state: ListState&) {
    state.following_last = true;
    if state.item_count > 0 { state.selected = state.item_count - 1; }
}
fn stop_following_last(state: ListState&) { state.following_last = false; }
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
fn with_list_direction(l: List, direction: ListDirection) -> List {
    var out = l;
    out.direction = direction;
    return out;
}
fn with_scroll_padding(l: List, padding: i64) -> List {
    assert(padding >= 0 && padding <= 65535);
    var out = l;
    out.scroll_padding = padding as u16;
    return out;
}
fn with_repeat_highlight(l: List, repeat: bool = true) -> List {
    var out = l;
    out.repeat_highlight_symbol = repeat;
    return out;
}
fn with_highlight_spacing(l: List, spacing: HighlightSpacing) -> List {
    var out = l;
    out.highlight_spacing = spacing;
    return out;
}

fn normalize_list_state(l: List, state: ListState&) {
    state.item_count = l.items.len;
    if state.following_last { state.selected = if l.items.len > 0 { l.items.len - 1 } else { -1 }; }
    if l.items.len == 0 { state.selected = -1; state.offset = 0; return; }
    if state.selected >= l.items.len { state.selected = l.items.len - 1; }
    if state.selected < -1 { state.selected = -1; }
    if state.offset < 0 { state.offset = 0; }
    if state.offset >= l.items.len { state.offset = l.items.len - 1; }
}

fn render_list(buf: Buffer&, target: Rect, l: List, state: ListState&) {
    normalize_list_state(l, state);
    var area = target.intersection(buf.area);
    if l.has_block {
        render_block(buf, area, l.container);
        area = l.container.inner(area);
    }
    if area.is_empty() || l.items.len == 0 { return; }
    buf.set_style(area, l.style);
    if state.selected >= 0 {
        var heights: i64[>..<] = [];
        heights.resize(l.items.len, 0);
        for item, i in l.items { heights[i] = item.text.text_height(); }
        let empty_margins: i64[0] = [];
        state.offset = compute_scroll_offset(heights, empty_margins, state.selected,
            state.offset, area.height, l.scroll_padding);
    }
    let prefix_width = if should_render_highlight_spacing(l.highlight_spacing, state.selected >= 0) {
        string_width(l.highlight_symbol)
    } else { 0 };
    var row = area.y as i64;
    var consumed_height = 0;
    var item_index = state.offset;
    while item_index < l.items.len && row < area.bottom() {
        let item = l.items[item_index];
        let selected = item_index == state.selected;
        let item_height = item.text.text_height();
        let available_height = area.bottom() - row;
        let visible_height = if item_height < available_height { item_height } else { available_height };
        let skip_top = if l.direction == ListDirection.BottomToTop && item_height > visible_height {
            item_height - visible_height
        } else { 0 };
        let draw_row = if l.direction == ListDirection.BottomToTop {
            area.bottom() - consumed_height - visible_height
        } else { row };
        let item_area = Rect { x: area.x, y: draw_row as u16, width: area.width, height: visible_height as u16 };
        var item_style = l.style.patch(item.style);
        if selected { item_style = item_style.patch(l.highlight_style); }
        buf.set_style(item_area, item_style);
        if prefix_width > 0 && item_area.width > 0 {
            var spaces: u8[>..] = [];
            for i in prefix_width { spaces.push(' '); }
            for line_index in visible_height {
                let symbol = if selected && (line_index + skip_top == 0 || l.repeat_highlight_symbol) { l.highlight_symbol } else { spaces };
                buf.set_stringn(item_area.x, draw_row + line_index, symbol, item_area.width, item_style);
            }
        }
        let text_x = area.x + prefix_width;
        let text_width_value = area.right() - text_x;
        if text_width_value > 0 {
            let text_area = Rect { x: text_x as u16, y: draw_row as u16, width: text_width_value as u16,
                height: visible_height as u16 };
            var p = paragraph_from_text(item.text).with_paragraph_style(item_style);
            if skip_top > 0 { p = p.with_scroll(0, skip_top); }
            render_paragraph(buf, text_area, p);
        }
        if selected { buf.set_style(item_area, l.highlight_style); }
        row += visible_height;
        consumed_height += visible_height;
        item_index++;
    }
}

fn render_widget(frame: Frame&, l: List) {
    var state = ListState { .. };
    render_list(frame.buffer, frame.buffer.area, l, state);
}
fn render_widget(frame: Frame&, l: List, area: Rect) {
    var state = ListState { .. };
    render_list(frame.buffer, area, l, state);
}
fn render_stateful_widget(frame: Frame&, l: List, state: ListState&) {
    render_list(frame.buffer, frame.buffer.area, l, state);
}
fn render_stateful_widget(frame: Frame&, l: List, state: ListState&, area: Rect) {
    render_list(frame.buffer, area, l, state);
}

struct Row {
    cells:         const Text[:],
    style:         Style = Style { .. },
    height:        u16   = 1,
    top_margin:    u16   = 0,
    bottom_margin: u16   = 0,
}
struct Table {
    rows:                   const Row[:],
    widths:                 const Constraint[:],
    header:                 Row              = Row { .. },
    has_header:             bool             = false,
    footer:                 Row              = Row { .. },
    has_footer:             bool             = false,
    container:              Block            = Block { .. },
    has_block:              bool             = false,
    style:                  Style            = Style { .. },
    highlight_style:        Style            = Style { .. },
    column_highlight_style: Style            = Style { .. },
    cell_highlight_style:   Style            = Style { .. },
    highlight_symbol:       const u8[:]      = "> ",
    highlight_spacing:      HighlightSpacing = HighlightSpacing.WhenSelected,
    column_spacing:         u16              = 1,
    scroll_padding:         u16              = 0,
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

fn select(state: TableState&, selected: i64) {
    state.selected = selected;
    state.following_last = false;
}
fn select_none(state: TableState&) {
    state.selected = -1;
    state.selected_column = -1;
    state.following_last = false;
}
fn scroll_down_by(state: TableState&, amount: i64, count: i64 = -1) {
    let total = if count < 0 { state.item_count } else { count };
    state.selected = scroll_selection_down(state.selected, amount, total);
    state.following_last = false;
}
fn scroll_up_by(state: TableState&, amount: i64, count: i64 = -1) {
    let total = if count < 0 { state.item_count } else { count };
    state.selected = scroll_selection_up(state.selected, amount, total);
    state.following_last = false;
}
fn select_next(state: TableState&, count: i64 = -1) {
    let count = if count < 0 { state.item_count } else { count };
    state.selected = next_selection(state.selected, count, state.selection_mode);
    state.following_last = false;
}
fn select_previous(state: TableState&, count: i64 = -1) {
    let count = if count < 0 { state.item_count } else { count };
    state.selected = previous_selection(state.selected, count, state.selection_mode);
    state.following_last = false;
}
fn select_first(state: TableState&) { state.selected = 0; state.following_last = false; }
fn select_last(state: TableState&, count: i64 = -1) {
    let count = if count < 0 { state.item_count } else { count };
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
    let count = if count < 0 { state.column_count } else { count };
    state.selected_column = next_selection(state.selected_column, count, state.selection_mode);
}
fn select_previous_column(state: TableState&, count: i64 = -1) {
    let count = if count < 0 { state.column_count } else { count };
    state.selected_column = previous_selection(state.selected_column, count, state.selection_mode);
}
fn select_first_column(state: TableState&) { state.selected_column = 0; }
fn select_last_column(state: TableState&, count: i64 = -1) {
    let count = if count < 0 { state.column_count } else { count };
    state.selected_column = if count > 0 { count - 1 } else if count == 0 { -1 } else { 9223372036854775807 };
}
fn select_cell(state: TableState&, row: i64, column: i64) {
    state.selected = row;
    state.selected_column = column;
    state.following_last = false;
}
fn scroll_right_by(state: TableState&, amount: i64, count: i64 = -1) {
    let total = if count < 0 { state.column_count } else { count };
    state.selected_column = scroll_selection_down(state.selected_column, amount, total);
}
fn scroll_left_by(state: TableState&, amount: i64, count: i64 = -1) {
    let total = if count < 0 { state.column_count } else { count };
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
fn with_scroll_padding(t: Table, padding: i64) -> Table {
    assert(padding >= 0 && padding <= 65535);
    var out = t;
    out.scroll_padding = padding as u16;
    return out;
}

fn text_row(cells: const Text[:]) -> Row {
    let out = Row { cells: cells, .. };
    return out;
}
fn table(rows: const Row[:], widths: const Constraint[:]) -> Table {
    let out = Table { rows: rows, widths: widths, .. };
    return out;
}
fn with_header(t: Table, header: Row) -> Table {
    var out = t;
    out.header = header;
    out.has_header = true;
    return out;
}
fn with_footer(t: Table, footer: Row) -> Table {
    var out = t;
    out.footer = footer;
    out.has_footer = true;
    return out;
}
fn with_table_highlight_spacing(t: Table, spacing: HighlightSpacing) -> Table {
    var out = t;
    out.highlight_spacing = spacing;
    return out;
}
fn with_column_highlight_style(t: Table, style: Style) -> Table {
    var out = t;
    out.column_highlight_style = style;
    return out;
}
fn with_cell_highlight_style(t: Table, style: Style) -> Table {
    var out = t;
    out.cell_highlight_style = style;
    return out;
}
fn with_table_block(t: Table, b: Block) -> Table {
    var out = t;
    out.container = b;
    out.has_block = true;
    return out;
}
fn with_table_highlight(t: Table, symbol: const u8[:], style: Style) -> Table {
    var out = t;
    out.highlight_symbol = symbol;
    out.highlight_style = style;
    return out;
}

fn render_table_row(buf: Buffer&, target: Rect, columns: const Rect[:], row: Row, style: Style,
    prefix: const u8[:], col_offset: i64 = 0) {
    if target.height == 0 { return; }
    buf.set_style(target, style);
    let prefix_width = string_width(prefix);
    if prefix_width > 0 { buf.set_stringn(target.x, target.y, prefix, target.width, style); }
    for col_idx in columns.len {
        let cell_idx = col_offset + col_idx;
        if cell_idx < 0 || cell_idx >= row.cells.len { continue; }
        let cell = row.cells[cell_idx];
        var cell_area = columns[col_idx];
        cell_area.y = target.y;
        cell_area.height = target.height;
        if col_idx == 0 && prefix_width > 0 {
            if cell_area.width <= prefix_width { continue; }
            cell_area.x = (cell_area.x + prefix_width) as u16;
            cell_area.width = (cell_area.width - prefix_width) as u16;
        }
        let p = paragraph_from_text(cell).with_paragraph_style(style);
        render_paragraph(buf, cell_area, p);
    }
}

fn normalize_table_state(t: Table, state: TableState&) {
    state.item_count = t.rows.len;
    state.column_count = t.widths.len;
    if t.widths.len == 0 {
        state.selected_column = -1;
        state.column_offset = 0;
    } else {
        if state.selected_column >= t.widths.len { state.selected_column = t.widths.len - 1; }
        if state.selected_column < -1 { state.selected_column = -1; }
        if state.column_offset < 0 { state.column_offset = 0; }
        if state.column_offset >= t.widths.len { state.column_offset = t.widths.len - 1; }
    }
    if state.following_last { state.selected = if t.rows.len > 0 { t.rows.len - 1 } else { -1 }; }
    if t.rows.len == 0 { state.selected = -1; state.offset = 0; return; }
    if state.selected >= t.rows.len { state.selected = t.rows.len - 1; }
    if state.selected < -1 { state.selected = -1; }
    if state.offset < 0 { state.offset = 0; }
    if state.offset >= t.rows.len { state.offset = t.rows.len - 1; }
}

fn render_table(buf: Buffer&, target: Rect, t: Table, state: TableState&) {
    normalize_table_state(t, state);
    var area = target.intersection(buf.area);
    if t.has_block {
        render_block(buf, area, t.container);
        area = t.container.inner(area);
    }
    if area.is_empty() || t.widths.len == 0 { return; }
    buf.set_style(area, t.style);
    let prefix_width = if should_render_highlight_spacing(t.highlight_spacing, state.selected >= 0) {
        string_width(t.highlight_symbol)
    } else { 0 };
    let used_prefix = if prefix_width < area.width { prefix_width } else { area.width as i64 };
    let remaining_width = area.width - used_prefix;
    let table_area = if used_prefix > 0 {
        Rect { x: (area.x + used_prefix) as u16, y: area.y,
            width: remaining_width as u16, height: area.height }
    } else { area };
    var prefix_spaces: u8[>..] = [];
    for i in used_prefix { prefix_spaces.push(' '); }
    if state.selected_column >= 0 && state.selected_column < state.column_offset {
        state.column_offset = state.selected_column;
    }
    var columns = horizontal(t.widths[state.column_offset..]).with_spacing(t.column_spacing).split(table_area);
    while state.selected_column > state.column_offset {
        let rel = state.selected_column - state.column_offset;
        if rel < columns.len && columns[rel].width > 0 { break; }
        state.column_offset++;
        columns = horizontal(t.widths[state.column_offset..]).with_spacing(t.column_spacing).split(table_area);
    }
    var y = area.y as i64;
    if t.has_header {
        y += t.header.top_margin;
        if y < area.bottom() {
            let height = if t.header.height == 0 { 1 } else { t.header.height as i64 };
            let vis_h = if y + height > area.bottom() { area.bottom() - y } else { height };
            let header_style = t.style.patch(t.header.style);
            buf.set_style(Rect { x: area.x, y: y as u16, width: area.width, height: vis_h as u16 }, header_style);
            if used_prefix > 0 {
                for line_index in vis_h { buf.set_stringn(area.x, y + line_index, prefix_spaces, used_prefix, header_style); }
            }
            let row_area = Rect { x: table_area.x, y: y as u16, width: table_area.width, height: vis_h as u16 };
            render_table_row(buf, row_area, columns, t.header, header_style, "", state.column_offset);
            y += height + t.header.bottom_margin;
        }
    }
    var body_bottom = area.bottom() as i64;
    var footer_vis_h = 0;
    var footer_top_m = 0;
    if t.has_footer && y < body_bottom {
        let fh = if t.footer.height == 0 { 1 } else { t.footer.height as i64 };
        let avail = body_bottom - y;
        let top_m = t.footer.top_margin as i64;
        if avail > top_m {
            footer_top_m = top_m;
            let rem = avail - top_m;
            footer_vis_h = if fh < rem { fh } else { rem };
            body_bottom -= footer_vis_h + top_m;
        }
    }
    if t.rows.len > 0 && y < body_bottom {
        if state.selected >= 0 {
            var heights: i64[>..<] = [];
            heights.resize(t.rows.len, 1);
            var margins: i64[>..<] = [];
            margins.resize(t.rows.len, 0);
            for row, i in t.rows {
                var row_h: i64 = row.top_margin;
                row_h += if row.height == 0 { 1 } else { row.height };
                heights[i] = row_h;
                margins[i] = row.bottom_margin;
            }
            state.offset = compute_scroll_offset(heights, margins, state.selected,
                state.offset, body_bottom - y, t.scroll_padding);
        }
        var index = state.offset;
        while index < t.rows.len && y < body_bottom {
            let row = t.rows[index];
            y += row.top_margin;
            if y >= body_bottom { break; }
            let selected = index == state.selected;
            let desired_height = if row.height == 0 { 1 } else { row.height as i64 };
            let visible_height = if y + desired_height > body_bottom { body_bottom - y } else { desired_height };
            var row_style = t.style.patch(row.style);
            if selected { row_style = row_style.patch(t.highlight_style); }
            let full_row_area = Rect { x: area.x, y: y as u16, width: area.width, height: visible_height as u16 };
            buf.set_style(full_row_area, row_style);
            if used_prefix > 0 {
                for line_index in visible_height {
                    let sym = if selected && line_index == 0 { t.highlight_symbol } else { prefix_spaces };
                    buf.set_stringn(area.x, y + line_index, sym, area.width, row_style);
                }
            }
            let row_area = Rect { x: table_area.x, y: y as u16, width: table_area.width, height: visible_height as u16 };
            render_table_row(buf, row_area, columns, row, row_style, "", state.column_offset);
            if selected { buf.set_style(full_row_area, t.highlight_style); }
            let rel_col = state.selected_column - state.column_offset;
            if state.selected_column >= 0 && rel_col >= 0 && rel_col < columns.len {
                let col = columns[rel_col];
                let cell_area = Rect { x: col.x, y: y as u16, width: col.width, height: visible_height as u16 };
                buf.set_style(cell_area, t.column_highlight_style);
                if selected { buf.set_style(cell_area, t.cell_highlight_style); }
            }
            y += desired_height + row.bottom_margin;
            index++;
        }
    }
    if footer_vis_h > 0 {
        let footer_y = body_bottom + footer_top_m;
        let footer_style = t.style.patch(t.footer.style);
        buf.set_style(Rect { x: area.x, y: footer_y as u16, width: area.width, height: footer_vis_h as u16 }, footer_style);
        if used_prefix > 0 {
            for line_index in footer_vis_h {
                buf.set_stringn(area.x, footer_y + line_index, prefix_spaces, used_prefix, footer_style);
            }
        }
        let footer_area = Rect { x: table_area.x, y: footer_y as u16, width: table_area.width, height: footer_vis_h as u16 };
        render_table_row(buf, footer_area, columns, t.footer, footer_style, "", state.column_offset);
    }
}

fn render_widget(frame: Frame&, t: Table) {
    var state = TableState { .. };
    render_table(frame.buffer, frame.buffer.area, t, state);
}
fn render_widget(frame: Frame&, t: Table, area: Rect) {
    var state = TableState { .. };
    render_table(frame.buffer, area, t, state);
}
fn render_stateful_widget(frame: Frame&, t: Table, state: TableState&) {
    render_table(frame.buffer, frame.buffer.area, t, state);
}
fn render_stateful_widget(frame: Frame&, t: Table, state: TableState&, area: Rect) {
    render_table(frame.buffer, area, t, state);
}
