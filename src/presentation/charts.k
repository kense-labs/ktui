// Chart axes, datasets and legends. Canvas handles rasterization.
namespace ktui;

import math;

struct DataPoint { x: f64, y: f64 }
enum Marker { Dot, Block, HalfBlock, Braille, Bar, Quadrant, Sextant, Octant, Custom { code: u32 } }
enum GraphType { Scatter, Line, Bar, Area }

struct Dataset {
    name_line:  Line        = Line { .. },
    has_name:   bool        = false,
    name:       const u8[:] = "",
    data:       const DataPoint[:],
    style:      Style     = Style { .. },
    marker:     Marker    = Marker.Dot,
    fill_to_y:  f64       = 0.0,
    graph_type: GraphType = GraphType.Scatter,
}
struct Axis {
    title:            Line   = Line { .. },
    has_title:        bool   = false,
    bounds:           f64[2] = [0.0, 0.0],
    labels:           const Line[:],
    labels_alignment: Alignment = Alignment.Left,
    style:            Style     = Style { .. },
}
enum LegendPosition { Top, TopLeft, TopRight, Left, Right, Bottom, BottomLeft, BottomRight }
struct Chart {
    datasets:        const Dataset[:],
    x_axis:          Axis           = Axis { .. },
    y_axis:          Axis           = Axis { .. },
    container:       Block          = Block { .. },
    has_block:       bool           = false,
    style:           Style          = Style { .. },
    show_legend:     bool           = true,
    compact_legend:  bool           = false,
    legend_anchor:   LegendPosition = LegendPosition.TopRight,
    legend_width:    Constraint     = Constraint.Ratio { numerator: 1, denominator: 4 },
    legend_height:   Constraint     = Constraint.Ratio { numerator: 1, denominator: 4 },
    legend_position: Alignment      = Alignment.Right,
    legend_style:    Style          = Style { .. },
}

fn dataset(data: const DataPoint[:]) -> Dataset {
    let out = Dataset { data: data, .. };
    return out;
}
fn chart(datasets: const Dataset[:]) -> Chart {
    let out = Chart { datasets: datasets, .. };
    return out;
}
fn with_axes(c: Chart, x_axis: Axis, y_axis: Axis) -> Chart {
    var out = c;
    out.x_axis = x_axis;
    out.y_axis = y_axis;
    return out;
}
fn with_chart_block(c: Chart, b: Block) -> Chart {
    var out = c;
    out.container = b;
    out.has_block = true;
    return out;
}
fn line_dataset(data: const DataPoint[:], style: Style) -> Dataset {
    let out = Dataset { data: data, style: style, graph_type: GraphType.Line, .. };
    return out;
}
fn scatter_dataset(data: const DataPoint[:], style: Style) -> Dataset {
    let out = Dataset { data: data, style: style, graph_type: GraphType.Scatter, .. };
    return out;
}
fn bar_dataset(data: const DataPoint[:], style: Style) -> Dataset {
    return Dataset { data: data, style: style, graph_type: GraphType.Bar, .. };
}
fn area_dataset(data: const DataPoint[:], style: Style, baseline: f64 = 0.0) -> Dataset {
    return Dataset { data: data, style: style, graph_type: GraphType.Area, fill_to_y: baseline, .. };
}
fn with_marker(d: Dataset, marker: Marker) -> Dataset {
    var out = d;
    out.marker = marker;
    return out;
}
fn with_fill_to_y(d: Dataset, baseline: f64) -> Dataset {
    var out = d;
    out.fill_to_y = baseline;
    return out;
}
fn axis(minimum: f64, maximum: f64) -> Axis {
    let out = Axis { bounds: [minimum, maximum], .. };
    return out;
}
fn with_axis_title(a: Axis, title: Line) -> Axis {
    var out = a;
    out.title = title;
    out.has_title = true;
    return out;
}
fn with_axis_labels(a: Axis, labels: const Line[:]) -> Axis {
    var out = a;
    out.labels = labels;
    return out;
}
fn with_axis_style(a: Axis, style: Style) -> Axis {
    var out = a;
    out.style = style;
    return out;
}
fn named_dataset(d: Dataset, name: const u8[:]) -> Dataset {
    var out = d;
    out.name = name;
    out.has_name = true;
    out.name_line = raw_line(name);
    return out;
}
fn named_dataset(d: Dataset, name: Line) -> Dataset {
    var out = d;
    out.has_name = true;
    out.name = "";
    out.name_line = name;
    return out;
}
fn dataset_label(d: const Dataset&) -> Line {
    return if d.name.len > 0 { raw_line(d.name) } else { d.name_line };
}
fn with_legend(c: Chart, position: Alignment = Alignment.Right) -> Chart {
    var out = c;
    out.show_legend = true;
    out.compact_legend = true;
    out.legend_position = position;
    return out;
}
fn with_legend_position(c: Chart, position: LegendPosition) -> Chart {
    var out = c;
    out.show_legend = true;
    out.compact_legend = false;
    out.legend_anchor = position;
    return out;
}
fn without_legend(c: Chart) -> Chart {
    var out = c;
    out.show_legend = false;
    return out;
}
fn with_hidden_legend_constraints(c: Chart, width: Constraint, height: Constraint) -> Chart {
    var out = c;
    out.legend_width = width;
    out.legend_height = height;
    return out;
}
fn with_legend_style(c: Chart, style: Style) -> Chart {
    var out = c;
    out.legend_style = style;
    return out;
}

fn chart_marker(marker: Marker) -> const u8[:] {
    match marker {
        Dot => "•",
        Block => "█",
        HalfBlock => "▀",
        Braille => "⣿",
        Bar => "▄",
        _ => "█",
    }
}

fn draw_half_block(buf: Buffer&, x: i64, y: i64, sub_y: i64, style: Style) {
    if !buf.in_bounds(x, y) || sub_y < 0 || sub_y >= 2 { return; }
    let existing = buf.cell(x, y);
    var has_top = false;
    var top_color = Color.Reset;
    var has_bottom = false;
    var bottom_color = Color.Reset;
    if existing.symbol == "█" {
        has_top = true;
        top_color = existing.style.fg;
        has_bottom = true;
        bottom_color = existing.style.fg;
    } else if existing.symbol == "▀" {
        has_top = true;
        top_color = existing.style.fg;
        if existing.style.bg != Color.Reset {
            has_bottom = true;
            bottom_color = existing.style.bg;
        }
    } else if existing.symbol == "▄" {
        has_bottom = true;
        bottom_color = existing.style.fg;
        if existing.style.bg != Color.Reset {
            has_top = true;
            top_color = existing.style.bg;
        }
    }
    if sub_y == 0 {
        has_top = true;
        top_color = style.fg;
    } else {
        has_bottom = true;
        bottom_color = style.fg;
    }
    var out_style = style;
    if has_top && has_bottom {
        if top_color == bottom_color {
            out_style.fg = top_color;
            buf.set_string(x, y, "█", out_style);
        } else {
            out_style.fg = top_color;
            out_style.bg = bottom_color;
            buf.set_string(x, y, "▀", out_style);
        }
    } else if has_top {
        out_style.fg = top_color;
        buf.set_string(x, y, "▀", out_style);
    } else {
        out_style.fg = bottom_color;
        buf.set_string(x, y, "▄", out_style);
    }
}

fn draw_braille(buf: Buffer&, x: i64, y: i64, sub_x: i64, sub_y: i64, style: Style) {
    if !buf.in_bounds(x, y) || sub_x < 0 || sub_x >= 2 || sub_y < 0 || sub_y >= 4 { return; }
    let dot_index = sub_x * 4 + sub_y;
    var cp: u32 = 0x2800;
    let existing = buf.cell(x, y);
    if existing.symbol.len > 0 {
        let old, len = utf8_decode(existing.symbol, 0);
        if len == existing.symbol.len && old >= 0x2800 && old <= 0x28FF { cp = old; }
    }
    cp |= BRAILLE_DOTS[dot_index];
    buf.set_codepoint(x, y, cp, style);
}

fn clip_segment(x0: f64, y0: f64, x1: f64, y1: f64, x_bounds: const f64[2], y_bounds: const f64[2]) -> f64, f64, f64, f64, bool {
    if !is_finite(x0) || !is_finite(y0) || !is_finite(x1) || !is_finite(y1) ||
        !is_finite(x_bounds[0]) || !is_finite(x_bounds[1]) ||
        !is_finite(y_bounds[0]) || !is_finite(y_bounds[1]) ||
        x_bounds[0] >= x_bounds[1] || y_bounds[0] >= y_bounds[1] {
        return 0.0, 0.0, 0.0, 0.0, false;
    }
    // Cohen-Sutherland. Resolve horizontal coordinates first so that both
    // endpoints use the same floating-point operation order as Ratatui.
    var ax = x0;
    var ay = y0;
    var bx = x1;
    var by = y1;
    fn region(x: f64, y: f64) -> i64 {
        var bits = 0;
        if x < x_bounds[0] { bits = 1; }
        else if x > x_bounds[1] { bits = 2; }
        if y < y_bounds[0] { bits += 4; }
        else if y > y_bounds[1] { bits += 8; }
        return bits;
    }
    var a = region(ax, ay);
    var b = region(bx, by);
    // Each cut removes at least one exterior half-plane in exact arithmetic.
    // Bound the loop even if an intersection rounds back outside an edge.
    for pass in 9 {
        if (a | b) == 0 { return ax, ay, bx, by, true; }
        if (a & b) != 0 { break; }
        let side = if a != 0 { a } else { b };
        var x = if a != 0 { ax } else { bx };
        var y = if a != 0 { ay } else { by };
        let dx = if a != 0 { bx - ax } else { ax - bx };
        let dy = if a != 0 { by - ay } else { ay - by };
        if !is_finite(dx) || !is_finite(dy) { break; }
        if (side & 3) != 0 {
            let edge = if (side & 1) != 0 { x_bounds[0] } else { x_bounds[1] };
            y += (edge - x) * dy / dx;
            x = edge;
        } else {
            let edge = if (side & 4) != 0 { y_bounds[0] } else { y_bounds[1] };
            x += (edge - y) * dx / dy;
            y = edge;
        }
        if !is_finite(x) || !is_finite(y) { break; }
        if a != 0 { ax = x; ay = y; a = region(x, y); }
        else { bx = x; by = y; b = region(x, y); }
    }
    return 0.0, 0.0, 0.0, 0.0, false;
}

fn chart_x(value: f64, bounds: const f64[2], width: i64) -> i64 {
    if width <= 0 || !is_finite(value) || !is_finite(bounds[0]) || !is_finite(bounds[1]) ||
        bounds[1] <= bounds[0] || value < bounds[0] || value > bounds[1] { return -1; }
    if width == 1 { return 0; }
    let ratio_value = (value - bounds[0]) * ((width - 1) / (bounds[1] - bounds[0]));
    if !is_finite(ratio_value) { return -1; }
    var px = round(ratio_value) as! i64;
    if px < 0 { px = 0; }
    if px >= width { px = width - 1; }
    return px;
}
fn chart_y(value: f64, bounds: const f64[2], height: i64) -> i64 {
    if height <= 0 || !is_finite(value) || !is_finite(bounds[0]) || !is_finite(bounds[1]) ||
        bounds[1] <= bounds[0] || value < bounds[0] || value > bounds[1] { return -1; }
    if height == 1 { return 0; }
    let ratio_value = (bounds[1] - value) * ((height - 1) / (bounds[1] - bounds[0]));
    if !is_finite(ratio_value) { return -1; }
    var py = round(ratio_value) as! i64;
    if py < 0 { py = 0; }
    if py >= height { py = height - 1; }
    return py;
}

fn draw_dataset(ctx: CanvasContext&, d: Dataset) {
    ctx.set_marker(d.marker);
    // The dataset style is used for its legend. Canvas shapes take a color.
    let paint = styled(d.style.fg);
    if d.graph_type == GraphType.Line {
        ctx.draw_polyline(d.data, paint);
        return;
    }
    ctx.draw_points(d.data, paint);
    if d.graph_type == GraphType.Bar {
        for point in d.data { ctx.draw_line(DataPoint { point.x, 0.0 }, point, paint); }
    } else if d.graph_type == GraphType.Area && d.data.len > 1 {
        for i in 1..d.data.len {
            ctx.draw_filled_line(d.data[i - 1], d.data[i], d.fill_to_y, paint);
        }
    }
}

fn render_boxed_legend(buf: Buffer&, graph: Rect, c: Chart, xw: i64 = 0, yw: i64 = 0) {
    var width = 2;
    var height = 2;
    for d in c.datasets {
        if !d.has_name && d.name.len == 0 { continue; }
        let w = dataset_label(d).line_width() + 2;
        if w > width { width = w; }
        height++;
    }
    if width == 2 || width > graph.width || height > graph.height { return; }
    let widths = split_horizontal(graph, [c.legend_width]);
    let heights = split_vertical(graph, [c.legend_height]);
    if width > widths[0].width || height > heights[0].height { return; }
    let dx = graph.width - width;
    let dy = graph.height - height;
    let anchor = c.legend_anchor;
    var x = graph.x as i64;
    var y = graph.y as i64;
    if anchor == LegendPosition.Top || anchor == LegendPosition.Bottom { x += dx / 2; }
    if anchor == LegendPosition.TopRight || anchor == LegendPosition.Right || anchor == LegendPosition.BottomRight { x += dx; }
    if anchor == LegendPosition.Left || anchor == LegendPosition.Right { y += dy / 2; }
    if anchor == LegendPosition.BottomLeft || anchor == LegendPosition.Bottom || anchor == LegendPosition.BottomRight { y += dy; }
    let top = if yw > 0 { 1 } else { 0 };
    let bottom = if xw > 0 { 1 } else { 0 };
    if dy < top + bottom { return; }
    if anchor == LegendPosition.Left || anchor == LegendPosition.Right {
        y += top - bottom;
        if y < graph.y { y = graph.y; }
    } else if anchor == LegendPosition.Top {
        if graph.x + yw > dx / 2 { y++; }
    } else if anchor == LegendPosition.TopLeft || anchor == LegendPosition.TopRight {
        if x < graph.x + yw { y++; }
    } else if x + width > graph.right() - xw { y--; }
    let area = rect(x, y, width, height);
    let base = c.style.patch(c.legend_style);
    for row in height {
        for col in width { buf.content[buf.index_of(x + col, y + row)].style = base; }
    }
    render_block(buf, area, bordered());
    for d in c.datasets {
        if !d.has_name && d.name.len == 0 { continue; }
        y++;
        var label = dataset_label(d);
        label.style = label.style.patch(d.style);
        render_line_widget(buf, rect(x + 1, y, width - 2, 1), label);
    }
}

fn render_chart_legend(buf: Buffer&, graph: Rect, c: Chart, xw: i64 = 0, yw: i64 = 0) {
    if !c.show_legend { return; }
    if !c.compact_legend { render_boxed_legend(buf, graph, c, xw, yw); return; }
    var total_width = 0;
    var named_count = 0;
    for d in c.datasets {
        if d.has_name || d.name.len > 0 {
            let marker = chart_marker(d.marker);
            total_width += string_width(marker) + 1 + dataset_label(d).line_width();
            named_count++;
        }
    }
    if named_count == 0 { return; }
    total_width += named_count - 1;
    var x = graph.x + aligned_offset(c.legend_position, graph.width, total_width);
    let y = if yw > 0 { graph.y + 1 } else { graph.y as i64 };
    var drawn = false;
    for d in c.datasets {
        if !d.has_name && d.name.len == 0 { continue; }
        if drawn {
            x = buf.set_stringn(x, y, " ", graph.right() - x, c.legend_style);
            if x >= graph.right() { break; }
        }
        let marker = chart_marker(d.marker);
        x = buf.set_stringn(x, y, marker, graph.right() - x, c.legend_style.patch(d.style));
        x = buf.set_stringn(x, y, " ", graph.right() - x, c.legend_style);
        var label = dataset_label(d);
        label.style = c.legend_style.patch(label.style).patch(d.style);
        x = buf.set_line(x, y, label, graph.right() - x);
        drawn = true;
        if x >= graph.right() { break; }
    }
}

fn with_labels_alignment(axis: Axis, alignment: Alignment) -> Axis {
    var out = axis;
    out.labels_alignment = alignment;
    return out;
}

fn chart_tick(graph: Rect, i: i64, count: i64) -> i64 {
    graph.x + ((graph.width - 1) * i + (count - 1) / 2) / (count - 1)
}

fn render_x_labels(buf: Buffer&, area: Rect, graph: Rect, axis: Axis) {
    let count = axis.labels.len;
    if count < 2 || area.height < 2 { return; }
    let y = area.bottom() - 1;
    let interval = graph.width / count;
    var left = area.x as i64;
    var right = graph.x as i64;
    var alignment = Alignment.Right;
    if axis.labels_alignment == Alignment.Center {
        alignment = Alignment.Center;
        let width = axis.labels[0].line_width();
        right += if width < interval { width } else { interval };
    } else if axis.labels_alignment == Alignment.Right {
        alignment = Alignment.Left;
        left = if graph.x > 0 { graph.x - 1 } else { 0 };
        right += interval;
    }
    render_line_widget(buf, rect(left, y, right - left, 1), axis.labels[0].aligned_line(alignment));
    let end = graph.right() - interval;
    let min_x = right + 1;
    let max_x = end - 2;
    for i in 1..(count - 1) {
        let tick = chart_tick(graph, i, count);
        if tick < min_x || tick > max_x { continue; }
        let prev = chart_tick(graph, i - 1, count);
        let next = chart_tick(graph, i + 1, count);
        var half = tick - min_x;
        if half > max_x - tick { half = max_x - tick; }
        if half > (tick - prev - 2) / 2 { half = (tick - prev - 2) / 2; }
        if half > (next - tick - 2) / 2 { half = (next - tick - 2) / 2; }
        if half < 0 { half = 0; }
        render_line_widget(buf, rect(tick - half, y, 2 * half + 1, 1), axis.labels[i].aligned_line(Alignment.Center));
    }
    render_line_widget(buf, rect(end, y, interval, 1), axis.labels[count - 1].aligned_line(Alignment.Right));
}

fn render_chart(buf: Buffer&, target: Rect, c: Chart) {
    var area = target.intersection(buf.area);
    let outer = area;
    if area.is_empty() { return; }
    if c.style != style() { buf.set_style(area, c.style); }
    area = render_container(buf, area, c);
    if area.is_empty() { return; }
    let original = buf.cell(outer.x, outer.y).style;
    let y_count = c.y_axis.labels.len;
    let x_count = c.x_axis.labels.len;
    var padding = 0;
    for label in c.y_axis.labels {
        let width = label.line_width();
        if width > padding { padding = width; }
    }
    if x_count > 0 {
        var width = c.x_axis.labels[0].line_width();
        if c.x_axis.labels_alignment == Alignment.Center { width /= 2; }
        else if c.x_axis.labels_alignment == Alignment.Right { width = 0; }
        else if y_count > 0 { width--; }
        if width > padding { padding = width; }
    }
    if padding > area.width / 3 { padding = area.width / 3; }
    let vertical_axis = y_count > 0 && padding + 1 < area.width;
    if vertical_axis { padding++; }
    let horizontal_axis = x_count > 0 && area.height > 2;
    var rows = area.height as i64;
    if x_count > 0 && rows > 1 { rows--; }
    if horizontal_axis { rows--; }
    let graph = rect(area.x + padding, area.y, area.width - padding, rows);
    render_x_labels(buf, area, graph, c.x_axis);
    if y_count >= 2 && padding > 1 {
        for label, i in c.y_axis.labels {
            let y = graph.bottom() - 1 - i * (rows - 1) / (y_count - 1);
            render_line_widget(buf, rect(area.x, y, padding - 1, 1), label.aligned_line(c.y_axis.labels_alignment));
        }
    }
    if horizontal_axis {
        for x in graph.width { buf.set_string(graph.x + x, graph.bottom(), "─", c.x_axis.style); }
    }
    if vertical_axis {
        for y in rows { buf.set_string(graph.x - 1, graph.y + y, "│", c.y_axis.style); }
        if horizontal_axis { buf.set_string(graph.x - 1, graph.bottom(), "└", c.x_axis.style); }
    }
    // Canvas sets only the background. An explicit chart background already
    // covers the plot unless a block could have changed the inner cells.
    if c.has_block || (c.style.bg == Color.Reset && (c.style.reset_colors & RESET_BG) == 0) {
        for row in graph.height {
            let start = buf.index_of(graph.x, graph.y + row);
            for col in graph.width {
                let i = start + col;
                buf.content[i].style = buf.content[i].style.on(c.style.bg);
            }
        }
    }
    var ctx = CanvasContext { buffer: buf, area: graph, x_bounds: c.x_axis.bounds,
        y_bounds: c.y_axis.bounds, marker: Marker.Dot, .. };
    for d in c.datasets { ctx.draw_dataset(d); }
    let xw = if c.x_axis.has_title { c.x_axis.title.line_width() } else { 0 };
    let yw = if c.y_axis.has_title { c.y_axis.title.line_width() } else { 0 };
    let show_x = xw > 0 && rows > 2 && xw < graph.width;
    let show_y = yw > 0 && rows > 2 && yw + 1 < graph.width;
    if show_x {
        let x = graph.right() - xw;
        let y = graph.bottom() - 1;
        for i in xw { buf.content[buf.index_of(x + i, y)].style = original; }
        buf.set_line(x, y, c.x_axis.title, xw);
    }
    if show_y {
        for i in yw { buf.content[buf.index_of(graph.x + i, graph.y)].style = original; }
        buf.set_line(graph.x, graph.y, c.y_axis.title, yw);
    }
    var overlay = c;
    overlay.style = original;
    render_chart_legend(buf, graph, overlay, if show_x { xw } else { 0 }, if show_y { yw } else { 0 });
}

fn render_widget(frame: Frame&, c: Chart) { render_chart(frame.buffer, frame.buffer.area, c); }
fn render_widget(frame: Frame&, c: Chart, area: Rect) { render_chart(frame.buffer, area, c); }
