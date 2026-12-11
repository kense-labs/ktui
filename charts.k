// Scatter/line charts with dot, block and Braille markers.
namespace ktui;

import math;

struct DataPoint { x: f64, y: f64 }
enum Marker { Dot, Block, HalfBlock, Braille }
enum GraphType { Scatter, Line }

struct Dataset {
    name:       const u8[:] = "",
    data:       const DataPoint[:],
    style:      Style     = Style { .. },
    marker:     Marker    = Marker.Braille,
    graph_type: GraphType = GraphType.Scatter,
}
struct Axis {
    title:     Line   = Line { .. },
    has_title: bool   = false,
    bounds:    f64[2] = [0.0, 0.0],
    labels:    const Line[:],
    style:     Style = Style { .. },
}
struct Chart {
    datasets:        const Dataset[:],
    x_axis:          Axis      = Axis { .. },
    y_axis:          Axis      = Axis { .. },
    container:       Block     = Block { .. },
    has_block:       bool      = false,
    style:           Style     = Style { .. },
    show_legend:     bool      = false,
    legend_position: Alignment = Alignment.Right,
    legend_style:    Style     = Style { .. },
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
    return out;
}
fn with_legend(c: Chart, position: Alignment = Alignment.Right) -> Chart {
    var out = c;
    out.show_legend = true;
    out.legend_position = position;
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
    let dx = x1 - x0;
    let dy = y1 - y0;
    if !is_finite(dx) || !is_finite(dy) { return 0.0, 0.0, 0.0, 0.0, false; }
    var t0 = 0.0;
    var t1 = 1.0;
    let p = [-dx, dx, -dy, dy];
    let q = [x0 - x_bounds[0], x_bounds[1] - x0, y0 - y_bounds[0], y_bounds[1] - y0];
    for i in 4 {
        if p[i] == 0.0 {
            if q[i] < 0.0 { return 0.0, 0.0, 0.0, 0.0, false; }
        } else {
            let t = q[i] / p[i];
            if p[i] < 0.0 {
                if t > t1 { return 0.0, 0.0, 0.0, 0.0, false; }
                if t > t0 { t0 = t; }
            } else {
                if t < t0 { return 0.0, 0.0, 0.0, 0.0, false; }
                if t < t1 { t1 = t; }
            }
        }
    }
    var cx0 = x0 + t0 * dx;
    var cy0 = y0 + t0 * dy;
    var cx1 = x0 + t1 * dx;
    var cy1 = y0 + t1 * dy;
    if cx0 < x_bounds[0] { cx0 = x_bounds[0]; }
    if cx0 > x_bounds[1] { cx0 = x_bounds[1]; }
    if cx1 < x_bounds[0] { cx1 = x_bounds[0]; }
    if cx1 > x_bounds[1] { cx1 = x_bounds[1]; }
    if cy0 < y_bounds[0] { cy0 = y_bounds[0]; }
    if cy0 > y_bounds[1] { cy0 = y_bounds[1]; }
    if cy1 < y_bounds[0] { cy1 = y_bounds[0]; }
    if cy1 > y_bounds[1] { cy1 = y_bounds[1]; }
    return cx0, cy0, cx1, cy1, true;
}

fn chart_x(value: f64, bounds: const f64[2], width: i64) -> i64 {
    if width <= 0 || !is_finite(value) || !is_finite(bounds[0]) || !is_finite(bounds[1]) ||
        bounds[1] <= bounds[0] || value < bounds[0] || value > bounds[1] { return -1; }
    if width == 1 { return 0; }
    let ratio_value = (value - bounds[0]) / (bounds[1] - bounds[0]);
    if !is_finite(ratio_value) { return -1; }
    var px = round(ratio_value * (width - 1)) as! i64;
    if px < 0 { px = 0; }
    if px >= width { px = width - 1; }
    return px;
}
fn chart_y(value: f64, bounds: const f64[2], height: i64) -> i64 {
    if height <= 0 || !is_finite(value) || !is_finite(bounds[0]) || !is_finite(bounds[1]) ||
        bounds[1] <= bounds[0] || value < bounds[0] || value > bounds[1] { return -1; }
    if height == 1 { return 0; }
    let ratio_value = (value - bounds[0]) / (bounds[1] - bounds[0]);
    if !is_finite(ratio_value) { return -1; }
    var py = round((1.0 - ratio_value) * (height - 1)) as! i64;
    if py < 0 { py = 0; }
    if py >= height { py = height - 1; }
    return py;
}

fn draw_chart_cell(buf: Buffer&, area: Rect, x: i64, y: i64, marker: Marker, style: Style) {
    if x < 0 || y < 0 || x >= area.width || y >= area.height { return; }
    let px = area.x + x;
    let py = area.y + y;
    match marker {
        Braille => draw_braille(buf, px, py, 0, 0, style),
        HalfBlock => draw_half_block(buf, px, py, 0, style),
        _ => { buf.set_string(px, py, chart_marker(marker), style); },
    }
}

fn draw_chart_line(buf: Buffer&, area: Rect, x0: i64, y0: i64, x1: i64, y1: i64, marker: Marker, style: Style) {
    var x = x0;
    var y = y0;
    let dx = if x1 > x0 { x1 - x0 } else { x0 - x1 };
    let sx = if x0 < x1 { 1 } else { -1 };
    let dy_magnitude = if y1 > y0 { y1 - y0 } else { y0 - y1 };
    let dy = -dy_magnitude;
    let sy = if y0 < y1 { 1 } else { -1 };
    var error = dx + dy;
    loop {
        draw_chart_cell(buf, area, x, y, marker, style);
        if x == x1 && y == y1 { break; }
        let twice = error * 2;
        if twice >= dy { error += dy; x += sx; }
        if twice <= dx { error += dx; y += sy; }
    }
}

fn draw_subpixel_point(buf: Buffer&, area: Rect, marker: Marker, px: i64, py: i64, style: Style) {
    if marker == Marker.Braille {
        draw_braille(buf, area.x + px / 2, area.y + py / 4, px % 2, py % 4, style);
    } else {
        draw_half_block(buf, area.x + px, area.y + py / 2, py % 2, style);
    }
}

fn draw_dataset_subpixel(buf: Buffer&, area: Rect, d: Dataset, x_axis: Axis, y_axis: Axis, factor_x: i64, factor_y: i64) {
    let resolution_x = area.width as i64 * factor_x;
    let resolution_y = area.height as i64 * factor_y;
    var have_previous = false;
    var previous_data_x = 0.0;
    var previous_data_y = 0.0;
    for point in d.data {
        if !is_finite(point.x) || !is_finite(point.y) {
            have_previous = false;
            continue;
        }
        if d.graph_type == GraphType.Line && have_previous {
            let cx0, cy0, cx1, cy1, ok = clip_segment(previous_data_x, previous_data_y,
                point.x, point.y, x_axis.bounds, y_axis.bounds);
            if ok {
                var ax = chart_x(cx0, x_axis.bounds, resolution_x);
                var ay = chart_y(cy0, y_axis.bounds, resolution_y);
                let x = chart_x(cx1, x_axis.bounds, resolution_x);
                let y = chart_y(cy1, y_axis.bounds, resolution_y);
                if ax >= 0 && ay >= 0 && x >= 0 && y >= 0 {
                    let dx = if x > ax { x - ax } else { ax - x };
                    let sx = if ax < x { 1 } else { -1 };
                    let dy_magnitude = if y > ay { y - ay } else { ay - y };
                    let dy = -dy_magnitude;
                    let sy = if ay < y { 1 } else { -1 };
                    var error = dx + dy;
                    loop {
                        if ax >= 0 && ay >= 0 && ax < resolution_x && ay < resolution_y {
                            draw_subpixel_point(buf, area, d.marker, ax, ay, d.style);
                        }
                        if ax == x && ay == y { break; }
                        let twice = error * 2;
                        if twice >= dy { error += dy; ax += sx; }
                        if twice <= dx { error += dx; ay += sy; }
                    }
                }
            }
        } else {
            let x = chart_x(point.x, x_axis.bounds, resolution_x);
            let y = chart_y(point.y, y_axis.bounds, resolution_y);
            if x >= 0 && y >= 0 && x < resolution_x && y < resolution_y {
                draw_subpixel_point(buf, area, d.marker, x, y, d.style);
            }
        }
        previous_data_x = point.x;
        previous_data_y = point.y;
        have_previous = true;
    }
}

fn render_chart_legend(buf: Buffer&, graph: Rect, c: Chart) {
    if !c.show_legend { return; }
    var total_width = 0;
    var named_count = 0;
    for d in c.datasets {
        if d.name.len > 0 {
            let marker = chart_marker(d.marker);
            total_width += string_width(marker) + 1 + string_width(d.name);
            named_count++;
        }
    }
    if named_count == 0 { return; }
    total_width += named_count - 1;
    var x = graph.x + aligned_offset(c.legend_position, graph.width, total_width);
    let y = graph.y;
    var drawn = false;
    for d in c.datasets {
        if d.name.len == 0 { continue; }
        if drawn {
            x = buf.set_stringn(x, y, " ", graph.right() - x, c.legend_style);
            if x >= graph.right() { break; }
        }
        let marker = chart_marker(d.marker);
        x = buf.set_stringn(x, y, marker, graph.right() - x, c.legend_style.patch(d.style));
        x = buf.set_stringn(x, y, " ", graph.right() - x, c.legend_style);
        x = buf.set_stringn(x, y, d.name, graph.right() - x, c.legend_style.patch(d.style));
        drawn = true;
        if x >= graph.right() { break; }
    }
}

fn render_chart(buf: Buffer&, target: Rect, c: Chart) {
    var area = target.intersection(buf.area);
    if c.has_block {
        render_block(buf, area, c.container);
        area = c.container.inner(area);
    }
    if area.is_empty() || !is_finite(c.x_axis.bounds[0]) || !is_finite(c.x_axis.bounds[1]) ||
        !is_finite(c.y_axis.bounds[0]) || !is_finite(c.y_axis.bounds[1]) ||
        c.x_axis.bounds[0] >= c.x_axis.bounds[1] || c.y_axis.bounds[0] >= c.y_axis.bounds[1] { return; }
    buf.set_style(area, c.style);
    var y_label_width = 0;
    for label in c.y_axis.labels {
        var styled_label = label;
        styled_label.style = c.y_axis.style.patch(label.style);
        if styled_label.line_width() > y_label_width { y_label_width = styled_label.line_width(); }
    }
    if y_label_width > 0 { y_label_width++; }
    let x_label_rows = if c.x_axis.labels.len > 0 { 1 } else { 0 };
    let x_title_rows = if c.x_axis.has_title { 1 } else { 0 };
    let y_title_rows = if c.y_axis.has_title { 1 } else { 0 };
    let graph_width = if area.width > y_label_width { area.width - y_label_width } else { 0 };
    let graph_height = if area.height > y_title_rows + x_label_rows + x_title_rows {
        area.height - y_title_rows - x_label_rows - x_title_rows
    } else { 0 };
    if graph_width <= 0 || graph_height <= 0 { return; }
    let graph = Rect {
        x:     (area.x + y_label_width) as u16, y: (area.y + y_title_rows) as u16,
        width: graph_width as u16, height: graph_height as u16,
    };
    if c.y_axis.has_title {
        var title = c.y_axis.title;
        title.style = c.y_axis.style.patch(title.style);
        render_line_widget(buf, Rect { x: area.x, y: area.y, width: area.width, height: 1 }, title);
    }
    let y_count = c.y_axis.labels.len;
    for label, i in c.y_axis.labels {
        var styled_label = label;
        styled_label.style = c.y_axis.style.patch(label.style);
        let y = if y_count == 1 {
            graph.bottom() - 1
        } else {
            graph.bottom() - 1 - i * (graph.height - 1) / (y_count - 1)
        };
        if y_label_width > 1 {
            render_line_widget(buf, Rect { x: area.x, y: y as u16, width: (y_label_width - 1) as u16, height: 1 }, styled_label);
        }
    }
    let x_count = c.x_axis.labels.len;
    for label, i in c.x_axis.labels {
        var styled_label = label;
        styled_label.style = c.x_axis.style.patch(label.style);
        let lw = styled_label.line_width();
        var x = graph.x as i64;
        if x_count > 1 {
            if i == x_count - 1 {
                x = graph.right() - lw;
            } else if i > 0 {
                let tick = graph.x + i * (graph.width - 1) / (x_count - 1);
                x = tick - lw / 2;
            }
            if x + lw > graph.right() { x = graph.right() - lw; }
            if x < graph.x { x = graph.x; }
        }
        buf.set_line(x, graph.bottom(), styled_label, area.right() - x);
    }
    if c.x_axis.has_title {
        var title = c.x_axis.title;
        title.style = c.x_axis.style.patch(title.style);
        if !title.has_alignment { title.alignment = Alignment.Center; title.has_alignment = true; }
        render_line_widget(buf, Rect { x: graph.x, y: (graph.bottom() + x_label_rows) as u16, width: graph.width, height: 1 }, title);
    }
    for d in c.datasets {
        if d.marker == Marker.Braille {
            draw_dataset_subpixel(buf, graph, d, c.x_axis, c.y_axis, 2, 4);
            continue;
        }
        if d.marker == Marker.HalfBlock {
            draw_dataset_subpixel(buf, graph, d, c.x_axis, c.y_axis, 1, 2);
            continue;
        }
        var have_previous = false;
        var previous_data_x = 0.0;
        var previous_data_y = 0.0;
        for point in d.data {
            if !is_finite(point.x) || !is_finite(point.y) {
                have_previous = false;
                continue;
            }
            if d.graph_type == GraphType.Line && have_previous {
                let cx0, cy0, cx1, cy1, ok = clip_segment(previous_data_x, previous_data_y,
                    point.x, point.y, c.x_axis.bounds, c.y_axis.bounds);
                if ok {
                    let x0 = chart_x(cx0, c.x_axis.bounds, graph.width);
                    let y0 = chart_y(cy0, c.y_axis.bounds, graph.height);
                    let x1 = chart_x(cx1, c.x_axis.bounds, graph.width);
                    let y1 = chart_y(cy1, c.y_axis.bounds, graph.height);
                    if x0 >= 0 && y0 >= 0 && x1 >= 0 && y1 >= 0 {
                        draw_chart_line(buf, graph, x0, y0, x1, y1, d.marker, d.style);
                    }
                }
            } else {
                let x = chart_x(point.x, c.x_axis.bounds, graph.width);
                let y = chart_y(point.y, c.y_axis.bounds, graph.height);
                if x >= 0 && y >= 0 {
                    draw_chart_cell(buf, graph, x, y, d.marker, d.style);
                }
            }
            previous_data_x = point.x;
            previous_data_y = point.y;
            have_previous = true;
        }
    }
    render_chart_legend(buf, graph, c);
}

fn render_widget(frame: Frame&, c: Chart) { render_chart(frame.buffer, frame.buffer.area, c); }
fn render_widget(frame: Frame&, c: Chart, area: Rect) { render_chart(frame.buffer, area, c); }
