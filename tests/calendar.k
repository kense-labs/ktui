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

    // Calendar default background fills entire inner area, and Tuesday-start ISO week uses Thursday of row.
    var cal_bg = ktui::monthly(ktui::date(2024, 1, 2))
        .with_calendar_style(ktui::style().on(ktui::Color.Blue))
        .with_week_numbers(ktui::style())
        .with_first_weekday(ktui::Weekday.Tuesday);
    var cal_bg_buf = ktui::buffer(ktui::rect(0, 0, cal_bg.monthly_width(), cal_bg.monthly_height()));
    ktui::render_monthly(cal_bg_buf, cal_bg_buf.area, cal_bg);
    assert(cal_bg_buf.cell(2, 0).style.bg == ktui::Color.Blue);
    assert(cal_bg_buf.cell(0, 0).symbol == "5" && cal_bg_buf.cell(1, 0).symbol == "2");
    assert(cal_bg_buf.cell(1, 1).symbol == "1");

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

fn test_custom_symbols() {
    var buf = ktui::buffer(ktui::rect(0, 0, 3, 3));
    ktui::render_block(buf, buf.area, ktui::bordered().with_line_set(ktui::DOUBLE_LINE_SET));
    assert(buf.render_to_string() == "╔═╗\n║ ║\n╚═╝");
    assert(ktui::BRAILLE_DOTS[7] == 128);
    assert(ktui::DOUBLE_VERTICAL_SCROLLBAR_SET.track == "║");
}

fn main() {
    test_dates();
    test_calendar_render();
    test_custom_symbols();
    print("calendar tests passed");
}
