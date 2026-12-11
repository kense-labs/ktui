// Vertical bar chart with values and labels.
namespace ktui;

struct Bar {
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
    bars:        const Bar[:],
    groups:      const BarGroup[:] = EMPTY_BAR_GROUPS,
    container:   Block             = Block { .. },
    has_block:   bool              = false,
    style:       Style             = Style { .. },
    bar_style:   Style             = Style { fg: Color.Green, .. },
    value_style: Style             = Style { .. },
    bar_width:   u16               = 1,
    bar_gap:     u16               = 1,
    group_gap:   u16               = 2,
    max:         u64               = 0,
    use_unicode: bool              = true,
    direction:   Direction         = Direction.Vertical,
}

fn bar(value: u64, label: const u8[:]) -> Bar {
    let line = raw_line(label);
    let out = Bar { label: line, value: value, .. };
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
        var label = item.label;
        label.style = c.style.patch(label.style);
        let mid_y = y + height / 2;
        render_line_widget(buf, Rect { x: area.x, y: mid_y as u16, width: lw_draw as u16, height: 1 }, label);
    }
    if bar_area_width <= 0 { return; }
    let ratio_value = if item.value > maximum { 1.0 } else { item.value as f64 / maximum };
    let exact_width = ratio_value * bar_area_width;
    var filled = exact_width as! i64;
    if filled < 0 { filled = 0; }
    if filled > bar_area_width { filled = bar_area_width; }
    let bar_style = c.style.patch(c.bar_style).patch(item.style);
    var partial_eighths = 0;
    if c.use_unicode && filled < bar_area_width {
        partial_eighths = ((exact_width - filled) * 8.0) as! i64;
        if partial_eighths < 0 { partial_eighths = 0; }
        if partial_eighths > 8 { partial_eighths = 8; }
    }
    for dy in height {
        for dx in 0..filled { buf.set_string(bar_start_x + dx, y + dy, "█", bar_style); }
        if partial_eighths > 0 {
            buf.set_string(bar_start_x + filled, y + dy, BAR_EIGHTHS[partial_eighths], bar_style);
        }
    }
    var value_text: u8[>..] = [];
    if item.text.len > 0 { value_text.append(item.text); } else { format(value_text, item.value); }
    let value_width = string_width(value_text);
    let value_y = y + height / 2;
    let val_style = c.style.patch(c.value_style).patch(item.value_style);
    if value_width > 0 {
        if filled >= value_width {
            let value_x = bar_start_x + filled - value_width;
            buf.set_stringn(value_x, value_y, value_text, value_width, bar_style.patch(val_style));
        } else if filled < bar_area_width {
            let value_x = bar_start_x + filled + (if partial_eighths > 0 { 1 } else { 0 });
            if value_x < area.right() {
                buf.set_stringn(value_x, value_y, value_text, area.right() - value_x, val_style);
            }
        }
    }
}

fn render_horizontal_barchart(buf: Buffer&, area: Rect, c: BarChart, maximum: u64) {
    let bar_width = if c.bar_width == 0 { 1 } else { c.bar_width as i64 };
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
    if c.groups.len > 0 {
        for g, gi in c.groups {
            if g.bars.len == 0 && !g.has_label { continue; }
            if y >= area.bottom() { break; }
            if g.has_label {
                var gl = g.label;
                gl.style = c.style.patch(gl.style);
                render_line_widget(buf, Rect { x: area.x, y: y as u16, width: area.width, height: 1 }, gl);
                y++;
                if y >= area.bottom() { break; }
            }
            for item, bi in g.bars {
                if y >= area.bottom() { break; }
                let height = if y + bar_width <= area.bottom() { bar_width } else { area.bottom() - y };
                draw_horizontal_bar(buf, area, y, height, lw_draw, bar_start_x, bar_area_width, item, maximum, c);
                y += height + (if bi + 1 < g.bars.len { c.bar_gap as i64 } else { 0 });
            }
            if gi + 1 < c.groups.len { y += c.group_gap; }
        }
        return;
    }
    for item, i in c.bars {
        if y >= area.bottom() { break; }
        let height = if y + bar_width <= area.bottom() { bar_width } else { area.bottom() - y };
        draw_horizontal_bar(buf, area, y, height, lw_draw, bar_start_x, bar_area_width, item, maximum, c);
        y += height + (if i + 1 < c.bars.len { c.bar_gap as i64 } else { 0 });
    }
}

fn draw_vertical_bar(buf: Buffer&, area: Rect, x: i64, width: i64, graph_height: i64,
    label_y: i64, item: Bar, maximum: u64, c: BarChart) {
    let ratio_value = if item.value > maximum { 1.0 } else { item.value as f64 / maximum };
    let exact_height = ratio_value * graph_height;
    let filled = exact_height as! i64;
    let bar_style = c.style.patch(c.bar_style).patch(item.style);
    for row in 0..filled {
        if row >= graph_height { break; }
        let y = area.y + graph_height - 1 - row;
        for dx in width { buf.set_string(x + dx, y, "█", bar_style); }
    }
    if c.use_unicode && filled < graph_height {
        var eighths = ((exact_height - filled) * 8.0) as! i64;
        if eighths < 0 { eighths = 0; }
        if eighths > 8 { eighths = 8; }
        if eighths > 0 {
            let y = area.y + graph_height - 1 - filled;
            for dx in width { buf.set_string(x + dx, y, BLOCK_EIGHTHS[eighths], bar_style); }
        }
    }
    var value_text: u8[>..] = [];
    if item.text.len > 0 { value_text.append(item.text); } else { format(value_text, item.value); }
    let value_width = string_width(value_text);
    let value_x = x + aligned_offset(Alignment.Center, width, value_width);
    let value_y = if filled < graph_height { area.y + graph_height - 1 - filled } else { area.y as i64 };
    let value_max_w = width - (value_x - x);
    buf.set_stringn(value_x, value_y, value_text, value_max_w,
        c.style.patch(c.value_style).patch(item.value_style));
    var label = item.label;
    label.style = c.style.patch(label.style);
    let label_x = x + aligned_offset(Alignment.Center, width, label.line_width());
    let label_max_w = width - (label_x - x);
    buf.set_line(label_x, label_y, label, label_max_w);
}

fn render_barchart(buf: Buffer&, target: Rect, c: BarChart) {
    var area = target.intersection(buf.area);
    if c.has_block {
        render_block(buf, area, c.container);
        area = c.container.inner(area);
    }
    if area.is_empty() || (c.bars.len == 0 && c.groups.len == 0) { return; }
    buf.set_style(area, c.style);
    var maximum = c.max;
    if maximum == 0 {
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
    let bar_width = if c.bar_width == 0 { 1 } else { c.bar_width as i64 };
    if c.groups.len > 0 {
        var has_group_labels = false;
        for g in c.groups {
            if g.has_label { has_group_labels = true; break; }
        }
        let group_label_rows = if has_group_labels { 1 } else { 0 };
        let graph_height = if area.height > 1 + group_label_rows { area.height - 1 - group_label_rows } else { 0 };
        if graph_height <= 0 { return; }
        let bar_label_y = area.bottom() - 1 - group_label_rows;
        let group_label_y = area.bottom() - 1;
        var x = area.x as i64;
        for g in c.groups {
            if g.bars.len == 0 { continue; }
            if x >= area.right() { break; }
            let group_start_x = x;
            for item, bi in g.bars {
                if x >= area.right() { break; }
                let width = if x + bar_width <= area.right() { bar_width } else { area.right() - x };
                draw_vertical_bar(buf, area, x, width, graph_height, bar_label_y, item, maximum, c);
                x += width + (if bi + 1 < g.bars.len { c.bar_gap as i64 } else { 0 });
            }
            let group_end_x = if x <= area.right() { x } else { area.right() as i64 };
            if has_group_labels && g.has_label && group_end_x > group_start_x {
                var gl = g.label;
                gl.style = c.style.patch(gl.style);
                if !gl.has_alignment { gl.alignment = Alignment.Center; gl.has_alignment = true; }
                render_line_widget(buf, Rect {
                    x:      group_start_x as u16,
                    y:      group_label_y,
                    width:  (group_end_x - group_start_x) as u16,
                    height: 1,
                }, gl);
            }
            x += c.group_gap;
        }
        return;
    }
    let stride = bar_width + c.bar_gap;
    let label_rows = 1;
    let graph_height = if area.height > label_rows { area.height - label_rows } else { 0 };
    if graph_height <= 0 { return; }
    for item, i in c.bars {
        let x = area.x + i * stride;
        if x >= area.right() { break; }
        let width = if x + bar_width <= area.right() { bar_width } else { area.right() - x };
        draw_vertical_bar(buf, area, x, width, graph_height, area.bottom() - 1, item, maximum, c);
    }
}

fn render_widget(frame: Frame&, c: BarChart) { render_barchart(frame.buffer, frame.buffer.area, c); }
fn render_widget(frame: Frame&, c: BarChart, area: Rect) { render_barchart(frame.buffer, area, c); }
