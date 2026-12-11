// Borders, titles, padding and Clear.
namespace ktui;

let BORDER_NONE:   u8 = 0;
let BORDER_LEFT:   u8 = 1;
let BORDER_RIGHT:  u8 = 2;
let BORDER_TOP:    u8 = 4;
let BORDER_BOTTOM: u8 = 8;
let BORDER_ALL:    u8 = 15;

enum BorderType { Plain, Rounded, Double, Thick }

struct BorderSet {
    top:          const u8[:],
    bottom:       const u8[:],
    left:         const u8[:],
    right:        const u8[:],
    top_left:     const u8[:],
    top_right:    const u8[:],
    bottom_left:  const u8[:],
    bottom_right: const u8[:],
}

let EMPTY_BLOCK_TITLES: Line[0] = [];

struct Block {
    title:                  Line          = Line { .. },
    has_title:              bool          = false,
    titles:                 const Line[:] = EMPTY_BLOCK_TITLES,
    bottom_title:           Line          = Line { .. },
    has_bottom_title:       bool          = false,
    bottom_titles:          const Line[:] = EMPTY_BLOCK_TITLES,
    title_alignment:        Alignment     = Alignment.Left,
    bottom_title_alignment: Alignment     = Alignment.Left,
    borders:                u8            = BORDER_NONE,
    border_type:            BorderType    = BorderType.Plain,
    border_style:           Style         = Style { .. },
    style:                  Style         = Style { .. },
    title_style:            Style         = Style { .. },
    has_title_style:        bool          = false,
    padding:                Padding       = Padding { .. },
    custom_border_set:      BorderSet     = BorderSet { .. },
    has_custom_border_set:  bool          = false,
    merge_borders:          bool          = false,
    merge_strategy:         MergeStrategy = MergeStrategy.Replace,
}

struct Clear {}
struct Fill { symbol: const u8[:] = " ", style: Style = Style { .. } }

fn new_block() -> Block { Block { .. } }
fn bordered() -> Block { Block { borders: BORDER_ALL, .. } }
fn with_title(b: Block, title: Line) -> Block {
    var out = b;
    out.title = title;
    out.has_title = true;
    return out;
}
fn with_bottom_title(b: Block, title: Line) -> Block {
    var out = b;
    out.bottom_title = title;
    out.has_bottom_title = true;
    return out;
}
fn with_titles(b: Block, titles: const Line[:]) -> Block {
    var out = b;
    out.titles = titles;
    return out;
}
fn with_bottom_titles(b: Block, titles: const Line[:]) -> Block {
    var out = b;
    out.bottom_titles = titles;
    return out;
}
fn with_borders(b: Block, borders: u8) -> Block {
    var out = b;
    out.borders = borders;
    return out;
}
fn with_border_type(b: Block, kind: BorderType) -> Block {
    var out = b;
    out.border_type = kind;
    return out;
}
fn with_block_style(b: Block, style: Style) -> Block {
    var out = b;
    out.style = style;
    return out;
}
fn with_border_style(b: Block, style: Style) -> Block {
    var out = b;
    out.border_style = style;
    return out;
}
fn with_title_style(b: Block, style: Style) -> Block {
    var out = b;
    out.title_style = style;
    out.has_title_style = true;
    return out;
}
fn border_set_from_lines(set: LineSet) -> BorderSet {
    let out = BorderSet {
        top:         set.horizontal, bottom: set.horizontal, left: set.vertical, right: set.vertical,
        top_left:    set.top_left, top_right: set.top_right,
        bottom_left: set.bottom_left, bottom_right: set.bottom_right,
    };
    return out;
}

fn with_border_set(b: Block, set: BorderSet) -> Block {
    var out = b;
    out.custom_border_set = set;
    out.has_custom_border_set = true;
    return out;
}
fn with_line_set(b: Block, set: LineSet) -> Block {
    return b.with_border_set(border_set_from_lines(set));
}
fn with_title_alignment(b: Block, alignment: Alignment) -> Block {
    var out = b;
    out.title_alignment = alignment;
    return out;
}
fn with_bottom_title_alignment(b: Block, alignment: Alignment) -> Block {
    var out = b;
    out.bottom_title_alignment = alignment;
    return out;
}

fn with_border_merging(b: Block, strategy: MergeStrategy) -> Block {
    var out = b;
    out.merge_borders = true;
    out.merge_strategy = strategy;
    return out;
}

fn with_padding(b: Block, padding: Padding) -> Block {
    var out = b;
    out.padding = padding;
    return out;
}

fn border_set(kind: BorderType) -> BorderSet {
    let out = match kind {
        Plain => BorderSet { "─", "─", "│", "│", "┌", "┐", "└", "┘" },
        Rounded => BorderSet { "─", "─", "│", "│", "╭", "╮", "╰", "╯" },
        Double => BorderSet { "═", "═", "║", "║", "╔", "╗", "╚", "╝" },
        Thick => BorderSet { "━", "━", "┃", "┃", "┏", "┓", "┗", "┛" },
    };
    return out;
}

fn inner(b: Block, target: Rect) -> Rect {
    var padding = b.padding;
    if b.borders & BORDER_LEFT != 0 && padding.left < 65535 { padding.left++; }
    if b.borders & BORDER_RIGHT != 0 && padding.right < 65535 { padding.right++; }
    if b.borders & BORDER_TOP != 0 && padding.top < 65535 { padding.top++; }
    if b.borders & BORDER_BOTTOM != 0 && padding.bottom < 65535 { padding.bottom++; }
    return target.padded(padding);
}

fn render_block_title(buf: Buffer&, target: Rect, title: Line, alignment: Alignment, bottom_title: bool,
    borders: u8, base_style: Style, has_base_style: bool) {
    if target.width == 0 || target.height == 0 { return; }
    let left_pad = if borders & BORDER_LEFT != 0 { 1 } else { 0 };
    let right_pad = if borders & BORDER_RIGHT != 0 { 1 } else { 0 };
    if target.width <= left_pad + right_pad { return; }
    let max_width = target.width - left_pad - right_pad;
    let width = if title.line_width() < max_width { title.line_width() } else { max_width };
    let effective_alignment = if title.has_alignment { title.alignment } else { alignment };
    let x = target.x + left_pad + aligned_offset(effective_alignment, max_width, width);
    let y = if bottom_title { target.bottom() - 1 } else { target.y as i64 };
    if has_base_style && width > 0 {
        for col in x..(x + width) {
            if buf.in_bounds(col, y) { buf.content[buf.index_of(col, y)].style = base_style; }
        }
    }
    buf.set_line(x, y, title, max_width);
}

fn render_block_all_titles(buf: Buffer&, area: Rect, b: Block, resolved_title_style: Style) {
    if b.has_title {
        render_block_title(buf, area, b.title, b.title_alignment, false, b.borders,
            resolved_title_style, b.has_title_style);
    }
    for title in b.titles {
        render_block_title(buf, area, title, b.title_alignment, false, b.borders,
            resolved_title_style, b.has_title_style);
    }
    let has_any_top = b.has_title || b.titles.len > 0;
    if area.height > 1 || !has_any_top {
        if b.has_bottom_title {
            render_block_title(buf, area, b.bottom_title, b.bottom_title_alignment, true, b.borders,
                resolved_title_style, b.has_title_style);
        }
        for title in b.bottom_titles {
            render_block_title(buf, area, title, b.bottom_title_alignment, true, b.borders,
                resolved_title_style, b.has_title_style);
        }
    }
}

fn render_block(buf: Buffer&, target: Rect, b: Block) {
    let area = target.intersection(buf.area);
    if area.is_empty() { return; }
    buf.set_style(area, b.style);
    let resolved_title_style = b.style.patch(b.title_style);
    if b.borders == BORDER_NONE {
        render_block_all_titles(buf, area, b, resolved_title_style);
        return;
    }
    let set = if b.has_custom_border_set { b.custom_border_set } else { border_set(b.border_type) };
    let merged_style = b.style.patch(b.border_style);
    let merging = b.merge_strategy != MergeStrategy.Replace;
    let use_merge = b.merge_borders || merging;
    fn draw_border(x: i64, y: i64, symbol: const u8[:]) {
        if use_merge {
            buf.merge_buffer_symbol(x, y, symbol, b.merge_strategy);
            if buf.in_bounds(x, y) {
                let index = buf.index_of(x, y);
                buf.content[index].style = buf.content[index].style.patch(merged_style);
            }
        } else { buf.set_string(x, y, symbol, merged_style); }
    }
    let x0 = area.x as i64;
    let y0 = area.y as i64;
    let x1 = area.right() as i64 - 1;
    let y1 = area.bottom() as i64 - 1;
    let draw_top = b.borders & BORDER_TOP != 0;
    let draw_bottom = (b.borders & BORDER_BOTTOM != 0) && (y1 != y0 || !draw_top);
    let draw_left = b.borders & BORDER_LEFT != 0;
    let draw_right = (b.borders & BORDER_RIGHT != 0) && (x1 != x0 || !draw_left);
    let horizontal_start = x0 + (if merging && draw_left { 1 } else { 0 });
    let horizontal_end = x1 + 1 - (if merging && draw_right { 1 } else { 0 });
    let vertical_start = y0 + (if merging && draw_top { 1 } else { 0 });
    let vertical_end = y1 + 1 - (if merging && draw_bottom { 1 } else { 0 });
    if draw_top {
        for x in horizontal_start..horizontal_end { draw_border(x, y0, set.top); }
    }
    if draw_bottom {
        for x in horizontal_start..horizontal_end { draw_border(x, y1, set.bottom); }
    }
    if draw_left {
        for y in vertical_start..vertical_end { draw_border(x0, y, set.left); }
    }
    if draw_right {
        for y in vertical_start..vertical_end { draw_border(x1, y, set.right); }
    }
    if draw_top {
        if draw_left { draw_border(x0, y0, set.top_left); }
        if draw_right { draw_border(x1, y0, set.top_right); }
    }
    if draw_bottom {
        if draw_left { draw_border(x0, y1, set.bottom_left); }
        if draw_right { draw_border(x1, y1, set.bottom_right); }
    }
    render_block_all_titles(buf, area, b, resolved_title_style);
}

fn render_clear(buf: Buffer&, target: Rect) {
    let area = target.intersection(buf.area);
    for y in (area.y as i64)..(area.bottom() as i64) {
        for x in (area.x as i64)..(area.right() as i64) {
            buf.set_cell(x, y, Cell { .. });
        }
    }
}

fn render_widget(frame: Frame&, b: Block) { render_block(frame.buffer, frame.buffer.area, b); }
fn render_widget(frame: Frame&, b: Block, area: Rect) { render_block(frame.buffer, area, b); }
fn render_widget(frame: Frame&, clear: Clear) { render_clear(frame.buffer, frame.buffer.area); }
fn render_widget(frame: Frame&, clear: Clear, area: Rect) { render_clear(frame.buffer, area); }

fn render_fill(buf: Buffer&, target: Rect, fill_widget: Fill) {
    let area = target.intersection(buf.area);
    if area.is_empty() { return; }
    buf.set_style(area, fill_widget.style);
    let sym_w = string_width(fill_widget.symbol);
    if sym_w <= 0 { return; }
    for y in (area.y as i64)..(area.bottom() as i64) {
        var x = area.x as i64;
        while x < area.right() {
            let next_x = buf.set_stringn(x, y, fill_widget.symbol, area.right() - x, fill_widget.style);
            if next_x <= x {
                buf.set_string(x, y, " ", fill_widget.style);
                x++;
            } else {
                x = next_x;
            }
        }
    }
}
fn render_widget(frame: Frame&, fill_widget: Fill) { render_fill(frame.buffer, frame.buffer.area, fill_widget); }
fn render_widget(frame: Frame&, fill_widget: Fill, area: Rect) { render_fill(frame.buffer, area, fill_widget); }
