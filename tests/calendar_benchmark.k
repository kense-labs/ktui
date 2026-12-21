// Include event selection, numeric formatting and drawing. Exclude data setup.
import ktui from "..";
import os;

fn measure(n: i64) {
    let first = ktui::date(2024, 3, 1);
    var events: ktui::CalendarEvent[>..] = [];
    for i in n { events.push(ktui::CalendarEvent { first.add_days(i - n + 1), ktui::style().bold() }); }
    let cal = ktui::monthly_with_events(first, events).with_surrounding_dates(ktui::style());
    var buf = ktui::buffer(ktui::rect(0, 0, 21, 6));
    let runs = if n > 100 { 100 } else { 1000 };
    var start = clock_ns();
    for i in (runs + 3) {
        if i == 3 { start = clock_ns(); }
        ktui::render_monthly(buf, buf.area, cal);
    }
    let elapsed = clock_ns() - start;
    assert(buf.cell(17, 0).symbol == "1");
    if n > 0 { assert(buf.cell(17, 0).style.effective_modifiers() == ktui::BOLD); }
    print(n, " events ns/frame=", elapsed / runs);
}
fn main() { for n in [0, 30, 4096] { measure(n); } }
