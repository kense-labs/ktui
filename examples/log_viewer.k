// Keep the log independent of the short-lived strings used to populate it.
import ktui from "..";
import os;

fn append_entry(doc: ktui::OwnedText&) {
    var label: u8[>..] = [];
    format(label, "Entry ", doc.lines.len + 1);
    doc.push_line(ktui::styled_line(label, ktui::style().bold()));
    doc.push_span(ktui::styled_span("  ready", ktui::styled(ktui::Color.Green)));
}

struct View { first: i64 = 0, last: i64 = 0, follow: bool = false }

fn draw(view: View&, doc: const ktui::OwnedText&, frame: ktui::Frame&) {
    let area = frame.area();
    if area.is_empty() { return; }
    let height = area.height as i64 - 1;
    view.last = if doc.lines.len > height { doc.lines.len - height } else { 0 };
    if view.follow || view.first > view.last { view.first = view.last; }
    var heading: u8[>..] = [];
    format(heading, doc.lines.len, " entries   j/k scroll   g/G top/tail   a append   q quit");
    frame.render_widget(ktui::styled_line(heading, ktui::style().reversed()),
        ktui::rect(area.x, area.y, area.width, 1));
    doc.with_text_window(view.first, height) { text =>
        frame.render_widget(text, ktui::rect(area.x, area.y + 1, area.width, height));
    };
}

fn handle(view: View&, doc: ktui::OwnedText&, code: ktui::KeyCode) {
    if code.is_char('a') { doc.append_entry(); }
    else if code.is_char('G') || code == ktui::KeyCode.End { view.follow = true; }
    else if code.is_char('g') || code == ktui::KeyCode.Home {
        view.follow = false;
        view.first = 0;
    } else if code.is_char('j') || code == ktui::KeyCode.Down {
        if view.first < view.last { view.first++; }
    } else if code.is_char('k') || code == ktui::KeyCode.Up {
        view.follow = false;
        if view.first > 0 { view.first--; }
    }
}

fn main() {
    var doc = ktui::OwnedText { .. };
    for i in 4096 { doc.append_entry(); }
    var view = View { .. };
    for arg in args() {
        if arg == "--snapshot" {
            var t = ktui::Terminal { .. };
            t.terminal(20, 4);
            defer t.restore();
            assert(t.draw() { frame => view.draw(doc, frame); });
            view.handle(doc, ktui::KeyCode.End);
            assert(t.draw() { frame => view.draw(doc, frame); });
            assert(view.first == 4093);
            doc.append_entry();
            assert(t.draw() { frame => view.draw(doc, frame); });
            assert(view.first == 4094 && t.current.cell(9, 3).symbol == "7");
            view.handle(doc, ktui::KeyCode.Up);
            doc.append_entry();
            assert(t.draw() { frame => view.draw(doc, frame); });
            assert(view.first == 4093 && t.current.cell(9, 3).symbol == "6");
            print("log viewer snapshot passed");
            return;
        }
    }
    let ok = ktui::run() { t =>
        var success = true;
        loop {
            let drawn = t.draw() { frame => view.draw(doc, frame); };
            if !drawn { success = false; break; }
            let event, status = ktui::poll_event_checked();
            if status == ktui::ReadStatus.InputError { success = false; break; }
            match event {
                Key k => {
                    if k.key.kind == ktui::KeyEventKind.Release { continue; }
                    if k.key.code.is_char('q') || k.key.code == ktui::KeyCode.Esc { break; }
                    view.handle(doc, k.key.code);
                },
                _ => {},
            }
        }
        success
    };
    if !ok { print("terminal unavailable"); }
}
