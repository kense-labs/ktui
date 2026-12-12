// Civil dates, week calculations and calendar events.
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
    value.year >= -9999 && value.year <= 9999 && value.month >= 1 && value.month <= 12 &&
        value.day >= 1 && value.day <= days_in_month(value.year, value.month)
}
fn try_date(year: i64, month: i64, day: i64) -> Date, bool {
    if year < -9999 || year > 9999 || month < 1 || month > 12 || day < 1 || day > days_in_month(year as i32, month) {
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
    let jan4 = Date { thursday.year, 1, 4 };
    let week1_thursday = jan4.add_days(3 - (jan4.days_from_civil() + 3) % 7);
    return (thursday.days_from_civil() - week1_thursday.days_from_civil()) / 7 + 1, thursday.year;
}

struct CalendarEvent { date: Date, style: Style = Style { .. } }
root struct CalendarEventStore { entries: CalendarEvent[>..] = [] }
fn add_calendar_event(store: CalendarEventStore&, event_date: Date, style: Style) {
    for entry, i in store.entries {
        if entry.date == event_date { store.entries[i].style = style; return; }
    }
    store.entries.push(CalendarEvent { date: event_date, style: style });
}
fn calendar_event_style(store: const CalendarEventStore&, event_date: Date) -> Style {
    var result = Style { .. };
    for event in store.entries { if event.date == event_date { result = event.style; } }
    return result;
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
