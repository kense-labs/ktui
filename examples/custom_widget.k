import ktui from "..";
import os;

struct Counter { label: const u8[:] }
struct CountState { value: i64 = 0 }

fn render_counter(counter: const Counter&, area: ktui::Rect, buf: ktui::Buffer&, state: CountState&) {
    var content: u8[>..] = [];
    format(content, counter.label, state.value);
    ktui::render_paragraph(buf, area, ktui::paragraph(content));
    state.value++;
}

fn render_header(title: const ktui::Line&, area: ktui::Rect, buf: ktui::Buffer&) {
    buf.set_line(area.x, area.y, title, area.width);
}

fn step(t: ktui::Terminal&, state: CountState&) -> bool {
    let counter = Counter { label: "Count " };
    let title = ktui::styled_line("Counter", ktui::style().bold());
    t.draw() { frame =>
        let rows = ktui::vertical([ktui::length(1), ktui::fill()]).split(frame.area());
        frame.render_widget_ref(title, rows[0], render_header);
        frame.render_stateful_widget_ref(counter, state, rows[1], render_counter);
    }
}

enum State { Normal, Selected, Active }
struct Buttons {
    selected: i64      = 0,
    states:   State[3] = [State.Selected, State.Normal, State.Normal],
}
struct Button { index: i64, state: State }

fn shade(index: i64, level: i64) -> ktui::Color {
    let high = (3 * level) as u8;
    let low = level as u8;
    if index == 0 { return ktui::Color.Rgb { r: high, g: low, b: low }; }
    if index == 1 { return ktui::Color.Rgb { r: low, g: high, b: low }; }
    return ktui::Color.Rgb { r: low, g: (level * 3 / 2) as u8, b: high };
}

fn render_button(button: const Button&, area: ktui::Rect, buf: ktui::Buffer&) {
    let labels = ["Red", "Green", "Blue"];
    let i = button.index;
    let pressed = button.state == State.Active;
    let background = shade(i, if button.state == State.Selected { 64 } else { 48 });
    buf.set_style(area, ktui::bg(ktui::styled(shade(i, 16)), background));
    if area.height > 2 {
        let top = ktui::bg(ktui::styled(shade(i, if pressed { 32 } else { 64 })), background);
        for x in area.width { buf.set_string(area.x + x, area.y, "▔", top); }
    }
    if area.height > 1 {
        let bottom = ktui::bg(ktui::styled(shade(i, if pressed { 64 } else { 32 })), background);
        for x in area.width { buf.set_string(area.x + x, area.bottom() - 1, "▁", bottom); }
    }
    let label = ktui::raw_line(labels[i]);
    let width = label.line_width();
    let dx = if area.width > width { (area.width - width) / 2 } else { 0 };
    let dy = if area.height > 0 { (area.height - 1) / 2 } else { 0 };
    buf.set_line(area.x + dx, area.y + dy, label, area.width);
}

fn buttons_frame(frame: ktui::Frame&, app: const Buttons&) {
    let rows = ktui::split_vertical(frame.area(), [ktui::length(1), ktui::constraint_max(3),
         ktui::length(1), ktui::constraint_min(0)]);
    frame.render_widget(ktui::paragraph("Custom Widget Example (mouse enabled)"), rows[0]);
    let columns = ktui::horizontal([ktui::length(15), ktui::length(15), ktui::length(15)])
        .with_flex(ktui::Flex.Start).split(rows[1]);
    for column, i in columns {
        let button = Button { index: i, state: app.states[i] };
        frame.render_widget_ref(button, column, render_button);
    }
    frame.render_widget(ktui::paragraph("←/→: select, Space: toggle, q: quit"), rows[2]);
}

fn toggle(app: Buttons&) {
    app.states[app.selected] = if app.states[app.selected] == State.Active { State.Normal } else { State.Active };
}

fn select_button(app: Buttons&, index: i64, hover: bool) {
    if hover && index == app.selected { return; }
    if !hover || app.states[app.selected] != State.Active { app.states[app.selected] = State.Normal; }
    app.selected = index;
    if !hover || app.states[index] != State.Active { app.states[index] = State.Selected; }
}

fn handle(app: Buttons&, event: const ktui::Event..&) -> bool {
    match event {
        Key k => {
            if k.key.kind != ktui::KeyEventKind.Press { return true; }
            let key = k.key.code;
            if key.is_char('q') || key == ktui::KeyCode.Esc { return false; }
            if key.is_char(' ') { app.toggle(); }
            if key.is_char('h') || key == ktui::KeyCode.Left {
                app.select_button(if app.selected > 0 { app.selected - 1 } else { 0 }, false);
            }
            if key.is_char('l') || key == ktui::KeyCode.Right {
                app.select_button(if app.selected < 2 { app.selected + 1 } else { 2 }, false);
            }
        },
        Mouse m => {
            if m.kind == ktui::MouseEventKind.Moved {
                app.select_button(if m.x < 15 { 0 } else if m.x < 30 { 1 } else { 2 }, true);
            } else if m.kind == ktui::MouseEventKind.Down && m.button == ktui::MouseButton.Left {
                app.toggle();
            }
        },
        _ => {},
    }
    return true;
}

fn main() {
    var counter_mode = false;
    var buttons = Buttons { .. };
    var state = CountState { .. };
    for arg in args() {
        if arg == "--counter" { counter_mode = true; }
        if arg == "--snapshot" {
            var t = ktui::Terminal { .. };
            ktui::terminal(t, 7, 2);
            defer t.restore();
            assert(step(t, state) && step(t, state));
            assert(t.current.render_to_string() == "Counter\nCount 1");
            assert(state.value == 2);
            buttons.toggle();
            buttons.select_button(1, true);
            assert(buttons.states[0] == State.Active && buttons.states[1] == State.Selected);
            buttons.toggle();
            buttons.select_button(2, false);
            assert(buttons.states[1] == State.Normal && buttons.states[2] == State.Selected);
            var screen = ktui::Terminal { .. };
            ktui::terminal(screen, 45, 5);
            defer screen.restore();
            assert(screen.draw() { frame => buttons_frame(frame, buttons); });
            assert(ktui::contains_bytes(screen.current.render_to_string(), "Blue"));
            print("custom widget references passed");
            return;
        }
    }
    let ok = ktui::run() { t =>
        var success = true;
        if !counter_mode { success = t.set_mouse_motion(true); }
        while success {
            if !counter_mode {
                let drawn = t.draw() { frame => buttons_frame(frame, buttons); };
                if !drawn { success = false; break; }
                let event, received = ktui::read_event();
                if !received { success = false; break; }
                if !buttons.handle(event) { break; }
                continue;
            }
            if !step(t, state) { success = false; break; }
            let event, status = ktui::poll_event_checked();
            if status == ktui::ReadStatus.InputError { success = false; break; }
            if ktui::is_key(event, ktui::KeyCode.Esc) { break; }
        }
        success
    };
    if !ok { print("terminal unavailable"); }
}
