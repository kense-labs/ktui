// Local civil time supplied by the host.
namespace ktui;

extern fn native_local_date(year: i32&, month: i32&, day: i32&) -> i32 = "ktui_native_local_date";
fn local_date() -> Date, bool {
    var year:  i32 = 0;
    var month: i32 = 0;
    var day:   i32 = 0;
    if native_local_date(year, month, day) == 0 { return Date { 1, 1, 1 }, false; }
    return try_date(year, month, day);
}

fn add_today(store: CalendarEventStore&, style: Style) -> bool {
    return store.add_today_with(style, local_date);
}
