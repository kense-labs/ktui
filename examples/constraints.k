// Constraint combinations and navigation from ratatui's constraints example.
// See RATATUI-LICENSE.txt.
import ktui from "..";
import os;
import terminal_theme;

let LABELS = ["  Min  ", "  Max  ", "  Length  ", "  Percentage  ", "  Ratio  ", "  Fill  "];
let COUNTS = [5, 5, 4, 5, 4, 2];
struct State { tab: i64 = 0, offset: i64 = 0, indexed: bool = false }

fn theme_color(index: i64, indexed: bool) -> ktui::Color {
    if indexed {
        let codes: u8[7] = [24, 25, 67, 18, 17, 16, 252];
        return ktui::Color.Indexed { index: codes[index] };
    }
    let colors = [ktui::TAILWIND_BLUE.c900, ktui::TAILWIND_BLUE.c800,
        ktui::TAILWIND_SLATE.c700, ktui::TAILWIND_SLATE.c800, ktui::TAILWIND_SLATE.c900,
        ktui::TAILWIND_SLATE.c950, ktui::TAILWIND_SLATE.c200];
    return colors[index];
}

fn navigate(state: State&, key: ktui::KeyCode) {
    let last = (COUNTS[state.tab] - 1) * 4;
    if key == ktui::KeyCode.Right || key.is_char('l') {
        if state.tab < 5 { state.tab++; }
        state.offset = 0;
    } else if key == ktui::KeyCode.Left || key.is_char('h') {
        if state.tab > 0 { state.tab--; }
        state.offset = 0;
    } else if key == ktui::KeyCode.Up || key.is_char('k') {
        if state.offset > 0 { state.offset--; }
    } else if key == ktui::KeyCode.Down || key.is_char('j') {
        if state.offset < last { state.offset++; }
    } else if key == ktui::KeyCode.Home || key.is_char('g') { state.offset = 0; }
    else if key == ktui::KeyCode.End || key.is_char('G') { state.offset = last; }
}

fn illustration(buf: ktui::Buffer&, area: ktui::Rect, cs: const ktui::Constraint[:], indexed: bool) {
    let parts = ktui::split_horizontal(area, cs);
    for c, i in cs {
        var text: u8[>..] = [];
        let index = match c {
            Min m => { format(text, "Min(", m.value, ")"); 0 },
            Max m => { format(text, "Max(", m.value, ")"); 1 },
            Length m => { format(text, "Length(", m.value, ")"); 2 },
            Percentage m => { format(text, "Percentage(", m.value, ")"); 3 },
            Ratio m => { format(text, "Ratio(", m.numerator, ", ", m.denominator, ")"); 4 },
            Fill m => { format(text, "Fill(", m.weight, ")"); 5 },
        };
        let bg = theme_color(index, indexed);
        let panel = ktui::bordered().with_border_type(ktui::BorderType.QuadrantOutside)
            .with_border_style(ktui::fg(ktui::reset_style(), bg).reversed())
            .with_block_style(ktui::styled(ktui::Color.White).on(bg));
        format(text, "\n", parts[i].width, " px");
        var para = ktui::paragraph(text).with_paragraph_block(panel);
        para.text.alignment = ktui::Alignment.Center;
        ktui::render_paragraph(buf, parts[i], para);
    }
}

fn examples(buf: ktui::Buffer&, state: State) {
    let indexed = state.indexed;
    // The upstream demo reserves a trailing blank row of four cells for
    // every tab except Length. Short viewports squeeze the rows together.
    let count = COUNTS[state.tab] + (if state.tab == 2 { 0 } else { 1 });
    let heights = [ktui::length(4); 6];
    let rows = ktui::split_vertical(buf.area, heights[..count]);
    match state.tab {
        0 => { for i in 5 { illustration(buf, rows[i], [ktui::percentage(100), ktui::constraint_min(i * 20)], indexed); } },
        1 => { for i in 5 { illustration(buf, rows[i], [ktui::percentage(0), ktui::constraint_max(i * 20)], indexed); } },
        2 => {
            illustration(buf, rows[0], [ktui::length(20), ktui::length(20)], indexed);
            illustration(buf, rows[1], [ktui::length(20), ktui::constraint_min(20)], indexed);
            illustration(buf, rows[2], [ktui::length(20), ktui::constraint_max(20)], indexed);
        },
        3 => {
            illustration(buf, rows[0], [ktui::percentage(75), ktui::fill(0)], indexed);
            illustration(buf, rows[1], [ktui::percentage(25), ktui::fill(0)], indexed);
            illustration(buf, rows[2], [ktui::percentage(50), ktui::constraint_min(20)], indexed);
            illustration(buf, rows[3], [ktui::percentage(0), ktui::constraint_max(0)], indexed);
            illustration(buf, rows[4], [ktui::percentage(0), ktui::fill(0)], indexed);
        },
        4 => {
            let q = ktui::ratio(1, 4);
            illustration(buf, rows[0], [ktui::ratio(1, 2), ktui::ratio(1, 2)], indexed);
            illustration(buf, rows[1], [q, q, q, q], indexed);
            illustration(buf, rows[2], [ktui::ratio(1, 2), ktui::ratio(1, 3), q], indexed);
            illustration(buf, rows[3], [ktui::ratio(1, 2), ktui::percentage(25), ktui::length(10)], indexed);
        },
        _ => {
            illustration(buf, rows[0], [ktui::fill(), ktui::fill(2), ktui::fill(3)], indexed);
            illustration(buf, rows[1], [ktui::fill(), ktui::percentage(50), ktui::fill()], indexed);
        },
    }
}

fn render(t: ktui::Terminal&, state: State) -> bool {
    t.draw() { frame =>
        let area = frame.area();
        let rows = ktui::vertical([ktui::length(3), ktui::length(3), ktui::fill(0)]).split(area);
        var titles: ktui::Line[>..] = [];
        for label, i in LABELS {
            titles.push(ktui::styled_line(label, ktui::styled(theme_color(6, state.indexed)).on(theme_color(i, state.indexed))));
        }
        let hints = [ktui::styled_line("Constraints ", ktui::style().bold()),
            ktui::raw_line(" Use h l or ◄ ► to change tab and j k or ▲ ▼  to scroll")];
        frame.render_widget(ktui::tabs(titles).with_tabs_padding("", "").with_tabs_divider(" ")
            .with_tabs_block(ktui::new_block().with_titles(hints)).select_tab(state.tab), rows[0]);
        if rows[1].height > 1 {
            var label: u8[>..] = [];
            format(label, area.width, " px");
            let padding = (area.width as i64) - label.len / 2 - label.len;
            let space = if padding > 0 { padding } else { 0 };
            var axis: u8[>..] = [];
            axis.push('<');
            for i in (space / 2) { axis.push('-'); }
            axis.append(label);
            for i in (space - space / 2) { axis.push('-'); }
            axis.push('>');
            let rule = ktui::rect(area.x, rows[1].y + 1, area.width, 1);
            let pieces = [ktui::styled_span(axis, ktui::styled(ktui::Color.DarkGray))];
            let lines = [ktui::spanned_line(pieces).aligned_line(ktui::Alignment.Center)];
            frame.render_widget(ktui::paragraph_from_text(ktui::text_from_lines(lines)), rule);
        }
        let demo = rows[2];
        let height = COUNTS[state.tab] * 4;
        let scroll = state.offset > 0 || height > demo.height;
        if !demo.is_empty() {
            let width = if scroll { demo.width - 1 } else { demo.width as i64 };
            var buf = ktui::buffer(ktui::rect(0, 0, width, height + (if demo.height < 4 { demo.height as i64 } else { 4 })));
            examples(buf, state);
            for y in demo.height {
                if y + state.offset >= height { break; }
                for x in width {
                    frame.buffer.set_cell(demo.x + x, demo.y + y, buf.cell(x, y + state.offset));
                }
            }
            if scroll {
                frame.render_widget(ktui::Scrollbar { position: state.offset as u64, content_length: (height - 4) as u64, .. }, demo);
            }
        }
    }
}

fn main() {
    var state = State { .. };
    var program: u8[>..] = [];
    var version: u8[>..] = [];
    env("TERM_PROGRAM", program);
    env("TERM_PROGRAM_VERSION", version);
    state.indexed = !terminal_theme::true_color(program, version);
    for arg in args() {
        if arg == "--snapshot" {
            assert(!terminal_theme::true_color("Apple_Terminal", "464.2") && terminal_theme::true_color("Apple_Terminal", "465"));
            var t = ktui::Terminal { .. };
            ktui::terminal(t, 81, 14);
            defer t.restore();
            for i in 6 {
                assert(state.tab == i && state.offset == 0 && render(t, state));
                assert(t.current.cell(2, 1).style.effective_modifiers() == (if i == 0 { ktui::REVERSED } else { 0 }));
                navigate(state, ktui::KeyCode.End);
                assert(state.offset == (COUNTS[i] - 1) * 4 && render(t, state));
                navigate(state, ktui::KeyCode.Right);
            }
            assert(ktui::contains_bytes(t.current.render_to_string(), "Fill(1)"));
            for width in 2 {
                t.resize_terminal(ktui::Size { width as u16, 8 });
                assert(render(t, state));
            }
            print("constraints snapshot passed");
            return;
        }
    }
    let ok = ktui::run() { t =>
        var success = true;
        loop {
            if !render(t, state) { success = false; break; }
            let event, status = ktui::poll_event_checked();
            if status == ktui::ReadStatus.InputError { success = false; break; }
            match event {
                Key k => {
                    if k.key.kind != ktui::KeyEventKind.Press { continue; }
                    if k.key.code == ktui::KeyCode.Esc || k.key.code.is_char('q') { break; }
                    navigate(state, k.key.code);
                },
                _ => {},
            }
        }
        success
    };
    if !ok { print("terminal unavailable"); }
}
