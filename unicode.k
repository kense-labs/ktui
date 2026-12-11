// UTF-8 decoding and terminal column widths. Invalid input uses U+FFFD.
namespace ktui;

fn utf8_decode(s: const u8[:], at: i64) -> u32, i64 {
    let b0 = s[at];
    if b0 < 0x80 { return b0, 1; }
    if b0 >= 0xC2 && b0 <= 0xDF && at + 1 < s.len {
        let b1 = s[at + 1];
        if b1 >= 0x80 && b1 <= 0xBF {
            return (((b0 as u32) & 0x1F) << 6) | ((b1 as u32) & 0x3F), 2;
        }
    }
    if b0 >= 0xE0 && b0 <= 0xEF && at + 2 < s.len {
        let b1 = s[at + 1];
        let b2 = s[at + 2];
        let valid_second = b1 >= 0x80 && b1 <= 0xBF &&
            (b0 != 0xE0 || b1 >= 0xA0) && (b0 != 0xED || b1 <= 0x9F);
        if valid_second && b2 >= 0x80 && b2 <= 0xBF {
            return (((b0 as u32) & 0x0F) << 12) | (((b1 as u32) & 0x3F) << 6) | ((b2 as u32) & 0x3F), 3;
        }
    }
    if b0 >= 0xF0 && b0 <= 0xF4 && at + 3 < s.len {
        let b1 = s[at + 1];
        let b2 = s[at + 2];
        let b3 = s[at + 3];
        let valid_second = b1 >= 0x80 && b1 <= 0xBF &&
            (b0 != 0xF0 || b1 >= 0x90) && (b0 != 0xF4 || b1 <= 0x8F);
        if valid_second && b2 >= 0x80 && b2 <= 0xBF && b3 >= 0x80 && b3 <= 0xBF {
            return (((b0 as u32) & 7) << 18) | (((b1 as u32) & 0x3F) << 12) |
                (((b2 as u32) & 0x3F) << 6) | ((b3 as u32) & 0x3F), 4;
        }
    }
    return 0xFFFD, 1;
}

fn is_zero_width_format(cp: u32) -> bool {
    cp == 0x200B || (cp >= 0x200E && cp <= 0x200F) ||
    (cp >= 0x202A && cp <= 0x202E) || (cp >= 0x2060 && cp <= 0x2064) ||
    cp == 0xFEFF
}

fn is_control(cp: u32) -> bool {
    cp < 0x20 || (cp >= 0x7F && cp < 0xA0)
}

fn is_combining(cp: u32) -> bool {
    (cp >= 0x0300 && cp <= 0x036F) || (cp >= 0x0483 && cp <= 0x0489) ||
    (cp >= 0x0591 && cp <= 0x05BD) || cp == 0x05BF || cp == 0x05C1 || cp == 0x05C2 ||
    (cp >= 0x0610 && cp <= 0x061A) || (cp >= 0x064B && cp <= 0x065F) || cp == 0x0670 ||
    (cp >= 0x06D6 && cp <= 0x06ED) || (cp >= 0x0711 && cp <= 0x0711) ||
    (cp >= 0x0730 && cp <= 0x074A) || (cp >= 0x07A6 && cp <= 0x07B0) ||
    (cp >= 0x07EB && cp <= 0x07F3) || (cp >= 0x0816 && cp <= 0x082D) ||
    (cp >= 0x0859 && cp <= 0x085B) || (cp >= 0x08D3 && cp <= 0x0902) ||
    (cp >= 0x093A && cp <= 0x093C) || cp == 0x0941 || cp == 0x0948 || cp == 0x094D ||
    (cp >= 0x0951 && cp <= 0x0957) || (cp >= 0x0962 && cp <= 0x0963) ||
    (cp >= 0x0981 && cp <= 0x0981) || cp == 0x09BC || cp == 0x09C1 || cp == 0x09C4 ||
    cp == 0x09CD || (cp >= 0x09E2 && cp <= 0x09E3) || (cp >= 0x0A01 && cp <= 0x0A02) ||
    cp == 0x0A3C || cp == 0x0A41 || cp == 0x0A42 || cp == 0x0A47 || cp == 0x0A48 ||
    (cp >= 0x0A4B && cp <= 0x0A4D) || (cp >= 0x0ABC && cp <= 0x0ABC) ||
    (cp >= 0x0B3C && cp <= 0x0B3C) || (cp >= 0x0B3F && cp <= 0x0B3F) ||
    (cp >= 0x0C3E && cp <= 0x0C40) || (cp >= 0x0C46 && cp <= 0x0C56) ||
    (cp >= 0x0D41 && cp <= 0x0D44) || (cp >= 0x0DCA && cp <= 0x0DCA) ||
    (cp >= 0x0E31 && cp <= 0x0E31) || (cp >= 0x0E34 && cp <= 0x0E3A) ||
    (cp >= 0x0E47 && cp <= 0x0E4E) || (cp >= 0x0EB1 && cp <= 0x0EB1) ||
    (cp >= 0x0EB4 && cp <= 0x0EBC) || (cp >= 0x0EC8 && cp <= 0x0ECD) ||
    (cp >= 0x0F18 && cp <= 0x0F19) || cp == 0x0F35 || cp == 0x0F37 || cp == 0x0F39 ||
    (cp >= 0x0F71 && cp <= 0x0F84) || (cp >= 0x0F86 && cp <= 0x0F87) ||
    (cp >= 0x0F8D && cp <= 0x0F97) || (cp >= 0x0F99 && cp <= 0x0FBC) ||
    (cp >= 0x102D && cp <= 0x1030) || (cp >= 0x1032 && cp <= 0x1037) ||
    (cp >= 0x1039 && cp <= 0x103A) || (cp >= 0x135D && cp <= 0x135F) ||
    (cp >= 0x1712 && cp <= 0x1714) || (cp >= 0x1732 && cp <= 0x1734) ||
    (cp >= 0x1752 && cp <= 0x1753) || (cp >= 0x1772 && cp <= 0x1773) ||
    (cp >= 0x17B4 && cp <= 0x17B5) || (cp >= 0x17B7 && cp <= 0x17BD) ||
    (cp >= 0x17C9 && cp <= 0x17D3) || (cp >= 0x180B && cp <= 0x180E) ||
    (cp >= 0x18A9 && cp <= 0x18A9) || (cp >= 0x1AB0 && cp <= 0x1AFF) ||
    (cp >= 0x1B00 && cp <= 0x1B03) || cp == 0x1B34 || (cp >= 0x1B36 && cp <= 0x1B3A) ||
    (cp >= 0x1B3C && cp <= 0x1B3C) || cp == 0x1B42 || (cp >= 0x1B6B && cp <= 0x1B73) ||
    (cp >= 0x1DC0 && cp <= 0x1DFF) || cp == 0x200C || cp == 0x200D ||
    (cp >= 0x20D0 && cp <= 0x20FF) || (cp >= 0x2CEF && cp <= 0x2CF1) ||
    (cp >= 0x2D7F && cp <= 0x2D7F) || (cp >= 0x2DE0 && cp <= 0x2DFF) ||
    (cp >= 0xA66F && cp <= 0xA672) || (cp >= 0xA674 && cp <= 0xA67D) ||
    (cp >= 0xA69E && cp <= 0xA69F) || (cp >= 0xA6F0 && cp <= 0xA6F1) ||
    (cp >= 0xA802 && cp <= 0xA802) || (cp >= 0xA806 && cp <= 0xA806) ||
    (cp >= 0xA80B && cp <= 0xA80B) || (cp >= 0xA825 && cp <= 0xA826) ||
    (cp >= 0xA8C4 && cp <= 0xA8C5) || (cp >= 0xA8E0 && cp <= 0xA8F1) ||
    (cp >= 0xA926 && cp <= 0xA92D) || (cp >= 0xA947 && cp <= 0xA951) ||
    (cp >= 0xA980 && cp <= 0xA982) || cp == 0xA9B3 || (cp >= 0xA9B6 && cp <= 0xA9B9) ||
    (cp >= 0xAA29 && cp <= 0xAA2E) || (cp >= 0xAA31 && cp <= 0xAA32) ||
    (cp >= 0xAAB0 && cp <= 0xAAB0) || (cp >= 0xAAB2 && cp <= 0xAAB4) ||
    (cp >= 0xFE00 && cp <= 0xFE0F) || (cp >= 0xFE20 && cp <= 0xFE2F) ||
    (cp >= 0x101FD && cp <= 0x101FD) ||
    (cp >= 0x102E0 && cp <= 0x102E0) || (cp >= 0x10376 && cp <= 0x1037A) ||
    (cp >= 0x10A01 && cp <= 0x10A0F) || (cp >= 0x10A38 && cp <= 0x10A3F) ||
    (cp >= 0x10AE5 && cp <= 0x10AE6) || (cp >= 0x11001 && cp <= 0x11001) ||
    (cp >= 0x11038 && cp <= 0x11046) || (cp >= 0x1107F && cp <= 0x11081) ||
    (cp >= 0x110B3 && cp <= 0x110B6) || (cp >= 0x110B9 && cp <= 0x110BA) ||
    (cp >= 0x11100 && cp <= 0x11102) || (cp >= 0x11127 && cp <= 0x1112B) ||
    (cp >= 0x1112D && cp <= 0x11134) || (cp >= 0x1122F && cp <= 0x11231) ||
    (cp >= 0x1123E && cp <= 0x1123E) || (cp >= 0x11300 && cp <= 0x11301) ||
    (cp >= 0x1133B && cp <= 0x1133C) || (cp >= 0x11438 && cp <= 0x1143F) ||
    (cp >= 0x114B3 && cp <= 0x114B8) || (cp >= 0x115B2 && cp <= 0x115B5) ||
    (cp >= 0x11637 && cp <= 0x11637) || (cp >= 0x1163D && cp <= 0x1163D) ||
    (cp >= 0x116AB && cp <= 0x116AF) || (cp >= 0x1171D && cp <= 0x1171F) ||
    (cp >= 0x1182F && cp <= 0x11837) || (cp >= 0x1193B && cp <= 0x1193C) ||
    (cp >= 0x11C30 && cp <= 0x11C36) || (cp >= 0x11C92 && cp <= 0x11CA7) ||
    (cp >= 0x16AF0 && cp <= 0x16AF4) || (cp >= 0x16B30 && cp <= 0x16B36) ||
    (cp >= 0x16F4F && cp <= 0x16F4F) || (cp >= 0x16F8F && cp <= 0x16F92) ||
    (cp >= 0x1BC9D && cp <= 0x1BC9E) || (cp >= 0x1D167 && cp <= 0x1D169) ||
    (cp >= 0x1D17B && cp <= 0x1D182) || (cp >= 0x1D185 && cp <= 0x1D18B) ||
    (cp >= 0x1D1AA && cp <= 0x1D1AD) || (cp >= 0x1DA00 && cp <= 0x1DA36) ||
    (cp >= 0x1DA3B && cp <= 0x1DA6C) || (cp >= 0x1E000 && cp <= 0x1E02A) ||
    (cp >= 0x1E130 && cp <= 0x1E136) || (cp >= 0x1E2AE && cp <= 0x1E2AE) ||
    (cp >= 0x1E8D0 && cp <= 0x1E8D6) || (cp >= 0xE0001 && cp <= 0xE0001) ||
    (cp >= 0xE0020 && cp <= 0xE007F) || (cp >= 0xE0100 && cp <= 0xE01EF)
}

fn is_emoji_presentation(cp: u32) -> bool {
    (cp >= 0x231A && cp <= 0x231B) || (cp >= 0x23E9 && cp <= 0x23EC) ||
    cp == 0x23F0 || cp == 0x23F3 || (cp >= 0x25FD && cp <= 0x25FE) ||
    (cp >= 0x2614 && cp <= 0x2615) || (cp >= 0x2648 && cp <= 0x2653) ||
    cp == 0x267F || cp == 0x2693 || cp == 0x26A1 ||
    (cp >= 0x26AA && cp <= 0x26AB) || (cp >= 0x26BD && cp <= 0x26BE) ||
    (cp >= 0x26C4 && cp <= 0x26C5) || cp == 0x26CE || cp == 0x26D4 ||
    cp == 0x26EA || (cp >= 0x26F2 && cp <= 0x26F3) || cp == 0x26F5 ||
    cp == 0x26FA || cp == 0x26FD || cp == 0x2705 ||
    (cp >= 0x270A && cp <= 0x270B) || cp == 0x2728 || cp == 0x274C ||
    cp == 0x274E || (cp >= 0x2753 && cp <= 0x2755) || cp == 0x2757 ||
    (cp >= 0x2795 && cp <= 0x2797) || cp == 0x27B0 || cp == 0x27BF ||
    (cp >= 0x2B1B && cp <= 0x2B1C) || cp == 0x2B50 || cp == 0x2B55 ||
    cp == 0x1F004 || cp == 0x1F0CF || cp == 0x1F18E ||
    (cp >= 0x1F191 && cp <= 0x1F19A) || (cp >= 0x1F201 && cp <= 0x1F251)
}

fn unicode_width(cp: u32) -> i64 {
    if is_control(cp) || is_zero_width_format(cp) || is_combining(cp) || is_hangul_v(cp) || is_hangul_t(cp) { return 0; }
    if is_emoji_presentation(cp) { return 2; }
    if cp >= 0x1100 && (cp <= 0x115F || cp == 0x2329 || cp == 0x232A ||
        (cp >= 0x2E80 && cp <= 0xA4CF && cp != 0x303F) ||
        (cp >= 0xA960 && cp <= 0xA97C) ||
        (cp >= 0xAC00 && cp <= 0xD7A3) || (cp >= 0xF900 && cp <= 0xFAFF) ||
        (cp >= 0xFE10 && cp <= 0xFE19) || (cp >= 0xFE30 && cp <= 0xFE6F) ||
        (cp >= 0xFF00 && cp <= 0xFF60) || (cp >= 0xFFE0 && cp <= 0xFFE6) ||
        (cp >= 0x1F300 && cp <= 0x1FAFF) || (cp >= 0x20000 && cp <= 0x3FFFD)) {
        return 2;
    }
    return 1;
}

fn is_regional_indicator(cp: u32) -> bool { cp >= 0x1F1E6 && cp <= 0x1F1FF }
fn is_emoji_modifier(cp: u32) -> bool { cp >= 0x1F3FB && cp <= 0x1F3FF }

fn is_hangul_l(cp: u32) -> bool { (cp >= 0x1100 && cp <= 0x115F) || (cp >= 0xA960 && cp <= 0xA97C) }
fn is_hangul_v(cp: u32) -> bool { (cp >= 0x1160 && cp <= 0x11A7) || (cp >= 0xD7B0 && cp <= 0xD7C6) }
fn is_hangul_t(cp: u32) -> bool { (cp >= 0x11A8 && cp <= 0x11FF) || (cp >= 0xD7CB && cp <= 0xD7FB) }
fn is_hangul_syllable(cp: u32) -> bool { cp >= 0xAC00 && cp <= 0xD7A3 }
fn is_hangul_lv(cp: u32) -> bool { is_hangul_syllable(cp) && (cp - 0xAC00) % 28 == 0 }
fn is_hangul_lvt(cp: u32) -> bool { is_hangul_syllable(cp) && (cp - 0xAC00) % 28 != 0 }

fn is_extended_pictographic(cp: u32) -> bool {
    cp == 0x00A9 || cp == 0x00AE || cp == 0x203C || cp == 0x2049 ||
    cp == 0x2122 || cp == 0x2139 || (cp >= 0x2194 && cp <= 0x2199) ||
    (cp >= 0x21A9 && cp <= 0x21AA) || (cp >= 0x231A && cp <= 0x231B) ||
    cp == 0x2328 || cp == 0x23CF || (cp >= 0x23E9 && cp <= 0x23F3) ||
    (cp >= 0x23F8 && cp <= 0x23FA) || cp == 0x24C2 ||
    (cp >= 0x25AA && cp <= 0x25AB) || cp == 0x25B6 || cp == 0x25C0 ||
    (cp >= 0x25FB && cp <= 0x25FE) || (cp >= 0x2600 && cp <= 0x27BF) ||
    (cp >= 0x2934 && cp <= 0x2935) || (cp >= 0x2B05 && cp <= 0x2B07) ||
    (cp >= 0x2B1B && cp <= 0x2B1C) || cp == 0x2B50 || cp == 0x2B55 ||
    cp == 0x3030 || cp == 0x303D || cp == 0x3297 || cp == 0x3299 ||
    (cp >= 0x1F000 && cp <= 0x1FAFF)
}

fn is_keycap_base(cp: u32) -> bool {
    cp == '#' || cp == '*' || (cp >= '0' && cp <= '9')
}

fn utf8_truncate_len(s: const u8[:], cap: i64) -> i64 {
    if s.len <= cap { return s.len; }
    var at = 0;
    while at < s.len {
        let _, len = utf8_decode(s, at);
        if at + len > cap { break; }
        at += len;
    }
    return at;
}

// True when current belongs to the same user-visible symbol as previous.
// regional_run is the number of consecutive regional indicators in the cluster.
fn grapheme_join(previous: u32, current: u32, regional_run: i64) -> bool {
    if is_control(previous) || is_zero_width_format(previous) || is_control(current) || is_zero_width_format(current) {
        return false;
    }
    if is_combining(current) || is_emoji_modifier(current) { return true; }
    if previous == 0x200D && is_extended_pictographic(current) { return true; }
    if is_regional_indicator(previous) && is_regional_indicator(current) && regional_run % 2 == 1 { return true; }
    if is_hangul_l(previous) && (is_hangul_l(current) || is_hangul_v(current) || is_hangul_syllable(current)) { return true; }
    if (is_hangul_v(previous) || is_hangul_lv(previous)) && (is_hangul_v(current) || is_hangul_t(current)) { return true; }
    if (is_hangul_t(previous) || is_hangul_lvt(previous)) && is_hangul_t(current) { return true; }
    return false;
}

// Decode one grapheme cluster starting at `at`, returning `(end_byte, display_width)`.
fn next_grapheme(s: const u8[:], at: i64) -> i64, i64 {
    if at < 0 || at >= s.len { return at, 0; }
    let first_cp, first_len = utf8_decode(s, at);
    if first_cp == '\r' && at + first_len < s.len && s[at + first_len] == '\n' {
        return at + first_len + 1, 0;
    }
    if is_control(first_cp) || is_zero_width_format(first_cp) {
        return at + first_len, 0;
    }
    var end = at + first_len;
    var previous = first_cp;
    var has_pictographic = is_extended_pictographic(first_cp);
    var ri_count = if is_regional_indicator(first_cp) { 1 } else { 0 };
    var saw_vs16 = false;
    var saw_emoji_mod = false;
    var saw_keycap = false;
    var saw_zwj_join = false;

    while end < s.len {
        let next_cp, next_len = utf8_decode(s, end);
        if is_control(next_cp) || is_zero_width_format(next_cp) { break; }
        var join = false;
        if is_combining(next_cp) || is_emoji_modifier(next_cp) {
            join = true;
            if next_cp == 0xFE0F { saw_vs16 = true; }
            if is_emoji_modifier(next_cp) { saw_emoji_mod = true; }
            if next_cp == 0x20E3 { saw_keycap = true; }
        } else if previous == 0x200D && has_pictographic && is_extended_pictographic(next_cp) {
            join = true;
            saw_zwj_join = true;
        } else if ri_count == 1 && is_regional_indicator(next_cp) {
            join = true;
            ri_count = 2;
        } else if is_hangul_l(previous) && (is_hangul_l(next_cp) || is_hangul_v(next_cp) || is_hangul_syllable(next_cp)) {
            join = true;
        } else if (is_hangul_v(previous) || is_hangul_lv(previous)) && (is_hangul_v(next_cp) || is_hangul_t(next_cp)) {
            join = true;
        } else if (is_hangul_t(previous) || is_hangul_lvt(previous)) && is_hangul_t(next_cp) {
            join = true;
        }
        if !join { break; }
        if is_extended_pictographic(next_cp) { has_pictographic = true; }
        previous = next_cp;
        end += next_len;
    }

    var width = unicode_width(first_cp);
    if ri_count == 2 || saw_zwj_join || ((saw_vs16 || saw_emoji_mod) && is_extended_pictographic(first_cp)) ||
        (saw_keycap && is_keycap_base(first_cp)) {
        width = 2;
    }
    return end, width;
}

fn string_width(s: const u8[:]) -> i64 {
    var width = 0;
    var at = 0;
    while at < s.len {
        let end, cluster_width = next_grapheme(s, at);
        width += cluster_width;
        at = end;
    }
    return width;
}
