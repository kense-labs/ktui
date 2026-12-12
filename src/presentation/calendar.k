// Monthly calendar configuration and rendering.
namespace ktui;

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
        let left,right = calendar.container.horizontal_space();
        width += left+right;
    }
    return if width > 65535 { 65535 } else { width };
}
fn monthly_height(calendar: Monthly) -> i64 {
    var height = calendar.calendar_weeks();
    if calendar.show_month { height++; }
    if calendar.show_weekdays { height++; }
    if calendar.has_block {
        let top,bottom = calendar.container.vertical_space();
        height += top+bottom;
    }
    return if height > 65535 { 65535 } else { height };
}
fn calendar_event_patch(calendar: Monthly, value: Date) -> Style {
    var result = Style { .. };
    for event in calendar.events { if event.date == value { result = event.style; } }
    return result;
}
fn month_name(month: i64) -> const u8[:] {
    if month < 1 || month > 12 { return ""; }
    return MONTH_NAMES[month - 1];
}

fn render_monthly(buf: Buffer&, target: Rect, calendar: Monthly) {
    if calendar.events.len == 0 {
        render_monthly_with(buf, target, calendar) { value => style() };
        return;
    }
    // The calendar covers at most six weeks. Index only those dates, in
    // input order so the last occurrence of each date wins.
    if target.intersection(buf.area).is_empty() { return; }
    let first = calendar.display_date.first_of_month().days_from_civil() - calendar.calendar_leading_days();
    var indices: i64[42] = [-1;42];
    for event, i in calendar.events {
        let delta = (event.date.year as i64) - calendar.display_date.year;
        if delta < -1 || delta > 1 || !event.date.is_valid_date() { continue; }
        let day = event.date.days_from_civil() - first;
        if day >= 0 && day < indices.len { indices[day] = i; }
    }
    render_monthly_with(buf, target, calendar) { value =>
        let index = indices[value.days_from_civil() - first];
        if index < 0 { style() } else { calendar.events[index].style }
    };
}

// The callback is evaluated for each visible date and returns its event style.
fn render_monthly_with<F>(buf: Buffer&, target: Rect, calendar: Monthly) {
    var area = target.intersection(buf.area);
    if calendar.has_block {
        render_block(buf, area, calendar.container);
        area = calendar.container.inner(area);
    }
    if area.is_empty() { return; }
    let background = Style { bg: calendar.default_style.bg,
        reset_colors: calendar.default_style.reset_colors & RESET_BG, .. };
    var y = area.y as i64;
    if calendar.show_month && y < area.bottom() {
        var header: u8[>..] = [];
        format(header, month_name(calendar.display_date.month), " ");
        format_int(header, calendar.display_date.year, 10, 4, '0');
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
            if x >= area.right() { break; }
            let day = weekday_from_number(weekday_number(calendar.first_day_of_week) + column);
            buf.set_string(x, y, " ", calendar.weekdays_style);
            buf.set_stringn(x + 1, y, weekday_abbreviation(day), area.right() - x - 1, calendar.weekdays_style);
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
            let monday = row_start.add_days((1 - weekday_number(weekday(row_start))) % 7);
            var number: u8[3] = [' ', ' ', ' '];
            if monday.is_valid_date() {
                let week_number, week_year = iso_week(monday);
                if week_number >= 10 { number[0] = (48 + week_number / 10) as u8; }
                number[1] = (48 + week_number % 10) as u8;
            }
            buf.set_stringn(x, y, number, area.right() - x, calendar.week_number_style);
            x += 3;
        }
        for column in 7 {
            if x >= area.right() { break; }
            let value = row_start.add_days(column);
            let same_month = value.year == calendar.display_date.year && value.month == calendar.display_date.month;
            buf.set_string(x, y, " ", if column == 0 { Style { .. } } else { background });
            let remaining = area.right() - x - 1;
            if !value.is_valid_date() {
                buf.set_stringn(x + 1, y, "  ", remaining, Style { .. });
            } else if same_month || calendar.show_surrounding {
                var day: u8[2] = [' ', (48 + value.day % 10) as u8];
                if value.day >= 10 { day[0] = (48 + value.day / 10) as u8; }
                let base = if same_month { calendar.default_style } else { calendar.default_style.patch(calendar.surrounding_style) };
                let event_style = F(value);
                buf.set_stringn(x + 1, y, day, remaining, base.patch(event_style));
            } else {
                buf.set_stringn(x + 1, y, "  ", remaining, background);
            }
            x += 3;
        }
        y++;
    }
}

fn render_widget(frame: Frame&, calendar: Monthly) { render_monthly(frame.buffer, frame.buffer.area, calendar); }
fn render_widget(frame: Frame&, calendar: Monthly, area: Rect) { render_monthly(frame.buffer, area, calendar); }
