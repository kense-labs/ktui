// The diagnostic borrows local storage and crosses two deferred scopes.
import ktui from "..";
import os;

fn fail(width: i64) {
    var reason: u8[>..] = [];
    format(reason, "nested failure at width ", width);
    defer print("helper scope released");
    ktui::panic(reason);
}

fn main() {
    var inline = false;
    for arg in args() { if arg == "--inline" { inline = true; } }
    let options = if inline { ktui::inline_options(2) } else { ktui::fullscreen_options() };
    let ok = ktui::run_with_options(options) { t =>
        defer print("session callback released");
        t.draw() { frame =>
            frame.render_widget("uncommitted frame");
            if frame.area().width > 0 { fail(frame.area().width); }
        }
    };
    print("unexpected return ", ok);
}
