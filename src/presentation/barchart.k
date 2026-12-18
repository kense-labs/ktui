// Vertical bar chart with values and labels.
namespace ktui;

struct Bar {
    has_label:   bool        = false,
    has_text:    bool        = false,
    label:       Line        = Line { .. },
    value:       u64         = 0,
    text:        const u8[:] = "",
    style:       Style       = Style { .. },
    value_style: Style       = Style { .. },
}
let EMPTY_BARS: Bar[0] = [];
struct BarGroup {
    label:     Line = Line { .. },
    has_label: bool = false,
    bars:      const Bar[:],
}
let EMPTY_BAR_GROUPS: BarGroup[0] = [];

struct BarChart {
    bars:           const Bar[:],
    groups:         const BarGroup[:] = EMPTY_BAR_GROUPS,
    container:      Block             = Block { .. },
    has_block:      bool              = false,
    style:          Style             = Style { .. },
    bar_set:        const u8[:][9]    = SPARKLINE_BARS,
    label_style:    Style             = Style { .. },
    bar_style:      Style             = Style { .. },
    value_style:    Style             = Style { .. },
    bar_width:      u16               = 1,
    bar_gap:        u16               = 1,
    group_gap:      u16               = 0,
    has_max:        bool              = false,
    max:            u64               = 0,
    use_unicode:    bool              = true,
    value_at_start: bool              = true,
    direction:      Direction         = Direction.Vertical,
}

fn bar(value: u64) -> Bar { Bar { value: value, .. } }
fn bar(value: u64, label: Line) -> Bar {
    return Bar { label: label, value: value, has_label: true, .. };
}
fn bar(value: u64, label: const u8[:]) -> Bar {
    let line = raw_line(label);
    let out = Bar { label: line, value: value, has_label: true, .. };
    return out;
}
fn with_text_value(item: Bar, text: const u8[:]) -> Bar {
    var out = item;
    out.text = text;
    out.has_text = true;
    return out;
}
fn with_max(c: BarChart, maximum: u64) -> BarChart {
    var out = c;
    out.max = maximum;
    out.has_max = true;
    return out;
}
fn with_value_at_start(c: BarChart, enabled: bool) -> BarChart {
    var out = c;
    out.value_at_start = enabled;
    return out;
}
fn bar_group(bars: const Bar[:]) -> BarGroup {
    let out = BarGroup { bars: bars, .. };
    return out;
}
fn with_group_label(g: BarGroup, label: Line) -> BarGroup {
    var out = g;
    out.label = label;
    out.has_label = true;
    return out;
}
fn bar_chart(bars: const Bar[:]) -> BarChart {
    let out = BarChart { bars: bars, .. };
    return out;
}
fn bar_chart_from_groups(groups: const BarGroup[:]) -> BarChart {
    let out = BarChart { bars: EMPTY_BARS, groups: groups, .. };
    return out;
}
fn with_barchart_block(c: BarChart, b: Block) -> BarChart {
    var out = c;
    out.container = b;
    out.has_block = true;
    return out;
}
fn horizontal_bar_chart(bars: const Bar[:]) -> BarChart {
    let out = BarChart { bars: bars, value_at_start: true, direction: Direction.Horizontal, .. };
    return out;
}
fn with_bar_set(c: BarChart, symbols: const u8[:][9]) -> BarChart {
    assert(symbols.len == 9);
    var out = c;
    out.bar_set = symbols;
    return out;
}
fn with_label_style(c: BarChart, style: Style) -> BarChart {
    var out = c;
    out.label_style = style;
    return out;
}
fn with_barchart_direction(c: BarChart, direction: Direction) -> BarChart {
    var out = c;
    out.direction = direction;
    return out;
}
fn with_group_gap(c: BarChart, gap: i64) -> BarChart {
    assert(gap >= 0 && gap <= 65535);
    var out = c;
    out.group_gap = gap as u16;
    return out;
}

fn draw_horizontal_bar(buf: Buffer&, area: Rect, y: i64, height: i64, lw_draw: i64,
    bar_start_x: i64, bar_area_width: i64, item: Bar, maximum: u64, c: BarChart) {
    if lw_draw > 0 {
        buf.set_line(area.x, y + height / 2, item.label, lw_draw);
    }
    if bar_area_width <= 0 { return; }
    let ticks = chart_ticks(item.value, maximum, bar_area_width * 8);
    let filled = ticks / 8;
    let bar_style = c.style.patch(c.bar_style).patch(item.style);
    let fraction = if !c.value_at_start && c.use_unicode && filled < bar_area_width {
        ticks % 8
    } else { 0 };
    for dy in height {
        for dx in bar_area_width {
            buf.set_string(bar_start_x + dx, y + dy, c.bar_set[if dx < filled { 8 } else { 0 }], bar_style);
        }
        if fraction > 0 { buf.set_string(bar_start_x + filled, y + dy, BAR_EIGHTHS[fraction], bar_style); }
    }
    var value_text: u8[>..] = [];
    if item.has_text || item.text.len > 0 { value_text.append(item.text); } else { format(value_text, item.value); }
    let value_width = string_width(value_text);
    let value_y = y + height / 2;
    let val_style = c.style.patch(c.value_style).patch(item.value_style);
    if c.value_at_start {
        // Keep a wide cluster intact when the fill boundary cuts through it.
        buf.set_stringn(bar_start_x, value_y, value_text, bar_area_width, bar_style);
        buf.set_stringn(bar_start_x, value_y, value_text, filled, val_style);
        return;
    }
    if value_width > 0 {
        if filled >= value_width {
            let value_x = bar_start_x + filled - value_width;
            buf.set_stringn(value_x, value_y, value_text, value_width, bar_style.patch(val_style));
        } else if filled < bar_area_width {
            let value_x = bar_start_x + filled + (if fraction > 0 { 1 } else { 0 });
            if value_x < area.right() {
                buf.set_stringn(value_x, value_y, value_text, area.right() - value_x, val_style);
            }
        }
    }
}

fn render_horizontal_barchart(buf: Buffer&, area: Rect, c: BarChart, maximum: u64) {
    let bar_width = c.bar_width as i64;
    var max_label_w = 0;
    if c.groups.len > 0 {
        for g in c.groups {
            for item in g.bars {
                let lw = item.label.line_width();
                if lw > max_label_w { max_label_w = lw; }
            }
        }
    } else {
        for item in c.bars {
            let lw = item.label.line_width();
            if lw > max_label_w { max_label_w = lw; }
        }
    }
    let label_col_w = if max_label_w > 0 {
        (if max_label_w + 1 < area.width { max_label_w + 1 } else { area.width as i64 })
    } else { 0 };
    let bar_start_x = area.x + label_col_w;
    let bar_area_width = area.width - label_col_w;
    let lw_draw = if max_label_w < area.width { max_label_w } else { area.width as i64 };
    var y = area.y as i64;
    let count = if c.groups.len > 0 { c.groups.len } else { 1 };
    for i in count {
        let group = if c.groups.len > 0 { c.groups[i] } else { bar_group(c.bars) };
        if group.bars.len == 0 { continue; }
        if y + bar_width > area.bottom() { return; }
        for item in group.bars {
            if y + bar_width > area.bottom() { break; }
            draw_horizontal_bar(buf, area, y, bar_width, lw_draw, bar_start_x, bar_area_width, item, maximum, c);
            y += bar_width + c.bar_gap;
        }
        let label_y = y - c.bar_gap;
        if c.group_gap > 0 && label_y < area.bottom() {
            if group.has_label && bar_area_width > 0 {
                draw_group_label(buf, bar_start_x, label_y, bar_area_width, group.label, c.label_style);
            }
            y += c.group_gap;
        }
    }
}

fn draw_group_label(buf: Buffer&, x: i64, y: i64, width: i64, label: Line, style: Style) {
    let w = if label.line_width() < width { label.line_width() } else { width };
    let offset = aligned_offset(label.alignment, width, w);
    let area = rect(x + offset, y, w, 1);
    buf.set_style(area, style);
    render_line_widget(buf, area, label);
}

fn draw_vertical_bar(buf: Buffer&, area: Rect, x: i64, width: i64, graph_height: i64,
    label_y: i64, item: Bar, maximum: u64, c: BarChart) {
    let ticks = chart_ticks(item.value, maximum, graph_height * 8);
    let filled = ticks / 8;
    let bar_style = c.style.patch(c.bar_style).patch(item.style);
    for row in graph_height {
        let y = area.y + graph_height - 1 - row;
        let level = if row < filled { 8 } else if row == filled && c.use_unicode {
            ticks % 8
        } else { 0 };
        for dx in width { buf.set_string(x + dx, y, c.bar_set[level], bar_style); }
    }
    var value_text: u8[>..] = [];
    if item.has_text || item.text.len > 0 { value_text.append(item.text); } else { format(value_text, item.value); }
    let value_width = string_width(value_text);
    let value_x = x + aligned_offset(Alignment.Center, width, value_width);
    if item.value != 0 && (value_width < width || (value_width == width && filled > 0)) {
        buf.set_stringn(value_x, area.y + graph_height - 1, value_text, value_width,
            c.style.patch(c.value_style).patch(item.value_style));
    }
    if label_y < area.y + graph_height { return; }
    let label_width = item.label.line_width();
    let visible = if label_width > width { width } else { label_width };
    let label_area = rect(x + (width - visible) / 2, label_y, visible, 1);
    buf.set_style(label_area, c.label_style);
    render_line_widget(buf, label_area, item.label);
}

fn render_barchart(buf: Buffer&, target: Rect, c: BarChart) {
    var area = target.intersection(buf.area);
    buf.set_style(area, c.style);
    area = render_container(buf, area, c);
    if area.is_empty() || (c.bars.len == 0 && c.groups.len == 0) { return; }
    if c.bar_width == 0 { return; }
    var maximum = c.max;
    if maximum == 0 && !c.has_max {
        if c.groups.len > 0 {
            for g in c.groups {
                for item in g.bars { if item.value > maximum { maximum = item.value; } }
            }
        } else {
            for item in c.bars { if item.value > maximum { maximum = item.value; } }
        }
    }
    if maximum == 0 { maximum = 1; }
    if c.direction == Direction.Horizontal {
        render_horizontal_barchart(buf, area, c, maximum);
        return;
    }
    let bar_width = c.bar_width as i64;
    let count = if c.groups.len > 0 { c.groups.len } else { 1 };
    var bar_rows = 0;
    var group_rows = 0;
    if area.height > 1 {
        for i in count {
            let group = if c.groups.len > 0 { c.groups[i] } else { bar_group(c.bars) };
            if group.bars.len == 0 { continue; }
            if group.has_label { group_rows = 1; }
            for item in group.bars {
                if item.has_label || item.label.line_width() > 0 { bar_rows = 1; break; }
            }
        }
        if area.height <= bar_rows + group_rows { group_rows = 0; }
    }
    let graph_height = area.height - bar_rows - group_rows;
    let label_y = area.bottom() - group_rows - 1;
    var x = area.x as i64;
    for i in count {
        let group = if c.groups.len > 0 { c.groups[i] } else { bar_group(c.bars) };
        if group.bars.len == 0 { continue; }
        let start = x;
        for item in group.bars {
            if x + bar_width > area.right() { break; }
            draw_vertical_bar(buf, area, x, bar_width, graph_height, label_y, item, maximum, c);
            x += bar_width + c.bar_gap;
        }
        if x == start { break; }
        if group_rows > 0 && group.has_label {
            draw_group_label(buf, start, area.bottom() - 1, x - start - c.bar_gap, group.label, c.label_style);
        }
        x += c.group_gap;
    }
}

fn render_widget(frame: Frame&, c: BarChart) { render_barchart(frame.buffer, frame.buffer.area, c); }
fn render_widget(frame: Frame&, c: BarChart, area: Rect) { render_barchart(frame.buffer, area, c); }
