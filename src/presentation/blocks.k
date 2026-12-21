// Borders, titles, padding and Clear.
namespace ktui;

let BORDER_NONE:   u8 = 0;
let BORDER_LEFT:   u8 = 1;
let BORDER_RIGHT:  u8 = 2;
let BORDER_TOP:    u8 = 4;
let BORDER_BOTTOM: u8 = 8;
let BORDER_ALL:    u8 = 15;

enum BorderType {
    Plain, Rounded, Double, Thick, QuadrantInside, QuadrantOutside,
    LightDoubleDashed, HeavyDoubleDashed, LightTripleDashed, HeavyTripleDashed, LightQuadrupleDashed, HeavyQuadrupleDashed,
}

let EMPTY_BLOCK_TITLES: Line[0] = [];

enum TitlePosition { Top, Bottom }

struct BlockTitle {
    line:     Line,
    position: TitlePosition = TitlePosition.Top,
    fixed:    bool          = false,
}

fn block_title(line: Line) -> BlockTitle { BlockTitle { line: line, .. } }
fn block_title(line: Line, position: TitlePosition) -> BlockTitle { BlockTitle { line, position, true } }

struct Block {
    title_position:         TitlePosition = TitlePosition.Top,
    positioned_titles:      const BlockTitle[:],
    top_title:              Line          = Line { .. },
    has_top_title:          bool          = false,
    shadow:                 Shadow        = Shadow { .. },
    has_shadow:             bool          = false,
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
fn with_title_position(b: Block, position: TitlePosition) -> Block {
    var out = b;
    out.title_position = position;
    return out;
}
fn with_positioned_titles(b: Block, titles: const BlockTitle[:]) -> Block {
    var out = b;
    out.positioned_titles = titles;
    return out;
}
fn with_top_title(b: Block, title: Line) -> Block {
    var out = b;
    out.top_title = title;
    out.has_top_title = true;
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
    out.bottom_title_alignment = alignment;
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
        QuadrantInside => BorderSet { "▄", "▀", "▐", "▌", "▗", "▖", "▝", "▘" },
        QuadrantOutside => BorderSet { "▀", "▄", "▌", "▐", "▛", "▜", "▙", "▟" },
        LightDoubleDashed => BorderSet { LIGHT_DOUBLE_DASH_HORIZONTAL, LIGHT_DOUBLE_DASH_HORIZONTAL,
            LIGHT_DOUBLE_DASH_VERTICAL, LIGHT_DOUBLE_DASH_VERTICAL, "┌", "┐", "└", "┘" },
        HeavyDoubleDashed => BorderSet { HEAVY_DOUBLE_DASH_HORIZONTAL, HEAVY_DOUBLE_DASH_HORIZONTAL,
            HEAVY_DOUBLE_DASH_VERTICAL, HEAVY_DOUBLE_DASH_VERTICAL, "┏", "┓", "┗", "┛" },
        LightTripleDashed => BorderSet { LIGHT_TRIPLE_DASH_HORIZONTAL, LIGHT_TRIPLE_DASH_HORIZONTAL,
            LIGHT_TRIPLE_DASH_VERTICAL, LIGHT_TRIPLE_DASH_VERTICAL, "┌", "┐", "└", "┘" },
        HeavyTripleDashed => BorderSet { HEAVY_TRIPLE_DASH_HORIZONTAL, HEAVY_TRIPLE_DASH_HORIZONTAL,
            HEAVY_TRIPLE_DASH_VERTICAL, HEAVY_TRIPLE_DASH_VERTICAL, "┏", "┓", "┗", "┛" },
        LightQuadrupleDashed => BorderSet { LIGHT_QUADRUPLE_DASH_HORIZONTAL, LIGHT_QUADRUPLE_DASH_HORIZONTAL,
            LIGHT_QUADRUPLE_DASH_VERTICAL, LIGHT_QUADRUPLE_DASH_VERTICAL, "┌", "┐", "└", "┘" },
        HeavyQuadrupleDashed => BorderSet { HEAVY_QUADRUPLE_DASH_HORIZONTAL, HEAVY_QUADRUPLE_DASH_HORIZONTAL,
            HEAVY_QUADRUPLE_DASH_VERTICAL, HEAVY_QUADRUPLE_DASH_VERTICAL, "┏", "┓", "┗", "┛" },

        Plain => BorderSet { "─", "─", "│", "│", "┌", "┐", "└", "┘" },
        Rounded => BorderSet { "─", "─", "│", "│", "╭", "╮", "╰", "╯" },
        Double => BorderSet { "═", "═", "║", "║", "╔", "╗", "╚", "╝" },
        Thick => BorderSet { "━", "━", "┃", "┃", "┏", "┓", "┗", "┛" },
    };
    return out;
}

fn title_at(t: BlockTitle, fallback: TitlePosition) -> TitlePosition {
    if t.fixed { t.position } else { fallback }
}

fn has_title_at(b: Block, position: TitlePosition) -> bool {
    if b.title_position == position && (b.has_title || b.titles.len > 0) { return true; }
    if position == TitlePosition.Top && b.has_top_title { return true; }
    if position == TitlePosition.Bottom && (b.has_bottom_title || b.bottom_titles.len > 0) { return true; }
    for t in b.positioned_titles {
        if t.title_at(b.title_position) == position { return true; }
    }
    return false;
}

fn block_padding(b: Block) -> Padding {
    var padding = b.padding;
    if b.borders & BORDER_LEFT != 0 && padding.left < 65535 { padding.left++; }
    if b.borders & BORDER_RIGHT != 0 && padding.right < 65535 { padding.right++; }
    if (b.borders & BORDER_TOP != 0 || b.has_title_at(TitlePosition.Top)) && padding.top < 65535 { padding.top++; }
    if (b.borders & BORDER_BOTTOM != 0 || b.has_title_at(TitlePosition.Bottom)) && padding.bottom < 65535 { padding.bottom++; }
    return padding;
}
fn horizontal_space(b: Block) -> i64, i64 {
    let p = b.block_padding();
    return p.left, p.right;
}
fn vertical_space(b: Block) -> i64, i64 {
    let p = b.block_padding();
    return p.top, p.bottom;
}
fn inner(b: Block, target: Rect) -> Rect {
    let p = b.block_padding();
    let dx = if target.width == 0 { b.padding.left } else { p.left };
    let dy = if target.height == 0 { b.padding.top } else { p.top };
    let x = target.x as i64 + dx;
    let y = target.y as i64 + dy;
    let w = target.width as i64 - p.left - p.right;
    let h = target.height as i64 - p.top - p.bottom;
    return rect(if x > 65535 { 65535 } else { x }, if y > 65535 { 65535 } else { y },
        if w < 0 { 0 } else { w }, if h < 0 { 0 } else { h });
}

// Widgets with an optional container share one geometry and rendering path.
fn inner_if_some<T>(widget: const T&, target: Rect) -> Rect {
    if widget.has_block { widget.container.inner(target) } else { target }
}

fn render_container<T>(buf: Buffer&, area: Rect, widget: const T&) -> Rect {
    if widget.has_block { render_block(buf, area, widget.container); }
    return inner_if_some(widget, area);
}

fn render_title_row(buf: Buffer&, target_row: Rect, titles: const Line[:], fallback: Alignment, style: Style) {
    let area = target_row.intersection(buf.area);
    if area.is_empty() { return; }
    for alignment in [Alignment.Left, Alignment.Center, Alignment.Right] {
        var x:         i64 = area.x;
        var available: i64 = area.width;
        var skip = 0;
        if alignment == Alignment.Center {
            var total = 0;
            for t in titles {
                if (if t.has_alignment { t.alignment } else { fallback }) == alignment {
                    total += t.line_width() + 1;
                    if total > 65535 { total = 65535; }
                }
            }
            if total == 0 { continue; }
            total--;
            if total <= available { x += (available - total) / 2; }
            else { skip = (total - available) / 2; }
        }
        for i in titles.len {
            if available <= 0 { break; }
            var t = titles[if alignment == Alignment.Right { titles.len - 1 - i } else { i }];
            if (if t.has_alignment { t.alignment } else { fallback }) != alignment { continue; }
            var width = t.line_width();
            if width > available { width = available; }
            if skip > 0 {
                width = if width > skip { width - skip } else { 0 };
                t = t.aligned_line(Alignment.Right);
                skip = if skip > width + 1 { skip - width - 1 } else { 0 };
            } else if alignment == Alignment.Center { t = t.aligned_line(Alignment.Left); }
            let start = if alignment == Alignment.Right { x + available - width } else { x };
            let target = rect(start, area.y, width, 1);
            if width > 0 {
                buf.set_style(target, style);
                // Preserve a leading wide glyph when a later title starts
                // on its second cell. Diffing still steps over that cell.
                let at = buf.index_of(start, area.y);
                let covered = start > area.x && buf.content[at].skip &&
                    !buf.content[at - 1].skip && buf.content[at - 1].cell_width() == 2;
                if covered { buf.content[at].skip = false; }
                render_line_widget(buf, target, t);
                if covered { buf.content[at].skip = true; }
            }
            available -= width + 1;
            if alignment != Alignment.Right { x += width + 1; }
        }
    }
}

fn render_block_all_titles(buf: Buffer&, area: Rect, b: Block, resolved_title_style: Style) {
    let left = if b.borders & BORDER_LEFT != 0 { 1 } else { 0 };
    let right = if b.borders & BORDER_RIGHT != 0 { 1 } else { 0 };
    if area.width <= left + right { return; }
    for position in [TitlePosition.Top, TitlePosition.Bottom] {
        let bottom = position == TitlePosition.Bottom;
        let y = if bottom { area.bottom() - 1 } else { area.y as i64 };
        let row = rect(area.x + left, y, area.width - left - right, 1);
        let alignment = if bottom { b.bottom_title_alignment } else { b.title_alignment };
        let defaults = b.title_position == position;
        let fixed = if bottom { b.has_bottom_title || b.bottom_titles.len > 0 } else { b.has_top_title };
        if !fixed && b.positioned_titles.len == 0 {
            if !defaults { continue; }
            if !b.has_title {
                if b.titles.len > 0 { render_title_row(buf, row, b.titles, alignment, resolved_title_style); }
                continue;
            }
            if b.titles.len == 0 {
                render_title_row(buf, row, [b.title], alignment, resolved_title_style);
                continue;
            }
        }
        var titles: Line[>..] = [];
        if defaults {
            if b.has_title { titles.push(b.title); }
            titles.append(b.titles);
        }
        if bottom {
            if b.has_bottom_title { titles.push(b.bottom_title); }
            titles.append(b.bottom_titles);
        } else if b.has_top_title { titles.push(b.top_title); }
        for t in b.positioned_titles {
            if t.title_at(b.title_position) == position { titles.push(t.line); }
        }
        if titles.len > 0 { render_title_row(buf, row, titles, alignment, resolved_title_style); }
    }
}

fn render_block(buf: Buffer&, target: Rect, b: Block) {
    let area = target.intersection(buf.area);
    if area.is_empty() { return; }
    if b.has_shadow { buf.render_shadow(area, b.shadow); }
    buf.set_style(area, b.style);
    let resolved_title_style = b.title_style;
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
    let draw_bottom = b.borders & BORDER_BOTTOM != 0;
    let draw_left = b.borders & BORDER_LEFT != 0;
    let draw_right = b.borders & BORDER_RIGHT != 0;
    let horizontal_start = x0 + (if merging && draw_left { 1 } else { 0 });
    let horizontal_end = x1 + 1 - (if merging && draw_right && x1 > 0 { 1 } else { 0 });
    let vertical_start = y0 + (if merging && draw_top { 1 } else { 0 });
    let vertical_end = y1 + 1 - (if merging && draw_bottom && y1 > 0 { 1 } else { 0 });
    // A one-cell dimension puts opposing edges on the same cells.
    // Ratatui paints sides clockwise from the left and corners in reverse
    // row order. Preserve all writes for Exact and Fuzzy merges as well.
    if draw_left {
        for y in vertical_start..vertical_end { draw_border(x0, y, set.left); }
    }
    if draw_top {
        for x in horizontal_start..horizontal_end { draw_border(x, y0, set.top); }
    }
    if draw_right {
        for y in vertical_start..vertical_end { draw_border(x1, y, set.right); }
    }
    if draw_bottom {
        for x in horizontal_start..horizontal_end { draw_border(x, y1, set.bottom); }
    }
    if draw_bottom && draw_right { draw_border(x1, y1, set.bottom_right); }
    if draw_top && draw_right { draw_border(x1, y0, set.top_right); }
    if draw_bottom && draw_left { draw_border(x0, y1, set.bottom_left); }
    if draw_top && draw_left { draw_border(x0, y0, set.top_left); }
    render_block_all_titles(buf, area, b, resolved_title_style);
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

// Only the portion of the translated rectangle outside the base casts a shadow.
struct Shadow {
    offset: Offset      = Offset { 1, 1 },
    style:  Style       = Style { .. },
    symbol: const u8[:] = "",
    dimmed: bool        = false,
}
fn with_shadow(b: Block, shadow: Shadow) -> Block {
    var out = b;
    out.shadow = shadow;
    out.has_shadow = true;
    out
}
fn render_shadow(buf: Buffer&, base: Rect, shadow: Shadow) {
    let area = base.offset(shadow.offset).intersection(buf.area);
    for y in (area.y as i64)..(area.bottom() as i64) {
        for x in (area.x as i64)..(area.right() as i64) {
            if base.contains(Position { x as u16, y as u16 }) { continue; }
            let idx = buf.index_of(x, y);
            var s = buf.content[idx].style.patch(shadow.style);
            if shadow.dimmed {
                s = s.dim();
                s.bg = match s.bg {
                    Rgb c => Color.Rgb { c.r / 2, c.g / 2, c.b / 2 },
                    _ => Color.Black,
                };
            }
            buf.content[idx].style = s;
            if shadow.symbol.len > 0 { buf.set_symbol(x, y, shadow.symbol); }
        }
    }
}
fn render_shadow_with<F>(buf: Buffer&, base: Rect, shadow: Shadow) {
    buf.render_shadow(base, shadow);
    F(base.offset(shadow.offset).intersection(buf.area), base, buf);
}
fn render_widget(frame: Frame&, shadow: Shadow, area: Rect) { frame.buffer.render_shadow(area, shadow); }
fn render_widget(frame: Frame&, shadow: Shadow) { frame.render_widget(shadow, frame.area()); }
