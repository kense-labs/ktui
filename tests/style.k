import ktui from "..";

fn color_case(text: const u8[:], expected: ktui::Color) {
    let color, ok = ktui::parse_color(text);
    assert(ok && color == expected);
}

fn main() {
    assert(ktui::color_from_okhsv(0.0, 1.0, 1.0) == ktui::color_from_u32(0xFF0088));
    assert(ktui::color_from_okhsv(120.0, 0.5, 0.75) == ktui::color_from_u32(0xA5B962));
    assert(ktui::color_from_okhsv(240.0, 1.0, 0.1) == ktui::color_from_u32(0x000F1B));
    assert(ktui::color_from_okhsv(-60.0, 0.25, 1.0) == ktui::color_from_u32(0xDDCDFF));
    assert(ktui::color_from_okhsv(300.0, 0.0, 0.5) == ktui::color_from_u32(0x777777));
    assert(ktui::color_from_okhsv(720.0, 1.0, 0.0) == ktui::color_from_u32(0x000000));

    let direct = ktui::Style { add_modifier: ktui::UNDER_DOTTED | ktui::UNDER_CURLED | ktui::BOLD, .. };
    assert(!direct.has_modifier(0));
    let normalized = direct.patch(ktui::style());
    assert(normalized == ktui::style().bold().under_curled());
    assert(normalized == normalized.patch(ktui::style()));
    assert(direct.remove_modifier(ktui::UNDER_CURLED).effective_modifiers() == ktui::BOLD);
    let conflict = ktui::Style { add_modifier: ktui::ALL_UNDERLINES, sub_modifier: ktui::UNDERLINED, .. };
    assert(direct.patch(conflict).sub_modifier == ktui::ALL_UNDERLINES);
    check_resets();
    check_style_records();
    assert(ktui::color_from_hsl(-240.0, 0.5, 0.75) == ktui::color_from_u32(0x9FDF9F));
    assert(ktui::color_from_hsluv(120.0, 50.0, 75.0) == ktui::color_from_u32(0x93C681));
    assert(ktui::color_from_hsluv(0.0, 150.0, 75.0) == ktui::color_from_u32(0xFF9CB1));
    assert(ktui::color_from_hsluv(-180.0, 50.0, 75.0) == ktui::color_from_u32(0x87C4BC));
    color_case("#F44336", ktui::MATERIAL_RED.c500);
    color_case("#020617", ktui::TAILWIND_SLATE.c950);
    color_case("bRight-bLue", ktui::Color.LightBlue);
    color_case("dark grey", ktui::Color.DarkGray);
    color_case("light_silver", ktui::Color.White);
    color_case("+255", ktui::Color.Indexed { index: 255 });
    color_case("reset", ktui::Color.Reset);
    let invalid: const u8[:][6] = ["", "-1", "256", "#FFF", "#XYZZZZ", "brightreset"];
    for text in invalid {
        let _, ok = ktui::parse_color(text);
        assert(!ok);
    }
    let dashed = ktui::style().bold().under_curled().patch(ktui::style().under_dashed());
    assert(dashed.has_modifier(ktui::UNDER_DASHED | ktui::BOLD));
    assert(!dashed.has_modifier(ktui::UNDER_CURLED));
    let both = ktui::add_modifier(dashed, ktui::DOUBLE_UNDERLINED | ktui::UNDER_DOTTED);
    assert(both.effective_modifiers() == (ktui::DOUBLE_UNDERLINED | ktui::BOLD));
    var out: u8[>..] = [];
    ktui::push_sgr(out, both);
    assert(out == "\x1b[0;1;4:2m");
    print("style tests passed");
}

fn check_resets() {
    let inherited = ktui::styled(ktui::Color.Red).on(ktui::Color.Green).underline(ktui::Color.Blue).bold();
    let defaults = ktui::reset_style();
    let neutral = inherited.patch(defaults);
    assert(neutral.fg == ktui::Color.Reset && neutral.bg == ktui::Color.Reset);
    assert(neutral.underline_color == ktui::Color.Reset && neutral.effective_modifiers() == 0);
    let selective = inherited.patch(ktui::styled(ktui::Color.Reset));
    assert(selective.fg == ktui::Color.Reset && selective.bg == ktui::Color.Green);
    assert(selective.underline_color == ktui::Color.Blue && selective.has_modifier(ktui::BOLD));
    let parts = [ktui::span("a"), ktui::span("b").reset_style(), ktui::span("c").patch_style(ktui::style().italic())];
    let lines = [ktui::spanned_line(parts).patch_style(inherited), ktui::raw_line("x").reset_style()];
    let value = ktui::text_from_lines(lines).patch_style(inherited).aligned_text(ktui::Alignment.Right);
    var b = ktui::buffer(ktui::rect(0, 0, 4, 3));
    ktui::render_text_widget(b, b.area, value);
    assert(b.cell(1, 0).style.fg == ktui::Color.Red);
    assert(b.cell(2, 0).style.bg == ktui::Color.Reset && b.cell(2, 0).style.effective_modifiers() == 0);
    assert(b.cell(3, 0).style.has_modifier(ktui::ITALIC | ktui::BOLD));
    assert(b.cell(3, 1).style.bg == ktui::Color.Reset && b.cell(3, 2).style.bg == ktui::Color.Green);
    b.reset();
    let before = ktui::buffer(b.area);
    b.set_style(b.area, defaults);
    assert(before.diff(b).len == 0);
    var seen = 0;
    ktui::span("a\t\r\n\x1bb").each_styled_grapheme(inherited) { g =>
        assert(g.symbol == (if seen == 0 { "a" } else { "b" }));
        seen++;
    };
    assert(seen == 2);
    let long = ktui::raw_line("🙂wide").aligned_line(ktui::Alignment.Right);
    ktui::render_line_widget(b, b.area, long);
    assert(b.symbol_at(0, 0) == "w");
}

fn check_style_records() {
    let base = ktui::styled(ktui::Color.Rgb { 1, 2, 3 }).on(ktui::Color.Reset);
    let mixed = ktui::underline_color(base, ktui::Color.Indexed { index: 254 }).bold().remove_modifier(ktui::CROSSED_OUT);
    let bytes: u8[16] = [19, 1, 2, 3, 1, 0, 0, 0, 18, 254, 0, 0, 1, 0, 0, 1];
    assert(mixed.style_record() == bytes);
    for value in [ktui::style(), ktui::reset_style(), mixed] {
        let result, valid = ktui::style_from_record(value.style_record());
        assert(valid && result == value);
    }
    for i in 8192 {
        let value = ktui::Style { add_modifier: i as u16, sub_modifier: (8191 - i) as u16, .. };
        let result, valid = ktui::style_from_record(value.style_record());
        assert(valid && result == value);
    }
    for tag in 256 {
        var data: u8[16] = [0; 16];
        data[0] = tag as u8;
        let result, valid = ktui::style_from_record(data);
        assert(valid == (tag < 20));
        if valid { assert(result.style_record() == data); }
    }
    for i in [0, 2, 3, 6, 7, 10, 11, 13, 15] {
        var bad = bytes;
        if i == 2 || i == 3 { bad[0] = 1; }
        bad[i] = 255;
        let result, valid = ktui::style_from_record(bad);
        assert(!valid && result == ktui::style());
    }
    for i in 16 {
        let result, valid = ktui::style_from_record(bytes[..i]);
        assert(!valid && result == ktui::style());
    }
}
