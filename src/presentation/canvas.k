// Immediate-mode Canvas and standalone Scrollbar.
namespace ktui;

import math;

struct Canvas {
    x_bounds:  f64[2] = [0.0, 1.0],
    y_bounds:  f64[2] = [0.0, 1.0],
    marker:    Marker = Marker.Braille,
    container: Block  = Block { .. },
    has_block: bool   = false,
    style:     Style  = Style { .. },
}
struct CanvasLabelRun { x: i64, y: i64, start: i64, end: i64, style: Style }
root struct CanvasContext {
    buffer:      Buffer&,
    area:        Rect,
    x_bounds:    f64[2],
    y_bounds:    f64[2],
    marker:      Marker,
    patterns:    u8[>..]             = [],
    labels:      CanvasLabelRun[>..] = [],
    label_bytes: u8[>..]             = [],
}

fn canvas(x_min: f64, x_max: f64, y_min: f64, y_max: f64) -> Canvas {
    Canvas { x_bounds: [x_min, x_max], y_bounds: [y_min, y_max], .. }
}
fn with_canvas_block(c: Canvas, b: Block) -> Canvas {
    var out = c;
    out.container = b;
    out.has_block = true;
    return out;
}
fn with_canvas_marker(c: Canvas, marker: Marker) -> Canvas {
    var out = c;
    out.marker = marker;
    return out;
}
fn with_canvas_style(c: Canvas, style: Style) -> Canvas {
    var out = c;
    out.style = style;
    return out;
}

fn layer(ctx: CanvasContext&) {
    for i in ctx.patterns.len { ctx.patterns[i] = 0; }
}

fn set_marker(ctx: CanvasContext&, marker: Marker) {
    ctx.layer();
    ctx.marker = marker;
}

fn draw_shape<S, F>(ctx: CanvasContext&, shape: const S&) { F(ctx, shape); }

fn canvas_factor_x(marker: Marker) -> i64 {
    match marker {
        Braille => 2, Quadrant => 2, Sextant => 2, Octant => 2, _ => 1,
    }
}
fn canvas_factor_y(marker: Marker) -> i64 {
    match marker {
        Braille => 4, HalfBlock => 2, Quadrant => 2, Sextant => 3, Octant => 4, _ => 1,
    }
}

fn canvas_coordinates(ctx: CanvasContext&, x: f64, y: f64) -> i64, i64 {
    let resolution_x = ctx.area.width * canvas_factor_x(ctx.marker);
    let resolution_y = ctx.area.height * canvas_factor_y(ctx.marker);
    let px = chart_x(x, ctx.x_bounds, resolution_x);
    let py = chart_y(y, ctx.y_bounds, resolution_y);
    return px, py;
}

fn draw_canvas_coordinate(ctx: CanvasContext&, px: i64, py: i64, style: Style) {
    let factor_x = canvas_factor_x(ctx.marker);
    let factor_y = canvas_factor_y(ctx.marker);
    if px < 0 || py < 0 || px >= ctx.area.width * factor_x || py >= ctx.area.height * factor_y { return; }
    let x = ctx.area.x + px / factor_x;
    let y = ctx.area.y + py / factor_y;
    if factor_y > 1 {
        let idx = (py / factor_y) * ctx.area.width + px / factor_x;
        while ctx.patterns.len <= idx { ctx.patterns.push(0); }
        let previous = ctx.patterns[idx];
        let bit = if ctx.marker == Marker.Braille {
            BRAILLE_DOTS[(px % 2) * 4 + py % 4] as u8
        } else { (1 << ((py % factor_y) * factor_x + px % factor_x)) as u8 };
        let mask = previous | bit;
        ctx.patterns[idx] = mask;
        if ctx.marker == Marker.HalfBlock {
            var paint = style;
            if mask == 3 {
                let prior = ctx.buffer.cell(x, y).style;
                if bit == 1 { paint.bg = if previous == 3 { prior.bg } else { prior.fg }; }
                else { paint.fg = prior.fg; paint.bg = style.fg; }
            }
            let symbol = if mask == 2 { "▄" } else if mask == 3 && paint.fg == paint.bg { "█" } else { "▀" };
            ctx.buffer.set_string(x, y, symbol, paint);
            if mask == 3 { ctx.buffer.content[ctx.buffer.index_of(x, y)].style.bg = paint.bg; }
        } else {
            let code: u32 = match ctx.marker {
                Quadrant => QUADRANTS[mask], Sextant => SEXTANTS[mask], Octant => OCTANTS[mask],
                _ => 0x2800 + (mask as u32),
            };
            ctx.buffer.set_codepoint(x, y, code, style);
        }
        return;
    }
    match ctx.marker {
        Custom symbol => ctx.buffer.set_codepoint(x, y, symbol.code, style),
        Block => { ctx.buffer.set_string(x, y, "█", style.on(style.fg)); },
        _ => { ctx.buffer.set_string(x, y, chart_marker(ctx.marker), style); },
    }
}

fn draw_label(ctx: CanvasContext&, x: f64, y: f64, line: Line) {
    if !is_finite(x) || !is_finite(y) || x < ctx.x_bounds[0] || x > ctx.x_bounds[1] ||
        y < ctx.y_bounds[0] || y > ctx.y_bounds[1] { return; }
    let px = (x - ctx.x_bounds[0]) * (ctx.area.width - 1) / (ctx.x_bounds[1] - ctx.x_bounds[0]);
    let py = (ctx.y_bounds[1] - y) * (ctx.area.height - 1) / (ctx.y_bounds[1] - ctx.y_bounds[0]);
    if !is_finite(px) || !is_finite(py) { return; }
    let bx = ctx.area.x + (px as! i64);
    let by = ctx.area.y + (py as! i64);
    // Own the UTF-8 until painting finishes, including temporary spans.
    if line.spans.len == 0 {
        ctx.queue_label(bx, by, line.content, line.style);
    } else {
        var col = bx;
        for part in line.spans {
            if col >= ctx.area.right() { break; }
            // Advance by the graphemes that fit. A later span can still use
            // the last column when a wide grapheme was clipped.
            var end = 0;
            let start = col;
            while end < part.content.len && col < ctx.area.right() {
                let next, width = next_grapheme(part.content, end);
                if col + width > ctx.area.right() { break; }
                col += width;
                end = next;
            }
            if end > 0 { ctx.queue_label(start, by, part.content[..end], line.style.patch(part.style)); }
        }
    }
}

fn queue_label(ctx: CanvasContext&, x: i64, y: i64, text: const u8[:], style: Style) {
    let start = ctx.label_bytes.len;
    ctx.label_bytes.append(text);
    ctx.labels.push(CanvasLabelRun { x, y, start, ctx.label_bytes.len, style });
}

fn draw_point(ctx: CanvasContext&, x: f64, y: f64, style: Style) {
    let px, py = ctx.canvas_coordinates(x, y);
    ctx.draw_canvas_coordinate(px, py, style);
}

fn draw_line(ctx: CanvasContext&, from: DataPoint, to: DataPoint, style: Style) {
    ctx.raster_line(from, to, -1, style);
}

fn draw_filled_line(ctx: CanvasContext&, from: DataPoint, to: DataPoint, baseline: f64, style: Style) {
    if !is_finite(baseline) { return; }
    let y = if baseline < ctx.y_bounds[0] { ctx.y_bounds[0] }
        else if baseline > ctx.y_bounds[1] { ctx.y_bounds[1] } else { baseline };
    let fill_y = chart_y(y, ctx.y_bounds, ctx.area.height * canvas_factor_y(ctx.marker));
    ctx.raster_line(from, to, fill_y, style);
}

fn raster_line(ctx: CanvasContext&, from: DataPoint, to: DataPoint, fill_y: i64, style: Style) {
    let cx0, cy0, cx1, cy1, ok = clip_segment(from.x, from.y, to.x, to.y, ctx.x_bounds, ctx.y_bounds);
    if !ok { return; }
    let x0, y0 = ctx.canvas_coordinates(cx0, cy0);
    let x1, y1 = ctx.canvas_coordinates(cx1, cy1);
    if x0 < 0 || y0 < 0 || x1 < 0 || y1 < 0 { return; }
    ctx.raster_pixels(x0, y0, x1, y1, fill_y, style);
}

fn raster_pixels(ctx: CanvasContext&, x0: i64, y0: i64, x1: i64, y1: i64, fill_y: i64, style: Style) {
    let dx = if x1 > x0 { x1 - x0 } else { x0 - x1 };
    let dy = if y1 > y0 { y1 - y0 } else { y0 - y1 };
    let steep = dy >= dx;
    let reverse = if steep { y1 < y0 } else { x1 < x0 };
    var x = if reverse { x1 } else { x0 };
    var y = if reverse { y1 } else { y0 };
    let sx = if (x0 < x1) != reverse { 1 } else { -1 };
    let sy = if (y0 < y1) != reverse { 1 } else { -1 };
    let major = if steep { dy } else { dx };
    let minor = if steep { dx } else { dy };
    var error = minor * 2 - major;
    // Steep lines advance down the screen. Samples at the same x form
    // a contiguous run, and their fills all share the same baseline.
    var run_start = y;
    for i in major + 1 {
        if fill_y < 0 {
            ctx.draw_canvas_coordinate(x, y, style);
        } else if !steep || error > 0 || i == major {
            let top = if steep { run_start } else { y };
            let first = if fill_y < top { fill_y } else { top };
            let last = if fill_y > y { fill_y } else { y };
            for row in first..(last + 1) { ctx.draw_canvas_coordinate(x, row, style); }
            run_start = y + 1;
        }
        if error > 0 {
            if steep { x += sx; } else { y += sy; }
            error -= 2 * major;
        }
        if steep { y++; } else { x++; }
        error += 2 * minor;
    }
}

fn draw_rectangle(ctx: CanvasContext&, top_left: DataPoint, bottom_right: DataPoint, style: Style) {
    ctx.draw_line(top_left, DataPoint { bottom_right.x, top_left.y }, style);
    ctx.draw_line(DataPoint { bottom_right.x, top_left.y }, bottom_right, style);
    ctx.draw_line(bottom_right, DataPoint { top_left.x, bottom_right.y }, style);
    ctx.draw_line(DataPoint { top_left.x, bottom_right.y }, top_left, style);
}

fn draw_filled_rectangle(ctx: CanvasContext&, top_left: DataPoint, bottom_right: DataPoint, style: Style) {
    if !is_finite(top_left.x) || !is_finite(top_left.y) || !is_finite(bottom_right.x) || !is_finite(bottom_right.y) { return; }
    var min_x = if top_left.x < bottom_right.x { top_left.x } else { bottom_right.x };
    var max_x = if top_left.x > bottom_right.x { top_left.x } else { bottom_right.x };
    var min_y = if top_left.y < bottom_right.y { top_left.y } else { bottom_right.y };
    var max_y = if top_left.y > bottom_right.y { top_left.y } else { bottom_right.y };
    if min_x < ctx.x_bounds[0] { min_x = ctx.x_bounds[0]; }
    if max_x > ctx.x_bounds[1] { max_x = ctx.x_bounds[1]; }
    if min_y < ctx.y_bounds[0] { min_y = ctx.y_bounds[0]; }
    if max_y > ctx.y_bounds[1] { max_y = ctx.y_bounds[1]; }
    if min_x > max_x || min_y > max_y { return; }
    let x0, py0 = ctx.canvas_coordinates(min_x, min_y);
    let x1, py1 = ctx.canvas_coordinates(max_x, max_y);
    if x0 < 0 || py0 < 0 || x1 < 0 || py1 < 0 { return; }
    let first = if py0 < py1 { py0 } else { py1 };
    let last = if py0 > py1 { py0 } else { py1 };
    let left = if x0 < x1 { x0 } else { x1 };
    let right = if x0 > x1 { x0 } else { x1 };
    for py in first..(last + 1) {
        for px in left..(right + 1) { ctx.draw_canvas_coordinate(px, py, style); }
    }
}

fn draw_points(ctx: CanvasContext&, points: const DataPoint[:], style: Style) {
    for point in points { ctx.draw_point(point.x, point.y, style); }
}

fn draw_polyline(ctx: CanvasContext&, points: const DataPoint[:], style: Style) {
    if points.len == 0 { return; }
    let first_x, first_y = ctx.canvas_coordinates(points[0].x, points[0].y);
    var x = first_x;
    var y = first_y;
    if x >= 0 && y >= 0 { ctx.draw_canvas_coordinate(x, y, style); }
    for i in 1..points.len {
        let point = points[i];
        let nx, ny = ctx.canvas_coordinates(point.x, point.y);
        if x >= 0 && y >= 0 && nx >= 0 && ny >= 0 {
            // The shared vertex was already projected by the preceding edge.
            if x != nx || y != ny { ctx.raster_pixels(x, y, nx, ny, -1, style); }
        } else {
            if nx >= 0 && ny >= 0 { ctx.draw_canvas_coordinate(nx, ny, style); }
            ctx.draw_line(points[i - 1], point, style);
        }
        x = nx;
        y = ny;
    }
}

// Compare ellipse corners exactly without relying on native 128-bit integers.
// Split the two unsigned products at 32 bits, then compare the high and low words.
fn circle_product(a: u64, b: u64) -> u64, u64 {
    let al = a & 0xffffffff;
    let bl = b & 0xffffffff;
    let ah = a >> 32;
    let bh = b >> 32;
    let lo = al * bl;
    let p = al * bh;
    let q = ah * bl;
    let carry = (lo >> 32) + (p & 0xffffffff) + (q & 0xffffffff);
    return ah * bh + (p >> 32) + (q >> 32) + (carry >> 32), ((carry & 0xffffffff) << 32) | (lo & 0xffffffff);
}

struct CircleAxis {
    center: i64, bound: i64, first: i64, last: i64, squared: i64,
}

fn circle_axis(center: i64, bound: i64, radius: f64, scale: i64) -> CircleAxis {
    let first = if center < 0 { -center } else if center > bound { center - bound } else { center & 1 };
    let far = if center * 2 > bound { center } else { bound - center };
    let limit = (radius + 1.0) as! i64;
    let last = if far < limit { far } else { limit };
    return CircleAxis { center, bound, first, last - ((last - center) & 1), round(radius * radius * scale) as! i64 };
}

// Negative inside, zero on the boundary, positive outside. All coordinates
// are in half dots. With the radius limit, each scaled square fits in i64.
fn ellipse_corner(x: i64, y: i64, a: i64, b: i64, scale: i64) -> i64 {
    let remain = a - x * x * scale;
    if remain < 0 { return 1; }
    let hi, lo = circle_product((y * y * scale) as u64, a as u64);
    let rh, rl = circle_product(remain as u64, b as u64);
    if hi != rh { return if hi > rh { 1 } else { -1 }; }
    if lo == rl { return 0; }
    return if lo > rl { 1 } else { -1 };
}

fn draw_circle(ctx: CanvasContext&, center: DataPoint, radius: f64, style: Style) {
    let width = ctx.x_bounds[1] - ctx.x_bounds[0];
    let height = ctx.y_bounds[1] - ctx.y_bounds[0];
    if ctx.area.is_empty() || width <= 0.0 || height <= 0.0 { return; }
    let sx = 2.0 * ((ctx.area.width * canvas_factor_x(ctx.marker) - 1) / width);
    let sy = 2.0 * ((ctx.area.height * canvas_factor_y(ctx.marker) - 1) / height);
    let cx = round((center.x - ctx.x_bounds[0]) * sx);
    let cy = round((ctx.y_bounds[1] - center.y) * sy);
    let r = if radius < 0.0 { -radius } else { radius };
    let rx = r * sx;
    let ry = r * sy;
    let xmax = width * sx;
    let ymax = height * sy;
    if !is_finite(cx) || !is_finite(cy) || !is_finite(rx) || !is_finite(ry) ||
        !is_finite(xmax) || !is_finite(ymax) || cx < -rx - 1.0 || cx > xmax + rx + 1.0 ||
        cy < -ry - 1.0 || cy > ymax + ry + 1.0 { return; }
    let largest = if rx > ry { rx } else { ry };
    let squared = largest * largest;
    var scale: i64 = 4294967296;
    while squared * scale >= 576460752303423488.0 {
        if scale == 1 { return; }
        scale /= 2;
    }
    let x = circle_axis(cx as! i64, xmax as! i64, rx, scale);
    let y = circle_axis(cy as! i64, ymax as! i64, ry, scale);
    let degenerate = x.squared == 0 || y.squared == 0;
    // The near corner must lie inside the ellipse and the far corner
    // outside. As dy grows, the rightmost candidate can only move left.
    var right = x.last;
    var dy = y.first;
    while dy <= y.last && right >= x.first {
        let near_y = if dy > 0 { dy - 1 } else { 0 };
        while !degenerate && right >= x.first {
            let near_x = if right > 0 { right - 1 } else { 0 };
            if ellipse_corner(near_x, near_y, x.squared, y.squared, scale) <= 0 { break; }
            right -= 2;
        }
        var dx = right;
        while dx >= x.first {
            if !degenerate && ellipse_corner(dx + 1, dy + 1, x.squared, y.squared, scale) < 0 { break; }
            for py in [y.center + dy, y.center - dy] {
                if py >= 0 && py <= y.bound {
                    for px in [x.center + dx, x.center - dx] {
                        if px >= 0 && px <= x.bound { ctx.draw_canvas_coordinate(px / 2, py / 2, style); }
                        if dx == 0 { break; }
                    }
                }
                if dy == 0 { break; }
            }
            dx -= 2;
        }
        dy += 2;
    }
}

fn draw_grid(ctx: CanvasContext&, x_step: f64, y_step: f64, style: Style) {
    if !is_finite(ctx.x_bounds[0]) || !is_finite(ctx.x_bounds[1]) ||
        !is_finite(ctx.y_bounds[0]) || !is_finite(ctx.y_bounds[1]) ||
        ctx.x_bounds[0] >= ctx.x_bounds[1] || ctx.y_bounds[0] >= ctx.y_bounds[1] { return; }
    if x_step > 0.0 && is_finite(x_step) {
        var x = ceil(ctx.x_bounds[0] / x_step) * x_step;
        var lines = 0;
        while x <= ctx.x_bounds[1] && lines < 65536 {
            ctx.draw_line(DataPoint { x, ctx.y_bounds[0] }, DataPoint { x, ctx.y_bounds[1] }, style);
            let next_x = x + x_step;
            if next_x <= x { break; }
            x = next_x;
            lines++;
        }
    }
    if y_step > 0.0 && is_finite(y_step) {
        var y = ceil(ctx.y_bounds[0] / y_step) * y_step;
        var lines = 0;
        while y <= ctx.y_bounds[1] && lines < 65536 {
            ctx.draw_line(DataPoint { ctx.x_bounds[0], y }, DataPoint { ctx.x_bounds[1], y }, style);
            let next_y = y + y_step;
            if next_y <= y { break; }
            y = next_y;
            lines++;
        }
    }
}

struct CanvasLine { from: DataPoint, to: DataPoint, style: Style = Style { .. } }
struct CanvasRectangle { top_left: DataPoint, bottom_right: DataPoint, filled: bool = false, style: Style = Style { .. } }
struct CanvasCircle { center: DataPoint, radius: f64, style: Style = Style { .. } }
struct CanvasPoints { points: const DataPoint[:], style: Style = Style { .. } }

fn draw(ctx: CanvasContext&, shape: CanvasLine) { ctx.draw_line(shape.from, shape.to, shape.style); }
fn draw(ctx: CanvasContext&, shape: CanvasRectangle) {
    if shape.filled { ctx.draw_filled_rectangle(shape.top_left, shape.bottom_right, shape.style); }
    else { ctx.draw_rectangle(shape.top_left, shape.bottom_right, shape.style); }
}
fn draw(ctx: CanvasContext&, shape: CanvasCircle) { ctx.draw_circle(shape.center, shape.radius, shape.style); }
fn draw(ctx: CanvasContext&, shape: CanvasPoints) { ctx.draw_points(shape.points, shape.style); }

fn render_canvas<F>(buf: Buffer&, target: Rect, c: Canvas) {
    var area = target.intersection(buf.area);
    area = render_container(buf, area, c);
    if area.is_empty() { return; }
    buf.set_style(area, c.style.on(c.style.bg));
    if !is_finite(c.x_bounds[0]) || !is_finite(c.x_bounds[1]) ||
        !is_finite(c.y_bounds[0]) || !is_finite(c.y_bounds[1]) ||
        c.x_bounds[0] >= c.x_bounds[1] || c.y_bounds[0] >= c.y_bounds[1] { return; }
    var ctx = CanvasContext { buffer: buf, area: area, x_bounds: c.x_bounds, y_bounds: c.y_bounds, marker: c.marker, .. };
    F(ctx);
    for label in ctx.labels {
        buf.set_stringn(label.x, label.y, ctx.label_bytes[label.start..label.end], area.right() - label.x, label.style);
    }
}

fn render_canvas_widget<F>(frame: Frame&, c: Canvas) {
    render_canvas(frame.buffer, frame.buffer.area, c) { ctx => F(ctx); };
}
fn render_canvas_widget<F>(frame: Frame&, c: Canvas, area: Rect) {
    render_canvas(frame.buffer, area, c) { ctx => F(ctx); };
}

enum MapResolution { Low, High }
struct CanvasMap {
    resolution: MapResolution = MapResolution.Low,
    style:      Style         = Style { .. },
}
fn draw(ctx: CanvasContext&, shape: CanvasMap) {
    if shape.resolution == MapResolution.High {
        ctx.draw_points(WORLD_HIGH_RESOLUTION, shape.style);
    } else {
        ctx.draw_points(WORLD_LOW_RESOLUTION, shape.style);
    }
}

struct CanvasFilledLine { from: DataPoint, to: DataPoint, baseline: f64, style: Style = Style { .. } }
fn draw(ctx: CanvasContext&, shape: CanvasFilledLine) {
    ctx.draw_filled_line(shape.from, shape.to, shape.baseline, shape.style);
}
struct CanvasArea { vertices: const DataPoint[:], fill: bool = false, style: Style = Style { .. } }

// Sutherland-Hodgman clipping closes edges at the canvas boundary before rasterization.
fn clip_polygon_edge(points: const DataPoint[:], vertical: bool, lower: bool, bound: f64) -> DataPoint[>..] {
    var result: DataPoint[>..] = [];
    if points.len == 0 { return result; }
    var prev = points[points.len - 1];
    for p in points {
        let a = if vertical { prev.x } else { prev.y };
        let b = if vertical { p.x } else { p.y };
        let inside_a = if lower { a >= bound } else { a <= bound };
        let inside_b = if lower { b >= bound } else { b <= bound };
        if inside_a != inside_b {
            let t = (bound - a) / (b - a);
            if vertical { result.push(DataPoint { bound, prev.y + t * (p.y - prev.y) }); }
            else { result.push(DataPoint { prev.x + t * (p.x - prev.x), bound }); }
        }
        if inside_b { result.push(p); }
        prev = p;
    }
    result
}
struct CanvasVertex { x: i64, y: i64 }
fn draw(ctx: CanvasContext&, shape: CanvasArea) {
    for p in shape.vertices { if !is_finite(p.x) || !is_finite(p.y) { return; } }
    let left = clip_polygon_edge(shape.vertices, true, true, ctx.x_bounds[0]);
    let right = clip_polygon_edge(left, true, false, ctx.x_bounds[1]);
    let bottom = clip_polygon_edge(right, false, true, ctx.y_bounds[0]);
    let points = clip_polygon_edge(bottom, false, false, ctx.y_bounds[1]);
    if points.len == 0 { return; }
    var vertices: CanvasVertex[>..] = [];
    var low = ctx.area.height * canvas_factor_y(ctx.marker);
    var high = 0;
    for p in points {
        let x, y = ctx.canvas_coordinates(p.x, p.y);
        if x < 0 || y < 0 { return; }
        if y < low { low = y; }
        if y > high { high = y; }
        vertices.push(CanvasVertex { x, y });
    }
    // The polygon has already been clipped and projected for the scanlines.
    var last = vertices[vertices.len - 1];
    for p in vertices {
        ctx.raster_pixels(last.x, last.y, p.x, p.y, -1, shape.style);
        last = p;
    }
    if !shape.fill { return; }
    var crossings: i64[>..] = [];
    for y in low..(high + 1) {
        crossings.clear();
        var prev = vertices[vertices.len - 1];
        for p in vertices {
            // Half-open edges count a shared vertex once.
            if (prev.y <= y && y < p.y) || (p.y <= y && y < prev.y) {
                let x = prev.x + (y - prev.y) * (p.x - prev.x) / (p.y - prev.y);
                var i = crossings.len;
                crossings.push(x);
                while i > 0 && crossings[i - 1] > x {
                    crossings[i] = crossings[i - 1];
                    i--;
                }
                crossings[i] = x;
            }
            prev = p;
        }
        for i in crossings.len / 2 {
            for x in crossings[2 * i]..(crossings[2 * i + 1] + 1) { ctx.draw_canvas_coordinate(x, y, shape.style); }
        }
    }
}
