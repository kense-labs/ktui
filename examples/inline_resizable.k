// Port of ratatui's inline-resizable example. See RATATUI-LICENSE.txt.
import ktui from "..";
import os;

struct Message {
    text:   const u8[:],
    number: i64 = -1,
}
struct App {
    height:   i64          = 6,
    inserts:  i64          = 0,
    messages: Message[>..] = [],
}

fn runtime_text(out: u8[>..]&, elapsed: i64) {
    format_int(out, elapsed / 60, 10, 2, '0');
    out.push(':');
    format_int(out, elapsed % 60, 10, 2, '0');
}

fn update(t: ktui::Terminal&, app: App&, key: ktui::KeyCode, elapsed: i64) -> bool {
    var message = Message { text: "", .. };
    if key.is_char('+') || key.is_char('=') {
        if app.height == 15 { message.text = "Maximum height reached (15)"; }
        else { app.height++; message = Message { "Height increased to ", app.height }; }
    } else if key.is_char('-') || key.is_char('_') {
        if app.height == 3 { message.text = "Minimum height reached (3)"; }
        else { app.height--; message = Message { "Height decreased to ", app.height }; }
    } else if key.is_char('r') {
        app.height = 6;
        message.text = "Height reset to 6";
    } else if key.is_char('i') {
        app.inserts++;
        message = Message { "Inserted line #", app.inserts };
        var line: u8[>..] = [];
        format(line, "📝 Inserted line #", app.inserts, " at ");
        runtime_text(line, elapsed);
        if !t.insert_before_lines([ktui::styled_line(line, ktui::styled(ktui::Color.Green).bold())]) { return false; }
    } else { return true; }
    if app.messages.len == 15 {
        for i in 14 { app.messages[i] = app.messages[i + 1]; }
        app.messages[14] = message;
    } else { app.messages.push(message); }
    return t.set_viewport_height(app.height);
}

fn draw_app(t: ktui::Terminal&, app: const App&, elapsed: i64) -> bool {
    t.draw() { frame =>
        var title: u8[>..] = [];
        format(title, " Resizable Viewport (Height: ", app.height, ") ");
        let panel = ktui::bordered().with_title(ktui::styled_line(title, ktui::styled(ktui::Color.Cyan).bold()));
        frame.render_widget(panel);
        let rows = ktui::vertical([ktui::length(1), ktui::length(2), ktui::constraint_min(0), ktui::length(1)])
            .split(panel.inner(frame.area()));
        var status: u8[>..] = [];
        status.append("Runtime: ");
        runtime_text(status, elapsed);
        format(status, " | Current Height: ", app.height);
        frame.render_widget(ktui::styled_span(status, ktui::styled(ktui::Color.Green)), rows[0]);
        frame.render_widget(ktui::spanned_line([
            ktui::styled_span("Controls: ", ktui::styled(ktui::Color.Yellow).bold()),
            ktui::span("'+' increase | '-' decrease | 'r' reset | 'i' insert | 'q' quit"),
        ]), rows[1]);
        let count = if rows[2].height < app.messages.len { rows[2].height as i64 } else { app.messages.len };
        for i in count {
            let message = app.messages[app.messages.len - count + i];
            var line: u8[>..] = [];
            line.append(message.text);
            if message.number >= 0 { format(line, message.number); }
            frame.buffer.set_stringn(rows[2].x, rows[2].y + i, line, rows[2].width,
                ktui::styled(if i == 0 { ktui::Color.Yellow } else { ktui::Color.White }));
        }
        var label: u8[>..] = [];
        format(label, "Height: ", app.height, "/15");
        frame.render_widget(ktui::new_gauge(app.height / 15.0)
            .with_gauge_style(ktui::styled(ktui::Color.Blue)).with_label(label), rows[3]);
    }
}

fn main() {
    var app = App { .. };
    app.messages.push(Message { text: "Welcome to Resizable Inline Viewport Demo!", .. });
    app.messages.push(Message { text: "Use '+' to increase height, '-' to decrease", .. });
    app.messages.push(Message { text: "Press 'r' to reset, 'i' to insert line, 'q' to quit", .. });
    let options = ktui::inline_options(6);
    for arg in args() {
        if arg == "--snapshot" {
            var t = ktui::Terminal { .. };
            ktui::terminal_with_options(t, 80, 20, options);
            defer t.restore();
            assert(draw_app(t, app, 0));
            assert(ktui::contains_bytes(t.current.render_to_string(), "Height: 6/15"));
            for i in 11 { assert(update(t, app, ktui::KeyCode.Char { ch: '+' }, 0)); }
            assert(t.viewport_area().height == 15 && draw_app(t, app, 0));
            assert(ktui::contains_bytes(t.current.render_to_string(), "Maximum height reached"));
            for i in 14 { assert(update(t, app, ktui::KeyCode.Char { ch: '-' }, 0)); }
            assert(t.viewport_area().height == 3 && draw_app(t, app, 0));
            assert(update(t, app, ktui::KeyCode.Char { ch: 'r' }, 0));
            assert(update(t, app, ktui::KeyCode.Char { ch: 'i' }, 0));
            assert(t.viewport_area().height == 6 && app.inserts == 1);
            print("inline resize snapshot passed");
            return;
        }
    }
    let started = time_ns();
    let ok = ktui::run_with_options(options) { t =>
        var success = true;
        loop {
            let elapsed = (time_ns() - started) / 1000000000;
            if !draw_app(t, app, elapsed) { success = false; break; }
            let event, status = ktui::poll_event_checked(100);
            if status == ktui::ReadStatus.InputError { success = false; break; }
            if status == ktui::ReadStatus.Timeout { continue; }
            match event {
                Key k => {
                    if k.key.kind == ktui::KeyEventKind.Release { continue; }
                    if k.key.code.is_char('q') || k.key.code == ktui::KeyCode.Esc { break; }
                    if !update(t, app, k.key.code, elapsed) { success = false; break; }
                },
                _ => {},
            }
        }
        success
    };
    if !ok { print("inline terminal unavailable"); }
}
