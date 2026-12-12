// Use a supplied clock so failure leaves the event store untouched.
namespace ktui;

fn add_today_with<Clock>(store: CalendarEventStore&, style: Style) -> bool {
    let today, ok = Clock();
    if ok { store.add_calendar_event(today, style); }
    return ok;
}
