// Monthly Gregorian calendar with event styling, week numbers and optional headers.
namespace ktui;

struct Date { year: i32, month: u8, day: u8 }
enum Weekday { Sunday, Monday, Tuesday, Wednesday, Thursday, Friday, Saturday }

fn is_leap_year(year: i32) -> bool { year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) }
fn days_in_month(year: i32, month: i64) -> i64 {
    match month {
        1 => 31,
        2 => if is_leap_year(year) { 29 } else { 28 },
        3 => 31,
        4 => 30,
        5 => 31,
        6 => 30,
        7 => 31,
        8 => 31,
        9 => 30,
        10 => 31,
        11 => 30,
        12 => 31,
        _ => 0,
    }
}
fn is_valid_date(value: Date) -> bool {
    value.year >= 1 && value.year <= 9999 && value.month >= 1 && value.month <= 12 &&
        value.day >= 1 && value.day <= days_in_month(value.year, value.month)
}
fn try_date(year: i64, month: i64, day: i64) -> Date, bool {
    if year < 1 || year > 9999 || month < 1 || month > 12 || day < 1 || day > days_in_month(year as i32, month) {
        return Date { year: 1, month: 1, day: 1 }, false;
    }
    return Date { year: year as i32, month: month as u8, day: day as u8 }, true;
}
fn date(year: i64, month: i64, day: i64) -> Date {
    let value, ok = try_date(year, month, day);
    assert(ok);
    return value;
}

// Days since 1970-01-01, using a proleptic Gregorian civil calendar.
fn days_from_civil(value: Date) -> i64 {
    var year = value.year as i64;
    let month = value.month as i64;
    if month <= 2 { year--; }
    let era = div_euclid(year, 400);
    let year_of_era = year - era * 400;
    let adjusted_month = month + (if month > 2 { -3 } else { 9 });
    let day_of_year = (153 * adjusted_month + 2) / 5 + value.day - 1;
    let day_of_era = year_of_era * 365 + year_of_era / 4 - year_of_era / 100 + day_of_year;
    return era * 146097 + day_of_era - 719468;
}

fn civil_from_days(days: i64) -> Date {
    let shifted = days + 719468;
    let era = div_euclid(shifted, 146097);
    let day_of_era = shifted - era * 146097;
    let year_of_era = (day_of_era - day_of_era / 1460 + day_of_era / 36524 - day_of_era / 146096) / 365;
    var year = year_of_era + era * 400;
    let day_of_year = day_of_era - (365 * year_of_era + year_of_era / 4 - year_of_era / 100);
    let month_prime = (5 * day_of_year + 2) / 153;
    let day = day_of_year - (153 * month_prime + 2) / 5 + 1;
    let month = month_prime + (if month_prime < 10 { 3 } else { -9 });
    if month <= 2 { year++; }
    return Date { year: year as i32, month: month as u8, day: day as u8 };
}

fn add_days(value: Date, days: i64) -> Date { civil_from_days(value.days_from_civil() + days) }
fn weekday_number(value: Weekday) -> i64 {
    match value {
        Sunday => 0,
        Monday => 1,
        Tuesday => 2,
        Wednesday => 3,
        Thursday => 4,
        Friday => 5,
        Saturday => 6,
    }
}
fn weekday(value: Date) -> Weekday {
    match (value.days_from_civil() + 4) % 7 {
        0 => Weekday.Sunday,
        1 => Weekday.Monday,
        2 => Weekday.Tuesday,
        3 => Weekday.Wednesday,
        4 => Weekday.Thursday,
        5 => Weekday.Friday,
        _ => Weekday.Saturday,
    }
}
fn weekday_abbreviation(value: Weekday) -> const u8[:] {
    match value {
        Sunday => "Su",
        Monday => "Mo",
        Tuesday => "Tu",
        Wednesday => "We",
        Thursday => "Th",
        Friday => "Fr",
        Saturday => "Sa",
    }
}
fn weekday_from_number(value: i64) -> Weekday {
    match value % 7 {
        0 => Weekday.Sunday,
        1 => Weekday.Monday,
        2 => Weekday.Tuesday,
        3 => Weekday.Wednesday,
        4 => Weekday.Thursday,
        5 => Weekday.Friday,
        _ => Weekday.Saturday,
    }
}
fn iso_week(value: Date) -> i64, i32 {
    let thursday = value.add_days(3 - (value.days_from_civil() + 3) % 7);
    let jan4 = date(thursday.year, 1, 4);
    let week1_thursday = jan4.add_days(3 - (jan4.days_from_civil() + 3) % 7);
    return (thursday.days_from_civil() - week1_thursday.days_from_civil()) / 7 + 1, thursday.year;
}

struct CalendarEvent { date: Date, style: Style = Style { .. } }
root struct CalendarEventStore { entries: CalendarEvent[>..] = [] }
fn add_calendar_event(store: CalendarEventStore&, event_date: Date, style: Style) {
    store.entries.push(CalendarEvent { date: event_date, style: style });
}
fn calendar_event_style(store: const CalendarEventStore&, event_date: Date) -> Style {
    var result = Style { .. };
    for event in store.entries { if event.date == event_date { result = result.patch(event.style); } }
    return result;
}

struct Monthly {
    display_date:      Date,
    events:            const CalendarEvent[:],
    container:         Block   = Block { .. },
    has_block:         bool    = false,
    show_surrounding:  bool    = false,
    surrounding_style: Style   = Style { .. },
    show_weekdays:     bool    = false,
    weekdays_style:    Style   = Style { .. },
    show_month:        bool    = false,
    month_style:       Style   = Style { .. },
    show_week_numbers: bool    = false,
    week_number_style: Style   = Style { .. },
    default_style:     Style   = Style { .. },
    first_day_of_week: Weekday = Weekday.Sunday,
}
let NO_CALENDAR_EVENTS: CalendarEvent[0] = [];
let MONTH_NAMES = ["January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December"];

fn monthly(display_date: Date) -> Monthly {
    let out = Monthly { display_date: display_date, events: NO_CALENDAR_EVENTS, .. };
    return out;
}
fn monthly_with_events(display_date: Date, events: const CalendarEvent[:]) -> Monthly {
    let out = Monthly { display_date: display_date, events: events, .. };
    return out;
}
fn with_calendar_block(calendar: Monthly, container: Block) -> Monthly {
    var out = calendar;
    out.container = container;
    out.has_block = true;
    return out;
}
fn show_month_header(calendar: Monthly, style: Style) -> Monthly {
    var out = calendar;
    out.show_month = true;
    out.month_style = style;
    return out;
}
fn show_weekdays_header(calendar: Monthly, style: Style) -> Monthly {
    var out = calendar;
    out.show_weekdays = true;
    out.weekdays_style = style;
    return out;
}
fn with_surrounding_dates(calendar: Monthly, style: Style) -> Monthly {
    var out = calendar;
    out.show_surrounding = true;
    out.surrounding_style = style;
    return out;
}
fn with_week_numbers(calendar: Monthly, style: Style) -> Monthly {
    var out = calendar;
    out.show_week_numbers = true;
    out.week_number_style = style;
    return out;
}
fn with_first_weekday(calendar: Monthly, weekday_value: Weekday) -> Monthly {
    var out = calendar;
    out.first_day_of_week = weekday_value;
    return out;
}
fn with_calendar_style(calendar: Monthly, style: Style) -> Monthly {
    var out = calendar;
    out.default_style = style;
    return out;
}
fn first_of_month(value: Date) -> Date { date(value.year, value.month, 1) }
fn add_months(value: Date, months: i64) -> Date {
    let month_index = value.year as i64 * 12 + value.month - 1 + months;
    let year = div_euclid(month_index, 12);
    let month = month_index % 12 + 1;
    let last_day = days_in_month(year as i32, month);
    let day = if value.day < last_day { value.day } else { last_day as u8 };
    return date(year, month, day);
}
fn calendar_leading_days(calendar: Monthly) -> i64 {
    (weekday_number(weekday(calendar.display_date.first_of_month())) - weekday_number(calendar.first_day_of_week)) % 7
}
fn calendar_weeks(calendar: Monthly) -> i64 {
    let days = calendar.calendar_leading_days() + days_in_month(calendar.display_date.year, calendar.display_date.month);
    return (days + 6) / 7;
}
fn monthly_width(calendar: Monthly) -> i64 {
    var width = 21;
    if calendar.show_week_numbers { width += 3; }
    if calendar.has_block {
        width += calendar.container.padding.left + calendar.container.padding.right;
        if calendar.container.borders & BORDER_LEFT != 0 { width++; }
        if calendar.container.borders & BORDER_RIGHT != 0 { width++; }
    }
    return width;
}
fn monthly_height(calendar: Monthly) -> i64 {
    var height = calendar.calendar_weeks();
    if calendar.show_month { height++; }
    if calendar.show_weekdays { height++; }
    if calendar.has_block {
        height += calendar.container.padding.top + calendar.container.padding.bottom;
        if calendar.container.borders & BORDER_TOP != 0 { height++; }
        if calendar.container.borders & BORDER_BOTTOM != 0 { height++; }
    }
    return height;
}
fn calendar_event_patch(calendar: Monthly, value: Date) -> Style {
    var result = Style { .. };
    for event in calendar.events { if event.date == value { result = result.patch(event.style); } }
    return result;
}
fn month_name(month: i64) -> const u8[:] {
    if month < 1 || month > 12 { return ""; }
    return MONTH_NAMES[month - 1];
}

fn render_monthly(buf: Buffer&, target: Rect, calendar: Monthly) {
    var area = target.intersection(buf.area);
    if calendar.has_block {
        render_block(buf, area, calendar.container);
        area = calendar.container.inner(area);
    }
    if area.is_empty() { return; }
    buf.set_style(area, calendar.default_style);
    var y = area.y as i64;
    if calendar.show_month && y < area.bottom() {
        var header: u8[>..] = [];
        format(header, month_name(calendar.display_date.month), " ", calendar.display_date.year);
        let line = styled_line(header, calendar.month_style).aligned_line(Alignment.Center);
        render_line_widget(buf, Rect { x: area.x, y: y as u16, width: area.width, height: 1 }, line);
        y++;
    }
    if calendar.show_weekdays && y < area.bottom() {
        var x = area.x as i64;
        if calendar.show_week_numbers {
            buf.set_stringn(x, y, "Wk ", area.width, calendar.week_number_style);
            x += 3;
        }
        for column in 7 {
            if x + 3 > area.right() { break; }
            let day = weekday_from_number(weekday_number(calendar.first_day_of_week) + column);
            buf.set_string(x, y, " ", calendar.weekdays_style);
            buf.set_string(x + 1, y, weekday_abbreviation(day), calendar.weekdays_style);
            x += 3;
        }
        y++;
    }
    let leading = calendar.calendar_leading_days();
    let first = calendar.display_date.first_of_month();
    for week in calendar.calendar_weeks() {
        if y >= area.bottom() { break; }
        var x = area.x as i64;
        let row_start = first.add_days(week * 7 - leading);
        if calendar.show_week_numbers {
            let thursday = row_start.add_days((4 - weekday_number(weekday(row_start))) % 7);
            let week_number, week_year = iso_week(thursday);
            var number: u8[>..] = [];
            format_int(number, week_number, 10, 2, ' ');
            number.push(' ');
            buf.set_stringn(x, y, number, area.right() - x, calendar.week_number_style);
            x += 3;
        }
        for column in 7 {
            if x + 3 > area.right() { break; }
            let value = row_start.add_days(column);
            let same_month = value.year == calendar.display_date.year && value.month == calendar.display_date.month;
            let event_style = calendar.calendar_event_patch(value);
            if same_month {
                var day: u8[>..] = [];
                format_int(day, value.day, 10, 2, ' ');
                buf.set_string(x, y, " ", calendar.default_style);
                buf.set_string(x + 1, y, day, calendar.default_style.patch(event_style));
            } else if calendar.show_surrounding {
                var day: u8[>..] = [];
                format_int(day, value.day, 10, 2, ' ');
                let base_surrounding = calendar.default_style.patch(calendar.surrounding_style);
                buf.set_string(x, y, " ", base_surrounding);
                buf.set_string(x + 1, y, day, base_surrounding.patch(event_style));
            } else {
                let background = Style { bg: calendar.default_style.bg, .. };
                buf.set_string(x, y, "   ", background);
            }
            x += 3;
        }
        y++;
    }
}

fn render_widget(frame: Frame&, calendar: Monthly) { render_monthly(frame.buffer, frame.buffer.area, calendar); }
fn render_widget(frame: Frame&, calendar: Monthly, area: Rect) { render_monthly(frame.buffer, area, calendar); }
