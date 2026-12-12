// Stateful List and Table widgets.
namespace ktui;

enum ListDirection { TopToBottom, BottomToTop }

// Fit tests use the content height. Once accepted, a table row also consumes
// both margins. The half-open result excludes partial list items by default.
fn collection_heights(item: const ListItem&) -> i64, i64 {
    let h = item.text.text_height();
    return h, h;
}
fn collection_heights(row: const Row&) -> i64, i64 {
    let h = (row.height as i64) + row.top_margin + row.bottom_margin;
    return row.height, if h > 65535 { 65535 } else { h };
}

fn collection_bounds<W>(items: const W[:], selected: i64, offset: i64, capacity: i64,
    padding: i64, is_table: bool, partial: bool) -> i64, i64 {
    return measured_bounds(items,selected,offset,capacity,padding,is_table,partial,collection_heights);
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
    highlight_symbol:        const u8[:]      = "",
    highlight_spacing:       HighlightSpacing = HighlightSpacing.WhenSelected,
    direction:               ListDirection    = ListDirection.TopToBottom,
    scroll_padding:          u16              = 0,
    partial_items:           bool             = false,
    highlight_line:          Line             = Line { .. },
    has_highlight_line:      bool             = false,
    repeat_highlight_symbol: bool             = false,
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
    out.has_highlight_line = false;
    out.highlight_style = style;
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

fn normalize_list_state(l: List, state: ListState&) { state.reconcile(l.items.len); }

fn with_partial_items(l: List, enabled: bool = true) -> List {
    var out = l;
    out.partial_items = enabled;
    return out;
}
fn with_highlight(l: List, symbol: Line, style: Style) -> List {
    var out = l;
    out.highlight_line = symbol;
    out.has_highlight_line = true;
    out.highlight_style = style;
    return out;
}

fn render_list(buf: Buffer&, target: Rect, l: List, state: ListState&) {
    normalize_list_state(l, state);
    var area = target.intersection(buf.area);
    if area.is_empty() { return; }
    buf.set_style(area, l.style);
    if l.has_block {
        render_block(buf, area, l.container);
        area = l.container.inner(area);
    }
    if area.is_empty() || l.items.len == 0 { return; }
    let first, end = collection_bounds(l.items, state.selected, state.offset, area.height,
        l.scroll_padding, false, l.partial_items);
    state.offset = first;
    let symbol = if l.has_highlight_line { l.highlight_line } else { raw_line(l.highlight_symbol) };
    var prefix = 0;
    if should_render_highlight_spacing(l.highlight_spacing, state.selected >= 0) {
        prefix = symbol.line_width();
        if prefix > area.width { prefix = area.width; }
    }
    var spaces: u8[>..] = [];
    for i in prefix { spaces.push(' '); }
    var consumed = 0;
    let reverse = l.direction == ListDirection.BottomToTop;
    for index in first..end {
        let item = l.items[index];
        let selected = index == state.selected;
        let height = item.text.text_height();
        let available = area.height - consumed;
        let visible = if height < available { height } else { available };
        let skip = if reverse { height - visible } else { 0 };
        let y = if reverse { area.bottom() - consumed - visible } else { area.y + consumed };
        let row = rect(area.x, y, area.width, visible);
        buf.set_style(row, l.style.patch(item.style));
        let content = rect(area.x + prefix, y, area.width - prefix, visible);
        if skip > 0 {
            render_paragraph(buf, content, paragraph_from_text(item.text).with_scroll(0, skip));
        } else {
            render_text_widget(buf, content, item.text);
        }
        if selected { buf.set_style(row, l.highlight_style); }
        if prefix > 0 {
            for j in visible {
                if selected && (j + skip == 0 || l.repeat_highlight_symbol) {
                    render_line_widget(buf, rect(area.x, y+j, prefix, 1), symbol);
                } else {
                    buf.set_stringn(area.x, y+j, spaces, prefix, style());
                }
            }
        }
        consumed += visible;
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

struct TableCell {
    content: Text,
    column_span: u16 = 1,
    style: Style = Style { .. },
}
fn table_cell(content: Text) -> TableCell { TableCell { content: content, .. } }
fn with_column_span(cell: TableCell, count: u16) -> TableCell {
    var out = cell;
    out.column_span = count;
    return out;
}
struct Row {
    table_cells:   const TableCell[:],
    cells:         const Text[:],
    style:         Style = Style { .. },
    height:        u16   = 1,
    top_margin:    u16   = 0,
    bottom_margin: u16   = 0,
}
fn cell_row(cells: const TableCell[:]) -> Row { Row { table_cells: cells, .. } }
struct Table {
    flex: Flex = Flex.Start,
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
    highlight_symbol:       const u8[:]      = "",
    highlight_spacing:      HighlightSpacing = HighlightSpacing.WhenSelected,
    auto_scroll_columns:    bool             = false,
    highlight_text:         Text             = Text { .. },
    has_highlight_text:     bool             = false,
    column_spacing:         u16              = 1,
    scroll_padding:         u16              = 0,
}

fn with_flex(t: Table, flex: Flex) -> Table {
    var out = t;
    out.flex = flex;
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
    out.has_highlight_text = false;
    out.highlight_style = style;
    return out;
}

fn render_table_row(buf: Buffer&, target: Rect, columns: const Rect[:], row: Row, style: Style,
    spacing: u16, col_offset: i64) {
    if target.height == 0 { return; }
    buf.set_style(target, style);
    var column = -col_offset;
    fn draw_cell(cell: TableCell) {
        let start = if column < 0 { 0 } else { column };
        column += cell.column_span;
        let end = if column > columns.len { columns.len } else { column };
        if end <= start { return; }
        var width = (end-start-1) * spacing;
        for i in start..end { width += columns[i].width; }
        let area = rect(columns[start].x,target.y,width,target.height).intersection(target);
        buf.set_style(area,cell.style);
        render_text_widget(buf,area,cell.content);
    }
    if row.table_cells.len > 0 {
        for cell in row.table_cells { draw_cell(cell); }
    } else {
        for value in row.cells { draw_cell(table_cell(value)); }
    }
}

fn with_table_highlight(t: Table, symbol: Text, style: Style) -> Table {
    var out = t;
    out.highlight_text = symbol;
    out.has_highlight_text = true;
    out.highlight_style = style;
    return out;
}

fn row_columns(row: const Row&) -> i64 {
    return if row.table_cells.len > 0 { row.table_cells.len } else { row.cells.len };
}

fn normalize_table_state(t: Table, state: TableState&) {
    var count = 0;
    for row in t.rows {
        let n = row_columns(row);
        if n > count { count = n; }
    }
    if t.has_header && row_columns(t.header) > count { count = row_columns(t.header); }
    if t.has_footer && row_columns(t.footer) > count { count = row_columns(t.footer); }
    state.reconcile(t.rows.len,count,t.widths.len);
}

fn table_sections(t: const Table&, area: Rect) -> Rect, Rect, Rect {
    if !t.has_header && !t.has_footer { return Rect { .. }, area, Rect { .. }; }
    let h = if t.has_header { t.header } else { Row { height: 0, .. } };
    let f = if t.has_footer { t.footer } else { Row { height: 0, .. } };
    // Without margins the footer has priority when the two fixed bands
    // cannot both fit. Partition directly, avoiding a seven-part solve.
    if h.top_margin == 0 && h.bottom_margin == 0 && f.top_margin == 0 && f.bottom_margin == 0 {
        let bottom = if f.height < area.height { f.height } else { area.height };
        let space = area.height-bottom;
        let top = if h.height < space { h.height } else { space };
        return rect(area.x,area.y,area.width,top),
            rect(area.x,area.y+top,area.width,space-top),
            rect(area.x,area.y+space,area.width,bottom);
    }
    let sizes = [length(h.top_margin), length(h.height), length(h.bottom_margin),
        constraint_min(0), length(f.top_margin), length(f.height), length(f.bottom_margin)];
    let parts = vertical(sizes).split(area);
    return parts[1], parts[3], parts[5];
}

fn render_table(buf: Buffer&, target: Rect, t: Table, state: TableState&) {
    var area = target.intersection(buf.area);
    if area.is_empty() { return; }
    buf.set_style(area, t.style);
    if t.has_block {
        render_block(buf, area, t.container);
        area = t.container.inner(area);
    }
    if area.is_empty() { return; }
    normalize_table_state(t, state);
    let symbol = if t.has_highlight_text { t.highlight_text } else { raw_text(t.highlight_symbol) };
    var prefix = 0;
    if should_render_highlight_spacing(t.highlight_spacing, state.selected >= 0) {
        prefix = symbol.text_width();
        if prefix > area.width { prefix = area.width; }
    }
    let content = rect(area.x + prefix, area.y, area.width - prefix, area.height);
    var defaults: Constraint[>..] = [];
    if t.widths.len == 0 && state.column_count > 0 {
        for i in state.column_count { defaults.push(length(area.width / state.column_count)); }
    }
    let widths = if t.widths.len > 0 { t.widths } else { defaults[..] };
    if state.selected_column >= 0 && state.selected_column < state.column_offset {
        state.column_offset = state.selected_column;
    }
    var columns = horizontal(widths[state.column_offset..]).with_flex(t.flex).with_spacing(t.column_spacing).split(content);
    while t.auto_scroll_columns && state.selected_column > state.column_offset && state.selected_column < widths.len {
        let rel = state.selected_column - state.column_offset;
        if columns[rel].width > 0 { break; }
        state.column_offset++;
        columns = horizontal(widths[state.column_offset..]).with_flex(t.flex).with_spacing(t.column_spacing).split(content);
    }
    let header, body, footer = table_sections(t, area);
    if t.has_header {
        render_table_row(buf, header, columns, t.header, t.header.style, t.column_spacing, state.column_offset);
    }
    if t.has_footer {
        render_table_row(buf, footer, columns, t.footer, t.footer.style, t.column_spacing, state.column_offset);
    }
    if t.rows.len == 0 { return; }
    let first, end = collection_bounds(t.rows, state.selected, state.offset, body.height,
        t.scroll_padding, true, true);
    state.offset = first;
    var y = body.y as i64;
    var selected_row = Rect { .. };
    for index in first..end {
        let row = t.rows[index];
        let top = y + row.top_margin;
        if top >= body.bottom() { break; }
        let available = body.bottom() - top;
        let height = if row.height < available { row.height as i64 } else { available };
        let row_area = rect(body.x, top, body.width, height);
        render_table_row(buf, row_area, columns, row, row.style, t.column_spacing, state.column_offset);
        if index == state.selected {
            selected_row = row_area;
            if prefix > 0 { render_text_widget(buf, rect(body.x, top, prefix, height), symbol); }
        }
        let base, full = collection_heights(row);
        y += full;
    }
    if !selected_row.is_empty() { buf.set_style(selected_row, t.highlight_style); }
    let rel = state.selected_column - state.column_offset;
    if rel >= 0 && rel < columns.len {
        let col = rect(columns[rel].x, body.y, columns[rel].width, body.height);
        buf.set_style(col, t.column_highlight_style);
        if !selected_row.is_empty() { buf.set_style(selected_row.intersection(col), t.cell_highlight_style); }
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
