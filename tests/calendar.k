import ktui from "..";

fn test_dates() {
    assert(ktui::date(2024, 2, 29).weekday() == ktui::Weekday.Thursday);
    assert(ktui::date(2023, 2, 28).weekday() == ktui::Weekday.Tuesday);
    assert(ktui::date(1970, 1, 1).days_from_civil() == 0);
    assert(ktui::civil_from_days(0) == ktui::date(1970, 1, 1));
    assert(ktui::date(2024, 3, 1).add_days(-1) == ktui::date(2024, 2, 29));
    assert(ktui::date(2023, 12, 31).add_days(1) == ktui::date(2024, 1, 1));
    assert(ktui::days_in_month(2000, 2) == 29);
    assert(ktui::days_in_month(1900, 2) == 28);
    assert(ktui::date(2024, 1, 31).add_months(1) == ktui::date(2024, 2, 29));
    assert(ktui::date(2024, 1, 31).add_months(-1) == ktui::date(2023, 12, 31));
    let invalid, ok = ktui::try_date(2023, 2, 29);
    assert(!ok);
    let week, year = ktui::iso_week(ktui::date(2021, 1, 1));
    assert(week == 53 && year == 2020);
}

fn test_calendar_render() {
    var events = ktui::CalendarEventStore { .. };
    events.add_calendar_event(ktui::date(2026, 11, 26), ktui::styled(ktui::Color.Red).bold());
    var calendar = ktui::monthly_with_events(ktui::date(2026, 11, 1), events.entries)
        .show_month_header(ktui::style().bold())
        .show_weekdays_header(ktui::styled(ktui::Color.Cyan))
        .with_surrounding_dates(ktui::styled(ktui::Color.DarkGray))
        .with_week_numbers(ktui::styled(ktui::Color.Yellow))
        .with_first_weekday(ktui::Weekday.Monday);
    assert(calendar.monthly_width() == 24);
    assert(calendar.monthly_height() == 8);

    var buf = ktui::buffer(ktui::rect(0, 0, calendar.monthly_width(), calendar.monthly_height()));
    ktui::render_monthly(buf, buf.area, calendar);
    assert(ktui::contains_bytes(buf.render_to_string(), "November 2026"));
    assert(ktui::contains_bytes(buf.render_to_string(), "Mo"));
    assert(ktui::contains_bytes(buf.render_to_string(), "26"));
    assert(ktui::contains_bytes(buf.render_to_string(), "30"));
    assert(buf.cell(0, 2).style.fg == ktui::Color.Yellow);

    let event_day = ktui::date(2026, 11, 26);
    let leading = calendar.calendar_leading_days();
    let offset = event_day.day - 1 + leading;
    let row = 2 + offset / 7;
    let column = 3 + (offset % 7) * 3;
    assert(buf.cell(column + 1, row).style.fg == ktui::Color.Red);

    // ISO week follows the Monday in each row. The first gutter and week numbers stay unstyled.
    var cal_bg = ktui::monthly(ktui::date(2024, 1, 2))
        .with_calendar_style(ktui::style().on(ktui::Color.Blue))
        .with_week_numbers(ktui::style())
        .with_first_weekday(ktui::Weekday.Tuesday);
    var cal_bg_buf = ktui::buffer(ktui::rect(0, 0, cal_bg.monthly_width(), cal_bg.monthly_height()));
    ktui::render_monthly(cal_bg_buf, cal_bg_buf.area, cal_bg);
    assert(cal_bg_buf.cell(2, 0).style.bg == ktui::Color.Reset && cal_bg_buf.cell(4, 0).style.bg == ktui::Color.Blue);
    assert(cal_bg_buf.cell(0, 0).symbol == " " && cal_bg_buf.cell(1, 0).symbol == "1");
    assert(cal_bg_buf.cell(1, 1).symbol == "2");

    // Surrounding date event style only colors the 2-digit day and not the leading space.
    var sur_events = ktui::CalendarEventStore { .. };
    sur_events.add_calendar_event(ktui::date(2023, 12, 31), ktui::style().on(ktui::Color.Red));
    let sur_cal = ktui::monthly_with_events(ktui::date(2024, 1, 1), sur_events.entries)
        .with_surrounding_dates(ktui::styled(ktui::Color.DarkGray));
    var sur_buf = ktui::buffer(ktui::rect(0, 0, sur_cal.monthly_width(), sur_cal.monthly_height()));
    ktui::render_monthly(sur_buf, sur_buf.area, sur_cal);
    assert(sur_buf.cell(0, 0).style.bg == ktui::Color.Reset);
    assert(sur_buf.cell(1, 0).style.bg == ktui::Color.Red && sur_buf.cell(2, 0).style.bg == ktui::Color.Red);
}

fn test_date_styler() {
    var today = ktui::CalendarEventStore { .. };
    assert(today.add_today(ktui::style().bold()));
    assert(today.entries.len == 1 && today.entries[0].date.is_valid_date());
    let first = ktui::date(2023, 1, 1);
    var store = ktui::CalendarEventStore { .. };
    store.add_calendar_event(first, ktui::styled(ktui::Color.Blue).bold());
    store.add_calendar_event(first, ktui::styled(ktui::Color.Red));
    assert(store.entries.len == 1 && store.calendar_event_style(first) == ktui::styled(ktui::Color.Red));
    var buf = ktui::buffer(ktui::rect(0, 0, 21, 6));
    ktui::render_monthly_with(buf, buf.area, ktui::monthly(first)) { value =>
        if value.weekday() == ktui::Weekday.Sunday { ktui::style().bold() } else { ktui::style() }
    };
    assert(buf.cell(2, 0).style.add_modifier == ktui::BOLD);
    assert(buf.cell(5, 0).style.add_modifier == 0);
    let repeated = [
        ktui::CalendarEvent { first, ktui::styled(ktui::Color.Blue) },
        ktui::CalendarEvent { first.add_days(-43), ktui::styled(ktui::Color.Green) },
        ktui::CalendarEvent { first.add_days(41), ktui::styled(ktui::Color.Yellow) },
        ktui::CalendarEvent { first, ktui::styled(ktui::Color.Red) },
    ];
    let march = ktui::date(2024, 3, 1);
    let edges = [ktui::CalendarEvent { march.add_days(-5), ktui::styled(ktui::Color.Green) },
                 ktui::CalendarEvent { march.add_days(36), ktui::styled(ktui::Color.Yellow) }];
    let styled = ktui::monthly_with_events(march, edges).with_surrounding_dates(ktui::style());
    ktui::render_monthly(buf, buf.area, styled);
    assert(buf.cell(2, 0).style.fg == ktui::Color.Green && buf.cell(20, 5).style.fg == ktui::Color.Yellow);
    ktui::render_monthly(buf, buf.area, ktui::monthly_with_events(first, repeated));
    assert(buf.cell(2, 0).style.fg == ktui::Color.Red);
    // One full Gregorian cycle includes every month length and weekday alignment.
    for year in 2000..2400 {
        for month in 1..13 {
            let day = ktui::date(year, month, 1);
            assert(ktui::civil_from_days(day.days_from_civil()) == day);
            for start in 7 {
                let cal = ktui::monthly(day).with_first_weekday(ktui::weekday_from_number(start));
                let leading = cal.calendar_leading_days();
                let weeks = cal.calendar_weeks();
                assert(leading >= 0 && leading < 7 && weeks >= 4 && weeks <= 6);
                assert(day.add_days(-leading).weekday() == cal.first_day_of_week);
                assert(weeks * 7 >= leading + ktui::days_in_month(year as i32, month));
            }
        }
    }
}

fn test_custom_symbols() {
    var buf = ktui::buffer(ktui::rect(0, 0, 3, 3));
    ktui::render_block(buf, buf.area, ktui::bordered().with_line_set(ktui::DOUBLE_LINE_SET));
    assert(buf.render_to_string() == "╔═╗\n║ ║\n╚═╝");
    assert(ktui::BRAILLE_DOTS[7] == 128);
    assert(ktui::DOUBLE_VERTICAL_SCROLLBAR_SET.track == "║");
}

fn main() {
    var narrow = ktui::buffer(ktui::rect(0, 0, 2, 2));
    let january = ktui::monthly(ktui::date(2021, 1, 1)).show_month_header(ktui::style());
    let boxed_jan = january.with_calendar_block(ktui::bordered()).with_week_numbers(ktui::style());
    assert(boxed_jan.monthly_width() == 26 && boxed_jan.monthly_height() == january.monthly_height() + 2);
    ktui::render_monthly(narrow, narrow.area, january);
    assert(narrow.symbol_at(0, 0) == "r" && narrow.symbol_at(1, 0) == "y");
    test_dates();
    test_calendar_render();
    test_date_styler();
    test_custom_symbols();
    print("calendar tests passed");
}
