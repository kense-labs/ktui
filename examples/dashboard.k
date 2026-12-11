import ktui from "..";

let CPU_HISTORY: u64[12] = [2, 4, 3, 7, 5, 8, 6, 9, 4, 7, 8, 10];

fn main() {
    var terminal = ktui::Terminal { .. };
    if !ktui::init(terminal) {
        print("ktui: stdin/stdout must be a terminal");
        return;
    }
    defer ktui::restore(terminal);
    let items = [ktui::list_item("API gateway"), ktui::list_item("Worker pool"), ktui::list_item("Cache")];
    let points = [ktui::DataPoint { 0.0, 0.0 }, ktui::DataPoint { 1.0, 0.7 },
        ktui::DataPoint { 2.0, 0.4 }, ktui::DataPoint { 3.0, 1.0 }];
    let datasets = [ktui::line_dataset(points, ktui::styled(ktui::Color.Cyan))];
    var selected = ktui::ListState { selected: 0, .. };
    var running = true;
    while running {
        let drawn = terminal.draw() { frame =>
            let rows = ktui::vertical([ktui::length(3), ktui::fill(), ktui::length(3)]).split(frame.area());
            let columns = ktui::horizontal([ktui::length(24), ktui::fill()]).split(rows[1]);

            let tabs_title = ktui::raw_line(" Dashboard ");
            let tabs_panel = ktui::bordered().with_title(tabs_title);
            let titles = [ktui::raw_line("Overview"), ktui::raw_line("Services")];
            let tab_bar = ktui::tabs(titles).with_tabs_block(tabs_panel);
            frame.render_widget(tab_bar, rows[0]);

            let services_panel = ktui::bordered().with_title(ktui::raw_line(" Services "));
            let service_list = ktui::list(items).with_list_block(services_panel)
                .with_highlight("> ", ktui::styled(ktui::Color.Black).on(ktui::Color.Cyan).bold());
            frame.render_stateful_widget(service_list, selected, columns[0]);

            let graph = ktui::chart(datasets).with_axes(ktui::axis(0.0, 3.0), ktui::axis(0.0, 1.0))
                .with_chart_block(ktui::bordered().with_title(ktui::raw_line(" Load ")));
            frame.render_widget(graph, columns[1]);

            let bottom = ktui::horizontal([ktui::percentage(50), ktui::fill()]).split(rows[2]);
            let gauge = ktui::new_gauge(0.68).with_label("68%")
                .with_gauge_block(ktui::bordered().with_title(ktui::raw_line(" CPU ")));
            frame.render_widget(gauge, bottom[0]);
            let spark = ktui::sparkline(CPU_HISTORY)
                .with_sparkline_block(ktui::bordered().with_title(ktui::raw_line(" History ")));
            frame.render_widget(spark, bottom[1]);
        };
        if !drawn { break; }

        let event, ok = ktui::poll_event(100);
        if !ok { continue; }
        match event {
            Key key_event => {
                let code = key_event.key.code;
                if code == ktui::KeyCode.Esc || ktui::is_char(code, 'q') { running = false; }
                if code == ktui::KeyCode.Down && selected.selected + 1 < items.len { selected.selected++; }
                if code == ktui::KeyCode.Up && selected.selected > 0 { selected.selected--; }
            },
            _ => {},
        }
    }
}
