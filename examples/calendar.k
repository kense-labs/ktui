import ktui from "..";
import os;

fn main() {
    var terminal = ktui::Terminal { .. };
    if !ktui::init(terminal) { return; }
    defer ktui::restore(terminal);
    var displayed, local = ktui::local_date();
    if !local { displayed = ktui::civil_from_days(time_ns() / 86400000000000); }
    var running = true;
    while running {
        let drawn = terminal.draw() { frame =>
            let calendar = ktui::monthly(displayed)
                .show_month_header(ktui::style().bold())
                .show_weekdays_header(ktui::styled(ktui::Color.Cyan))
                .with_surrounding_dates(ktui::styled(ktui::Color.DarkGray))
                .with_first_weekday(ktui::Weekday.Monday)
                .with_calendar_block(ktui::bordered().with_title(ktui::raw_line(" Calendar ")));
            let width = calendar.monthly_width();
            let height = calendar.monthly_height();
            let area = frame.area();
            let x = area.x + ktui::aligned_offset(ktui::Alignment.Center, area.width, width);
            let y = area.y + ktui::aligned_offset(ktui::Alignment.Center, area.height, height);
            frame.render_widget(calendar, ktui::Rect { x: x as u16, y: y as u16,
                width: width as u16, height: height as u16 });
            frame.render_widget("←/→ month · ↑/↓ year · q quit", ktui::rect(0, area.bottom() - 1, area.width, 1));
        };
        if !drawn { break; }
        let event, ok = ktui::poll_event(250);
        if !ok { continue; }
        match event {
            Key key_event => {
                let code = key_event.key.code;
                if ktui::is_char(code, 'q') || code == ktui::KeyCode.Esc { running = false; }
                if code == ktui::KeyCode.Left { displayed = displayed.add_months(-1); }
                if code == ktui::KeyCode.Right { displayed = displayed.add_months(1); }
                if code == ktui::KeyCode.Up { displayed = displayed.add_months(12); }
                if code == ktui::KeyCode.Down { displayed = displayed.add_months(-12); }
            },
            _ => {},
        }
    }
}
