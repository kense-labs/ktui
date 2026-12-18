// Run with an app name, e.g. k run examples/gallery.k -- popup.
// Adapted from ratatui/examples/apps. See RATATUI-LICENSE.txt.
import ktui from "..";
import os;

let APPS = ["minimal", "hello-world", "popup", "hyperlink", "advanced-widget-impl",
    "color-explorer", "colors-rgb", "modifiers", "weather", "release-header"];
let MARKERS = ["Hello World!", "press 'q'", "Content", "Example hyperlink", "Green square",
    "Indexed colors", "colors_rgb example", "Strikethrough", "Weather demo", "Bryndza"];
let BACKGROUNDS = [ktui::Color.Black, ktui::Color.DarkGray, ktui::Color.Gray, ktui::Color.White, ktui::Color.Red];
let BACKGROUND_NAMES = ["Black", "Dark gray", "Gray", "White", "Red"];
let HOURS = ["00:00", "01:00", "02:00", "03:00", "04:00", "05:00", "06:00", "07:00",
    "08:00", "09:00", "10:00", "11:00", "12:00", "13:00", "14:00", "15:00",
    "16:00", "17:00", "18:00", "19:00", "20:00", "21:00", "22:00", "23:00"];
let TEMPS: u64[24] = [58, 57, 56, 54, 53, 52, 53, 55, 61, 64, 67, 71, 74, 77, 81, 83, 82, 78, 75, 71, 68, 65, 62, 60];

fn popup(frame: ktui::Frame&, visible: bool) {
    let rows = ktui::split_vertical(frame.area(), [ktui::length(1), ktui::fill()]);
    frame.render_widget(ktui::raw_line("Press 'p' to toggle popup, 'q' to quit").aligned_line(ktui::Alignment.Center), rows[0]);
    frame.render_widget(ktui::bordered().with_title(ktui::raw_line("Content")).with_block_style(ktui::style().on(ktui::Color.Blue)), rows[1]);
    if visible {
        let area = ktui::centered(frame.area(), ktui::percentage(60), ktui::percentage(20));
        frame.render_widget(ktui::Clear {}, area);
        frame.render_widget(ktui::paragraph("Lorem ipsum").with_paragraph_block(
            ktui::bordered().with_title(ktui::raw_line("Popup"))), area);
    }
}

fn hyperlink(frame: ktui::Frame&) {
    let area = frame.area();
    if area.is_empty() { return; }
    let parts = [ktui::span("Example "), ktui::styled_span("hyperlink", ktui::styled(ktui::Color.Blue))];
    frame.render_widget(ktui::spanned_line(parts), area);
    // Each OSC 8 sequence covers two ASCII cells, except at the right edge.
    let text = "Example hyperlink";
    let limit = if area.width < text.len { area.width as i64 } else { text.len };
    var i = 0;
    while i < limit {
        let end = if i + 2 <= limit { i + 2 } else { limit };
        var symbol: u8[>..] = [];
        symbol.append("\x1b]8;;https://example.com\x07");
        symbol.append(text[i..end]);
        symbol.append("\x1b]8;;\x07");
        frame.buffer.set_symbol(area.x + i, area.y, symbol);
        let idx = frame.buffer.index_of(area.x + i, area.y);
        frame.buffer.content[idx].set_diff_option(ktui::CellDiffOption.ForcedWidth { width: (end - i) as u16 });
        i = end;
    }
}

fn squares(frame: ktui::Frame&, elapsed: i64) {
    let rows = ktui::split_vertical(frame.area(), [ktui::length(1), ktui::length(1), ktui::length(2), ktui::length(1)]);
    frame.render_widget("Hello, Ratatui!!", rows[0]);
    var clock: u8[>..] = [];
    format(clock, "Elapsed: ", elapsed / 1000, ".", elapsed / 100 % 10, "s");
    frame.render_widget(clock, rows[1]);
    let colors = [ktui::Color.Red, ktui::Color.Blue, ktui::Color.Green];
    let parts = ktui::split_horizontal(rows[2], [ktui::length(4), ktui::length(4)]);
    let width = if rows[2].width < 4 { rows[2].width as i64 } else { 4 };
    let green = ktui::rect(rows[2].right() - width, rows[2].y, width, rows[2].height);
    var position = ktui::Position { .. };
    for color, i in colors {
        let area = if i == 2 { green } else { parts[i] };
        frame.render_stateful_widget_ref(color, position, area) { c, r, buf, pos =>
            pos = r.position();
            ktui::render_fill(buf, r, ktui::Fill { symbol: "█", style: ktui::styled(c) });
        };
    }
    var status: u8[>..] = [];
    format(status, "Green square is at (", position.x, ", ", position.y, ")");
    frame.render_widget(status, rows[3]);
}

fn color_panel(frame: ktui::Frame&, area: ktui::Rect, title: const u8[:]) -> ktui::Rect {
    let panel = ktui::bordered().with_borders(ktui::BORDER_TOP)
        .with_title_alignment(ktui::Alignment.Center)
        .with_border_style(ktui::styled(ktui::Color.DarkGray))
        .with_title_style(ktui::reset_style()).with_title(ktui::raw_line(title));
    frame.render_widget(panel, area);
    return panel.inner(area);
}

fn swatch(frame: ktui::Frame&, area: ktui::Rect, index: i64) {
    if area.is_empty() { return; }
    let color = ktui::Color.Indexed { index: index as u8 };
    let base = index < 16;
    let gray = index >= 232;
    let bg = if index == 0 { ktui::Color.DarkGray }
        else if base || index >= 244 { ktui::Color.Black }
        else if gray { ktui::Color.Gray } else { ktui::Color.Reset };
    var number: u8[>..] = [];
    format_int(number, index, 10, if base { 2 } else { 3 }, '0');
    let edge = area.right() as i64;
    var x = frame.buffer.set_stringn(area.x, area.y, number, area.width, ktui::styled(color).on(bg));
    x = frame.buffer.set_stringn(x, area.y, if base || gray { "██" } else { "." },
        edge - x, ktui::styled(color).on(color));
    if !base && x < edge {
        frame.buffer.set_stringn(x, area.y, if gray { "███████" } else { "███" }, edge - x, ktui::style().reversed());
    }
}

fn colors(frame: ktui::Frame&) {
    let names = ["Black", "Red", "Green", "Yellow", "Blue", "Magenta", "Cyan", "Gray", "DarkGray",
        "LightRed", "LightGreen", "LightYellow", "LightBlue", "LightMagenta", "LightCyan", "White"];
    let tones = [ktui::Color.Reset, ktui::Color.Black, ktui::Color.DarkGray, ktui::Color.Gray, ktui::Color.White];
    let tone_names = ["Reset", "Black", "DarkGray", "Gray", "White"];
    let sections = ktui::split_vertical(frame.area(), [ktui::length(30), ktui::length(17), ktui::length(2)]);
    let blocks = ktui::split_vertical(sections[0], [ktui::length(3); 10]);
    for section, i in blocks {
        if section.is_empty() { continue; }
        let tone = tones[i % 5];
        var title: u8[>..] = [];
        if i < 5 { format(title, "Foreground colors on ", tone_names[i % 5], " background"); }
        else { format(title, "Background colors with ", tone_names[i % 5], " foreground"); }
        let inner = color_panel(frame, section, title);
        let rows = ktui::split_vertical(inner, [ktui::length(1); 2]);
        for row, j in rows {
            if row.is_empty() { continue; }
            let cells = ktui::split_horizontal(row, [ktui::ratio(1, 8); 8]);
            for cell, k in cells {
                let name = names[j * 8 + k];
                let color, ok = ktui::parse_color(name);
                assert(ok);
                let paint = if i < 5 { ktui::styled(color).on(tone) } else { ktui::styled(tone).on(color) };
                frame.render_widget(ktui::paragraph(name).with_paragraph_style(paint), cell);
            }
        }
    }
    let indexed = color_panel(frame, sections[1], "Indexed colors");
    let bands = ktui::split_vertical(indexed, [ktui::length(1), ktui::length(1), ktui::constraint_min(6),
         ktui::length(1), ktui::constraint_min(6), ktui::length(1)]);
    let base = ktui::split_horizontal(bands[0], [ktui::length(5); 16]);
    for cell, i in base { swatch(frame, cell, i); }
    for band in 2 {
        let groups = ktui::split_horizontal(bands[2 + band * 2], [ktui::length(27); 3]);
        for group, g in groups {
            let rows = ktui::split_vertical(group, [ktui::length(1); 6]);
            for row, r in rows {
                if row.is_empty() { continue; }
                let cells = ktui::split_horizontal(row, [ktui::constraint_min(4); 6]);
                for cell, i in cells { swatch(frame, cell, 16 + band * 108 + g * 36 + r * 6 + i); }
            }
        }
    }
    let gray = ktui::split_vertical(sections[2], [ktui::length(1); 2]);
    for row, r in gray {
        let cells = ktui::split_horizontal(row, [ktui::length(6); 12]);
        for cell, i in cells { swatch(frame, cell, 232 + r * 12 + i); }
    }
}

struct Spectrum {
    width:    i64              = 0, height: i64 = 0,
    position: i64              = 0, frames: i64 = 0, last: i64 = 0, tenths: i64 = -1,
    pixels:   ktui::Color[>..] = [],
}

fn prepare(s: Spectrum&, width: i64, height: i64) {
    if s.width == width && s.height == height { return; }
    s.width = width;
    s.height = height;
    s.pixels.clear();
    for x in width {
        let gradient = ktui::okhsv_gradient(x * 360.0 / width, 1.0);
        for y in height {
            s.pixels.push(gradient.at_value(((height - y) as f32) / height));
        }
    }
}

fn rgb(frame: ktui::Frame&, s: Spectrum&, elapsed: i64) {
    let rows = ktui::split_vertical(frame.area(), [ktui::length(1), ktui::constraint_min(0)]);
    let top = ktui::split_horizontal(rows[0], [ktui::constraint_min(0), ktui::length(8)]);
    frame.render_widget(ktui::raw_line("colors_rgb example. Press q to quit").aligned_line(ktui::Alignment.Center), top[0]);
    s.frames++;
    if elapsed - s.last > 1000 && s.frames > 2 {
        s.tenths = (s.frames * 10000 + (elapsed - s.last) / 2) / (elapsed - s.last);
        s.frames = 0;
        s.last = elapsed;
    }
    if s.tenths >= 0 {
        var label: u8[>..] = [];
        format(label, s.tenths / 10, ".", s.tenths % 10, " fps");
        frame.render_widget(ktui::raw_line(label), top[1]);
    }
    let area = rows[1];
    s.prepare(area.width, 2 * (area.height as i64));
    for x in s.width {
        let base = (x + s.position) % s.width * s.height;
        for y in area.height {
            let i = base + 2 * y;
            frame.buffer.set_string(area.x + x, area.y + y, "▀", ktui::styled(s.pixels[i]).on(s.pixels[i + 1]));
        }
    }
    s.position++;
}

fn modifiers(frame: ktui::Frame&, active: i64) {
    let names = ["None", "Bold", "Dim", "Italic", "Single underline", "Double underline",
        "Curly underline", "Dotted underline", "Dashed underline", "Slow blink", "Rapid blink",
        "Reversed", "Hidden", "Strikethrough"];
    let masks: u16[14] = [0, ktui::BOLD, ktui::DIM, ktui::ITALIC, ktui::UNDERLINED, ktui::DOUBLE_UNDERLINED,
        ktui::UNDER_CURLED, ktui::UNDER_DOTTED, ktui::UNDER_DASHED, ktui::SLOW_BLINK, ktui::RAPID_BLINK,
        ktui::REVERSED, ktui::HIDDEN, ktui::CROSSED_OUT];
    let area = ktui::split_horizontal(frame.area(), [ktui::constraint_max(76)])[0];
    let regions = ktui::split_vertical(area, [ktui::length(3), ktui::constraint_min(0), ktui::length(2)]);
    var tabs:     ktui::Line[>..] = [];
    var headings: ktui::Text[>..] = [];
    headings.push(ktui::raw_text("Modifier"));
    for name in BACKGROUND_NAMES {
        tabs.push(ktui::raw_line(name));
        headings.push(ktui::raw_text(name));
    }
    frame.render_widget(ktui::tabs(tabs).select_tab(active)
        .with_tabs_highlight_style(ktui::styled(ktui::Color.Black).on(ktui::Color.Yellow).bold())
        .with_tabs_block(ktui::bordered().with_title(ktui::raw_line(" Background "))), regions[0]);
    var header = ktui::text_row(headings);
    header.style = ktui::style().bold();
    header.bottom_margin = 1;
    var cells: ktui::TableCell[>..] = [];
    for name, i in names {
        cells.push(ktui::table_cell(ktui::raw_text(name)));
        for color in BACKGROUNDS {
            let base = ktui::styled(color).on(BACKGROUNDS[active]);
            cells.push(ktui::TableCell { content: ktui::raw_text("Sample"), style: ktui::add_modifier(base, masks[i]), .. });
        }
    }
    var rows: ktui::Row[>..] = [];
    for i in names.len { rows.push(ktui::cell_row(cells[i * 6..i * 6 + 6])); }
    let widths = [ktui::length(16), ktui::fill(), ktui::fill(), ktui::fill(), ktui::fill(), ktui::fill()];
    var table = ktui::table(rows, widths).with_header(header)
        .with_table_block(ktui::bordered().with_title(ktui::raw_line(" Foreground colors ")));
    table.column_spacing = 2;
    frame.render_widget(table, regions[1]);
    let help = [ktui::raw_line("←/→ or Tab: background   q/Esc: quit"),
        ktui::styled_line("Some effects depend on your terminal; hidden samples are blank.", ktui::styled(ktui::Color.DarkGray))];
    frame.render_widget(ktui::paragraph_from_text(ktui::text_from_lines(help)), regions[2]);
}

fn random_temperatures(values: u64[:]) {
    var samples: u8[32] = [0; 32];
    var i = 0;
    while i < values.len {
        if !random_bytes(samples) { return; }
        for sample in samples {
            if sample >= 240 { continue; }
            values[i] = 50 + sample % 40;
            i += 1;
            if i == values.len { return; }
        }
    }
}

fn weather(frame: ktui::Frame&, temps: const u64[:]) {
    let rows = ktui::vertical([ktui::length(1), ktui::fill()]).with_spacing(1).split(frame.area());
    let title = [ktui::styled_span("Weather demo", ktui::style().bold())];
    frame.render_widget(ktui::spanned_line(title).aligned_line(ktui::Alignment.Center), rows[0]);
    var bars:   ktui::Bar[>..] = [];
    var labels: u8[>..]        = [];
    for temp in temps { format(labels, " ", temp, "°"); }
    for temp, i in temps {
        var bar = ktui::bar(temp, HOURS[i]);
        // Temperatures in 50..90 occupy two ASCII digits and ° takes two bytes.
        bar.text = labels[i * 5..i * 5 + 5];
        let green = (255.0 * (1.0 - (temp - 50) / 40.0)) as! u8;
        bar.style = ktui::styled(ktui::Color.Rgb { r: 255, g: green, b: 0 });
        bar.value_style = bar.style.reversed();
        bars.push(bar);
    }
    var chart = ktui::bar_chart(bars);
    chart.bar_width = 5;
    frame.render_widget(chart, rows[1]);
}

fn shadow_tone(row: i64, letter: i64) -> ktui::Color {
    let reds = [41, 43, 50, 68, 104, 156];
    let greens = [24, 30, 41, 65, 105, 168];
    let blues = [55, 57, 62, 78, 113, 166];
    let ambient = [17, 18, 20, 25, 40, 60];
    let low = ambient[row];
    let blue = low * (6 - row);
    let r = if letter == 3 || letter == 4 { low } else if letter == 5 { blues[row] } else { reds[row] };
    let g = if letter == 1 { greens[row] / 2 } else if letter == 2 || letter == 3 { greens[row] } else { low };
    let b = if letter >= 4 && blues[row] > blue { blues[row] } else { blue };
    return ktui::Color.Rgb { r: r as u8, g: g as u8, b: b as u8 };
}

fn menu_block(frame: ktui::Frame&, area: ktui::Rect, title: const u8[:], items: const u8[:]) {
    let panel = ktui::bordered().with_border_type(ktui::BorderType.Rounded)
        .with_border_style(ktui::styled(ktui::color_from_u32(0xffffa0)))
        .with_padding(ktui::horizontal_padding(1)).with_border_merging(ktui::MergeStrategy.Fuzzy)
        .with_title(ktui::raw_line(title));
    frame.render_widget(ktui::paragraph(items).with_paragraph_block(panel), area);
}

fn release(frame: ktui::Frame&) {
    let area = frame.area();
    let foreground = ktui::styled(ktui::color_from_u32(0xf6d6bb));
    frame.buffer.set_style(area, foreground.on(ktui::color_from_u32(0x141432)));
    let center = area.centered(ktui::length(54), ktui::length(11));
    // Reserve the menu and the two logo margins when the header is narrow.
    let width = center.width as i64;
    let gap = if width >= 4 { 2 } else { 0 };
    let logo_width = if width >= 27 { width - 25 } else if width >= 4 { 2 } else { width };
    let cols = ktui::split_horizontal(center, [ktui::length(logo_width), ktui::length(gap), ktui::fill()]);
    let logo = ktui::RatatuiLogo { size: ktui::LogoSize.Small };
    let sizes = [ktui::length(6), ktui::length(2), ktui::length(1)];
    let parts = ktui::vertical(sizes).with_flex(ktui::Flex.End).split(cols[0].inner(ktui::Margin { 1, 0 }));
    let letters = [ktui::length(5), ktui::length(4), ktui::length(4), ktui::length(4),
        ktui::length(4), ktui::length(5), ktui::length(1)];
    for y in parts[0].height {
        let row = ktui::rect(parts[0].x, parts[0].y + y, parts[0].width, 1);
        let cells = ktui::split_horizontal(row, letters);
        for cell, i in cells { frame.buffer.set_style(cell, ktui::styled(shadow_tone(y, i))); }
        frame.render_widget(logo, row);
    }
    frame.buffer.set_style(parts[1], foreground);
    frame.render_widget(logo, parts[1]);
    if !parts[2].is_empty() {
        frame.buffer.set_stringn(parts[2].x, parts[2].y, "v0.30.1 \"Bryndza\"", parts[2].width, ktui::style().dim());
    }
    let heights = [ktui::length(6), ktui::length(6)];
    let menu = ktui::vertical(heights).with_overlap(1).split(cols[2]);
    menu_block(frame, menu[0], "Main Courses", "> ratatui\n> ratatui-core\n> ratatui-widgets\n> ratatui-macros");
    menu_block(frame, menu[1], "Pairings", "> ratatui-crossterm\n> ratatui-termion\n> ratatui-termina\n> ratatui-termwiz");
}

fn draw_app(t: ktui::Terminal&, spectrum: Spectrum&, app: i64, selection: i64, elapsed: i64, temps: const u64[:]) -> bool {
    t.draw() { frame =>
        match app {
            0 => frame.render_widget("Hello World!"),
            1 => frame.render_widget(ktui::paragraph("Hello World! (press 'q' to quit)")),
            2 => popup(frame, selection == 1),
            3 => hyperlink(frame),
            4 => squares(frame, elapsed),
            5 => colors(frame),
            6 => rgb(frame, spectrum, elapsed),
            7 => modifiers(frame, selection),
            8 => weather(frame, temps),
            _ => release(frame),
        }
    }
}

fn main() {
    var spectrum = Spectrum { .. };
    var app = 0;
    for arg in args() {
        if arg == "--snapshot" {
            var t = ktui::Terminal { .. };
            ktui::terminal(t, 80, 27);
            defer t.restore();
            for name, i in APPS {
                assert(draw_app(t, spectrum, i, 0, 100, TEMPS));
                if i == 3 {
                    assert(ktui::contains_bytes(t.output, "\x1b]8;;https://example.com\x07Ex\x1b]8;;\x07"));
                    assert(t.current.content[8].style.fg == ktui::Color.Blue);
                } else { assert(ktui::contains_bytes(t.current.render_to_string(), MARKERS[i])); }
            }
            assert(draw_app(t, spectrum, 2, 1, 0, TEMPS) && ktui::contains_bytes(t.current.render_to_string(), "Lorem ipsum"));
            assert(draw_app(t, spectrum, 2, 0, 0, TEMPS) && !ktui::contains_bytes(t.current.render_to_string(), "Lorem ipsum"));
            for width in 18 {
                var small = ktui::Terminal { .. };
                ktui::terminal(small, width, 1);
                defer small.restore();
                assert(draw_app(small, spectrum, 3, 0, 0, TEMPS));
                var expected: u8[>..] = [];
                let label = "Example hyperlink";
                var pos = 0;
                while pos < width {
                    let end = if pos + 2 > width { width } else { pos + 2 };
                    format(expected, "\x1b]8;;https://example.com\x07", label[pos..end], "\x1b]8;;\x07");
                    if end == 8 || end == width {
                        assert(ktui::contains_bytes(small.output, expected));
                        expected.clear();
                    }
                    pos = end;
                }
            }
            // A title-only viewport must not index an empty color table.
            t.resize_terminal(ktui::Size { 80, 1 });
            assert(draw_app(t, spectrum, 6, 0, 1000, TEMPS));
            assert(spectrum.pixels.len == 0 && spectrum.tenths == -1);
            t.resize_terminal(ktui::Size { 12, 4 });
            assert(draw_app(t, spectrum, 6, 0, 1200, TEMPS));
            assert(spectrum.pixels.len == 72 && spectrum.frames == 0 && spectrum.tenths == 25);
            assert(ktui::contains_bytes(t.current.render_to_string(), "2.5 fps"));
            let shifted = t.current.content[13].style;
            assert(draw_app(t, spectrum, 6, 0, 1300, TEMPS));
            assert(t.current.content[12].style.fg == shifted.fg && t.current.content[12].style.bg == shifted.bg);
            print("10 gallery snapshots passed");
            return;
        }
        for name, i in APPS { if name == arg { app = i; } }
    }
    var temps = TEMPS;
    if app == 8 { random_temperatures(temps); }
    var selection = 0;
    let started = clock_ns();
    // The release artwork uses a fixed viewport on the alternate screen.
    let options = if app == 9 { ktui::fixed_options(ktui::rect(0, 0, 68, 16)) } else { ktui::fullscreen_options() };
    let ok = ktui::run_with_options(options) { t =>
        var success = app != 9 || ktui::native_write("\x1b[?1049h") == 1;
        while success {
            if !draw_app(t, spectrum, app, selection, (clock_ns() - started) / 1000000, temps) { success = false; break; }
            let timeout = if app == 6 { 16 } else if app == 4 { 20 } else if app == 1 { 250 } else { -1 };
            let event, status = ktui::poll_event_checked(timeout);
            if status == ktui::ReadStatus.Timeout { continue; }
            if status == ktui::ReadStatus.InputError { success = false; break; }
            match event {
                Key k => {
                    if k.key.kind == ktui::KeyEventKind.Release { continue; }
                    let key = k.key.code;
                    if key.is_char('q') || key == ktui::KeyCode.Esc { break; }
                    if app == 2 {
                        if key.is_char('p') { selection = 1 - selection; }
                    } else if app == 7 {
                        if key == ktui::KeyCode.Right || key == ktui::KeyCode.Tab { selection = (selection + 1) % 5; }
                        if key == ktui::KeyCode.Left || key == ktui::KeyCode.BackTab { selection = (selection + 4) % 5; }
                    } else if app != 1 { break; }
                },
                _ => {},
            }
        }
        if app == 9 && ktui::native_write("\x1b[?25h\x1b[?1049l") != 1 { success = false; }
        success
    };
    if !ok { print("terminal unavailable"); }
}
