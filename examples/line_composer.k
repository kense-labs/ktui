// Add a gutter to each visual row while keeping style and alignment.
import ktui from "..";
import os;

struct View { wrap: bool = true, offset: i64 = 0 }

fn paint(rows: ktui::LineComposer&, frame: ktui::Frame&) {
    let area = frame.area();
    for i in (area.height as i64 - 1) {
        let y = area.y + i + 1;
        let ok = rows.next_line() { row =>
            var label: u8[>..] = [];
            format(label, i + 1);
            frame.render_widget(ktui::styled_span(label, ktui::style().dim()), ktui::rect(area.x, y, 2, 1));
            frame.render_widget(row, ktui::rect(area.x + 3, y, area.width - 3, 1));
        };
        if !ok { break; }
    }
}

fn draw(view: View, frame: ktui::Frame&) {
    let area = frame.area();
    if area.is_empty() { return; }
    var status: u8[>..] = [];
    if view.wrap { status.append("Wrap"); } else { format(status, "Clip ", view.offset); }
    status.append("  w toggle  h/l scroll  q exit");
    frame.render_widget(ktui::styled_line(status, ktui::style().reversed()), ktui::rect(area.x, area.y, area.width, 1));
    if area.width <= 3 || area.height <= 1 { return; }
    let parts = [ktui::span("alpha beta "), ktui::styled_span("gamma", ktui::style().bold())];
    let lines = [ktui::spanned_line(parts), ktui::raw_line("界面"), ktui::raw_line("end").aligned_line(ktui::Alignment.Right)];
    let text = ktui::text_from_lines(lines);
    if view.wrap {
        var rows = ktui::word_wrapper(text, area.width - 3, true);
        rows.paint(frame);
    } else {
        var rows = ktui::line_truncator(text, area.width - 3);
        rows.set_horizontal_offset(view.offset);
        rows.paint(frame);
    }
}

fn main() {
    var view = View { .. };
    for arg in args() {
        if arg == "--snapshot" {
            var t = ktui::Terminal { .. };
            t.terminal(16, 5);
            defer t.restore();
            assert(t.draw() { f => view.draw(f); });
            assert(t.current.symbol_at(3, 2) == "g" && t.current.cell(3, 2).style.has_modifier(ktui::BOLD));
            view.wrap = false;
            view.offset = 1;
            assert(t.draw() { f => view.draw(f); });
            assert(t.current.symbol_at(3, 1) == "l" && t.current.symbol_at(3, 2) == "界");
            assert(t.current.symbol_at(13, 3) == "e" && t.current.symbol_at(0, 4) == " ");
            print("line composer snapshot passed");
            return;
        }
    }
    let ok = ktui::run() { t =>
        var success = true;
        loop {
            let drawn = t.draw() { f => view.draw(f); };
            if !drawn { success = false; break; }
            let event, status = ktui::poll_event_checked();
            if status == ktui::ReadStatus.InputError { success = false; break; }
            match event {
                Key k => {
                    if k.key.kind == ktui::KeyEventKind.Release { continue; }
                    if k.key.code.is_char('q') || k.key.code == ktui::KeyCode.Esc { break; }
                    if k.key.code.is_char('w') { view.wrap = !view.wrap; }
                    if !view.wrap && k.key.code.is_char('h') && view.offset > 0 { view.offset--; }
                    if !view.wrap && k.key.code.is_char('l') && view.offset < 16 { view.offset++; }
                },
                _ => {},
            }
        }
        success
    };
    if !ok { print("terminal unavailable"); }
}
