// A caller-owned backend that mirrors accepted frames in memory and writes
// ANSI to a real PTY. Inject one partial write without touching the baseline.
import ktui from "..";

struct Mirror {
    screen:   ktui::TestBackend&,
    attempts: u64 = 0,
}

fn measure(b: Mirror&) -> ktui::Size {
    let extent, ok = ktui::terminal_size();
    assert(ok);
    if b.screen.size() != extent { b.screen.resize(extent.width, extent.height); }
    return extent;
}

fn submit(b: Mirror&, packet: ktui::BackendFrame) -> bool {
    b.attempts++;
    if b.attempts == 2 {
        assert(packet.count == 1 && packet.updates.len == 1);
        assert(ktui::native_write("\x1b[1;1Hpartial failure") == 1);
        return false;
    }
    if b.attempts == 3 {
        assert(packet.count == 1 && packet.updates.len == packet.area.area());
        assert(packet.change_visibility && packet.visible);
    }
    if b.attempts == 4 { assert(packet.clear_current == ktui::rect(0, 0, 30, 4)); }
    if !b.screen.present(packet) { return false; }
    return ktui::native_write(packet.ansi) == 1;
}

fn send_retry(frame: ktui::Frame&) {
    frame.render_widget("version 2");
    frame.set_cursor_position(ktui::Position { 9, 0 });
}

fn main() {
    var t = ktui::Terminal { .. };
    assert(t.init());
    defer t.restore();
    var memory = ktui::TestBackend { .. };
    var mirror = Mirror { screen: memory, .. };
    assert(t.draw_to(mirror, measure, submit) { frame => frame.render_widget("version 1"); });
    assert(!t.draw_to(mirror, measure, submit, send_retry));
    assert(!t.cursor_visible && t.frame_count == 1);
    assert(t.draw_to(mirror, measure, submit, send_retry));
    mirror.screen.assert_cursor_position(ktui::Position { 9, 0 });
    assert(mirror.screen.screen.cell(8, 0).symbol == "2" && mirror.screen.visible);
    let event, ok = ktui::read_event();
    assert(ok);
    match event {
        Resize r => assert(r.width == 30 && r.height == 4),
        _ => assert(false),
    }
    assert(t.draw_to(mirror, measure, submit) { frame =>
        assert(frame.area() == ktui::rect(0, 0, 30, 4));
        frame.render_widget("mirror resized");
    });
    assert(mirror.attempts == 4 && t.frame_count == 3 && !mirror.screen.visible);
}
