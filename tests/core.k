import ktui from "..";

fn main() {
    let area = ktui::rect(0, 0, 12, 3);
    assert(area.area() == 36);
    assert(area.contains(ktui::Position { 11, 2 }));
    assert(!area.contains(ktui::Position { 12, 2 }));
    assert(ktui::Rect { x: 65530, width: 20, .. }.right() == 65535);

    var buf = ktui::buffer(area);
    buf.set_string(0, 0, "hello", ktui::styled(ktui::Color.Green).bold());
    buf.set_string(0, 1, "界x", ktui::style());
    assert(buf.render_to_string() == "hello       \n界x         \n            ");
    assert(ktui::string_width("a界🙂") == 5);
    assert(ktui::string_width("👩‍💻") == 2);
    assert(ktui::string_width("👶🏿̈‍👶🏿") == 4);
    assert(ktui::string_width("👶̈‍👶‍👶") == 4);
    assert(ktui::string_width("👶🏿‍👶🏿") == 2);
    assert(ktui::string_width("ស្ត្រី") == 2);
    assert(ktui::string_width("ផ្អម") == 2);
    assert(ktui::string_width("👍🏽") == 2);
    assert(ktui::string_width("🇨🇳") == 2);
    assert(ktui::string_width("é") == 1);
    assert(ktui::string_width("각") == 2);

    var graphemes = ktui::buffer(ktui::rect(0, 0, 8, 1));
    let end = graphemes.set_string(0, 0, "👩‍💻🇨🇳", ktui::style());
    assert(end == 4);
    assert(graphemes.content[0].symbol == "👩‍💻");
    assert(graphemes.content[1].skip);
    assert(graphemes.content[2].symbol == "🇨🇳");
    assert(graphemes.content[3].skip);

    let rows = ktui::vertical([ktui::length(1), ktui::fill()]).split(area);
    assert(rows.len == 2);
    assert(rows[0] == ktui::rect(0, 0, 12, 1));
    assert(rows[1] == ktui::rect(0, 1, 12, 2));

    let cols = ktui::horizontal([ktui::percentage(50), ktui::fill()]).split(area);
    assert(cols[0].width == 6 && cols[1].width == 6);

    let capped = ktui::horizontal([ktui::constraint_max(2), ktui::fill()]).split(ktui::rect(0, 0, 10, 1));
    assert(capped[0].width == 2 && capped[1].width == 8);
    let separated = ktui::horizontal([ktui::length(1), ktui::length(1)])
        .with_flex(ktui::Flex.SpaceBetween)
        .split(ktui::rect(0, 0, 5, 1));
    assert(separated[0].x == 0 && separated[1].x == 4);

    let merged = ktui::styled(ktui::Color.Red).bold().patch(ktui::styled(ktui::Color.Blue));
    assert(merged.fg == ktui::Color.Blue);
    assert(merged.effective_modifiers() == ktui::BOLD);

    // Geometry high-coordinate saturation (no u16 overflow in --debug).
    let high = ktui::rect(65534, 65534, 4, 4);
    let inner_high = high.inner(ktui::Margin { horizontal: 2, vertical: 2 });
    assert(inner_high == ktui::Rect { .. });
    let padded_high = ktui::rect(65533, 65533, 10, 10).padded(ktui::Padding { left: 5, top: 5, right: 1, bottom: 1 });
    assert(high == ktui::Rect { 65534, 65534, 1, 1 });
    assert(padded_high.is_empty());
    let bounds = ktui::rect(2, 3, 10, 8);
    let beyond = ktui::rect(15, 5, 3, 4);
    assert(beyond.clamp_rect(bounds) == ktui::rect(9, 5, 3, 4));
    assert(!bounds.intersects(beyond) && bounds.intersection(beyond) == ktui::rect(15, 5, 0, 4));
    assert(bounds.union(ktui::Rect { .. }) == ktui::rect(0, 0, 12, 11));
    let margin = ktui::Margin { 2, 1 };
    assert(bounds.outer(margin).inner(margin) == bounds);
    assert(high.resize(ktui::Size { 100, 100 }) == high);
    assert(ktui::Position { 10, 2 }.offset(ktui::Offset { -12, 2147483647 }) == ktui::Position { 0, 65535 });
    assert(ktui::aligned_offset(ktui::VerticalAlignment.Bottom, 8, 2) == 6);
    let off_high = ktui::rect(65530, 65530, 2, 2).offset(ktui::Position { x: 20, y: 20 });
    assert(off_high.x == 65535 && off_high.y == 65535);

    // Layout priority, Fill(0), Ratio, Flex remainder, and large spacing regressions.
    let shifted = ktui::rect(20, 10, 3, 4).offset(ktui::Offset { x: -30, y: 2147483647 });
    assert(shifted == ktui::rect(0, 65531, 3, 4));
    let legacy = ktui::vertical([ktui::length(2), ktui::length(2)]).with_spacing(1)
        .with_flex(ktui::Flex.Legacy).split(ktui::rect(3, 4, 8, 10));
    assert(legacy[0] == ktui::rect(3, 4, 8, 2) && legacy[1] == ktui::rect(3, 7, 8, 7));
    let spans, gaps = ktui::horizontal([ktui::length(2), ktui::length(2)])
        .with_spacing(2).with_flex(ktui::Flex.Center).split_with_spacers(ktui::rect(1, 3, 10, 4));
    assert(spans.len == 2 && gaps.len == 3);
    assert(gaps[0] == ktui::rect(1, 3, 2, 4) && gaps[1] == ktui::rect(5, 3, 2, 4));
    assert(gaps[2] == ktui::rect(9, 3, 2, 4));
    let w10 = ktui::rect(0, 0, 10, 1);
    let min_fill = ktui::horizontal([ktui::constraint_min(5), ktui::fill()]).split(w10);
    assert(min_fill[0].width == 5 && min_fill[1].width == 5);

    let max_fill = ktui::horizontal([ktui::constraint_max(5), ktui::fill(10)]).split(w10);
    assert(max_fill[0].width == 5 && max_fill[1].width == 5);

    let max_len = ktui::horizontal([ktui::constraint_max(5), ktui::length(8)]).split(w10);
    assert(max_len[0].width == 2 && max_len[1].width == 8);

    let len_min = ktui::horizontal([ktui::length(6), ktui::constraint_min(4)]).split(ktui::rect(0, 0, 8, 1));
    assert(len_min[0].width == 4 && len_min[1].width == 4);

    let pct_len = ktui::horizontal([ktui::percentage(50), ktui::length(6)]).split(w10);
    assert(pct_len[0].width == 4 && pct_len[1].width == 6);

    let min_min = ktui::horizontal([ktui::constraint_min(2), ktui::constraint_min(6)]).split(w10);
    assert(min_min[0].width == 4 && min_min[1].width == 6);

    let fill_zero = ktui::horizontal([ktui::fill(0), ktui::fill(1)]).split(w10);
    assert(fill_zero[0].width == 0 && fill_zero[1].width == 10);

    let fill_weighted = ktui::horizontal([ktui::fill(1), ktui::fill(2)]).split(w10);
    assert(fill_weighted[0].width == 3 && fill_weighted[1].width == 7);

    let ratios = ktui::horizontal([ktui::ratio(1, 3), ktui::ratio(2, 3)]).split(w10);
    assert(ratios[0].width == 3 && ratios[1].width == 7);

    let over_ratio = ktui::horizontal([ktui::ratio(3, 2), ktui::fill()]).split(w10);
    assert(over_ratio[0].width == 10 && over_ratio[1].width == 0);

    let zero_r: ktui::Constraint = ktui::Constraint.Ratio { numerator: 1, denominator: 0 };
    let zero_ratio = ktui::horizontal([zero_r, ktui::fill()]).split(w10);
    assert(zero_ratio[0].width == 10 && zero_ratio[1].width == 0);

    let sb3 = ktui::horizontal([ktui::length(1), ktui::length(1), ktui::length(1)])
        .with_flex(ktui::Flex.SpaceBetween)
        .split(ktui::rect(0, 0, 6, 1));
    assert(sb3[0].x == 0 && sb3[1].x == 3 && sb3[2].x == 5);

    let sa2 = ktui::horizontal([ktui::length(1), ktui::length(1)])
        .with_flex(ktui::Flex.SpaceAround)
        .split(ktui::rect(0, 0, 6, 1));
    assert(sa2[0].x == 1 && sa2[1].x == 4);

    let se2 = ktui::horizontal([ktui::length(1), ktui::length(1)])
        .with_flex(ktui::Flex.SpaceEvenly)
        .split(ktui::rect(0, 0, 8, 1));
    assert(se2[0].x == 2 && se2[1].x == 5);

    let uneven = ktui::horizontal([ktui::length(6), ktui::length(6)])
        .with_flex(ktui::Flex.SpaceEvenly).split(ktui::rect(3, 2, 13, 1));
    assert(uneven[0].x == 3 && uneven[1].x == 10);

    let big_gap = ktui::horizontal([ktui::length(2), ktui::length(2)])
        .with_spacing(20)
        .split(ktui::rect(0, 0, 5, 1));
    assert(big_gap[0].x == 0 && big_gap[0].width == 0 && big_gap[1].x == 5 && big_gap[1].width == 0);

    // Unicode grapheme width, control chars, cross-span truncation and raw text width.
    assert(ktui::string_width("❤️") == 2);
    assert(ktui::string_width("1️⃣") == 2);
    assert(ktui::string_width("✨⭐") == 4);
    assert(ktui::string_width("🇨🇳🇺🇸") == 4);
    assert(ktui::string_width("🇨") == 1);
    assert(ktui::string_width("a\xE2\x80\x8Db") == 2);
    assert(ktui::string_width("a\xE2\x80\x8Bb") == 2);
    assert(ktui::string_width("가\xE1\x85\xA1") == 2);
    assert(ktui::string_width("가\xE1\x86\xA8") == 2);
    assert(ktui::string_width("\xE1\x84\x80가") == 4);
    assert(ktui::text_width(ktui::raw_text("ab\ncdef")) == 4);

    var ctrl_buf = ktui::buffer(ktui::rect(0, 0, 4, 1));
    ctrl_buf.set_string(0, 0, "a\nb\x1b", ktui::style());
    assert(ctrl_buf.content[0].symbol == "a" && ctrl_buf.content[1].symbol == "b");

    var span_trunc = ktui::buffer(ktui::rect(0, 0, 2, 1));
    let trunc_spans = [ktui::span("a"), ktui::span("界"), ktui::span("b")];
    span_trunc.set_line(0, 0, ktui::spanned_line(trunc_spans), 2);
    assert(span_trunc.render_to_string() == "ab");

    var sym_buf = ktui::buffer(ktui::rect(0, 0, 4, 1));
    sym_buf.set_string(0, 0, "界x", ktui::style());
    sym_buf.set_symbol(1, 0, "y");
    assert(sym_buf.content[0].symbol == " " && sym_buf.content[1].symbol == "y" && !sym_buf.content[1].skip);
    var long_utf8: u8[>..] = [];
    for i in 12 { long_utf8.append("界"); }
    sym_buf.set_symbol(2, 0, long_utf8);
    assert(sym_buf.content[2].symbol.len == 30);

    // render_clear clears both halves of a wide glyph cleanly.
    var clear_wide = ktui::buffer(ktui::rect(0, 0, 4, 1));
    clear_wide.set_string(0, 0, "界a", ktui::style());
    ktui::render_clear(clear_wide, ktui::rect(0, 0, 1, 1));
    assert(clear_wide.content[0].symbol == " " && clear_wide.content[1].symbol == " " && !clear_wide.content[1].skip);
    clear_wide.set_string(0, 0, "界a", ktui::style());
    ktui::render_clear(clear_wide, ktui::rect(1, 0, 1, 1));
    assert(clear_wide.content[0].symbol == " " && clear_wide.content[1].symbol == " " && !clear_wide.content[1].skip);

    // Round 3 regressions: cumulative rounding, underline() sub_modifier,
    // and narrow Extended_Pictographic + emoji skin-tone modifier width.
    let prop_eq = ktui::horizontal([ktui::length(10), ktui::length(10), ktui::length(10)]).split(ktui::rect(0, 0, 5, 1));
    assert(prop_eq[0].width == 2 && prop_eq[1].width == 1 && prop_eq[2].width == 2);
    let prop_4 = ktui::horizontal([ktui::length(10), ktui::length(10), ktui::length(10), ktui::length(10)]).split(ktui::rect(0, 0, 3, 1));
    assert(prop_4[0].width == 1 && prop_4[1].width == 1 && prop_4[2].width == 0 && prop_4[3].width == 1);

    let re_ul = ktui::style().remove_modifier(ktui::UNDERLINED).underline(ktui::Color.Red);
    assert(re_ul.effective_modifiers() == ktui::UNDERLINED);

    assert(ktui::string_width("\xE2\x98\x9D\xF0\x9F\x8F\xBD") == 2);
    var emoji_mod_buf = ktui::buffer(ktui::rect(0, 0, 4, 1));
    assert(emoji_mod_buf.set_string(0, 0, "\xE2\x98\x9D\xF0\x9F\x8F\xBDx", ktui::style()) == 3);
    assert(emoji_mod_buf.content[0].symbol == "\xE2\x98\x9D\xF0\x9F\x8F\xBD" && emoji_mod_buf.content[1].skip);

    // Round 4 regressions: SpaceEvenly/SpaceAround with spacing.
    let se_sp = ktui::horizontal([ktui::length(2), ktui::length(2)])
        .with_flex(ktui::Flex.SpaceEvenly)
        .with_spacing(1)
        .split(ktui::rect(0, 0, 10, 1));
    assert(se_sp[0].x == 2 && se_sp[1].x == 6);
    let se_min_sp = ktui::horizontal([ktui::length(2), ktui::length(2)])
        .with_flex(ktui::Flex.SpaceEvenly)
        .with_spacing(4)
        .split(ktui::rect(0, 0, 10, 1));
    assert(se_min_sp[0] == ktui::rect(3, 0, 0, 1) && se_min_sp[1] == ktui::rect(7, 0, 0, 1));
    let sa_sp = ktui::horizontal([ktui::length(2), ktui::length(2)])
        .with_flex(ktui::Flex.SpaceAround)
        .with_spacing(1)
        .split(ktui::rect(0, 0, 8, 1));
    assert(sa_sp[0].x == 1 && sa_sp[1].x == 5);

    // Round 5 regressions: Hangul V/T jamo width 0 & Hangul Jamo Extended-A width 2.
    assert(ktui::string_width("\xE1\x85\xA1") == 0);
    assert(ktui::string_width("\xE1\x86\xA8") == 0);
    assert(ktui::string_width("\xEA\xA5\xA0") == 2);

    // Round 6 regression: layout split saturates extent at u16 coordinate boundary (65535).
    let sat_split = ktui::horizontal([ktui::length(6), ktui::length(4)])
        .split(ktui::Rect { x: 65530, y: 0, width: 10, height: 1 });
    assert(sat_split[0].x as i64 + sat_split[0].width <= 65535);
    assert(sat_split[1].x as i64 + sat_split[1].width <= 65535);
    assert(sat_split[0].width + sat_split[1].width == 5);

    let narrow = ktui::rect(3, 2, 0, 1);
    let empty_cols = ktui::horizontal([ktui::length(6), ktui::fill()]).split(narrow);
    assert(empty_cols[0] == narrow && empty_cols[1] == narrow);
    let odd = ktui::horizontal([ktui::length(6), ktui::length(6)])
        .with_flex(ktui::Flex.Center).split(ktui::rect(3, 2, 13, 1));
    assert(odd[0].x == 4 && odd[1].x == 10);

    // Round 8: Layout centered helpers.
    let c_box = ktui::rect(0, 0, 20, 10);
    assert(c_box.centered(ktui::percentage(50), ktui::length(4)) == ktui::rect(5, 3, 10, 4));
    assert(c_box.centered_horizontally(ktui::length(6)) == ktui::rect(7, 0, 6, 10));
    assert(c_box.centered_vertically(ktui::length(2)) == ktui::rect(0, 4, 20, 2));
    assert(ktui::Rect { .. }.centered(ktui::length(4), ktui::length(2)).is_empty());

    // Round 9: Layout with_overlap & Buffer::merge_buffer.
    let ov_panes = ktui::horizontal([ktui::fill(), ktui::fill()]).with_overlap(1).split(ktui::rect(0, 0, 5, 3));
    assert(ov_panes[0] == ktui::rect(0, 0, 3, 3) && ov_panes[1] == ktui::rect(2, 0, 3, 3));
    let big_ov = ktui::horizontal([ktui::length(2), ktui::length(2)]).with_overlap(5).split(ktui::rect(0, 0, 10, 1));
    assert(big_ov[0].x == 0 && big_ov[1].x == 0);

    var m_dst = ktui::buffer(ktui::rect(0, 0, 2, 1));
    m_dst.set_string(0, 0, "ab", ktui::style());
    var m_src = ktui::buffer(ktui::rect(2, 0, 2, 1));
    m_src.set_string(2, 0, "cd", ktui::style());
    m_dst.merge_buffer(m_src);
    assert(m_dst.area == ktui::rect(0, 0, 4, 1) && m_dst.render_to_string() == "abcd");

    var mw_dst = ktui::buffer(ktui::rect(0, 0, 4, 1));
    mw_dst.set_string(0, 0, "界界", ktui::style());
    var mw_src = ktui::buffer(ktui::rect(1, 0, 2, 1));
    mw_src.set_string(1, 0, "xy", ktui::style());
    mw_dst.merge_buffer(mw_src);
    assert(mw_dst.render_to_string() == " xy ");

    // Rect clamp_position, rect_rows, rect_columns.
    let cr = ktui::rect(2, 3, 4, 5);
    let cp_in = cr.clamp_position(ktui::Position { x: 4, y: 5 });
    assert(cp_in.x == 4 && cp_in.y == 5);
    let cp_lo = cr.clamp_position(ktui::Position { x: 0, y: 1 });
    assert(cp_lo.x == 2 && cp_lo.y == 3);
    let cp_hi = cr.clamp_position(ktui::Position { x: 20, y: 20 });
    assert(cp_hi.x == 5 && cp_hi.y == 7);
    let empty_cr = ktui::rect(10, 12, 0, 0);
    let cp_empty = empty_cr.clamp_position(ktui::Position { x: 99, y: 99 });
    assert(cp_empty.x == 10 && cp_empty.y == 12);
    let sat_cr = ktui::rect(65530, 65530, 100, 100);
    let cp_sat = sat_cr.clamp_position(ktui::Position { x: 65535, y: 65535 });
    assert(cp_sat.x == 65534 && cp_sat.y == 65534);

    let rows = ktui::rect(1, 2, 4, 3).rect_rows();
    assert(rows.len == 3);
    assert(rows[0].x == 1 && rows[0].y == 2 && rows[0].width == 4 && rows[0].height == 1);
    assert(rows[2].x == 1 && rows[2].y == 4 && rows[2].width == 4 && rows[2].height == 1);
    let cols = ktui::rect(1, 2, 3, 4).rect_columns();
    assert(cols.len == 3);
    assert(cols[0].x == 1 && cols[0].y == 2 && cols[0].width == 1 && cols[0].height == 4);
    assert(cols[2].x == 3 && cols[2].y == 2 && cols[2].width == 1 && cols[2].height == 4);
    assert(ktui::rect(0, 0, 0, 2).rect_rows().len == 2);
    assert(ktui::rect(0, 0, 3, 0).rect_columns().len == 3);
    assert(ktui::rect(0, 0, 0, 0).rect_rows().len == 0);
    assert(ktui::rect(0, 0, 0, 0).rect_columns().len == 0);

    // Rect padded non-empty and high-coordinate clamping.
    let pad_r = ktui::rect(10, 20, 30, 40).padded(ktui::uniform_padding(5));
    assert(pad_r == ktui::rect(15, 25, 20, 30));
    assert(ktui::rect(10, 20, 4, 4).padded(ktui::uniform_padding(5)).is_empty());

    print("core tests passed");
}
