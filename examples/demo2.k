// Interactive K adaptation of ratatui/examples/apps/demo2, see RATATUI-LICENSE.txt.
import ktui from "..";
import demo2_data;
import os;
import math;

struct Demo {
    tab:      i64        = 0,
    selected: i64[5]     = [0, 0, 0, 0, 0],
    today:    ktui::Date = ktui::Date { 2024, 2, 29 },
    destroy:  i64        = 0,
    rng:      DropStream = DropStream { .. },
    live:     i64        = 0, applied: i64 = 0, drop_width: i64 = 0,
    origins:  i64[>..]   = [],
}

fn handle(app: Demo&, key: ktui::KeyCode) {
    if key == ktui::KeyCode.Tab || key == ktui::KeyCode.Right || key.is_char('l') {
        if app.tab < 4 { app.tab++; }
    } else if key == ktui::KeyCode.Left || key.is_char('h') {
        if app.tab > 0 { app.tab--; }
    } else if key == ktui::KeyCode.Delete || key.is_char('d') {
        if app.destroy == 0 { app.destroy = 1; }
    } else {
        let up = key == ktui::KeyCode.Up || key.is_char('k');
        let down = key == ktui::KeyCode.Down || key.is_char('j');
        if !up && !down { return; }
        let counts = [0, demo2_data::INGREDIENTS.len, demo2_data::MAIL.len, demo2_data::HOSTS.len, 0];
        let count = counts[app.tab];
        let next = app.selected[app.tab] + (if up { -1 } else { 1 });
        if count > 0 { app.selected[app.tab] = (next + count) % count; }
        else if next >= 0 { app.selected[app.tab] = next; }
    }
}

let NAVY = ktui::Color.Rgb { 16, 24, 48 };
let LIGHT = ktui::Color.Rgb { 188, 188, 188 };
let WHITE = ktui::Color.Rgb { 238, 238, 238 };
let MID = ktui::Color.Rgb { 128, 128, 128 };
let YELLOW = ktui::Color.Rgb { 192, 192, 96 };

fn content() -> ktui::Style { ktui::styled(LIGHT).on(NAVY) }

fn swatch(buf: ktui::Buffer&, area: ktui::Rect) {
    for x in area.width {
        let gradient = ktui::okhsv_gradient(x * 360.0 / area.width, 1.0);
        let height: f32 = area.height;
        for y in area.height {
            let value = height - y;
            let fg = gradient.at_value(value / height);
            let bg = gradient.at_value((value - 0.5) / height);
            buf.set_string(area.x + x, area.y + y, "▀", ktui::styled(fg).on(bg));
        }
    }
}

fn about(frame: ktui::Frame&, area: ktui::Rect, row: i64) {
    let sections = ktui::split_horizontal(area, [ktui::length(34), ktui::constraint_min(0)]);
    let box = sections[1].inner(ktui::Margin { 2, 4 });
    frame.render_widget(ktui::Clear {}, box);
    frame.buffer.set_style(box, content());
    let panel = ktui::new_block().with_title(ktui::raw_line(" Ratatui ")).with_title_alignment(ktui::Alignment.Center)
        .with_borders(ktui::BORDER_TOP).with_border_style(ktui::styled(LIGHT).bold());
    frame.render_widget(ktui::paragraph("- cooking up terminal user interfaces -\n\n    Ratatui is a Rust crate that provides widgets (e.g. Paragraph, Table) and draws them to the screen efficiently every frame.")
        .with_paragraph_style(content()).with_paragraph_block(panel).with_wrap(true), box.inner(ktui::Margin { 2, 1 }));
    let eye = if row % 2 == 0 { ktui::MascotEyeColor.Default } else { ktui::MascotEyeColor.Red };
    frame.render_widget(ktui::RatatuiMascot { eye: eye }, sections[0].inner(ktui::Margin { 2, 0 }));
}

fn scroll(frame: ktui::Frame&, area: ktui::Rect, pos: i64, count: i64, viewport: u64, left: bool) {
    frame.render_widget(ktui::Scrollbar {
        orientation: if left { ktui::ScrollbarOrientation.VerticalLeft } else { ktui::ScrollbarOrientation.VerticalRight },
        position:    pos as u64, content_length: count as u64, viewport_length: viewport,
        thumb_symbol: if left { "▌" } else { "▐" }, arrows: false, show_track: false, .. }, area);
}

fn recipe(frame: ktui::Frame&, area: ktui::Rect, selected: i64) {
    let title = ktui::styled_line("Ratatouille Recipe", ktui::styled(ktui::Color.White).bold());
    frame.render_widget(ktui::new_block().with_title(title).with_title_alignment(ktui::Alignment.Center)
        .with_block_style(content()).with_padding(ktui::Padding { 1, 1, 2, 1 }), area);
    if area.height > 3 {
        scroll(frame, ktui::rect(area.x, area.y + 2, area.width, area.height - 3), selected, demo2_data::INGREDIENTS.len, 6, false);
    }
    let columns = ktui::split_horizontal(area.inner(ktui::Margin { 2, 1 }), [ktui::length(44), ktui::constraint_min(0)]);
    let step = ktui::styled(ktui::Color.White).bold();
    let gray = ktui::styled(ktui::Color.Gray);
    let first = [ktui::styled_span("Step 1: ", step), ktui::styled_span("Over medium-low heat, add the oil to a large skillet with the onion, garlic, and bay leaf, stirring occasionally, until the onion has softened.", gray)];
    let second = [ktui::styled_span("Step 2: ", step), ktui::styled_span("Add the eggplant and cook, stirring occasionally, for 8 minutes or until the eggplant has softened. Stir in the zucchini, red bell pepper, tomatoes, and salt, and cook over medium heat, stirring occasionally, for 5 to 7 minutes or until the vegetables are tender. Stir in the basil and few grinds of pepper to taste.", gray)];
    let steps = [ktui::spanned_line(first), ktui::spanned_line(second)];
    frame.render_widget(ktui::paragraph_from_text(ktui::text_from_lines(steps)).with_wrap(true)
        .with_paragraph_block(ktui::new_block().with_padding(ktui::Padding { 0, 1, 0, 0 })), columns[0]);
    var cells: ktui::Text[22] = [ktui::Text { .. }; 22];
    for pair, i in demo2_data::INGREDIENTS {
        cells[2 * i] = ktui::raw_text(pair[0]);
        cells[2 * i + 1] = ktui::raw_text(pair[1]);
    }
    var rows: ktui::Row[>..] = [];
    for pair, i in demo2_data::INGREDIENTS {
        var row = ktui::text_row(cells[2 * i..2 * i + 2]);
        row.height = cells[2 * i + 1].text_height() as u16;
        rows.push(row);
    }
    let header = [ktui::raw_text("Qty"), ktui::raw_text("Ingredient")];
    let widths = [ktui::length(7), ktui::length(30)];
    var table = ktui::table(rows, widths).with_table_highlight("", ktui::styled(ktui::Color.LightYellow));
    table.header = ktui::text_row(header);
    table.header.style = ktui::style().bold().underlined();
    table.has_header = true;
    var state = ktui::TableState { selected: selected, .. };
    frame.render_stateful_widget(table, state, columns[1]);
}

fn mail(frame: ktui::Frame&, area: ktui::Rect, selected: i64) {
    let regions = ktui::split_vertical(area, [ktui::length(5), ktui::constraint_min(0)]);
    let rows = ktui::split_vertical(regions[0], [ktui::length(1), ktui::constraint_min(0)]);
    frame.render_widget(ktui::tabs([ktui::raw_line(" Inbox "), ktui::raw_line(" Sent "), ktui::raw_line(" Drafts ")])
        .with_tabs_style(ktui::styled(MID).on(NAVY)).with_tabs_highlight_style(ktui::styled(WHITE).on(NAVY).bold())
        .with_tabs_divider("").select_tab(0), rows[0]);
    var width = 0;
    for message in demo2_data::MAIL {
        let n = ktui::string_width(message[0]);
        if n > width { width = n; }
    }
    var summaries: u8[..256][5] = [""; 5];
    for message, i in demo2_data::MAIL {
        summaries[i].append(message[0]);
        for j in (width - ktui::string_width(message[0]) + 1) { summaries[i].push(' '); }
        summaries[i].append(message[1]);
    }
    var items: ktui::ListItem[>..] = [];
    for i in 5 { items.push(ktui::list_item(summaries[i])); }
    var state = ktui::ListState { selected: selected, .. };
    var inbox = ktui::list(items).with_highlight(">>", ktui::styled(YELLOW));
    inbox.style = content();
    frame.render_stateful_widget(inbox, state, rows[1]);
    scroll(frame, rows[1], selected, items.len, 0, false);
    let panel = ktui::new_block().with_block_style(content()).with_padding(ktui::Padding { 2, 2, 0, 0 })
        .with_borders(ktui::BORDER_TOP).with_border_type(ktui::BorderType.Thick);
    frame.render_widget(panel, regions[1]);
    let inner = panel.inner(regions[1]);
    let parts = ktui::split_vertical(inner, [ktui::length(3), ktui::constraint_min(0)]);
    let message = demo2_data::MAIL[selected];
    let sender = [ktui::styled_span("From: ", ktui::style().bold()), ktui::styled_span(message[0], ktui::styled(LIGHT))];
    let subject = [ktui::styled_span("Subject: ", ktui::style().bold()), ktui::styled_span(message[1], ktui::styled(LIGHT))];
    var rule: u8[>..] = [];
    for i in inner.width { rule.push('-'); }
    let headers = [ktui::spanned_line(sender), ktui::spanned_line(subject), ktui::styled_line(rule, ktui::style().dim())];
    frame.render_widget(ktui::paragraph_from_text(ktui::text_from_lines(headers)).with_paragraph_style(content()), parts[0]);
    frame.render_widget(ktui::paragraph(message[2]).with_paragraph_style(content()), parts[1]);
}

fn route(frame: ktui::Frame&, area: ktui::Rect, selected: i64) {
    let cols = ktui::split_horizontal(area, [ktui::ratio(1, 2); 2]);
    let rows = ktui::split_vertical(cols[0], [ktui::constraint_min(0), ktui::length(3)]);
    var cells: ktui::Text[58] = [ktui::Text { .. }; 58];
    for hop, i in demo2_data::HOSTS {
        cells[2 * i] = ktui::raw_text(hop[0]);
        cells[2 * i + 1] = ktui::raw_text(hop[1]);
    }
    var hosts: ktui::Row[>..] = [];
    for i in demo2_data::HOSTS.len { hosts.push(ktui::text_row(cells[2 * i..2 * i + 2])); }
    let panel = ktui::new_block().with_padding(ktui::uniform_padding(1)).with_title_alignment(ktui::Alignment.Center)
        .with_title(ktui::styled_line("Traceroute bad.horse", ktui::styled(ktui::Color.White).bold()));
    let header = [ktui::raw_text("Host"), ktui::raw_text("Address")];
    let widths = [ktui::constraint_max(100), ktui::length(15)];
    var table = ktui::table(hosts, widths).with_table_block(panel).with_table_highlight("", ktui::styled(YELLOW));
    table.header = ktui::text_row(header);
    table.header.style = ktui::style().on(NAVY).bold().underlined();
    table.has_header = true;
    var state = ktui::TableState { selected: selected, .. };
    frame.render_stateful_widget(table, state, rows[0]);
    let hops = rows[0];
    if hops.height > 4 {
        scroll(frame, ktui::rect(hops.x, hops.y + 3, hops.width + 1, hops.height - 4), selected, hosts.len, 0, true);
    }
    var ping: u64[>..] = [];
    for i in demo2_data::PING.len { ping.push(demo2_data::PING[(i + selected) % demo2_data::PING.len]); }
    frame.render_widget(ktui::sparkline(ping).with_sparkline_style(ktui::styled(WHITE))
        .with_sparkline_block(ktui::new_block().with_title(ktui::raw_line("Ping")).with_title_alignment(ktui::Alignment.Center)), rows[1]);
    let bg = ktui::style().on(NAVY);
    let map = ktui::canvas(112.0, 155.0, -46.0, -11.0).with_canvas_marker(ktui::Marker.HalfBlock).with_canvas_style(bg)
        .with_canvas_block(ktui::new_block().with_padding(ktui::Padding { 1, 0, 1, 0 }).with_block_style(bg));
    frame.render_canvas_widget(map, cols[1]) { ctx =>
        ctx.draw(ktui::CanvasMap { resolution: ktui::MapResolution.High, style: ktui::styled(LIGHT) });
        if selected + 1 < demo2_data::LOCATIONS.len {
            let start = demo2_data::LOCATIONS[selected];
            let end = demo2_data::LOCATIONS[selected + 1];
            ctx.draw_line(start, end, ktui::styled(ktui::Color.Rgb { 64, 96, 192 }));
            ctx.draw_point(start.x, start.y, ktui::styled(ktui::Color.Rgb { 64, 192, 96 }));
            ctx.draw_point(end.x, end.y, ktui::styled(ktui::Color.Rgb { 192, 96, 96 }));
        }
    };
}

fn weather(frame: ktui::Frame&, area: ktui::Rect, progress: i64, today: ktui::Date) {
    let rows = ktui::split_vertical(area.inner(ktui::Margin { 2, 1 }), [ktui::constraint_min(0), ktui::length(1), ktui::length(1)]);
    let cols = ktui::split_horizontal(rows[0], [ktui::length(23), ktui::constraint_min(0)]);
    let events = [ktui::CalendarEvent { date: today, style: ktui::styled(ktui::Color.Red).bold() }];
    let padded = ktui::new_block().with_padding(ktui::Padding { 0, 0, 2, 0 });
    frame.render_widget(ktui::monthly_with_events(today, events).show_month_header(ktui::style().bold())
        .show_weekdays_header(ktui::style().italic()).with_calendar_block(padded), cols[0]);
    let sections = ktui::split_vertical(cols[1], [ktui::length(29), ktui::constraint_min(0)]);
    var forecast = [ktui::bar(76, "Sat"), ktui::bar(69, "Sun"), ktui::bar(65, "Mon"), ktui::bar(67, "Tue"),
        ktui::bar(65, "Wed"), ktui::bar(69, "Thu"), ktui::bar(73, "Fri")];
    let temps = ["76°", "69°", "65°", "67°", "65°", "69°", "73°"];
    for i in 7 {
        let hot = forecast[i].value > 70;
        let color = if hot { ktui::Color.Red } else { ktui::Color.Yellow };
        forecast[i].style = ktui::styled(color);
        forecast[i].value_style = ktui::styled(if hot { ktui::Color.Gray } else { ktui::Color.DarkGray }).on(color).bold();
        forecast[i].has_text = true;
        forecast[i].text = temps[i];
    }
    var chart = ktui::bar_chart(forecast);
    chart.bar_width = 3;
    frame.render_widget(chart, sections[0]);
    var seasons = [ktui::bar(51).with_text_value("Winter 37-51"), ktui::bar(65).with_text_value("Spring 40-65"),
        ktui::bar(77).with_text_value("Summer 54-77"), ktui::bar(71).with_text_value("Fall 41-71")];
    seasons[3].value_style = ktui::style().bold();
    let groups = [ktui::bar_group(seasons).with_group_label(ktui::raw_line("GPU"))];
    var horizontal = ktui::bar_chart_from_groups(groups).with_barchart_direction(ktui::Direction.Horizontal).with_barchart_block(padded);
    let bg = ktui::Color.Rgb { 32, 48, 96 };
    horizontal.bar_style = ktui::styled(bg);
    horizontal.value_style = ktui::styled(ktui::Color.Gray).on(bg);
    frame.render_widget(horizontal, sections[1]);
    let percent = if progress >= 34 { 100 } else { progress * 3 };
    var label: u8[>..] = [];
    if percent == 100 { label.append("Download Complete!"); }
    else { format(label, "Downloading: ", percent, "%"); }
    let hue: f32 = 90.0 - percent * 0.6;
    let gradient = ktui::okhsv_gradient(hue, 1.0);
    var gauge = ktui::line_gauge(percent / 100.0).with_line_gauge_label(ktui::raw_line(label))
        .with_line_gauge_symbols("━", "━")
        .with_line_gauge_styles(ktui::styled(gradient.at_value(1.0)), ktui::styled(gradient.at_value(0.5)));
    gauge.style = ktui::styled(ktui::Color.LightBlue);
    frame.render_widget(gauge, rows[2]);
}

let LOGO = "██████      ████    ██████    ████    ██████  ██    ██  ██\n██    ██  ██    ██    ██    ██    ██    ██    ██    ██  ██\n██████    ████████    ██    ████████    ██    ██    ██  ██\n██  ██    ██    ██    ██    ██    ██    ██    ██    ██  ██\n██    ██  ██    ██    ██    ██    ██    ██      ████    ██";

// The upstream demo restarts ChaCha8 from seed 10 on each frame. Keep
// the stream and the source index of every cell to replay only new drops.
// This generator is private to the visual effect.
struct DropStream {
    words: u32[16] = [0; 16], state: u32[16] = [0; 16], at: i64 = 16,
}

fn seed_drops() -> DropStream {
    var r = DropStream { .. };
    r.state[0] = 0x61707865;
    r.state[1] = 0x3320646e;
    r.state[2] = 0x79622d32;
    r.state[3] = 0x6b206574;
    var seed: u64 = 10;
    for i in 8 {
        seed = seed * 0x5851f42d4c957f2d + 0xa17654e46fbe17f3;
        r.state[4 + i] = rotr((((seed >> 18) ^ seed) >> 27) as! u32, seed >> 59);
    }
    return r;
}

fn quarter(v: u32[16]&, a: i64, b: i64, c: i64, d: i64) {
    v[a] += v[b]; v[d] = rotl(v[d] ^ v[a], 16);
    v[c] += v[d]; v[b] = rotl(v[b] ^ v[c], 12);
    v[a] += v[b]; v[d] = rotl(v[d] ^ v[a], 8);
    v[c] += v[d]; v[b] = rotl(v[b] ^ v[c], 7);
}

fn word(r: DropStream&) -> u32 {
    if r.at == 16 {
        r.words = r.state;
        for i in 4 {
            for j in 4 { quarter(r.words, j, j + 4, j + 8, j + 12); }
            for j in 4 { quarter(r.words, j, (j + 1) % 4 + 4, (j + 2) % 4 + 8, (j + 3) % 4 + 12); }
        }
        for i in 16 { r.words[i] += r.state[i]; }
        r.state[12] += 1;
        if r.state[12] == 0 { r.state[13] += 1; }
        r.at = 0;
    }
    let n = r.words[r.at];
    r.at++;
    return n;
}

fn pick(r: DropStream&, bound: i64) -> i64 {
    let n = bound as u64;
    let product = r.word() * n;
    let low = product & 0xffffffff;
    var high = product >> 32;
    if low > 0x100000000 - n {
        if low + ((r.word() * n) >> 32) >= 0x100000000 { high++; }
    }
    return high as i64;
}

fn below(r: DropStream&, threshold: u64) -> bool {
    let lo = r.word() as u64;
    let hi = r.word() as u64;
    return (lo | (hi << 32)) < threshold;
}

fn drip(app: Demo&, buf: ktui::Buffer&, frame: i64) {
    let w: i64 = buf.area.width;
    let h: i64 = buf.area.height;
    if w == 0 || h < 4 { return; }
    let fraction = frame / 450.0;
    let pixels = frame * (500.0 * fraction * fraction * fraction);
    if app.drop_width != w || app.origins.len != w * h || pixels < app.applied {
        app.origins.clear();
        for i in (w * h) { app.origins.push(i); }
        app.drop_width = w;
        app.applied = 0;
        app.live = w * (h - 2);
        app.rng = seed_drops();
    }
    // After every interior cell is blank, no subsequent copy can revive it.
    while app.live > 0 && app.applied + 1 <= pixels {
        let x = app.rng.pick(w);
        let y = app.rng.pick(h - 3) + 1;
        var source = app.origins[y * w + x];
        var dest = (y + 1) * w + x;
        if app.rng.below(184467440737095520) {
            let low = if x < 5 { 0 } else { x - 5 };
            let high = if x > 65530 { 65535 } else { x + 5 };
            let col = low + app.rng.pick(high - low);
            dest = w + (if col < w { col } else { w - 1 });
            if !app.rng.below(1844674407370955264) { source = -1; }
        }
        if app.origins[dest] >= 0 { app.live--; }
        if source >= 0 { app.live++; }
        app.origins[dest] = source;
        app.applied++;
    }
    // Resolve all origins against the same unmodified image. Recycled
    // drops can refer to cells on either side of the destination row.
    let original = copy(buf.content);
    for i in w..(w * (h - 1)) {
        let src = app.origins[i];
        buf.content[i] = if src < 0 { ktui::Cell { .. } } else { original[src] };
    }
}

fn fade(c: u8, fraction: f64) -> u8 {
    return mul_add(255.0, fraction, c * (1.0 - fraction)) as! u8;
}

fn destroy(frame: ktui::Frame&, app: Demo&) {
    if app.destroy <= 120 { return; }
    drip(app, frame.buffer, app.destroy - 120);
    if app.destroy <= 300 { return; }
    let factor = if app.destroy >= 780 { 1.0 } else { (app.destroy - 300) / 480.0 };
    let logo = ktui::raw_text(LOGO);
    let area = ktui::centered(frame.area(), ktui::length(logo.text_width()), ktui::length(logo.text_height()));
    var mask = ktui::buffer(area);
    ktui::render_text_widget(mask, area, logo);
    for y in area.height {
        for x in area.width {
            let px = area.x + x;
            let py = area.y + y;
            let bg = frame.buffer.cell(px, py).style.bg;
            let fg = match bg {
                Rgb rgb => ktui::Color.Rgb { fade(rgb.r, factor), fade(rgb.g, factor), fade(rgb.b, factor) },
                _ => ktui::Color.Rgb { 255, 255, 255 },
            };
            let cell = mask.cell(px, py);
            frame.buffer.set_grapheme(px, py, cell.symbol, 1, ktui::styled(fg));
        }
    }
}

fn render(t: ktui::Terminal&, app: Demo&) -> bool {
    t.draw() { frame =>
        let rows = ktui::split_vertical(frame.area(), [ktui::length(1), ktui::constraint_min(0), ktui::length(1)]);
        let top = ktui::split_horizontal(rows[0], [ktui::constraint_min(0), ktui::length(43)]);
        frame.buffer.set_style(frame.area(), ktui::style().on(NAVY));
        frame.render_widget(ktui::spanned_line([ktui::styled_span("Ratatui", ktui::styled(WHITE).on(NAVY).bold())]), top[0]);
        let tabs = [ktui::raw_line(""), ktui::raw_line(" Recipe "), ktui::raw_line(" Email "),
            ktui::raw_line(" Traceroute "), ktui::raw_line(" Weather ")];
        frame.render_widget(ktui::tabs(tabs).with_tabs_padding("", "").with_tabs_divider("").select_tab(app.tab)
            .with_tabs_style(ktui::styled(MID).on(NAVY)).with_tabs_highlight_style(ktui::styled(WHITE).on(NAVY).bold().reversed()), top[1]);
        swatch(frame.buffer, rows[1]);
        let body = rows[1].inner(ktui::Margin { 2, 1 });
        if app.tab != 0 {
            frame.render_widget(ktui::Clear {}, body);
            frame.buffer.set_style(body, content());
        }
        let index = app.selected[app.tab];
        match app.tab {
            0 => about(frame, rows[1], index),
            1 => recipe(frame, body, index),
            2 => mail(frame, body, index),
            3 => route(frame, body, index),
            _ => weather(frame, body, index, app.today),
        }
        let black = ktui::Color.Rgb { 8, 8, 8 };
        let gray = ktui::Color.Rgb { 68, 68, 68 };
        let labels = [" H/← ", " Left ", " L/→ ", " Right ", " K/↑ ", " Up ", " J/↓ ", " Down ", " D/Del ", " Destroy ", " Q/Esc ", " Quit "];
        var keys: ktui::Span[>..] = [];
        for label, i in labels {
            keys.push(ktui::styled_span(label, if i % 2 == 0 { ktui::styled(black).on(gray) } else { ktui::styled(gray).on(black) }));
        }
        frame.render_widget(ktui::spanned_line(keys).aligned_line(ktui::Alignment.Center)
            .patch_style(ktui::styled(ktui::Color.Indexed { 236 }).on(ktui::Color.Indexed { 232 })), rows[2]);
        destroy(frame, app);
    }
}

fn main() {
    var app = Demo { .. };
    for arg in args() {
        if arg == "--snapshot" {
            var t = ktui::Terminal { .. };
            ktui::terminal(t, 90, 30);
            defer t.restore();
            let markers = ["cooking up", "Ingredient", "Inbox", "Traceroute bad.horse", "Downloading: 0%"];
            for i in 5 {
                assert(render(t, app) && ktui::contains_bytes(t.current.render_to_string(), markers[i]));
                handle(app, ktui::KeyCode.Down);
                assert(app.selected[i] == 1 && render(t, app));
                handle(app, ktui::KeyCode.Tab);
            }
            assert(ktui::contains_bytes(t.current.render_to_string(), "Downloading: 3%"));
            // Reusing the drop stream must match a fresh replay even when
            // switching tabs, skipping frames or rewinding the clock.
            var reference = ktui::Terminal { .. };
            ktui::terminal(reference, 81, 18);
            defer reference.restore();
            t.resize_terminal(ktui::Size { 81, 18 });
            var animation = Demo { .. };
            for count, i in [120, 150, 220, 300, 301, 360, 480, 200] {
                animation.destroy = count;
                animation.tab = i % 5;
                var fresh = Demo { tab: i % 5, destroy: count, .. };
                assert(render(t, animation) && render(reference, fresh));
                for j in (81 * 18) {
                    assert(ktui::same_cell(t.current, t.current.content[j], reference.current, reference.current.content[j]));
                }
            }
            t.resize_terminal(ktui::Size { 1, 2 });
            assert(render(t, animation));
            print("demo2 snapshot passed");
            return;
        }
    }
    let today, valid = ktui::local_date();
    if valid { app.today = today; }
    let options = ktui::fixed_options(ktui::rect(0, 0, 81, 18));
    let ok = ktui::run_with_options(options) { t =>
        var success = ktui::native_write("\x1b[?1049h") == 1;
        while success {
            if app.destroy > 0 { app.destroy = t.frame_count as i64; }
            if !render(t, app) { success = false; break; }
            let event, status = ktui::poll_event_checked(20);
            if status == ktui::ReadStatus.InputError { success = false; break; }
            if status == ktui::ReadStatus.Timeout { continue; }
            match event {
                Key k => {
                    if k.key.kind != ktui::KeyEventKind.Press { continue; }
                    if k.key.code == ktui::KeyCode.Esc || k.key.code.is_char('q') { break; }
                    handle(app, k.key.code);
                },
                _ => {},
            }
        }
        if ktui::native_write("\x1b[?25h\x1b[?1049l") != 1 { success = false; }
        success
    };
    if !ok { print("terminal unavailable"); }
}
