import ktui from "..";

fn main() {
    var terminal = ktui::Terminal { .. };
    if !ktui::init(terminal) {
        print("ktui: stdin/stdout must be a terminal");
        return;
    }
    defer ktui::restore(terminal);
    var running = true;
    while running {
        let drawn = terminal.draw() { frame =>
            let title = ktui::raw_line(" ktui ");
            let panel = ktui::bordered()
                .with_border_type(ktui::BorderType.Rounded)
                .with_title(title)
                .with_border_style(ktui::styled(ktui::Color.Cyan));
            let text = ktui::paragraph("Hello from K!\n\nPress q or Esc to quit.")
                .with_paragraph_block(panel)
                .with_paragraph_style(ktui::styled(ktui::Color.White));
            frame.render_widget(text);
        };
        if !drawn { break; }
        let event, ok = ktui::poll_event(100);
        if !ok { continue; }
        match event {
            Key key_event => {
                let code = key_event.key.code;
                if code == ktui::KeyCode.Esc || ktui::is_char(code, 'q') { running = false; }
            },
            Resize => {},
            _ => {},
        }
    }
}
