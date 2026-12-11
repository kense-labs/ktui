import ktui from "..";
import os;

fn main() {
    print("before the inline UI");
    var terminal = ktui::Terminal { .. };
    if !ktui::init_with_options(terminal, ktui::inline_options(5)) {
        print("ktui: cannot initialize an inline viewport");
        return;
    }
    defer ktui::restore(terminal);
    var insert_logs = false;
    for argument in args() { if argument == "--insert" { insert_logs = true; } }
    var inserted = false;
    var running = true;
    while running {
        let drawn = terminal.draw() { frame =>
            let panel = ktui::bordered()
                .with_border_type(ktui::BorderType.Rounded)
                .with_title(ktui::raw_line(" Inline viewport "));
            frame.render_widget(ktui::paragraph("Normal CLI output stays above.\nPress q or Esc to continue.")
                .with_paragraph_block(panel));
        };
        if !drawn { break; }
        if insert_logs && !inserted {
            assert(terminal.insert_before_lines([ktui::raw_line("inserted-one"), ktui::raw_line("inserted-two")]));
            inserted = true;
        }
        let event, ok = ktui::poll_event(250);
        if !ok { continue; }
        match event {
            Key key_event => {
                if key_event.key.code == ktui::KeyCode.Esc || ktui::is_char(key_event.key.code, 'q') { running = false; }
            },
            _ => {},
        }
    }
    ktui::restore(terminal);
    print("after the inline UI");
}
