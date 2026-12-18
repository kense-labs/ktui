import ktui from "..";

fn leap_day() -> ktui::Date, bool { return ktui::date(2024, 2, 29), true; }
fn unavailable() -> ktui::Date, bool { return ktui::date(1, 1, 1), false; }
struct Sink { attempts: i64 = 0 }
fn measure(s: Sink&) -> ktui::Size { ktui::Size { 3, 1 } }
fn encode(out: u8[>..]&, plan: ktui::FramePlan, updates: const ktui::CellUpdate[:]) {
    assert(plan.count == 0 && plan.area.width == 3 && out.len == 0);
    out.push(updates.len as u8);
}
fn accept(s: Sink&, packet: ktui::BackendFrame) -> bool {
    s.attempts++;
    assert(packet.count == 0 && packet.ansi.len == 1 && packet.ansi[0] == packet.updates.len);
    if s.attempts == 1 { return false; }
    assert(packet.updates.len == 3);
    return true;
}
fn draw(frame: ktui::Frame&) -> bool {
    frame.buffer.set_string(0, 0, "x", ktui::Style { .. });
    return true;
}
fn stream_cells(s: Sink&, plan: ktui::FramePlan, stream: ktui::CellStream&) -> bool {
    assert(plan.count == 1 && !plan.visible);
    var writes = 0;
    assert(stream.try_each_update() { update => writes++; true });
    assert(writes == 0);
    s.attempts++;
    return true;
}
fn main() {
    var store = ktui::CalendarEventStore { .. };
    assert(!store.add_today_with(ktui::Style { .. }, unavailable) && store.entries.len == 0);
    assert(store.add_today_with(ktui::Style { .. }, leap_day));
    assert(store.entries[0].date == ktui::date(2024, 2, 29));
    var t = ktui::Terminal { .. };
    var sink = Sink { .. };
    t.terminal_for(sink, ktui::fullscreen_options(), measure);
    assert(!t.try_submit(sink, measure, encode, accept, draw));
    assert(t.frame_count == 0 && !t.previous.valid);
    assert(t.try_submit(sink, measure, encode, accept, draw));
    assert(t.frame_count == 1 && sink.attempts == 2);
    assert(!t.try_draw_cells_to(sink, measure, stream_cells) { frame => false });
    assert(t.frame_count == 1 && sink.attempts == 2);
    assert(t.try_draw_cells_to(sink, measure, stream_cells, draw));
    assert(t.output.len == 0 && t.frame_count == 2 && sink.attempts == 3);
}
