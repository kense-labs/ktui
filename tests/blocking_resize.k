import ktui from "..";

fn main() {
    var t = ktui::Terminal { .. };
    assert(t.init());
    defer t.restore();
    let window, sized = ktui::window_size();
    assert(sized && window.columns_rows == ktui::Size { width: 80, height: 24 });
    assert(window.pixels == ktui::Size { width: 640, height: 480 });
    assert(t.draw() { frame => frame.render_widget("ready for resize"); });
    let event, ok = ktui::read_event();
    assert(ok);
    match event {
        Resize r => assert(r.width == 42 && r.height == 12),
        _ => assert(false),
    }
    assert(t.draw() { frame =>
        assert(frame.area() == ktui::rect(0, 0, 42, 12));
        frame.render_widget("resize delivered");
    });
    let _, timed = ktui::poll_event_checked(125);
    assert(timed == ktui::ReadStatus.Timeout);
}
