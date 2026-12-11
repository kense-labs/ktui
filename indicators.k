// Tabs, Gauge and Sparkline.
namespace ktui;

import math;

struct Tabs {
    titles:          const Line[:],
    selected:        i64         = 0,
    container:       Block       = Block { .. },
    has_block:       bool        = false,
    style:           Style       = Style { .. },
    highlight_style: Style       = Style { add_modifier: BOLD, .. },
    divider:         const u8[:] = "│",
    padding_left:    const u8[:] = "",
    padding_right:   const u8[:] = "",
}

fn tabs(titles: const Line[:]) -> Tabs {
    let out = Tabs { titles: titles, .. };
    return out;
}
fn select_tab(t: Tabs, selected: i64) -> Tabs {
    var out = t;
    out.selected = selected;
    return out;
}
fn with_tabs_block(t: Tabs, b: Block) -> Tabs {
    var out = t;
    out.container = b;
    out.has_block = true;
    return out;
}
fn with_tabs_padding(t: Tabs, left: const u8[:], right: const u8[:]) -> Tabs {
    var out = t;
    out.padding_left = left;
    out.padding_right = right;
    return out;
}
fn with_tabs_divider(t: Tabs, divider: const u8[:]) -> Tabs {
    var out = t;
    out.divider = divider;
    return out;
}
fn with_tabs_style(t: Tabs, style: Style) -> Tabs {
    var out = t;
    out.style = style;
    return out;
}
fn with_tabs_highlight_style(t: Tabs, style: Style) -> Tabs {
    var out = t;
    out.highlight_style = style;
    return out;
}

fn render_tabs(buf: Buffer&, target: Rect, t: Tabs) {
    var area = target.intersection(buf.area);
    if t.has_block {
        render_block(buf, area, t.container);
        area = t.container.inner(area);
    }
    if area.is_empty() { return; }
    buf.set_style(area, t.style);
    var x = area.x as i64;
    for title, i in t.titles {
        if x >= area.right() { break; }
        let tab_start = x;
        var truncated = false;
        if t.padding_left.len > 0 {
            var left_trunc = false;
            x, left_trunc = buf.set_stringn_checked(x, area.y, t.padding_left, area.right() - x, t.style);
            if left_trunc { truncated = true; }
        }
        if !truncated && x < area.right() {
            let available_w = area.right() - x;
            if title.line_width() > available_w { truncated = true; }
            var base_title = title;
            base_title.style = t.style.patch(title.style);
            x = buf.set_line(x, area.y, base_title, available_w);
        }
        if !truncated && x < area.right() && t.padding_right.len > 0 {
            var right_trunc = false;
            x, right_trunc = buf.set_stringn_checked(x, area.y, t.padding_right, area.right() - x, t.style);
            if right_trunc { truncated = true; }
        }
        if i == t.selected && x > tab_start {
            buf.set_style(Rect { x: tab_start as u16, y: area.y, width: (x - tab_start) as u16, height: 1 }, t.highlight_style);
        }
        if truncated || x >= area.right() { break; }
        if i + 1 < t.titles.len {
            let div_start = x;
            let div_truncated = string_width(t.divider) > area.right() - div_start;
            x = buf.set_stringn(div_start, area.y, t.divider, area.right() - div_start, t.style);
            if div_truncated || x >= area.right() { break; }
        }
    }
}

fn render_widget(frame: Frame&, t: Tabs) { render_tabs(frame.buffer, frame.buffer.area, t); }
fn render_widget(frame: Frame&, t: Tabs, area: Rect) { render_tabs(frame.buffer, area, t); }

struct Gauge {
    ratio:       f64         = 0.0,
    label:       const u8[:] = "",
    has_label:   bool        = false,
    container:   Block       = Block { .. },
    has_block:   bool        = false,
    style:       Style       = Style { .. },
    gauge_style: Style       = Style { fg: Color.Green, .. },
    use_unicode: bool        = true,
}

fn new_gauge(ratio_value: f64) -> Gauge { Gauge { ratio: ratio_value, .. } }
fn gauge_percent(percent: i64) -> Gauge {
    let clamped = if percent < 0 { 0 } else if percent > 100 { 100 } else { percent };
    return Gauge { ratio: clamped / 100.0, .. };
}
fn with_label(g: Gauge, label: const u8[:]) -> Gauge {
    var out = g;
    out.label = label;
    out.has_label = true;
    return out;
}
fn with_gauge_block(g: Gauge, b: Block) -> Gauge {
    var out = g;
    out.container = b;
    out.has_block = true;
    return out;
}
fn with_gauge_style(g: Gauge, style: Style) -> Gauge {
    var out = g;
    out.gauge_style = style;
    return out;
}

fn normalized_ratio(value: f64) -> f64 {
    if value != value || value < 0.0 { return 0.0; }
    if value > 1.0 { return 1.0; }
    return value;
}

fn gauge_label_style(base: Style, gauge_style: Style, filled_cell: bool) -> Style {
    if !filled_cell { return base; }
    var inverted = Style { .. };
    if gauge_style.fg != Color.Reset { inverted.bg = gauge_style.fg; }
    if gauge_style.bg != Color.Reset { inverted.fg = gauge_style.bg; }
    return base.patch(inverted);
}

fn render_gauge(buf: Buffer&, target: Rect, g: Gauge) {
    var area = target.intersection(buf.area);
    if g.has_block {
        render_block(buf, area, g.container);
        area = g.container.inner(area);
    }
    if area.is_empty() { return; }
    buf.set_style(area, g.style);
    let ratio_value = normalized_ratio(g.ratio);
    let width = area.width as i64;
    let exact = ratio_value * width;
    var filled = exact as! i64;
    if filled < 0 { filled = 0; }
    if filled > width { filled = width; }
    let bar_style = g.style.patch(g.gauge_style);
    for y in (area.y as i64)..(area.bottom() as i64) {
        for x in 0..filled { buf.set_string(area.x + x, y, "█", bar_style); }
        if filled < width && g.use_unicode {
            var eighths = ((exact - filled) * 8.0) as! i64;
            if eighths < 0 { eighths = 0; }
            if eighths > 8 { eighths = 8; }
            if eighths > 0 { buf.set_string(area.x + filled, y, BAR_EIGHTHS[eighths], bar_style); }
        }
    }
    var label: u8[>..] = [];
    if g.has_label { label.append(g.label); } else { format(label, (ratio_value * 100.0 + 0.5) as! i64, "%"); }
    let label_width = string_width(label);
    let x = area.x + aligned_offset(Alignment.Center, width, label_width);
    let label_y = area.y + area.height / 2;
    var col = x;
    var at = 0;
    while at < label.len {
        let end, gw = next_grapheme(label, at);
        if gw == 0 {
            at = end;
            continue;
        }
        if col + gw > area.right() { break; }
        let in_filled = col - area.x < filled;
        let cell_style = gauge_label_style(g.style, g.gauge_style, in_filled);
        buf.set_grapheme(col, label_y, label[at..end], gw, cell_style);
        let idx = buf.index_of(col, label_y);
        buf.content[idx].style = cell_style;
        if gw == 2 && col + 1 < area.right() {
            buf.content[idx + 1].style = cell_style;
        }
        col += gw;
        at = end;
    }
}

fn render_widget(frame: Frame&, g: Gauge) { render_gauge(frame.buffer, frame.buffer.area, g); }
fn render_widget(frame: Frame&, g: Gauge, area: Rect) { render_gauge(frame.buffer, area, g); }

enum RenderDirection { LeftToRight, RightToLeft }
struct SparklineBar {
    value:     u64   = 0,
    has_value: bool  = true,
    style:     Style = Style { .. },
    has_style: bool  = false,
}
let EMPTY_SPARKLINE_BARS: SparklineBar[0] = [];
struct Sparkline {
    data:                const u64[:],
    bars:                const SparklineBar[:] = EMPTY_SPARKLINE_BARS,
    max:                 u64                   = 0,
    container:           Block                 = Block { .. },
    has_block:           bool                  = false,
    style:               Style                 = Style { fg: Color.Yellow, .. },
    direction:           RenderDirection       = RenderDirection.LeftToRight,
    bar_set:             const u8[:][:]        = SPARKLINE_BARS,
    absent_value_style:  Style                 = Style { .. },
    absent_value_symbol: const u8[:]           = " ",
}

fn sparkline(data: const u64[:]) -> Sparkline {
    let out = Sparkline { data: data, .. };
    return out;
}
fn sparkline_bar(value: u64) -> SparklineBar { SparklineBar { value: value, .. } }
fn absent_sparkline_bar() -> SparklineBar { SparklineBar { has_value: false, .. } }
fn with_sparkline_bar_style(bar: SparklineBar, style: Style) -> SparklineBar {
    var out = bar;
    out.style = style;
    out.has_style = true;
    return out;
}
fn sparkline_from_bars(bars: const SparklineBar[:]) -> Sparkline {
    let out = Sparkline { bars: bars, .. };
    return out;
}
fn with_sparkline_direction(s: Sparkline, direction: RenderDirection) -> Sparkline {
    var out = s;
    out.direction = direction;
    return out;
}
fn with_sparkline_style(s: Sparkline, style: Style) -> Sparkline {
    var out = s;
    out.style = style;
    return out;
}
fn with_sparkline_bar_set(s: Sparkline, bar_set: const u8[:][:]) -> Sparkline {
    var out = s;
    out.bar_set = bar_set;
    return out;
}
fn with_absent_value(s: Sparkline, symbol: const u8[:], style: Style) -> Sparkline {
    var out = s;
    out.absent_value_symbol = symbol;
    out.absent_value_style = style;
    return out;
}

fn with_sparkline_block(s: Sparkline, b: Block) -> Sparkline {
    var out = s;
    out.container = b;
    out.has_block = true;
    return out;
}

fn render_sparkline_value(buf: Buffer&, area: Rect, value: SparklineBar, maximum: u64, x: i64, s: Sparkline) {
    let style = if value.has_style { s.style.patch(value.style) } else { s.style };
    if !value.has_value {
        let absent_style = if value.has_style { s.style.patch(value.style) } else { s.style.patch(s.absent_value_style) };
        for y in (area.y as i64)..(area.bottom() as i64) {
            buf.set_string(x, y, s.absent_value_symbol, absent_style);
        }
        return;
    }
    if s.bar_set.len == 0 { return; }
    let levels = s.bar_set.len - 1;
    if levels == 0 {
        for row in area.height { buf.set_string(x, area.bottom() - 1 - row, s.bar_set[0], style); }
        return;
    }
    let effective = if value.value > maximum { maximum } else { value.value };
    let max_units = area.height * levels as u64;
    var total_units = 0;
    if max_units > 0 {
        let limit: u64 = 9223372036854775807 / max_units;
        if effective <= limit {
            total_units = (effective * max_units / maximum) as i64;
        } else {
            total_units = floor((effective as f64 / maximum) * max_units) as! i64;
        }
    }
    for row in area.height {
        var level = total_units - row * levels;
        if level < 0 { level = 0; }
        if level > levels { level = levels; }
        let symbol = s.bar_set[level];
        buf.set_string(x, area.bottom() - 1 - row, symbol, style);
    }
}

fn render_sparkline(buf: Buffer&, target: Rect, s: Sparkline) {
    var area = target.intersection(buf.area);
    if s.has_block {
        render_block(buf, area, s.container);
        area = s.container.inner(area);
    }
    if area.is_empty() || (s.data.len == 0 && s.bars.len == 0) { return; }
    buf.set_style(area, s.style);
    if s.bars.len > 0 {
        let count = if s.bars.len < area.width { s.bars.len } else { area.width };
        var maximum = s.max;
        if maximum == 0 {
            for i in count {
                if s.bars[i].has_value && s.bars[i].value > maximum { maximum = s.bars[i].value; }
            }
        }
        if maximum == 0 { maximum = 1; }
        for i in count {
            let x = if s.direction == RenderDirection.LeftToRight { area.x + i } else { area.right() - 1 - i };
            render_sparkline_value(buf, area, s.bars[i], maximum, x, s);
        }
        return;
    }
    let count = if s.data.len < area.width { s.data.len } else { area.width };
    var maximum = s.max;
    if maximum == 0 {
        for i in count {
            if s.data[i] > maximum { maximum = s.data[i]; }
        }
    }
    if maximum == 0 { maximum = 1; }
    for i in count {
        let x = if s.direction == RenderDirection.LeftToRight { area.x + i } else { area.right() - 1 - i };
        render_sparkline_value(buf, area, sparkline_bar(s.data[i]), maximum, x, s);
    }
}

fn render_widget(frame: Frame&, s: Sparkline) { render_sparkline(frame.buffer, frame.buffer.area, s); }
fn render_widget(frame: Frame&, s: Sparkline, area: Rect) { render_sparkline(frame.buffer, area, s); }

// A single-row gauge with independent filled and unfilled symbols.
struct LineGauge {
    ratio:           f64         = 0.0,
    label:           Line        = Line { .. },
    has_label:       bool        = false,
    container:       Block       = Block { .. },
    has_block:       bool        = false,
    style:           Style       = Style { .. },
    filled_style:    Style       = Style { fg: Color.Green, .. },
    unfilled_style:  Style       = Style { fg: Color.DarkGray, .. },
    filled_symbol:   const u8[:] = "─",
    unfilled_symbol: const u8[:] = "─",
}

fn line_gauge(ratio_value: f64) -> LineGauge { LineGauge { ratio: ratio_value, .. } }
fn with_line_gauge_block(g: LineGauge, b: Block) -> LineGauge {
    var out = g;
    out.container = b;
    out.has_block = true;
    return out;
}
fn with_line_gauge_label(g: LineGauge, label: Line) -> LineGauge {
    var out = g;
    out.label = label;
    out.has_label = true;
    return out;
}
fn with_line_gauge_symbols(g: LineGauge, filled_symbol: const u8[:], unfilled_symbol: const u8[:]) -> LineGauge {
    var out = g;
    out.filled_symbol = filled_symbol;
    out.unfilled_symbol = unfilled_symbol;
    return out;
}
fn with_line_gauge_styles(g: LineGauge, filled_style: Style, unfilled_style: Style) -> LineGauge {
    var out = g;
    out.filled_style = filled_style;
    out.unfilled_style = unfilled_style;
    return out;
}

fn render_line_gauge(buf: Buffer&, target: Rect, g: LineGauge) {
    var area = target.intersection(buf.area);
    if g.has_block {
        render_block(buf, area, g.container);
        area = g.container.inner(area);
    }
    if area.is_empty() { return; }
    area.height = 1;
    buf.set_style(area, g.style);
    let ratio_value = normalized_ratio(g.ratio);
    let filled = (ratio_value * area.width) as! i64;
    let filled_style = g.style.patch(g.filled_style);
    let unfilled_style = g.style.patch(g.unfilled_style);
    var end_x = area.x as i64;
    if g.has_label {
        end_x = buf.set_line(area.x, area.y, g.label, area.width);
    } else {
        var label: u8[>..] = [];
        format(label, (ratio_value * 100.0 + 0.5) as! i64, "%");
        end_x = buf.set_stringn(area.x, area.y, label, area.width, g.style);
    }
    let start_col = end_x - area.x;
    for x in start_col..area.width {
        let is_filled = x < filled;
        buf.set_string(area.x + x, area.y, if is_filled { g.filled_symbol } else { g.unfilled_symbol },
            if is_filled { filled_style } else { unfilled_style });
    }
}

fn render_widget(frame: Frame&, g: LineGauge) { render_line_gauge(frame.buffer, frame.buffer.area, g); }
fn render_widget(frame: Frame&, g: LineGauge, area: Rect) { render_line_gauge(frame.buffer, area, g); }
