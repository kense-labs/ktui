// Interactive plots adapted from ratatui examples. See RATATUI-LICENSE.txt.
import ktui from "..";
import math;
import os;

let APPS = ["canvas", "chart", "demo", "mouse-drawing", "volatility-surface"];
let MARKERS = [ktui::Marker.Dot, ktui::Marker.Braille, ktui::Marker.Block, ktui::Marker.HalfBlock,
    ktui::Marker.Quadrant, ktui::Marker.Sextant, ktui::Marker.Octant, ktui::Marker.Custom { code: 215 }, ktui::Marker.Bar];
struct InkPoint { pos: ktui::Position, ink: ktui::Color }
root struct App {
    demo:     i64, tick: i64       = 0, paused: bool = false, marker: i64 = 0,
    enhanced: bool                 = true, tasks: ktui::ListState = ktui::ListState { .. },
    progress: f64                  = 0.0, spark: u64[300] = [0; 300],
    tab:      i64                  = 0, chart: bool = true, mesh: Surface = Surface { .. },
    x:        f64                  = 0.0, y: f64 = 0.0,
    ink:      ktui::Color          = ktui::Color.Reset,
    mouse:    ktui::Position       = ktui::Position { .. }, has_mouse: bool = false,
    points:   InkPoint[>..]        = [],
    first:    ktui::DataPoint[>..] = [], second: ktui::DataPoint[>..] = [],
    first_x:  f64                  = 0.0, second_x: f64 = 0.0,
    ball_x:   i64                  = 20, ball_y: i64 = 40, vx: i64 = 1, vy: i64 = 1,
}
fn advance(a: App&, sample: i64 = -1) {
    a.tick++;
    if a.demo == 4 { a.mesh.time += 0.05; a.mesh.randomize(); }
    if a.demo == 1 { a.sample_chart(); }
    if a.demo == 2 { a.tick_demo(if sample < 0 { random_sample() } else { sample as u64 }); }
    if a.demo != 0 { return; }
    if a.ball_x < 20 || a.ball_x > 200 { a.vx = -a.vx; }
    if a.ball_y < 20 || a.ball_y > 100 { a.vy = -a.vy; }
    a.ball_x += a.vx;
    a.ball_y += a.vy;
}

fn move_pen(a: App&, kind: ktui::MouseEventKind, x: i64, y: i64) {
    let pos = ktui::Position { x as u16, y as u16 };
    a.mouse = pos;
    a.has_mouse = true;
    if a.demo == 0 {
        if kind == ktui::MouseEventKind.Drag { a.points.push(InkPoint { pos, ktui::Color.White }); }
        return;
    }
    if kind == ktui::MouseEventKind.Down { a.points.push(InkPoint { pos, a.ink }); }
    if kind != ktui::MouseEventKind.Drag || a.points.len == 0 { return; }
    let from = a.points[a.points.len - 1].pos;
    let sx = if x >= from.x { 1 } else { -1 };
    let sy = if y >= from.y { 1 } else { -1 };
    let dx = sx * (x - from.x);
    let dy = sy * (y - from.y);
    let steps = if dx > dy { dx } else { dy };
    // Bresenham in the dominant axis. A new color also repaints the join.
    for i in (steps + 1) {
        let px = from.x + (if steps == 0 { 0 } else { i * dx / steps }) * sx;
        let py = from.y + (if steps == 0 { 0 } else { i * dy / steps }) * sy;
        a.points.push(InkPoint { ktui::Position { px as u16, py as u16 }, a.ink });
    }
}

fn mouse_view(frame: ktui::Frame&, a: const App&) {
    let area = frame.area();
    if area.is_empty() { return; }
    for point in a.points {
        let p = area.clamp_position(point.pos);
        frame.buffer.set_string(p.x, p.y, "█", ktui::styled(point.ink));
    }
    if a.has_mouse {
        let p = area.clamp_position(a.mouse);
        frame.buffer.set_string(p.x, p.y, "╳", ktui::bg(ktui::style(), a.ink));
    }
    let title = ktui::raw_line("Mouse Example ('Esc' to quit. Click / drag to draw. 'Space' to change color)");
    frame.render_widget(title.aligned_line(ktui::Alignment.Center), area);
}

fn canvas_panel(title: const u8[:], marker: ktui::Marker, left: f64, right: f64, bottom: f64, top: f64) -> ktui::Canvas {
    return ktui::canvas(left, right, bottom, top).with_canvas_marker(marker)
        .with_canvas_block(ktui::bordered().with_title(ktui::raw_line(title)));
}

fn canvas_view(frame: ktui::Frame&, a: const App&) {
    let title = [ktui::styled_span("Canvas Example", ktui::style().bold())];
    let header = [ktui::spanned_line(title),
        ktui::raw_line("<q> Quit | <enter> Change Marker | <hjkl> Move")];
    let rows = ktui::split_vertical(frame.area(), [ktui::length(2), ktui::fill(), ktui::fill()]);
    frame.render_widget(ktui::text_from_lines(header).aligned_text(ktui::Alignment.Center), rows[0]);
    let upper = ktui::split_horizontal(rows[1], [ktui::fill(), ktui::fill()]);
    let lower = ktui::split_horizontal(rows[2], [ktui::fill(), ktui::fill()]);
    let marker = MARKERS[a.marker];
    frame.render_canvas_widget(canvas_panel("World", marker, -180.0, 180.0, -90.0, 90.0), lower[0]) { ctx =>
        ctx.draw(ktui::CanvasMap { resolution: ktui::MapResolution.High, style: ktui::styled(ktui::Color.Green) });
        ctx.draw_label(a.x, -a.y, ktui::styled_line("You are here", ktui::styled(ktui::Color.Yellow)));
    }
    let draw = upper[0];
    frame.render_canvas_widget(canvas_panel("Draw here", marker, 0.0, draw.width, 0.0, draw.height), draw) { ctx =>
        for point in a.points {
            ctx.draw_point(point.pos.x as f64 - draw.x, draw.bottom() as f64 - point.pos.y, ktui::styled(point.ink));
        }
    }
    frame.render_canvas_widget(canvas_panel("Pong", marker, 10.0, 210.0, 10.0, 110.0), upper[1]) { ctx =>
        ctx.draw_circle(ktui::DataPoint { a.ball_x, a.ball_y }, 10.0, ktui::styled(ktui::Color.Yellow));
    }
    let boxes = lower[1];
    frame.render_canvas_widget(canvas_panel("Rects", marker, 0.0, boxes.width, 0.0, boxes.height * 2.0 - 4.0), boxes) { ctx =>
        for i in 12 {
            let left = (i * i + 3 * i) / 2.0 + 2.0;
            for bottom in [2, 21] {
                ctx.draw_rectangle(ktui::DataPoint { left, bottom + i }, ktui::DataPoint { left + i, bottom },
                    ktui::styled(if bottom == 2 { ktui::Color.Red } else { ktui::Color.Blue }));
            }
        }
        let digits = "0123456789";
        for i in 100 {
            let n = i % 10;
            if n == 0 { continue; }
            let label = ktui::raw_line(digits[n..n + 1]);
            ctx.draw_label(i + 1, 0.0, label);
            if i % 2 == 0 { ctx.draw_label(0.0, i, label); }
        }
    }
}

fn handle(a: App&, k: ktui::KeyCode, mods: u8 = 0) {
    if a.demo == 3 {
        if k.is_char(' ') {
            var rgb: u8[3] = [0; 3];
            if random_bytes(rgb) { a.ink = ktui::Color.Rgb { rgb[0], rgb[1], rgb[2] }; }
        }
        return;
    }
    if a.demo == 2 {
        let prev = k == ktui::KeyCode.Up || k.is_char('k');
        if prev || k == ktui::KeyCode.Down || k.is_char('j') {
            let current = a.tasks.selected;
            a.tasks.selected = if current < 0 { 0 } else if prev { (current + 23) % 24 } else { (current + 1) % 24 };
            return;
        }
    }
    if a.demo == 4 { camera(a, k, mods); return; }
    let step = 1.0;
    if k == ktui::KeyCode.Left || k.is_char('h') {
        if a.demo == 2 { a.tab = (a.tab + 2) % 3; } else { a.x -= step; }
    } else if k == ktui::KeyCode.Right || k.is_char('l') {
        if a.demo == 2 { a.tab = (a.tab + 1) % 3; } else { a.x += step; }
    } else if k == ktui::KeyCode.Up || k.is_char('k') { a.y -= step; }
    else if k == ktui::KeyCode.Down || k.is_char('j') { a.y += step; }
    else if k == ktui::KeyCode.Enter { a.marker = (a.marker + 1) % MARKERS.len; }
    else if k.is_char(' ') { a.paused = !a.paused; }
    else if k.is_char('t') { a.chart = !a.chart; }
    else if k.is_char('r') && (mods & ktui::CONTROL) != 0 { a.tick = 0; }
}
fn magnitude(v: f64) -> f64 { if v < 0.0 { -v } else { v } }
// Sample the same colorgrad 0.9 ramps as the upstream 25×20 mesh. Only
// 20 row colors (0.3+0.7*i/20), 13 column colors (0.3+0.7*j/12) and
// the peak color (0.9) are needed, independent of time and camera position.
let RAMP_NAMES = ["plasma", "phosphor", "fear", "calm", "inferno", "viridis"];
let SWATCHES = [
    // plasma
    [0x8f10a1, 0x9b189c, 0xa72195, 0xb12b8e, 0xbb3586, 0xc43f7e, 0xcd4976, 0xd5546e, 0xdc5e66, 0xe3695e,
     0xe97457, 0xee7f4f, 0xf38a47, 0xf79640, 0xfaa339, 0xfbb032, 0xfbbe2c, 0xfacc28, 0xf8da25, 0xf4ea22,
     0x8f10a1, 0xa31e98, 0xb52f8c, 0xc43f7e, 0xd25071, 0xde6264, 0xe97457,
     0xf1864a, 0xf89b3d, 0xfbb032, 0xfbc729, 0xf7df24, 0xf0f921, 0xface27],
    // phosphor
    [0x0b6913, 0x0d7015, 0x0e7817, 0x0f7f1a, 0x11871c, 0x128e1e, 0x139620, 0x159d22, 0x16a525, 0x17ac27,
     0x19b429, 0x1abb2b, 0x1bc32d, 0x1dca30, 0x1ed232, 0x1fd934, 0x21e136, 0x22e838, 0x23f03b, 0x25f73d,
     0x0b6913, 0x0e7517, 0x10821a, 0x128e1e, 0x149b22, 0x16a725, 0x19b429,
     0x1bc02d, 0x1dcd30, 0x1fd934, 0x22e638, 0x24f23b, 0x26ff3f, 0x22ea39],
    // fear
    [0xa51700, 0xaa1900, 0xae1c00, 0xb31f00, 0xb72100, 0xbc2400, 0xc02700, 0xc52900, 0xc92c00, 0xce2f00,
     0xd23100, 0xd73400, 0xdb3700, 0xe03900, 0xe43c00, 0xe93f00, 0xed4100, 0xf24400, 0xf64700, 0xfb4900,
     0xa51700, 0xad1b00, 0xb42000, 0xbc2400, 0xc32900, 0xcb2d00, 0xd23100,
     0xda3600, 0xe13a00, 0xe93f00, 0xf04300, 0xf84800, 0xff4c00, 0xf24400],
    // calm
    [0x4272a5, 0x4477aa, 0x467bae, 0x4880b3, 0x4984b7, 0x4b89bc, 0x4d8dc0, 0x4f92c5, 0x5196c9, 0x529bce,
     0x549fd2, 0x56a4d7, 0x58a8db, 0x5aade0, 0x5bb1e4, 0x5db6e9, 0x5fbaed, 0x61bff2, 0x62c3f6, 0x64c8fb,
     0x4272a5, 0x457aad, 0x4881b4, 0x4b89bc, 0x4e90c3, 0x5198cb, 0x549fd2,
     0x57a7da, 0x5aaee1, 0x5db6e9, 0x60bdf0, 0x63c5f8, 0x66ccff, 0x61bff2],
    // inferno
    [0x6b176c, 0x791c6b, 0x872268, 0x952764, 0xa32d5f, 0xb13358, 0xbe3a51, 0xca4348, 0xd54d3f, 0xdf5835,
     0xe7642a, 0xee7220, 0xf48118, 0xf79113, 0xf9a115, 0xf9b11e, 0xf9c22f, 0xf8d247, 0xf8e263, 0xfaf183,
     0x6b176c, 0x822069, 0x9a2963, 0xb13358, 0xc6404b, 0xd9503b, 0xe7642a,
     0xf27c1b, 0xf89613, 0xf9b11e, 0xf8cd3e, 0xf9e76d, 0xfcffa4, 0xf8d54a],
    // viridis
    [0x39558b, 0x365e8c, 0x32668d, 0x2f6e8e, 0x2b758e, 0x297d8e, 0x26858e, 0x248c8d, 0x25958a, 0x2a9e85,
     0x36a97d, 0x46b472, 0x59c065, 0x6fca58, 0x84d14b, 0x98d73f, 0xaddb35, 0xc1df2e, 0xd6e22a, 0xeae527,
     0x39558b, 0x33638d, 0x2e708e, 0x297d8e, 0x258a8d, 0x269888, 0x36a97d,
     0x53bc6a, 0x76cd54, 0x98d73f, 0xbbde30, 0xdce328, 0xfee825, 0xc4df2d],
];

struct Surface {
    tilt:    f64      = 0.6, azimuth: f64 = 0.3, zoom: f64 = 1.0,
    palette: i64      = 0, fps: i64 = 0, time: f64 = 0.0,
    base:    f64[500] = [0.0; 500],
    values:  f64[500] = [0.0; 500],
    low:     f64      = 0.0, high: f64 = 0.0,
}

fn clamp_value(x: f64, low: f64, high: f64) -> f64 {
    if x < low { low } else if x > high { high } else { x }
}

fn initialize(s: Surface&) {
    for row in 20 {
        let expiry = 0.02 + row * 0.1;
        let term = 20.0 + 5.0 * (1.0 - exp(-expiry * 2.0));
        let root_expiry = sqrt(expiry);
        for col in 25 {
            let strike = 0.7 + col * 0.025;
            let m = log(strike);
            let skew = -0.3 * m * 100.0 / root_expiry;
            let smile = 5.0 * (m * m) / root_expiry;
            let wing = if strike >= 0.95 && strike <= 1.05 { 0.0 } else { (magnitude(strike - 1.0) - 0.05) * 20.0 };
            s.base[25 * row + col] = term + skew + smile + wing;
        }
    }
}

// Noise is supplied separately so redraws while paused retain the same surface.
fn regenerate(s: Surface&, noise: const f64[:]) {
    s.low = 80.0;
    s.high = 5.0;
    let shock = sin(s.time * 0.3) * 1.5;
    var clusters: f64[25] = [0.0; 25];
    for col in 25 { clusters[col] = magnitude(sin(s.time * 2.0 + (0.7 + col * 0.025) * 10.0)) * 1.5; }
    for row in 20 {
        let wave = sin(s.time * 0.5 + row * 0.1) * 20.0;
        for col in 25 {
            let n = 25 * row + col;
            let value = clamp_value(s.base[n] + wave + shock + clusters[col] + noise[n], 5.0, 80.0);
            s.values[n] = value;
            if value < s.low { s.low = value; }
            if value > s.high { s.high = value; }
        }
    }
}

fn randomize(s: Surface&) {
    var bytes: u8[4000] = [0; 4000];
    var noise: f64[500] = [0.0; 500];
    if random_bytes(bytes) {
        for i in 500 {
            var bits: u64 = 0;
            for j in 8 { bits = (bits << 8) | bytes[8 * i + j]; }
            noise[i] = ((bits >> 11) / 9007199254740992.0 - 0.5) * 0.5;
        }
    }
    s.regenerate(noise);
}

fn camera(a: App&, k: ktui::KeyCode, mods: u8) {
    if k.is_char(' ') { a.paused = !a.paused; }
    else if k.is_char('r') && (mods & ktui::CONTROL) != 0 {
        a.mesh.time = 0.0;
        a.mesh.randomize();
    } else if k == ktui::KeyCode.Left || k.is_char('h') { a.mesh.azimuth += 0.1; }
    else if k == ktui::KeyCode.Right || k.is_char('l') { a.mesh.azimuth -= 0.1; }
    else if k == ktui::KeyCode.Up || k.is_char('k') { a.mesh.tilt += 0.1; }
    else if k == ktui::KeyCode.Down || k.is_char('j') { a.mesh.tilt -= 0.1; }
    else if k.is_char('p') { a.mesh.palette = (a.mesh.palette + 1) % RAMP_NAMES.len; }
    else if k.is_char('z') { a.mesh.zoom *= 1.1; }
    else if k.is_char('x') { a.mesh.zoom *= 0.9; }
    a.mesh.zoom = clamp_value(a.mesh.zoom, 0.3, 3.0);
    a.mesh.tilt = clamp_value(a.mesh.tilt, -PI / 2.0, PI / 2.0);
    if a.mesh.azimuth > 2.0 * PI { a.mesh.azimuth -= 2.0 * PI; }
    if a.mesh.azimuth < 0.0 { a.mesh.azimuth += 2.0 * PI; }
}

fn surface(ctx: ktui::CanvasContext&, s: const Surface&) {
    let sx = sin(s.tilt);
    let cx = cos(s.tilt);
    let sz = sin(s.azimuth);
    let cz = cos(s.azimuth);
    let span = s.high - s.low;
    if span <= 0.0 { return; }
    // Reuse projected points in both grid directions and the peak pass.
    var points: ktui::DataPoint[500] = [ktui::DataPoint { 0.0, 0.0 }; 500];
    for row in 20 {
        let y = (row / 19.0 - 0.5) * 3.0;
        for col in 25 {
            let n = row * 25 + col;
            let x = (col / 24.0 - 0.5) * 3.0;
            let z = ((s.values[n] - s.low) / span - 0.5) * 2.0;
            let horizontal = x * cz - y * sz;
            let depth = x * sz + y * cz;
            let vertical = depth * cx - z * sx;
            let perspective = 4.0 / (4.0 + (depth * sx + z * cx));
            points[n] = ktui::DataPoint { horizontal * perspective * s.zoom, vertical * perspective * s.zoom };
        }
        let color = ktui::color_from_u32(SWATCHES[s.palette][row] as u32);
        ctx.draw_polyline(points[row * 25..row * 25 + 25], ktui::styled(color));
    }
    for i in 13 {
        let style = ktui::styled(ktui::color_from_u32(SWATCHES[s.palette][20 + i] as u32));
        for j in 19 {
            let n = j * 25 + 2 * i;
            ctx.draw_line(points[n], points[n + 25], style);
        }
    }
    let peak = ktui::styled(ktui::color_from_u32(SWATCHES[s.palette][33] as u32));
    for j in 10 {
        for i in 13 {
            let n = j * 50 + 2 * i;
            if (s.values[n] - s.low) / span > 0.7 { ctx.draw_point(points[n].x, points[n].y, peak); }
        }
    }
}

fn surface_view(frame: ktui::Frame&, a: const App&) {
    let parts = ktui::split_vertical(frame.area(), [ktui::length(1), ktui::constraint_min(0), ktui::length(1)]);
    let slate = ktui::TAILWIND_SLATE;
    var title: u8[..128] = "";
    format(title, "volatility-surface - Status: ", if a.paused { "Paused" } else { "Live" },
        ", Palette: ", RAMP_NAMES[a.mesh.palette], ", FPS: ", a.mesh.fps);
    frame.render_widget(ktui::paragraph_from_text(ktui::raw_text(title).aligned_text(ktui::Alignment.Center))
        .with_paragraph_style(ktui::styled(slate.c800).on(slate.c100)), parts[0]);
    frame.render_canvas_widget(ktui::canvas(-2.0, 2.0, -1.5, 1.5).with_canvas_marker(ktui::Marker.Braille), parts[1]) { ctx =>
        surface(ctx, a.mesh);
    }
    let cyan = ktui::styled(ktui::Color.Cyan);
    let controls = [
        ktui::styled_span("↑↓←→/hjkl", cyan), ktui::span(" Rotate | "),
        ktui::styled_span("zx", cyan), ktui::span(" Zoom | "),
        ktui::styled_span("p", cyan), ktui::span(" Palette | "),
        ktui::styled_span("space", cyan), ktui::span(" Pause | "),
        ktui::styled_span("ctrl-r", cyan), ktui::span(" Reset | "),
        ktui::styled_span("q", cyan), ktui::span(" Quit")];
    let footer = [ktui::spanned_line(controls)];
    frame.render_widget(ktui::paragraph_from_text(ktui::text_from_lines(footer).aligned_text(ktui::Alignment.Center))
        .with_paragraph_style(ktui::styled(slate.c400).on(slate.c950)), parts[2]);
}

let BAR_SAMPLES = [
    ktui::DataPoint { 0.0, 0.4 },
    ktui::DataPoint { 10.0, 2.9 },
    ktui::DataPoint { 20.0, 13.5 },
    ktui::DataPoint { 30.0, 41.1 },
    ktui::DataPoint { 40.0, 80.1 },
    ktui::DataPoint { 50.0, 100.0 },
    ktui::DataPoint { 60.0, 80.1 },
    ktui::DataPoint { 70.0, 41.1 },
    ktui::DataPoint { 80.0, 13.5 },
    ktui::DataPoint { 90.0, 2.9 },
    ktui::DataPoint { 100.0, 0.4 },
];
let HEAVY_PAYLOAD_DATA = [
    ktui::DataPoint { 1965.0, 8200.0 },
    ktui::DataPoint { 1967.0, 5400.0 },
    ktui::DataPoint { 1981.0, 65400.0 },
    ktui::DataPoint { 1989.0, 30800.0 },
    ktui::DataPoint { 1997.0, 10200.0 },
    ktui::DataPoint { 2004.0, 11600.0 },
    ktui::DataPoint { 2014.0, 4500.0 },
    ktui::DataPoint { 2016.0, 7900.0 },
    ktui::DataPoint { 2018.0, 1500.0 },
];
let MEDIUM_PAYLOAD_DATA = [
    ktui::DataPoint { 1963.0, 29500.0 },
    ktui::DataPoint { 1964.0, 30600.0 },
    ktui::DataPoint { 1965.0, 177900.0 },
    ktui::DataPoint { 1965.0, 21000.0 },
    ktui::DataPoint { 1966.0, 17900.0 },
    ktui::DataPoint { 1966.0, 8400.0 },
    ktui::DataPoint { 1975.0, 17500.0 },
    ktui::DataPoint { 1982.0, 8300.0 },
    ktui::DataPoint { 1985.0, 5100.0 },
    ktui::DataPoint { 1988.0, 18300.0 },
    ktui::DataPoint { 1990.0, 38800.0 },
    ktui::DataPoint { 1990.0, 9900.0 },
    ktui::DataPoint { 1991.0, 18700.0 },
    ktui::DataPoint { 1992.0, 9100.0 },
    ktui::DataPoint { 1994.0, 10500.0 },
    ktui::DataPoint { 1994.0, 8500.0 },
    ktui::DataPoint { 1994.0, 8700.0 },
    ktui::DataPoint { 1997.0, 6200.0 },
    ktui::DataPoint { 1999.0, 18000.0 },
    ktui::DataPoint { 1999.0, 7600.0 },
    ktui::DataPoint { 1999.0, 8900.0 },
    ktui::DataPoint { 1999.0, 9600.0 },
    ktui::DataPoint { 2000.0, 16000.0 },
    ktui::DataPoint { 2001.0, 10000.0 },
    ktui::DataPoint { 2002.0, 10400.0 },
    ktui::DataPoint { 2002.0, 8100.0 },
    ktui::DataPoint { 2010.0, 2600.0 },
    ktui::DataPoint { 2013.0, 13600.0 },
    ktui::DataPoint { 2017.0, 8000.0 },
];
let SMALL_PAYLOAD_DATA = [
    ktui::DataPoint { 1961.0, 118500.0 },
    ktui::DataPoint { 1962.0, 14900.0 },
    ktui::DataPoint { 1975.0, 21400.0 },
    ktui::DataPoint { 1980.0, 32800.0 },
    ktui::DataPoint { 1988.0, 31100.0 },
    ktui::DataPoint { 1990.0, 41100.0 },
    ktui::DataPoint { 1993.0, 23600.0 },
    ktui::DataPoint { 1994.0, 20600.0 },
    ktui::DataPoint { 1994.0, 34600.0 },
    ktui::DataPoint { 1996.0, 50600.0 },
    ktui::DataPoint { 1997.0, 19200.0 },
    ktui::DataPoint { 1997.0, 45800.0 },
    ktui::DataPoint { 1998.0, 19100.0 },
    ktui::DataPoint { 2000.0, 73100.0 },
    ktui::DataPoint { 2003.0, 11200.0 },
    ktui::DataPoint { 2008.0, 12600.0 },
    ktui::DataPoint { 2010.0, 30500.0 },
    ktui::DataPoint { 2012.0, 20000.0 },
    ktui::DataPoint { 2013.0, 10600.0 },
    ktui::DataPoint { 2013.0, 34500.0 },
    ktui::DataPoint { 2015.0, 10600.0 },
    ktui::DataPoint { 2018.0, 23100.0 },
    ktui::DataPoint { 2019.0, 17300.0 },
];

fn next_samples(data: ktui::DataPoint[>..]&, next: f64&, step: f64, period: f64, scale: f64, shift: i64, count: i64 = 200) {
    if data.len > 0 {
        for i in (count - shift) { data[i] = data[i + shift]; }
        data.resize(count - shift, ktui::DataPoint { 0.0, 0.0 });
    }
    while data.len < count {
        data.push(ktui::DataPoint { next, sin(next / period) * scale });
        next += step;
    }
}

fn sample_chart(a: App&) {
    next_samples(a.first, a.first_x, 0.2, 3.0, 18.0, 5, if a.demo == 2 { 100 } else { 200 });
    next_samples(a.second, a.second_x, 0.1, 2.0, 10.0, 10);
}

fn chart_panel(title: const u8[:]) -> ktui::Block {
    return ktui::bordered().with_title(ktui::styled_line(title, ktui::styled(ktui::Color.Cyan).bold())
        .aligned_line(ktui::Alignment.Center));
}

fn chart_axis(low: f64, high: f64, title: const u8[:], labels: const ktui::Line[:]) -> ktui::Axis {
    let axis = ktui::axis(low, high).with_axis_style(ktui::styled(ktui::Color.Gray)).with_axis_labels(labels);
    if title.len == 0 { return axis; }
    return axis.with_axis_title(ktui::raw_line(title));
}

fn chart_view(frame: ktui::Frame&, a: const App&) {
    let rows = ktui::split_vertical(frame.area(), [ktui::fill(), ktui::fill()]);
    let upper = ktui::split_horizontal(rows[0], [ktui::fill(), ktui::length(29)]);
    let lower = ktui::split_horizontal(rows[1], [ktui::fill(), ktui::fill()]);
    let bold = ktui::style().bold();
    let half = ktui::ratio(1, 2);
    let yellow = ktui::styled(ktui::Color.Yellow);
    let cyan = ktui::styled(ktui::Color.Cyan);
    signal_plot(frame, upper[0], a);
    let bars = [ktui::bar_dataset(BAR_SAMPLES, ktui::styled(ktui::Color.Blue)).with_marker(ktui::Marker.HalfBlock)];
    let counts0 = [ktui::styled_span("0", bold)];
    let counts1 = [ktui::styled_span("100.0", bold)];
    let counts = [ktui::spanned_line(counts0), ktui::raw_line("50"), ktui::spanned_line(counts1)];
    let axis = chart_axis(0.0, 100.0, "", counts);
    frame.render_widget(ktui::chart(bars).with_chart_block(chart_panel("Bar chart")).with_axes(axis, axis)
        .with_hidden_legend_constraints(half, half), upper[1]);

    let ends = [ktui::DataPoint { 1.0, 1.0 }, ktui::DataPoint { 4.0, 4.0 }];
    let legend = [ktui::styled_span("Line from only 2 points", ktui::style().italic())];
    let name = ktui::spanned_line(legend);
    let lines = [ktui::line_dataset(ends, yellow).with_marker(ktui::Marker.Braille).named_dataset(name)];
    let ticks0 = [ktui::styled_span("0", bold)];
    let ticks1 = [ktui::styled_span("5.0", bold)];
    let ticks = [ktui::spanned_line(ticks0), ktui::raw_line("2.5"), ktui::spanned_line(ticks1)];
    frame.render_widget(ktui::chart(lines).with_chart_block(chart_panel("Line chart"))
        .with_axes(chart_axis(0.0, 5.0, "X Axis", ticks), chart_axis(0.0, 5.0, "Y Axis", ticks))
        .with_legend_position(ktui::LegendPosition.TopLeft).with_hidden_legend_constraints(half, half), lower[0]);

    let mid = [ktui::styled_span("Medium", ktui::style().underlined())];
    let medium = ktui::spanned_line(mid);
    let points = [ktui::scatter_dataset(HEAVY_PAYLOAD_DATA, yellow).with_marker(ktui::Marker.Dot).named_dataset("Heavy"),
        ktui::scatter_dataset(MEDIUM_PAYLOAD_DATA, ktui::styled(ktui::Color.Magenta))
            .with_marker(ktui::Marker.Custom { code: 215 }).named_dataset(medium),
        ktui::scatter_dataset(SMALL_PAYLOAD_DATA, cyan).with_marker(ktui::Marker.Custom { code: 43 }).named_dataset("Small")];
    let years = [ktui::raw_line("1960"), ktui::raw_line("1990"), ktui::raw_line("2020")];
    let cost = [ktui::raw_line("0"), ktui::raw_line("37 500"), ktui::raw_line("75 000")];
    frame.render_widget(ktui::chart(points).with_chart_block(chart_panel("Scatter chart"))
        .with_axes(chart_axis(1960.0, 2020.0, "Year", years), chart_axis(0.0, 75000.0, "Cost", cost))
        .with_hidden_legend_constraints(half, half), lower[1]);
    if a.paused { frame.render_widget("Paused", frame.area()); }
}

fn signal_plot(frame: ktui::Frame&, area: ktui::Rect, a: const App&) {
    let bold = ktui::style().bold();
    let cyan = ktui::styled(ktui::Color.Cyan);
    let yellow = ktui::styled(ktui::Color.Yellow);
    var times: u8[..32][3] = [""; 3];
    for i in 3 { format(times[i], a.tick + 10 * i); }
    let xs0 = [ktui::styled_span(times[0], bold)];
    let xs1 = [ktui::styled_span(times[2], bold)];
    let xs = [ktui::spanned_line(xs0), ktui::raw_line(times[1]), ktui::spanned_line(xs1)];
    let ys0 = [ktui::styled_span("-20", bold)];
    let ys1 = [ktui::styled_span("20", bold)];
    let ys = [ktui::spanned_line(ys0), ktui::raw_line("0"), ktui::spanned_line(ys1)];
    let signals = [ktui::scatter_dataset(a.first, cyan).with_marker(ktui::Marker.Dot).named_dataset("data2"),
        ktui::scatter_dataset(a.second, yellow).with_marker(if a.demo == 2 && !a.enhanced { ktui::Marker.Dot } else { ktui::Marker.Braille }).named_dataset("data3")];
    var panel = ktui::bordered();
    if a.demo == 2 { panel = panel.with_title(ktui::styled_line("Chart", cyan.bold())); }
    frame.render_widget(ktui::chart(signals).with_chart_block(panel)
        .with_axes(chart_axis(a.tick, a.tick + 20, "X Axis", xs), chart_axis(-20.0, 20.0, "Y Axis", ys)), area);
}

let BASIC_BARS = [" ", " ", "▄", "▄", "▄", "▄", "▄", "█", "█"];
let BARS: u64[24] = [9, 12, 5, 8, 2, 4, 5, 9, 14, 15, 1, 0, 4, 6, 4, 6, 4, 7, 13, 8, 11, 9, 3, 5];
let LEVELS = ["INFO     ", "CRITICAL ", "ERROR    ", "WARNING  "];
let LEVEL_COLORS = [ktui::Color.Blue, ktui::Color.Red, ktui::Color.Magenta, ktui::Color.Yellow];
let SEVERITY = [0, 0, 1, 2, 0, 0, 3, 0, 0, 0, 1, 0, 0, 0, 0, 0, 2, 2, 0, 0, 3, 0, 0, 3, 0, 0];

fn random_sample() -> u64 {
    var byte: u8[1] = [0];
    while random_bytes(byte) {
        if byte[0] < 200 { return byte[0] % 100; }
    }
    return 0;
}

fn start_demo(a: App&) {
    a.first.clear();
    a.second.clear();
    a.first_x = 0.0;
    a.second_x = 0.0;
    a.sample_chart();
    // Draw a batch at startup. Discard bytes above 199 to keep the
    // distribution uniform across the 100 possible sample values.
    var bytes: u8[384] = [0; 384];
    var n = 0;
    while n < a.spark.len && random_bytes(bytes) {
        for byte in bytes {
            if byte >= 200 { continue; }
            a.spark[n] = byte % 100;
            n++;
            if n == a.spark.len { break; }
        }
    }
}

fn tick_demo(a: App&, sample: u64) {
    a.progress += 0.001;
    if a.progress > 1.0 { a.progress = 0.0; }
    for i in 299 { a.spark[i] = a.spark[i + 1]; }
    a.spark[299] = sample;
    a.sample_chart();
}

fn titled(name: const u8[:]) -> ktui::Block {
    ktui::bordered().with_title(ktui::raw_line(name))
}

fn demo_gauges(frame: ktui::Frame&, area: ktui::Rect, a: const App&) {
    frame.render_widget(titled("Graphs"), area);
    let rows = ktui::vertical([ktui::length(2), ktui::length(3), ktui::length(2)]).with_margin(1).split(area);
    let magenta = ktui::styled(ktui::Color.Magenta);
    var label: u8[>..] = [];
    format_flt(label, a.progress * 100.0, 2);
    label.push('%');
    frame.render_widget(ktui::new_gauge(a.progress).with_label(label).with_unicode(a.enhanced)
        .with_gauge_style(magenta.on(ktui::Color.Black).italic().bold())
        .with_gauge_block(ktui::new_block().with_title(ktui::raw_line("Gauge:"))), rows[0]);
    let symbols = if a.enhanced { ktui::SPARKLINE_BARS } else { BASIC_BARS };
    frame.render_widget(ktui::sparkline(a.spark).with_sparkline_bar_set(symbols)
        .with_sparkline_style(ktui::styled(ktui::Color.Green))
        .with_sparkline_block(ktui::new_block().with_title(ktui::raw_line("Sparkline:"))), rows[1]);
    let line = if a.enhanced { "━" } else { "─" };
    frame.render_widget(ktui::line_gauge(a.progress).with_line_gauge_symbols(line, line)
        .with_line_gauge_styles(magenta, ktui::style())
        .with_line_gauge_block(ktui::new_block().with_title(ktui::raw_line("LineGauge:"))), rows[2]);
}

fn demo_charts(frame: ktui::Frame&, area: ktui::Rect, a: App&) {
    let half = ktui::percentage(50);
    let cols = ktui::split_horizontal(area, [half, half]);
    let left = if a.chart { cols[0] } else { area };
    let rows = ktui::split_vertical(left, [half, half]);
    let lists = ktui::split_horizontal(rows[0], [half, half]);
    var names: u8[..16][24]        = [""; 24];
    var tasks: ktui::ListItem[>..] = [];
    for i in 24 { format(names[i], "Item", i + 1); }
    for i in 24 { tasks.push(ktui::list_item(names[i])); }
    let task_list = ktui::list(tasks).with_list_block(titled("List")).with_highlight("> ", ktui::style().bold());
    frame.render_stateful_widget(task_list, a.tasks, lists[0]);
    var events: u8[..16][26] = [""; 26];
    for i in 26 { format(events[i], "Event", i + 1); }
    var spans: ktui::Span[2][26] = [[ktui::span(""); 2]; 26];
    for i in 26 {
        let j = (i + 26 - a.tick % 26) % 26;
        let level = SEVERITY[j];
        spans[i] = [ktui::styled_span(LEVELS[level], ktui::styled(LEVEL_COLORS[level])), ktui::span(events[j])];
    }
    var lines: ktui::Line[>..] = [];
    for i in 26 { lines.push(ktui::spanned_line(spans[i])); }
    var logs: ktui::ListItem[>..] = [];
    for i in 26 { logs.push(ktui::list_item_from_text(ktui::text_from_lines(lines[i..i + 1]))); }
    frame.render_widget(ktui::list(logs).with_list_block(titled("List")), lists[1]);
    var labels: u8[..8][24] = [""; 24];
    for i in 24 { format(labels[i], "B", i + 1); }
    var bars: ktui::Bar[>..] = [];
    for i in 24 {
        let j = (i + 24 - a.tick % 24) % 24;
        bars.push(ktui::bar(BARS[j], labels[j]));
    }
    var graph = ktui::bar_chart(bars).with_barchart_block(titled("Bar chart"));
    graph.bar_width = 3;
    graph.bar_gap = 2;
    if !a.enhanced { graph.bar_set = BASIC_BARS; }
    graph.label_style = ktui::styled(ktui::Color.Yellow);
    graph.value_style = ktui::styled(ktui::Color.Black).on(ktui::Color.Green).italic();
    graph.bar_style = ktui::styled(ktui::Color.Green);
    frame.render_widget(graph, rows[1]);
    if a.chart { signal_plot(frame, cols[1], a); }
}

fn demo_text(frame: ktui::Frame&, area: ktui::Rect) {
    let rainbow = [ktui::span("For example: "), ktui::styled_span("under", ktui::styled(ktui::Color.Red)),
        ktui::span(" "), ktui::styled_span("the", ktui::styled(ktui::Color.Green)), ktui::span(" "),
        ktui::styled_span("rainbow", ktui::styled(ktui::Color.Blue)), ktui::span(".")];
    let emphasis = [ktui::span("Oh and if you didn't "), ktui::styled_span("notice", ktui::style().italic()),
        ktui::span(" you can "), ktui::styled_span("automatically", ktui::style().bold()), ktui::span(" "),
        ktui::styled_span("wrap", ktui::style().reversed()), ktui::span(" your "),
        ktui::styled_span("text", ktui::style().underlined()), ktui::span(".")];
    let lines = [ktui::raw_line("This is a paragraph with several lines. You can change style your text the way you want"),
        ktui::raw_line(""), ktui::spanned_line(rainbow), ktui::spanned_line(emphasis),
        ktui::raw_line("One more thing is that it should display unicode characters: 10€")];
    let footer = ktui::bordered().with_title(ktui::styled_line("Footer", ktui::styled(ktui::Color.Magenta).bold()));
    frame.render_widget(ktui::paragraph_from_text(ktui::text_from_lines(lines)).with_paragraph_block(footer).with_wrap(true), area);
}

fn demo_world(frame: ktui::Frame&, area: ktui::Rect, enhanced: bool) {
    let cols = ktui::split_horizontal(area, [ktui::percentage(30), ktui::percentage(70)]);
    let names = ["NorthAmerica-1", "Europe-1", "SouthAmerica-1", "Asia-1"];
    let cities = ["New York City", "Paris", "São Paulo", "Singapore"];
    let coords = [ktui::DataPoint { -74.0, 40.71 }, ktui::DataPoint { 2.35, 48.85 },
        ktui::DataPoint { -46.62, -23.54 }, ktui::DataPoint { 103.86, 1.35 }];
    let labels = [ktui::raw_text("Server"), ktui::raw_text("Location"), ktui::raw_text("Status")];
    var header = ktui::text_row(labels);
    header.style = ktui::styled(ktui::Color.Yellow);
    header.bottom_margin = 1;
    var cells: ktui::Text[3][4] = [[ktui::raw_text(""); 3]; 4];
    for i in 4 {
        cells[i] = [ktui::raw_text(names[i]), ktui::raw_text(cities[i]), ktui::raw_text(if i == 1 { "Failure" } else { "Up" })];
    }
    var rows: ktui::Row[>..] = [];
    for i in 4 {
        var row = ktui::text_row(cells[i]);
        row.style = if i == 1 { ktui::styled(ktui::Color.Red).rapid_blink().crossed_out() } else { ktui::styled(ktui::Color.Green) };
        rows.push(row);
    }
    let widths = [ktui::length(15), ktui::length(15), ktui::length(10)];
    frame.render_widget(ktui::table(rows, widths).with_header(header).with_table_block(titled("Servers")), cols[0]);
    let marker = if enhanced { ktui::Marker.Braille } else { ktui::Marker.Dot };
    let map = canvas_panel("World", marker, -180.0, 180.0, -90.0, 90.0);
    frame.render_canvas_widget(map, cols[1]) { ctx =>
        ctx.draw(ktui::CanvasMap { resolution: ktui::MapResolution.High, style: ktui::styled(ktui::Color.White) });
        ctx.layer();
        let yellow = ktui::styled(ktui::Color.Yellow);
        ctx.draw_rectangle(ktui::DataPoint { 0.0, 40.0 }, ktui::DataPoint { 10.0, 30.0 }, yellow);
        ctx.draw_circle(coords[2], 10.0, ktui::styled(ktui::Color.Green));
        for p, i in coords {
            for q in coords[i + 1..] { ctx.draw_line(p, q, yellow); }
        }
        for p, i in coords {
            ctx.draw_label(p.x, p.y, ktui::styled_line("X", ktui::styled(if i == 1 { ktui::Color.Red } else { ktui::Color.Green })));
        }
    }
}

fn demo_colors(frame: ktui::Frame&, area: ktui::Rect) {
    let names = ["Reset: ", "Black: ", "Red: ", "Green: ", "Yellow: ", "Blue: ", "Magenta: ", "Cyan: ", "Gray: ", "DarkGray: ",
        "LightRed: ", "LightGreen: ", "LightYellow: ", "LightBlue: ", "LightMagenta: ", "LightCyan: ", "White: "];
    let colors = [ktui::Color.Reset, ktui::Color.Black, ktui::Color.Red, ktui::Color.Green, ktui::Color.Yellow,
        ktui::Color.Blue, ktui::Color.Magenta, ktui::Color.Cyan, ktui::Color.Gray, ktui::Color.DarkGray, ktui::Color.LightRed,
        ktui::Color.LightGreen, ktui::Color.LightYellow, ktui::Color.LightBlue, ktui::Color.LightMagenta, ktui::Color.LightCyan, ktui::Color.White];
    var pieces: ktui::Span[2][17] = [[ktui::span(""); 2]; 17];
    for color, i in colors {
        pieces[i] = [ktui::styled_span("Foreground", ktui::styled(color)), ktui::styled_span("Background", ktui::style().on(color))];
    }
    var lines: ktui::Line[>..] = [];
    for i in 17 {
        for j in 2 { lines.push(ktui::spanned_line(pieces[i][j..j + 1])); }
    }
    var cells: ktui::Text[3][17] = [[ktui::raw_text(""); 3]; 17];
    for i in 17 {
        cells[i] = [ktui::raw_text(names[i]), ktui::text_from_lines(lines[2 * i..2 * i + 1]), ktui::text_from_lines(lines[2 * i + 1..2 * i + 2])];
    }
    var rows: ktui::Row[>..] = [];
    for i in 17 { rows.push(ktui::text_row(cells[i])); }
    let parts = ktui::split_horizontal(area, [ktui::ratio(1, 2); 2]);
    frame.render_widget(ktui::table(rows, [ktui::ratio(1, 3); 3]).with_table_block(titled("Colors")), parts[0]);
}

fn dashboard(frame: ktui::Frame&, a: App&) {
    let regions = ktui::split_vertical(frame.area(), [ktui::length(3), ktui::constraint_min(0)]);
    let green = ktui::styled(ktui::Color.Green);
    let tabs = [ktui::styled_line("Tab0", green), ktui::styled_line("Tab1", green), ktui::styled_line("Tab2", green)];
    frame.render_widget(ktui::tabs(tabs).with_tabs_block(titled("Crossterm Demo"))
        .with_tabs_highlight_style(ktui::styled(ktui::Color.Yellow)).select_tab(a.tab), regions[0]);
    if a.tab == 0 {
        let rows = ktui::split_vertical(regions[1], [ktui::length(9), ktui::constraint_min(8), ktui::length(7)]);
        demo_gauges(frame, rows[0], a);
        demo_charts(frame, rows[1], a);
        demo_text(frame, rows[2]);
    } else if a.tab == 1 { demo_world(frame, regions[1], a.enhanced); }
    else { demo_colors(frame, regions[1]); }
}

fn view(t: ktui::Terminal&, a: App&) -> bool {
    if a.demo == 0 { return t.draw() { frame => canvas_view(frame, a); }; }
    if a.demo == 1 { return t.draw() { frame => chart_view(frame, a); }; }
    if a.demo == 2 { return t.draw() { frame => dashboard(frame, a); }; }
    if a.demo == 3 { return t.draw() { frame => mouse_view(frame, a); }; }
    t.draw() { frame => surface_view(frame, a); }
}
fn main() {
    var a = App { demo: 0, .. };
    var demo_rate = 250;
    var option = 0;
    for arg in args() {
        if option == 1 {
            let ms, valid = parse_int(arg);
            if !valid || ms < 0 || ms > 2147483647 { print("Invalid tick rate"); return; }
            demo_rate = ms;
            option = 0;
            continue;
        }
        if option == 2 {
            if arg != "true" && arg != "false" { print("Expected true or false"); return; }
            a.enhanced = arg == "true";
            option = 0;
            continue;
        }
        if arg == "--tick-rate" || arg == "-t" { option = 1; continue; }
        if arg == "--unicode" || arg == "-u" { option = 2; continue; }
        for name, i in APPS { if arg == name { a.demo = i; } }
        if arg == "--snapshot" {
            var t = ktui::Terminal { .. };
            ktui::terminal(t, 88, 28);
            for name, i in APPS {
                a.demo = i; a.tick = 0;
                if i == 1 { a.sample_chart(); }
                if i == 2 { a.start_demo(); }
                if i == 4 { a.mesh.initialize(); a.mesh.randomize(); }
                let expected = if i == 2 { "Crossterm Demo" } else if i == 0 { "Canvas Example" } else if i == 1 { "Bar chart" } else if i == 3 { "Mouse Example" } else { name };
                assert(view(t, a) && ktui::contains_bytes(t.current.render_to_string(), expected));
                a.advance();
                if i == 2 {
                    assert(a.first.len == 100 && a.second.len == 200);
                    let second = a.spark[1];
                    a.advance(42);
                    assert(a.spark[0] == second && a.spark[299] == 42);
                    assert(a.tick == 2 && a.progress == 0.002);
                    a.handle(ktui::KeyCode.Up);
                    assert(a.tasks.selected == 0);
                    a.handle(ktui::KeyCode.Up);
                    assert(a.tasks.selected == 23);
                    a.handle(ktui::KeyCode.Right);
                    assert(view(t, a) && ktui::contains_bytes(t.current.render_to_string(), "Servers"));
                    a.handle(ktui::KeyCode.Right);
                    assert(view(t, a) && ktui::contains_bytes(t.current.render_to_string(), "Background"));
                    a.handle(ktui::KeyCode.Right);
                    assert(a.tab == 0);
                }
                if i == 4 {
                    let previous = a.mesh.values;
                    for n in 30 {
                        a.handle(ktui::KeyCode.Up);
                        a.handle(ktui::KeyCode.Char { ch: 'z' });
                    }
                    assert(a.mesh.tilt == PI / 2.0 && a.mesh.zoom == 3.0);
                    assert(view(t, a) && previous == a.mesh.values);
                    for n in 45 {
                        a.handle(ktui::KeyCode.Down);
                        a.handle(ktui::KeyCode.Char { ch: 'x' });
                    }
                    assert(a.mesh.tilt == -PI / 2.0 && a.mesh.zoom == 0.3);
                    a.handle(ktui::KeyCode.Char { ch: 'r' }, ktui::CONTROL);
                    assert(a.mesh.time == 0.0 && a.mesh.low >= 5.0 && a.mesh.high <= 80.0);
                }
                if i == 3 {
                    a.move_pen(ktui::MouseEventKind.Down, 10, 4);
                    a.move_pen(ktui::MouseEventKind.Drag, 30, 4);
                    assert(view(t, a) && ktui::contains_bytes(t.current.render_to_string(), "█████"));
                }
                assert(view(t, a));
            }
            print("plot snapshots passed");
            return;
        }
    }
    if a.demo == 1 { a.sample_chart(); }
    if option != 0 { print("Missing option value"); return; }
    if a.demo == 2 { a.start_demo(); }
    if a.demo == 4 { a.mesh.initialize(); a.mesh.randomize(); }
    let ok = ktui::run() { t =>
        var success = a.demo != 3 || t.set_mouse_motion(true);
        let rate = if a.demo == 0 { 16 } else if a.demo == 1 { 250 } else if a.demo == 2 { demo_rate } else { 20 };
        var frames = 0;
        var start = clock_ns();
        var deadline = clock_ns() + rate * 1000000;
        while success {
            if !view(t, a) { success = false; break; }
            if a.demo == 4 {
                frames++;
                let now = clock_ns();
                if now - start >= 1000000000 {
                    a.mesh.fps = frames * 1000000000 / (now - start);
                    start = now;
                    frames = 0;
                }
            }
            let remaining = deadline - clock_ns();
            let wait_ms = if (a.paused && a.demo != 4) || a.demo == 3 { -1 } else if remaining <= 0 { 0 }
                          else { (remaining + 999999) / 1000000 };
            let event, status = ktui::poll_event_checked(wait_ms);
            if status == ktui::ReadStatus.InputError { success = false; break; }
            if a.demo != 4 && !a.paused && a.demo != 3 && clock_ns() >= deadline {
                a.advance();
                deadline = clock_ns() + rate * 1000000;
            }
            if status != ktui::ReadStatus.Timeout {
                match event {
                    Key k => {
                        let press = k.key.kind == ktui::KeyEventKind.Press;
                        if press || (a.demo != 4 && k.key.kind != ktui::KeyEventKind.Release) {
                            if k.key.code == ktui::KeyCode.Esc || k.key.code.is_char('q') { break; }
                            let paused = a.paused;
                            a.handle(k.key.code, k.key.modifiers);
                            if a.demo != 4 && paused && !a.paused { deadline = clock_ns() + rate * 1000000; }
                        }
                    },
                    Mouse m => { if a.demo == 3 || a.demo == 0 { a.move_pen(m.kind, m.x, m.y); } },
                    _ => {},
                }
            }
            // Apply a surface key before a due tick, including pause and reset.
            if a.demo == 4 && clock_ns() >= deadline {
                if !a.paused { a.advance(); }
                deadline = clock_ns() + rate * 1000000;
            }
        }
        success
    };
    if !ok { print("terminal unavailable"); }
}
