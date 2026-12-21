// Layout and gauge interactions adapted from ratatui. See RATATUI-LICENSE.txt.
import ktui from "..";
import flex_data;
import os;
import terminal_theme;

let MODES = [ktui::Flex.Legacy, ktui::Flex.Start, ktui::Flex.Center, ktui::Flex.End,
    ktui::Flex.SpaceAround, ktui::Flex.SpaceEvenly, ktui::Flex.SpaceBetween];
let NAMES = ["Legacy", "Start", "Center", "End", "SpaceAround", "SpaceEvenly", "SpaceBetween"];
struct Item { kind: i64 = 2, value: i64 = 20 }
struct App {
    demo:    i64, index: i64 = 0, spacing: i64 = 0, offset: i64 = 0,
    started: bool            = false, columns: i64 = 0, progress: f64 = 0.0, indexed: bool = false,
    items:   Item[>..]       = [],
}
fn init_app(demo: i64) -> App {
    var app = App { demo: demo, .. };
    for i in 3 { app.items.push(Item { .. }); }
    app
}
fn bound(v: i64, low: i64, high: i64) -> i64 {
    if v < low { low } else if v > high { high } else { v }
}
fn measure(item: Item) -> ktui::Constraint {
    let v = item.value;
    match item.kind {
        0 => ktui::constraint_min(v), 1 => ktui::constraint_max(v), 2 => ktui::length(v),
        3 => ktui::percentage(v), 4 => ktui::ratio(1, v), _ => ktui::fill(v),
    }
}
fn handle(a: App&, key: ktui::KeyCode) {
    if a.demo == 2 {
        if key == ktui::KeyCode.Enter || key.is_char(' ') { a.started = true; }
        return;
    }
    let n = if a.demo == 1 { MODES.len } else { a.items.len };
    let up = key == ktui::KeyCode.Up || key.is_char('k');
    let down = key == ktui::KeyCode.Down || key.is_char('j');
    if key.is_char('+') { a.spacing = bound(a.spacing + 1, -32768, if a.demo == 1 { 65535 } else { 32767 }); }
    else if key.is_char('-') { a.spacing = bound(a.spacing - 1, if a.demo == 1 { 0 } else { -32768 }, 65535); }
    else if key.is_char('h') || key == ktui::KeyCode.Left { if a.index > 0 { a.index--; } else if a.demo == 0 && n > 0 { a.index = n - 1; } }
    else if key.is_char('l') || key == ktui::KeyCode.Right { if a.index + 1 < n { a.index++; } else if a.demo == 0 { a.index = 0; } }
    else if a.demo == 1 {
        let height, last = flex_height();
        if up && a.offset > 0 { a.offset--; }
        if down && a.offset < last { a.offset++; }
        if key.is_char('g') || key == ktui::KeyCode.Home { a.offset = 0; }
        if key.is_char('G') || key == ktui::KeyCode.End { a.offset = last; }
    } else if key.is_char('a') || key.is_char('x') {
        var items: Item[>..] = [];
        let add = key.is_char('a');
        if add && n == 0 { items.push(Item { .. }); }
        for item, i in a.items {
            if i != a.index || add { items.push(item); }
            if i == a.index && add { items.push(Item { .. }); }
        }
        a.items = copy(items);
        if add && n > 0 { a.index++; }
        if !add && a.index > 0 { a.index--; }
    } else if n > 0 {
        let i = a.index;
        if up || down {
            a.items[i].value = bound(a.items[i].value + (if up { 1 } else { -1 }), 0, if a.items[i].kind == 4 { 4294967295 } else { 65535 });
        }
        for j in 6 {
            if key.is_char(('1' + j) as u32) { a.items[i] = Item { kind: j, value: if j == 4 { 5 } else { 20 } }; }
        }
    }
}
fn description_height(desc: const u8[:]) -> i64 {
    if desc.len == 0 { return 0; }
    var h = 1;
    for ch in desc { if ch == '\n' { h++; } }
    return h;
}

fn flex_height() -> i64, i64 {
    var height = 0;
    var last = 0;
    for desc in flex_data::DESCRIPTIONS {
        last = height;
        height += description_height(desc) + 4;
    }
    return height, last;
}

fn flex_row(buf: ktui::Buffer&, a: const App&, cs: const ktui::Constraint[:]) {
    let parts, gaps = ktui::horizontal(cs).with_flex(MODES[a.index]).with_spacing(a.spacing).split_with_spacers(buf.area);
    let ansi: u8[6] = [24, 25, 67, 18, 17, 16];
    let colors = [ktui::TAILWIND_BLUE.c900, ktui::TAILWIND_BLUE.c800, ktui::TAILWIND_SLATE.c700,
        ktui::TAILWIND_SLATE.c800, ktui::TAILWIND_SLATE.c900, ktui::TAILWIND_SLATE.c950];
    for c, i in cs {
        if parts[i].is_empty() { continue; }
        var text: u8[>..] = [];
        let kind = match c {
            Min v => { format(text, "Min(", v.value, ")"); 0 },
            Max v => { format(text, "Max(", v.value, ")"); 1 },
            Length v => { format(text, "Length(", v.value, ")"); 2 },
            Percentage v => { format(text, "Percentage(", v.value, ")"); 3 },
            Ratio v => { format(text, "Ratio(", v.numerator, ", ", v.denominator, ")"); 4 },
            Fill v => { format(text, "Fill(", v.weight, ")"); 5 },
        };
        format(text, "\n", parts[i].width, " px");
        let color: ktui::Color = if a.indexed { ktui::Color.Indexed { ansi[kind] } } else { colors[kind] };
        let panel = ktui::bordered().with_border_type(ktui::BorderType.QuadrantOutside)
            .with_border_style(ktui::fg(ktui::reset_style(), color).reversed())
            .with_block_style(ktui::styled(ktui::Color.White).on(color));
        ktui::render_paragraph(buf, parts[i], centered_text(text).with_paragraph_block(panel));
    }
    let gray = ktui::fg(ktui::reset_style(), ktui::Color.DarkGray);
    let corners = ktui::BorderSet { " ", " ", " ", " ", "┌", "┐", "└", "┘" };
    for gap in gaps {
        if gap.is_empty() { continue; }
        if gap.width > 1 {
            ktui::render_block(buf, gap, ktui::bordered().with_border_set(corners).with_border_style(gray));
        } else {
            ktui::render_paragraph(buf, gap, ktui::paragraph("\n│\n│\n").with_paragraph_style(gray));
        }
        var label: u8[>..] = [];
        if gap.width > 4 { format(label, gap.width, " px"); }
        else if gap.width > 2 { format(label, gap.width); }
        buf.set_style(gap, gray);
        ktui::render_paragraph(buf, ktui::rect(gap.x, gap.y + 2, gap.width, 1), centered_text(label).with_paragraph_style(gray));
    }
}

fn flex_view(frame: ktui::Frame&, a: const App&) {
    let rows = ktui::split_vertical(frame.area(), [ktui::length(3), ktui::length(1), ktui::fill(0)]);
    let hints = [ktui::styled_line("Flex Layouts ", ktui::style().bold()),
        ktui::raw_line(" Use ◄ ► to change tab, ▲ ▼  to scroll, - + to change spacing ")];
    let labels = [" Legacy ", " Start ", " Center ", " End ", " SpaceAround ", " SpaceEvenly ", " SpaceBetween "];
    let colors = [ktui::TAILWIND_ORANGE.c400, ktui::TAILWIND_SKY.c400, ktui::TAILWIND_SKY.c300,
        ktui::TAILWIND_SKY.c200, ktui::TAILWIND_INDIGO.c500, ktui::TAILWIND_INDIGO.c400, ktui::TAILWIND_INDIGO.c300];
    let ansi: u8[7] = [173, 74, 116, 152, 68, 104, 146];
    var titles: ktui::Line[>..] = [];
    for label, i in labels {
        let color: ktui::Color = if a.indexed { ktui::Color.Indexed { ansi[i] } } else { colors[i] };
        titles.push(ktui::styled_line(label, ktui::styled(color).on(ktui::Color.Black)));
    }
    frame.render_widget(ktui::tabs(titles).with_tabs_block(ktui::new_block().with_titles(hints))
        .with_tabs_padding("", "").with_tabs_divider(" ").select_tab(a.index), rows[0]);
    let demo = rows[2];
    let height, last = flex_height();
    let scroll = a.offset > 0 || height > demo.height;
    let width: i64 = if scroll && demo.width > 0 { demo.width - 1 } else { demo.width };
    var label: u8[>..] = [];
    format(label, width, " px");
    if a.spacing > 0 { format(label, " (gap: ", a.spacing, " px)"); }
    let padding = bound(width - 2 - label.len, 0, width);
    var axis: u8[>..] = [];
    axis.push('<');
    for i in (padding / 2) { axis.push('-'); }
    axis.append(label);
    for i in (padding - padding / 2) { axis.push('-'); }
    axis.push('>');
    let spans = [ktui::styled_span(axis, ktui::styled(ktui::Color.DarkGray))];
    let lines = [ktui::spanned_line(spans).aligned_line(ktui::Alignment.Center)];
    frame.render_widget(ktui::paragraph_from_text(ktui::text_from_lines(lines)), rows[1]);
    if demo.is_empty() { return; }
    // Only materialize a single four-line illustration, including when
    // the top or bottom of that illustration is outside the viewport.
    var scratch = ktui::buffer(ktui::rect(0, 0, width, 4));
    let fg: ktui::Color = if a.indexed { ktui::Color.Indexed { 109 } } else { ktui::TAILWIND_SLATE.c400 };
    var y = -a.offset;
    for desc, i in flex_data::DESCRIPTIONS {
        if y >= demo.height { break; }
        let h = description_height(desc);
        if y + h + 4 <= 0 { y += h + 4; continue; }
        if h > 0 {
            var start = 0;
            for end in (desc.len + 1) {
                if end < desc.len && desc[end] != '\n' { continue; }
                if y >= 0 && y < demo.height {
                    var text: u8[>..] = [];
                    format(text, "// ", desc[start..end]);
                    frame.buffer.set_stringn(demo.x, demo.y + y, text, width, ktui::styled(fg).italic());
                }
                y++;
                start = end + 1;
            }
        }
        if y >= demo.height { break; }
        scratch.reset();
        flex_row(scratch, a, flex_data::constraints(i));
        for j in 4 {
            if y + j < 0 || y + j >= demo.height { continue; }
            for x in width { frame.buffer.set_cell(demo.x + x, demo.y + y + j, scratch.cell(x, j)); }
        }
        y += 4;
    }
    if scroll {
        frame.render_widget(ktui::Scrollbar { position: a.offset as u64, content_length: last as u64, .. }, demo);
    }
}

let NORMAL = [ktui::TAILWIND_BLUE.c800, ktui::TAILWIND_BLUE.c900, ktui::TAILWIND_SLATE.c700,
    ktui::TAILWIND_SLATE.c800, ktui::TAILWIND_SLATE.c900, ktui::TAILWIND_SLATE.c950];
let LIGHT = [ktui::TAILWIND_SKY.c600, ktui::TAILWIND_SKY.c700, ktui::TAILWIND_STONE.c500,
    ktui::TAILWIND_STONE.c600, ktui::TAILWIND_STONE.c700, ktui::TAILWIND_STONE.c800];
let KINDS = ["Min", "Max", "Length", "Percentage", "Ratio", "Fill"];

fn width_label(out: u8[>..]&, width: i64, available: i64) {
    var digits: u8[>..] = [];
    format(digits, width);
    if digits.len < available { out.append(digits); }
    if digits.len + 3 < available { out.append(" px"); }
}

fn centered_text(text: const u8[:]) -> ktui::Paragraph {
    ktui::paragraph_from_text(ktui::raw_text(text).aligned_text(ktui::Alignment.Center))
}

fn constraint_box(f: ktui::Frame&, rect: ktui::Rect, item: Item, selected: bool, legend: bool) {
    if rect.is_empty() { return; }
    let active = if selected { LIGHT[item.kind] } else { NORMAL[item.kind] };
    let color = if legend || rect.height <= 2 { active } else { NORMAL[item.kind] };
    let style = ktui::styled(ktui::TAILWIND_SLATE.c200).on(color);
    if rect.height == 1 { f.buffer.set_style(rect, style); return; }
    let panel = ktui::bordered().with_border_type(ktui::BorderType.QuadrantOutside)
        .with_border_style(ktui::fg(ktui::reset_style(), color).reversed());
    if rect.height == 2 { f.render_widget(panel, rect); return; }
    var label: u8[>..] = [];
    format(label, KINDS[item.kind], "(");
    if item.kind == 4 { label.append("1, "); }
    format(label, item.value, ")\n");
    width_label(label, rect.width, (rect.width as i64) - 2);
    f.render_widget(centered_text(label).with_paragraph_style(style)
        .with_paragraph_block(panel.with_block_style(style)), rect);
    if !legend {
        f.buffer.set_style(ktui::rect(rect.x, rect.bottom() - 1, rect.width, 1), ktui::styled(active));
    }
}

fn spacer(f: ktui::Frame&, rect: ktui::Rect) {
    if rect.is_empty() || rect.height == 1 { return; }
    let edge = ktui::styled(ktui::TAILWIND_SLATE.c600);
    let style = ktui::styled(ktui::TAILWIND_SLATE.c500);
    if rect.width > 1 {
        let corners = ktui::BorderSet { " ", " ", " ", " ", "┌", "┐", "└", "┘" };
        f.render_widget(ktui::bordered().with_border_set(corners).with_border_style(edge), rect);
    } else {
        f.render_widget(ktui::paragraph("\n│\n│\n").with_paragraph_style(edge), rect);
    }
    if rect.height >= 3 && rect.width >= 6 {
        f.render_widget(ktui::spanned_line([ktui::styled_span("Spacer", style)]).aligned_line(ktui::Alignment.Center),
            ktui::rect(rect.x, rect.y + 1, rect.width, 1));
    }
    if rect.height >= 4 {
        var label: u8[>..] = [];
        width_label(label, rect.width, rect.width);
        f.render_widget(ktui::styled_line(label, style).aligned_line(ktui::Alignment.Center),
            ktui::rect(rect.x, rect.y + 2, rect.width, 1));
    }
}

fn editor(f: ktui::Frame&, a: const App&) {
    let rows = ktui::split_vertical(f.area(), [ktui::length(2), ktui::length(2), ktui::length(1), ktui::length(1), ktui::fill()]);
    let text = ktui::styled(ktui::TAILWIND_SLATE.c200);
    f.render_widget(ktui::spanned_line([ktui::styled_span("Constraint Explorer", text.bold())]).aligned_line(ktui::Alignment.Center), rows[0]);
    f.render_widget(centered_text("◄ ►: select, ▲ ▼: edit, 1-6: swap, a: add, x: delete, q/Esc: quit, +/-: spacing")
        .with_paragraph_style(ktui::styled(ktui::TAILWIND_SLATE.c400)).with_wrap(), rows[1]);
    let keys = ["  1: Min  ", "  2: Max  ", "  3: Length  ", "  4: Percentage  ", "  5: Ratio  ", "  6: Fill  "];
    var spans: ktui::Span[>..] = [];
    for key, i in keys {
        if i > 0 { spans.push(ktui::span(" ")); }
        spans.push(ktui::styled_span(key, text.on(NORMAL[i])));
    }
    let lines = [ktui::spanned_line(spans).aligned_line(ktui::Alignment.Center)];
    f.render_widget(ktui::paragraph_from_text(ktui::text_from_lines(lines)).with_wrap(), rows[2]);
    let sections = ktui::vertical([ktui::length(3), ktui::fill()]).with_spacing(1).split(rows[4]);
    var cs: ktui::Constraint[>..] = [];
    for item in a.items { cs.push(ktui::fill()); }
    let legend = ktui::split_horizontal(sections[0], cs);
    for item, i in a.items {
        constraint_box(f, legend[i], item, a.index == i, true);
        cs[i] = item.measure();
    }
    let width: i64 = sections[1].width;
    var label: u8[>..] = [];
    format(label, width, " px");
    if a.spacing > 0 { format(label, " (gap: ", a.spacing, " px)"); }
    if a.spacing < 0 { format(label, " (overlap: ", -a.spacing, " px)"); }
    let padding = bound(width - 2 - label.len, 0, width);
    var axis: u8[>..] = [];
    axis.push('<');
    for i in (padding / 2) { axis.push('-'); }
    axis.append(label);
    for i in (padding - padding / 2) { axis.push('-'); }
    axis.push('>');
    let groups = ktui::split_vertical(sections[1], [ktui::length(7); 7]);
    for mode, i in [0, 1, 2, 3, 6, 4, 5] {
        if groups[i].is_empty() { continue; }
        let parts = ktui::split_vertical(groups[i], [ktui::length(1), ktui::constraint_max(1), ktui::length(4)]);
        var title: u8[>..] = [];
        format(title, "Flex::", NAMES[mode]);
        f.render_widget(ktui::spanned_line([ktui::styled_span(title, ktui::style().bold())]), parts[0]);
        f.render_widget(centered_text(axis).with_paragraph_style(ktui::styled(ktui::TAILWIND_SLATE.c500)), parts[1]);
        let boxes, gaps = ktui::horizontal(cs).with_flex(MODES[mode]).with_spacing(a.spacing).split_with_spacers(parts[2]);
        for item, j in a.items { constraint_box(f, boxes[j], item, j == a.index, false); }
        for gap in gaps { spacer(f, gap); }
    }
}

fn advance(a: App&, width: i64) {
    if !a.started { return; }
    a.columns = bound(a.columns + 1, 0, width);
    let next = a.progress + 0.1;
    a.progress = if next < 40.0 { 40.0 } else if next > 100.0 { 100.0 } else { next };
}

fn decimal_label(out: u8[>..]&, value: f64) {
    // Of the exact decimal ties ending in .05, .15, ..., .95, only
    // .25 and .75 are binary fractions. Only .25 needs rounding down.
    let whole = value as! i64;
    if value == whole + 0.25 { format(out, whole, ".2"); }
    else { format_flt(out, value, 1); }
}

fn gauges(frame: ktui::Frame&, a: const App&) {
    let area = frame.area();
    let parts = ktui::split_vertical(area, [ktui::length(2), ktui::constraint_min(0), ktui::length(1)]);
    let quarter = ktui::ratio(1, 4);
    let rows = ktui::split_vertical(parts[1], [quarter, quarter, quarter, quarter]);
    let center = ktui::Alignment.Center;
    let label_style = ktui::styled(if a.indexed { ktui::Color.Gray } else { ktui::TAILWIND_SLATE.c200 });
    frame.render_widget(ktui::paragraph_from_text(ktui::raw_text("Ratatui Gauge Example").aligned_text(center))
        .with_paragraph_style(label_style.bold()), parts[0]);
    frame.render_widget(ktui::paragraph_from_text(ktui::raw_text("Press ENTER to start").aligned_text(center))
        .with_paragraph_style(label_style.bold()), parts[2]);
    let w = bound(area.width, 1, 65535);
    let cols = bound(a.columns, 0, w);
    let ratio = cols * 100.0 / w;
    let titles = ["Gauge with percentage", "Gauge with ratio and custom label",
        "Gauge with ratio (no unicode)", "Gauge with ratio (unicode)"];
    let rgb = [ktui::TAILWIND_RED.c800, ktui::TAILWIND_GREEN.c800, ktui::TAILWIND_BLUE.c800, ktui::TAILWIND_ORANGE.c800];
    let fallback = [ktui::Color.Red, ktui::Color.Green, ktui::Color.Blue, ktui::Color.Indexed { index: 208 }];
    var custom: u8[>..] = [];
    decimal_label(custom, ratio);
    custom.append("/100");
    var percent: u8[>..] = [];
    decimal_label(percent, a.progress);
    percent.push('%');
    for title, i in titles {
        let panel = ktui::Block { .. }.with_padding(ktui::vertical_padding(1))
            .with_title(ktui::raw_line(title).aligned_line(center)).with_block_style(label_style);
        var g = ktui::new_gauge(a.progress / 100.0).with_label(percent);
        if i == 0 { g = ktui::gauge_percent(cols * 100 / w); }
        if i == 1 {
            g = ktui::new_gauge(ratio / 100.0).with_label(ktui::styled_span(custom, label_style.bold().italic()));
        }
        let color = if a.indexed { fallback[i] } else { rgb[i] };
        frame.render_widget(g.with_unicode(i == 3).with_gauge_style(ktui::styled(color))
            .with_gauge_block(panel), rows[i]);
    }
}
fn view(t: ktui::Terminal&, a: App&) -> bool {
    t.draw() { frame =>
        if a.demo == 2 { gauges(frame, a); }
        else if a.demo == 0 { editor(frame, a); }
        else { flex_view(frame, a); }
    }
}
fn main() {
    var demo = 0;
    for arg in args() {
        if arg == "flex" { demo = 1; }
        if arg == "gauge" { demo = 2; }
        if arg == "--snapshot" {
            var t = ktui::Terminal { .. };
            ktui::terminal(t, 90, 26);
            for i in 3 {
                var a = init_app(i);
                assert(view(t, a));
                a.handle(ktui::KeyCode.Right);
                a.handle(ktui::KeyCode.Up);
                a.handle(ktui::KeyCode.Enter);
                a.advance(90);
                assert(view(t, a));
                if i == 0 { assert(ktui::contains_bytes(t.current.render_to_string(), "Length(21)")); }
                if i == 1 { assert(ktui::contains_bytes(t.current.render_to_string(), "Start")); }
                if i == 2 { assert(ktui::contains_bytes(t.current.render_to_string(), "40.0%")); }
            }
            print("explorer snapshots passed");
            return;
        }
    }
    var a = init_app(demo);
    if demo == 1 { ktui::init_layout_cache(flex_data::DESCRIPTIONS.len * MODES.len * 100); }
    var program: u8[>..] = [];
    var version: u8[>..] = [];
    env("TERM_PROGRAM", program);
    env("TERM_PROGRAM_VERSION", version);
    a.indexed = !terminal_theme::true_color(program, version);
    let ok = ktui::run() { t =>
        var success = true;
        loop {
            if !view(t, a) { success = false; break; }
            let event, status = ktui::poll_event_checked(if a.started { 50 } else { -1 });
            if status == ktui::ReadStatus.InputError { success = false; break; }
            if status == ktui::ReadStatus.Timeout {
                a.advance(t.current.area.width);
                continue;
            }
            match event {
                Key k => {
                    if k.key.kind == ktui::KeyEventKind.Release || (demo != 2 && k.key.kind != ktui::KeyEventKind.Press) { continue; }
                    if k.key.code == ktui::KeyCode.Esc || k.key.code.is_char('q') { break; }
                    a.handle(k.key.code);
                },
                _ => {},
            }
            a.advance(t.current.area.width);
        }
        success
    };
    if !ok { print("terminal unavailable"); }
}
