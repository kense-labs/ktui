// Tabs, Gauge and Sparkline.
namespace ktui;

import math;

struct Tabs {
    titles:          const Line[:],
    selected:        i64         = 0,
    container:       Block       = Block { .. },
    has_block:       bool        = false,
    style:           Style       = Style { .. },
    highlight_style: Style       = Style { add_modifier: REVERSED, .. },
    divider_style:   Style       = Style { .. },
    left_line:       Line        = Line { .. },
    right_line:      Line        = Line { .. },
    has_padding_lines: bool      = false,
    divider:         const u8[:] = "│",
    padding_left:    const u8[:] = " ",
    padding_right:   const u8[:] = " ",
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
    out.has_padding_lines = false;
    out.padding_left = left;
    out.padding_right = right;
    return out;
}
fn with_tabs_divider(t: Tabs, divider: const u8[:]) -> Tabs {
    var out = t;
    out.divider = divider;
    out.divider_style = style();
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

fn with_tabs_padding(t: Tabs, left: Line, right: Line) -> Tabs {
    var out = t;
    out.left_line = left;
    out.right_line = right;
    out.has_padding_lines = true;
    return out;
}
fn with_tabs_divider(t: Tabs, divider: Span) -> Tabs {
    var out = t;
    out.divider = divider.content;
    out.divider_style = divider.style;
    return out;
}

fn render_tabs(buf: Buffer&, target: Rect, t: Tabs) {
    var area = target.intersection(buf.area);
    if area.is_empty() { return; }
    buf.set_style(area, t.style);
    if t.has_block {
        render_block(buf, area, t.container);
        area = t.container.inner(area);
    }
    if area.is_empty() { return; }
    let left = if t.has_padding_lines { t.left_line } else { raw_line(t.padding_left) };
    let right = if t.has_padding_lines { t.right_line } else { raw_line(t.padding_right) };
    let divider = styled_span(t.divider, t.divider_style);
    var x = area.x as i64;
    for title, i in t.titles {
        if x >= area.right() { break; }
        x = buf.set_line(x, area.y, left, area.right()-x);
        if x >= area.right() { break; }
        let start = x;
        x = buf.set_line(x, area.y, title, area.right()-x);
        if i == t.selected && x > start {
            buf.set_style(rect(start, area.y, x-start, 1), t.highlight_style);
        }
        if x >= area.right() { break; }
        x = buf.set_line(x, area.y, right, area.right()-x);
        if x >= area.right() || i+1 == t.titles.len { break; }
        x = buf.set_span(x, area.y, divider, area.right()-x);
    }
}

fn render_widget(frame: Frame&, t: Tabs) { render_tabs(frame.buffer, frame.buffer.area, t); }
fn render_widget(frame: Frame&, t: Tabs, area: Rect) { render_tabs(frame.buffer, area, t); }

struct Gauge {
    ratio:       f64         = 0.0,
    label:       const u8[:] = "",
    has_label:   bool        = false,
    label_style: Style       = Style { .. },
    container:   Block       = Block { .. },
    has_block:   bool        = false,
    style:       Style       = Style { .. },
    gauge_style: Style       = Style { .. },
    use_unicode: bool        = false,
}

fn with_unicode(g: Gauge, enabled: bool = true) -> Gauge {
    var out = g;
    out.use_unicode = enabled;
    return out;
}

fn new_gauge(ratio_value: f64) -> Gauge { Gauge { ratio: ratio_value, .. } }
fn gauge_percent(percent: i64) -> Gauge {
    let clamped = if percent < 0 { 0 } else if percent > 100 { 100 } else { percent };
    return Gauge { ratio: clamped / 100.0, .. };
}
fn with_label(g: Gauge, label: const u8[:]) -> Gauge {
    var out = g;
    out.label = label;
    out.label_style = Style { .. };
    out.has_label = true;
    return out;
}
fn with_label(g: Gauge, label: Span) -> Gauge {
    var out = g.with_label(label.content);
    out.label_style = label.style;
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

fn render_gauge(buf: Buffer&, target: Rect, g: Gauge) {
    var area = target.intersection(buf.area);
    buf.set_style(area, g.style);
    if g.has_block {
        render_block(buf, area, g.container);
        area = g.container.inner(area);
    }
    if area.is_empty() { return; }
    let ratio_value = normalized_ratio(g.ratio);
    let width = area.width as i64;
    let exact = ratio_value * width;
    var filled = if g.use_unicode { exact as! i64 } else { (exact + 0.5) as! i64 };
    if filled < 0 { filled = 0; }
    if filled > width { filled = width; }
    buf.set_style(area, g.gauge_style);
    var default_label: u8[>..] = [];
    if !g.has_label { format(default_label, (ratio_value * 100.0 + 0.5) as! i64, "%"); }
    let label = if g.has_label { g.label } else { default_label[..] };
    let label_width = string_width(label);
    let label_x = area.x + aligned_offset(Alignment.Center, width, label_width);
    let label_y = area.y + area.height / 2;
    for y in (area.y as i64)..(area.bottom() as i64) {
        for col in filled {
            let x = area.x + col;
            let under_label = y == label_y && x >= label_x && x < label_x + label_width;
            buf.set_symbol(x, y, if under_label { " " } else { "█" });
            let index = buf.index_of(x, y);
            buf.content[index].style.fg = if under_label { g.gauge_style.bg } else { g.gauge_style.fg };
            buf.content[index].style.bg = if under_label { g.gauge_style.fg } else { g.gauge_style.bg };
        }
        if filled < width && g.use_unicode {
            let eighths = ((exact - filled) * 8.0 + 0.5) as! i64;
            if eighths > 0 { buf.set_symbol(area.x + filled, y, BAR_EIGHTHS[eighths]); }
        }
    }
    buf.set_stringn(label_x, label_y, label, area.right() - label_x, g.label_style);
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
    marker: Marker = Marker.Bar,
    data:                const u64[:],
    bars:                const SparklineBar[:] = EMPTY_SPARKLINE_BARS,
    has_max:             bool                  = false,
    max:                 u64                   = 0,
    container:           Block                 = Block { .. },
    has_block:           bool                  = false,
    style:               Style                 = Style { .. },
    direction:           RenderDirection       = RenderDirection.LeftToRight,
    bar_set:             const u8[:][:]        = SPARKLINE_BARS,
    absent_value_style:  Style                 = Style { .. },
    absent_value_symbol: const u8[:]           = " ",
}

fn sparkline(data: const u64[:]) -> Sparkline {
    let out = Sparkline { data: data, .. };
    return out;
}
fn with_max(s: Sparkline, maximum: u64) -> Sparkline {
    var out = s;
    out.max = maximum;
    out.has_max = true;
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

fn with_marker(s: Sparkline, marker: Marker) -> Sparkline {
    var out = s;
    out.marker = marker;
    return out;
}

fn spark_ticks(bar: SparklineBar, maximum: u64, scale: i64) -> i64 {
    if !bar.has_value { return 0; }
    return chart_ticks(bar.value,maximum,scale);
}

fn chart_ticks(value: u64, maximum: u64, scale: i64) -> i64 {
    if maximum == 0 || scale == 0 { return 0; }
    if value >= maximum { return scale; }
    if value <= 18446744073709551615 / (scale as u64) {
        return (value * (scale as u64) / maximum) as i64;
    }
    return scaled_ratio(value,scale,maximum,0,0);
}

fn spark_pattern(marker: Marker, ticks: i64, levels: i64, side: i64) -> u32 {
    var mask: u32 = 0;
    for row in levels {
        if row >= ticks { break; }
        let top = levels - row - 1;
        if marker == Marker.Braille { mask |= BRAILLE_DOTS[side*4+top]; }
        else { mask |= (1 << (2*top+side)) as u32; }
    }
    return mask;
}

fn render_sparkline(buf: Buffer&, target: Rect, s: Sparkline) {
    var area = target.intersection(buf.area);
    if s.has_block {
        render_block(buf, area, s.container);
        area = s.container.inner(area);
    }
    let len = if s.bars.len > 0 { s.bars.len } else { s.data.len };
    if area.is_empty() || len == 0 { return; }
    fn sample(i: i64) -> SparklineBar {
        if i >= len { return absent_sparkline_bar(); }
        if s.bars.len > 0 { return s.bars[i]; }
        return sparkline_bar(s.data[i]);
    }
    var maximum = s.max;
    if maximum == 0 && !s.has_max {
        for i in len {
            let bar = sample(i);
            if bar.has_value && bar.value > maximum { maximum = bar.value; }
        }
    }
    let pair = canvas_factor_x(s.marker) == 2;
    let reverse = s.direction == RenderDirection.RightToLeft;
    if s.marker == Marker.Bar && s.bar_set.len == 0 { return; }
    let levels = if s.marker == Marker.Bar { s.bar_set.len - 1 } else { canvas_factor_y(s.marker) };
    assert(levels <= 65535);
    let scale = levels * area.height;
    for col in area.width {
        let base = if pair { col*2 } else { col };
        if base >= len { break; }
        let x = if reverse { area.right()-1-col } else { area.x+col };
        let left = sample(if pair && reverse { base+1 } else { base });
        let right = if pair { sample(if reverse { base } else { base+1 }) } else { absent_sparkline_bar() };
        let bar = if right.has_value { right } else { left };
        if !bar.has_value {
            let absent = s.style.patch(s.absent_value_style);
            for row in area.height { buf.set_string(x,area.y+row,s.absent_value_symbol,absent); }
            continue;
        }
        let paint = if bar.has_style { s.style.patch(bar.style) } else { s.style };
        let lt = spark_ticks(left,maximum,scale);
        let rt = spark_ticks(right,maximum,scale);
        for row in area.height {
            let y = area.bottom()-1-row;
            let ticks = lt - row*levels;
            if pair {
                let mask = spark_pattern(s.marker,ticks,levels,0) |
                    spark_pattern(s.marker,rt-row*levels,levels,1);
                let cp: u32 = match s.marker {
                    Quadrant => QUADRANTS[mask], Sextant => SEXTANTS[mask], Octant => OCTANTS[mask],
                    _ => 0x2800 + mask,
                };
                buf.set_codepoint(x,y,cp,paint);
            } else if s.marker == Marker.Bar {
                let level = if ticks < 0 { 0 } else if ticks > levels { levels } else { ticks };
                buf.set_string(x,y,s.bar_set[level],paint);
            } else if ticks <= 0 { buf.set_string(x,y," ",paint); }
            else {
                match s.marker {
                    Custom c => buf.set_codepoint(x,y,c.code,paint),
                    Dot => { buf.set_string(x,y,DOT,paint); },
                    HalfBlock => { buf.set_string(x,y,if ticks == 1 { "▄" } else { "█" },paint); },
                    _ => { buf.set_string(x,y,"█",paint); },
                }
            }
        }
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
    filled_style:    Style       = Style { .. },
    unfilled_style:  Style       = Style { .. },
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
    buf.set_style(area, g.style);
    if g.has_block {
        render_block(buf, area, g.container);
        area = g.container.inner(area);
    }
    if area.is_empty() { return; }

    let ratio_value = normalized_ratio(g.ratio);
    let filled_style = g.style.patch(g.filled_style);
    let unfilled_style = g.style.patch(g.unfilled_style);
    var end_x = area.x as i64;
    if g.has_label {
        end_x = buf.set_line(area.x, area.y, g.label, area.width);
    } else {
        var label: u8[>..] = [];
        // LineGauge formats a zero-decimal number with ties to even.
        let exact = ratio_value * 100.0;
        var percent = exact as! i64;
        let fraction = exact - percent;
        if fraction > 0.5 || (fraction == 0.5 && percent % 2 == 1) { percent++; }
        if percent < 100 { label.append(" "); }
        if percent < 10 { label.append(" "); }
        format(label, percent, "%");
        end_x = buf.set_stringn(area.x, area.y, label, area.width, g.style);
    }
    let start_col = end_x - area.x + 1;
    if start_col >= area.width { return; }
    let filled = start_col + ((ratio_value * (area.width - start_col)) as! i64);
    for x in start_col..area.width {
        let is_filled = x < filled;
        buf.set_string(area.x + x, area.y, if is_filled { g.filled_symbol } else { g.unfilled_symbol },
            if is_filled { filled_style } else { unfilled_style });
    }
}

fn render_widget(frame: Frame&, g: LineGauge) { render_line_gauge(frame.buffer, frame.buffer.area, g); }
fn render_widget(frame: Frame&, g: LineGauge, area: Rect) { render_line_gauge(frame.buffer, area, g); }

fn with_gauge_style(g: LineGauge, s: Style) -> LineGauge {
    g.with_line_gauge_styles(bg(fg(s,s.fg),Color.Reset),bg(fg(s,s.bg),Color.Reset))
}
