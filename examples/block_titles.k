// Mix a fixed caption with a status that can move between edges.
import ktui from "..";
import os;

struct View { bottom: bool = false, framed: bool = true }

fn draw(view: View, frame: ktui::Frame&) {
    let titles = [
        ktui::block_title(ktui::styled_line(" Build ", ktui::style().bold()), ktui::TitlePosition.Top),
        ktui::block_title(ktui::styled_line(" Ready ", ktui::styled(ktui::Color.Green))
            .aligned_line(ktui::Alignment.Right)),
    ];
    let panel = ktui::bordered().with_positioned_titles(titles)
        .with_title_position(if view.bottom { ktui::TitlePosition.Bottom } else { ktui::TitlePosition.Top });
    var help = ktui::paragraph("m move  b border  q quit");
    if view.framed { help = help.with_paragraph_block(panel); }
    frame.render_widget(help);
    let inner = help.inner_if_some(frame.area());
    if inner.height > 1 {
        let row = ktui::rect(inner.x, inner.y + 1, inner.width, 1);
        frame.render_widget(ktui::raw_line("All jobs completed."), row);
    }
}

fn main() {
    var view = View { .. };
    for arg in args() {
        if arg == "--snapshot" {
            var t = ktui::Terminal { .. };
            t.terminal(28, 4);
            defer t.restore();
            assert(t.draw() { f => view.draw(f); });
            assert(t.current.symbol_at(21, 0) == "R");
            view.bottom = true;
            assert(t.draw() { f => view.draw(f); });
            assert(t.current.symbol_at(21, 3) == "R" && t.current.symbol_at(2, 0) == "B");
            view.framed = false;
            assert(t.draw() { f => view.draw(f); });
            assert(t.current.symbol_at(0, 0) == "m" && t.current.symbol_at(0, 1) == "A");
            print("block title snapshot passed");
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
                    if k.key.code.is_char('m') { view.bottom = !view.bottom; }
                    if k.key.code.is_char('b') { view.framed = !view.framed; }
                },
                _ => {},
            }
        }
        success
    };
    if !ok { print("terminal unavailable"); }
}
