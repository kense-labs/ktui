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
struct CanvasContext {
    buffer:   Buffer&,
    area:     Rect,
    x_bounds: f64[2],
    y_bounds: f64[2],
    marker:   Marker,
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

fn canvas_factor_x(marker: Marker) -> i64 {
    if marker == Marker.Braille { 2 } else { 1 }
}
fn canvas_factor_y(marker: Marker) -> i64 {
    match marker {
        Braille => 4,
        HalfBlock => 2,
        _ => 1,
    }
}

fn canvas_coordinates(ctx: CanvasContext&, x: f64, y: f64) -> i64, i64 {
    let resolution_x = ctx.area.width as i64 * canvas_factor_x(ctx.marker);
    let resolution_y = ctx.area.height as i64 * canvas_factor_y(ctx.marker);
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
    match ctx.marker {
        Braille => draw_braille(ctx.buffer, x, y, px % 2, py % 4, style),
        HalfBlock => draw_half_block(ctx.buffer, x, y, py % 2, style),
        _ => { ctx.buffer.set_string(x, y, chart_marker(ctx.marker), style); },
    }
}

fn draw_label(ctx: CanvasContext&, x: f64, y: f64, line: Line) {
    let bx = chart_x(x, ctx.x_bounds, ctx.area.width);
    let by = chart_y(y, ctx.y_bounds, ctx.area.height);
    if bx < 0 || by < 0 || bx >= ctx.area.width || by >= ctx.area.height { return; }
    ctx.buffer.set_line(ctx.area.x + bx, ctx.area.y + by, line, ctx.area.width - bx);
}

fn draw_point(ctx: CanvasContext&, x: f64, y: f64, style: Style) {
    let px, py = ctx.canvas_coordinates(x, y);
    ctx.draw_canvas_coordinate(px, py, style);
}

fn draw_line(ctx: CanvasContext&, from: DataPoint, to: DataPoint, style: Style) {
    let cx0, cy0, cx1, cy1, ok = clip_segment(from.x, from.y, to.x, to.y, ctx.x_bounds, ctx.y_bounds);
    if !ok { return; }
    let x0, y0 = ctx.canvas_coordinates(cx0, cy0);
    let x1, y1 = ctx.canvas_coordinates(cx1, cy1);
    if x0 < 0 || y0 < 0 || x1 < 0 || y1 < 0 { return; }
    var x = x0;
    var y = y0;
    let dx = if x1 > x0 { x1 - x0 } else { x0 - x1 };
    let sx = if x0 < x1 { 1 } else { -1 };
    let dy_size = if y1 > y0 { y1 - y0 } else { y0 - y1 };
    let dy = -dy_size;
    let sy = if y0 < y1 { 1 } else { -1 };
    var error = dx + dy;
    loop {
        ctx.draw_canvas_coordinate(x, y, style);
        if x == x1 && y == y1 { break; }
        let twice = error * 2;
        if twice >= dy { error += dy; x += sx; }
        if twice <= dx { error += dx; y += sy; }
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
    if points.len < 2 { if points.len == 1 { ctx.draw_point(points[0].x, points[0].y, style); } return; }
    for i in points.len - 1 { ctx.draw_line(points[i], points[i + 1], style); }
}

fn draw_circle(ctx: CanvasContext&, center: DataPoint, radius: f64, style: Style) {
    if !is_finite(radius) || radius < 0.0 || !is_finite(center.x) || !is_finite(center.y) ||
        !is_finite(ctx.x_bounds[0]) || !is_finite(ctx.x_bounds[1]) || !is_finite(ctx.y_bounds[0]) ||
        !is_finite(ctx.y_bounds[1]) || ctx.x_bounds[0] >= ctx.x_bounds[1] || ctx.y_bounds[0] >= ctx.y_bounds[1] { return; }
    if center.x + radius < ctx.x_bounds[0] || center.x - radius > ctx.x_bounds[1] ||
        center.y + radius < ctx.y_bounds[0] || center.y - radius > ctx.y_bounds[1] { return; }
    let resolution_x = ctx.area.width as i64 * canvas_factor_x(ctx.marker);
    let resolution_y = ctx.area.height as i64 * canvas_factor_y(ctx.marker);
    if resolution_x <= 0 || resolution_y <= 0 { return; }
    let span_x = ctx.x_bounds[1] - ctx.x_bounds[0];
    let span_y = ctx.y_bounds[1] - ctx.y_bounds[0];
    let center_x = if resolution_x == 1 { 0.0 } else { (center.x - ctx.x_bounds[0]) / span_x * (resolution_x - 1) };
    let center_y = if resolution_y == 1 { 0.0 } else { (1.0 - (center.y - ctx.y_bounds[0]) / span_y) * (resolution_y - 1) };
    let radius_x = radius * (resolution_x - 1) / span_x;
    let radius_y = radius * (resolution_y - 1) / span_y;
    let largest = if radius_x > radius_y { radius_x } else { radius_y };
    if !is_finite(largest) || !is_finite(center_x) || !is_finite(center_y) { return; }
    let raw_samples = ceil(TAU * largest * 2.0);
    let samples = if !is_finite(raw_samples) || raw_samples >= 262144.0 {
        262144
    } else if raw_samples <= 16.0 {
        16
    } else {
        raw_samples as! i64
    };
    for i in samples {
        let angle = TAU * i / samples;
        let x = round(center_x + radius_x * cos(angle)) as! i64;
        let y = round(center_y + radius_y * sin(angle)) as! i64;
        ctx.draw_canvas_coordinate(x, y, style);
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
    if c.has_block {
        render_block(buf, area, c.container);
        area = c.container.inner(area);
    }
    if area.is_empty() || !is_finite(c.x_bounds[0]) || !is_finite(c.x_bounds[1]) ||
        !is_finite(c.y_bounds[0]) || !is_finite(c.y_bounds[1]) ||
        c.x_bounds[0] >= c.x_bounds[1] || c.y_bounds[0] >= c.y_bounds[1] { return; }
    buf.set_style(area, c.style);
    var ctx = CanvasContext { buffer: buf, area: area, x_bounds: c.x_bounds, y_bounds: c.y_bounds, marker: c.marker };
    F(ctx);
}

fn render_canvas_widget<F>(frame: Frame&, c: Canvas) {
    render_canvas(frame.buffer, frame.buffer.area, c) { ctx => F(ctx); };
}
fn render_canvas_widget<F>(frame: Frame&, c: Canvas, area: Rect) {
    render_canvas(frame.buffer, area, c) { ctx => F(ctx); };
}

enum ScrollbarOrientation { VerticalRight, VerticalLeft, HorizontalBottom, HorizontalTop }
struct Scrollbar {
    orientation:     ScrollbarOrientation = ScrollbarOrientation.VerticalRight,
    position:        u64                  = 0,
    content_length:  u64                  = 0,
    viewport_length: u64                  = 0,
    style:           Style                = Style { .. },
    thumb_style:     Style                = Style { fg: Color.Gray, .. },
    track_style:     Style                = Style { fg: Color.DarkGray, .. },
    begin_style:     Style                = Style { .. },
    has_begin_style: bool                 = false,
    end_style:       Style                = Style { .. },
    has_end_style:   bool                 = false,
    thumb_symbol:    const u8[:]          = "█",
    track_symbol:    const u8[:]          = "─",
    begin_symbol:    const u8[:]          = "",
    end_symbol:      const u8[:]          = "",
    arrows:          bool                 = true,
}

fn with_scrollbar_symbols(s: Scrollbar, set: const ScrollbarSymbolSet&) -> Scrollbar {
    var out = s;
    out.track_symbol = set.track;
    out.thumb_symbol = set.thumb;
    out.begin_symbol = set.begin;
    out.end_symbol = set.end;
    return out;
}
fn with_scrollbar_styles(s: Scrollbar, thumb_style: Style, track_style: Style) -> Scrollbar {
    var out = s;
    out.thumb_style = thumb_style;
    out.track_style = track_style;
    return out;
}
fn with_scrollbar_arrow_styles(s: Scrollbar, begin_style: Style, end_style: Style) -> Scrollbar {
    var out = s;
    out.begin_style = begin_style;
    out.has_begin_style = true;
    out.end_style = end_style;
    out.has_end_style = true;
    return out;
}

enum ScrollDirection { Forward, Backward }
struct ScrollbarState {
    content_length:          u64,
    position:                u64 = 0,
    viewport_content_length: u64 = 0,
}

fn scrollbar_state(content_length: u64) -> ScrollbarState {
    ScrollbarState { content_length: content_length, .. }
}
fn scrollbar_end(state: const ScrollbarState&) -> u64 {
    if state.content_length == 0 { return 0; }
    if state.viewport_content_length > 0 {
        let visible = if state.viewport_content_length < state.content_length { state.viewport_content_length } else { state.content_length };
        return state.content_length - visible;
    }
    return state.content_length - 1;
}
fn set_scroll_position(state: ScrollbarState&, position: u64) {
    let end = state.scrollbar_end();
    state.position = if position > end { end } else { position };
}
fn with_scroll_position(state: ScrollbarState, position: u64) -> ScrollbarState {
    var out = state;
    out.set_scroll_position(position);
    return out;
}
fn with_scroll_viewport(state: ScrollbarState, viewport_length: u64) -> ScrollbarState {
    var out = state;
    out.viewport_content_length = viewport_length;
    out.set_scroll_position(out.position);
    return out;
}
fn next_scroll(state: ScrollbarState&) {
    let end = state.scrollbar_end();
    if state.position < end { state.position++; } else { state.position = end; }
}
fn previous_scroll(state: ScrollbarState&) { state.set_scroll_position(if state.position > 0 { state.position - 1 } else { 0 }); }
fn first_scroll(state: ScrollbarState&) { state.position = 0; }
fn last_scroll(state: ScrollbarState&) { state.position = state.scrollbar_end(); }
fn is_at_scroll_end(state: const ScrollbarState&) -> bool { state.position >= state.scrollbar_end() }
fn scroll(state: ScrollbarState&, direction: ScrollDirection) {
    if direction == ScrollDirection.Forward { state.next_scroll(); } else { state.previous_scroll(); }
}

fn render_scrollbar_impl(buf: Buffer&, target: Rect, s: Scrollbar, use_viewport_end: bool) {
    let area = target.intersection(buf.area);
    if area.is_empty() || s.content_length == 0 { return; }
    let vertical_scrollbar = s.orientation == ScrollbarOrientation.VerticalRight || s.orientation == ScrollbarOrientation.VerticalLeft;
    var track_area = area;
    if vertical_scrollbar {
        track_area.width = 1;
        track_area.x = if s.orientation == ScrollbarOrientation.VerticalLeft { area.x } else { area.right() - 1 };
    } else {
        track_area.height = 1;
        track_area.y = if s.orientation == ScrollbarOrientation.HorizontalTop { area.y } else { area.bottom() - 1 };
    }
    buf.set_style(track_area, s.style);
    let track_length = if vertical_scrollbar { track_area.height as i64 } else { track_area.width as i64 };
    let arrow_cells = if s.arrows && track_length >= 3 { 1 } else { 0 };
    let usable = track_length - arrow_cells * 2;
    if usable <= 0 { return; }
    var thumb_length = usable;
    if s.content_length > 0 {
        let calculated = (s.viewport_length as f64 / s.content_length * usable) as! i64;
        thumb_length = if calculated < 1 { 1 } else if calculated > usable { usable } else { calculated };
    }
    let travel = usable - thumb_length;
    var thumb_start = 0;
    if s.content_length > 1 && travel > 0 {
        let maximum_position = if use_viewport_end && s.viewport_length > 0 && s.viewport_length < s.content_length {
            s.content_length - s.viewport_length
        } else {
            s.content_length - 1
        };
        let position = if s.position > maximum_position { maximum_position } else { s.position };
        thumb_start = if maximum_position > 0 {
            (position as f64 / maximum_position * travel) as! i64
        } else { 0 };
    }
    for i in track_length {
        let x = if vertical_scrollbar { track_area.x as i64 } else { track_area.x + i };
        let y = if vertical_scrollbar { track_area.y + i } else { track_area.y as i64 };
        if arrow_cells > 0 && i == 0 {
            let symbol = if s.begin_symbol.len > 0 { s.begin_symbol } else { if vertical_scrollbar { "▲" } else { "◀" } };
            let arrow_style = if s.has_begin_style { s.begin_style } else { s.track_style };
            buf.set_string(x, y, symbol, arrow_style);
            continue;
        }
        if arrow_cells > 0 && i == track_length - 1 {
            let symbol = if s.end_symbol.len > 0 { s.end_symbol } else { if vertical_scrollbar { "▼" } else { "▶" } };
            let arrow_style = if s.has_end_style { s.end_style } else { s.track_style };
            buf.set_string(x, y, symbol, arrow_style);
            continue;
        }
        let in_thumb = i >= arrow_cells + thumb_start && i < arrow_cells + thumb_start + thumb_length;
        let track_symbol = if vertical_scrollbar && s.track_symbol == "─" { "│" } else { s.track_symbol };
        let symbol = if in_thumb { s.thumb_symbol } else { track_symbol };
        buf.set_string(x, y, symbol, if in_thumb { s.thumb_style } else { s.track_style });
    }
}

fn render_scrollbar(buf: Buffer&, target: Rect, s: Scrollbar) {
    render_scrollbar_impl(buf, target, s, s.viewport_length > 0 && s.viewport_length < s.content_length);
}

fn render_scrollbar_state(buf: Buffer&, target: Rect, scrollbar: Scrollbar, state: ScrollbarState&) {
    var configured = scrollbar;
    state.set_scroll_position(state.position);
    configured.position = state.position;
    configured.content_length = state.content_length;
    let vertical_scrollbar = configured.orientation == ScrollbarOrientation.VerticalRight ||
        configured.orientation == ScrollbarOrientation.VerticalLeft;
    let clipped = target.intersection(buf.area);
    let use_viewport_end = state.viewport_content_length > 0 && state.viewport_content_length < state.content_length;
    configured.viewport_length = if state.viewport_content_length > 0 {
        state.viewport_content_length
    } else if vertical_scrollbar {
        clipped.height
    } else {
        clipped.width
    };
    render_scrollbar_impl(buf, target, configured, use_viewport_end);
}

fn render_widget(frame: Frame&, s: Scrollbar) { render_scrollbar(frame.buffer, frame.buffer.area, s); }
fn render_widget(frame: Frame&, s: Scrollbar, area: Rect) { render_scrollbar(frame.buffer, area, s); }
fn render_stateful_widget(frame: Frame&, s: Scrollbar, state: ScrollbarState&) {
    render_scrollbar_state(frame.buffer, frame.buffer.area, s, state);
}
fn render_stateful_widget(frame: Frame&, s: Scrollbar, state: ScrollbarState&, area: Rect) {
    render_scrollbar_state(frame.buffer, area, s, state);
}
