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

fn unicode_properties(cp: u32) -> i64 {
    if cp >= 32 && cp <= 126 { return 128; }
    var lo = 0;
    var hi = UNICODE_TRANSITIONS.len;
    while hi - lo > 1 {
        let mid = (lo + hi) / 2;
        if (UNICODE_TRANSITIONS[mid] >> 9) <= cp { lo = mid; } else { hi = mid; }
    }
    return UNICODE_TRANSITIONS[lo] & 511;
}

fn unicode_width(cp: u32) -> i64 { unicode_properties(cp) >> 7 }
fn is_extended_pictographic(cp: u32) -> bool { (unicode_properties(cp) & 16) != 0 }
fn is_combining(cp: u32) -> bool {
    let kind = unicode_properties(cp) & 15;
    return kind == GCB_EXTEND || kind == GCB_ZWJ;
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

fn is_regional_indicator(cp: u32) -> bool { cp >= 0x1F1E6 && cp <= 0x1F1FF }
fn is_emoji_modifier(cp: u32) -> bool { cp >= 0x1F3FB && cp <= 0x1F3FF }

fn is_hangul_l(cp: u32) -> bool { (cp >= 0x1100 && cp <= 0x115F) || (cp >= 0xA960 && cp <= 0xA97C) }
fn is_hangul_v(cp: u32) -> bool { (cp >= 0x1160 && cp <= 0x11A7) || (cp >= 0xD7B0 && cp <= 0xD7C6) }
fn is_hangul_t(cp: u32) -> bool { (cp >= 0x11A8 && cp <= 0x11FF) || (cp >= 0xD7CB && cp <= 0xD7FB) }
fn is_hangul_syllable(cp: u32) -> bool { cp >= 0xAC00 && cp <= 0xD7A3 }
fn is_hangul_lv(cp: u32) -> bool { is_hangul_syllable(cp) && (cp - 0xAC00) % 28 == 0 }
fn is_hangul_lvt(cp: u32) -> bool { is_hangul_syllable(cp) && (cp - 0xAC00) % 28 != 0 }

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

// Unicode 17 extended grapheme boundaries, UAX #29 GB3 through GB999.
// State is scoped to the current cluster, so RI pairs restart at every boundary.
fn join_break_classes(a: i64, b: i64, odd_ri: bool, pictographic_join: bool, conjunct: bool) -> bool {
    if a == GCB_CR && b == GCB_LF { return true; }
    if (a >= GCB_CR && a <= GCB_CONTROL) || (b >= GCB_CR && b <= GCB_CONTROL) { return false; }
    if a == GCB_L && (b == GCB_L || b == GCB_V || b == GCB_LV || b == GCB_LVT) { return true; }
    if (a == GCB_LV || a == GCB_V) && (b == GCB_V || b == GCB_T) { return true; }
    if (a == GCB_LVT || a == GCB_T) && b == GCB_T { return true; }
    if b == GCB_EXTEND || b == GCB_ZWJ || b == GCB_SPACINGMARK || a == GCB_PREPEND { return true; }
    return conjunct || pictographic_join || (odd_ri && a == GCB_REGIONAL_INDICATOR && b == GCB_REGIONAL_INDICATOR);
}

fn grapheme_join(previous: u32, current: u32, regional_run: i64) -> bool {
    return join_break_classes(unicode_properties(previous) & 15, unicode_properties(current) & 15,
        regional_run % 2 == 1, previous == 0x200D && is_extended_pictographic(current), false);
}

// A Khmer coeng changes the width only for a subset of following
// letters. The Rust comparison checks every code point in 1780..17AF.
fn coeng_letter(cp: u32) -> bool {
    if cp < 0x1780 || cp > 0x17AF { return false; }
    return cp <= 0x1782 || (cp >= 0x1784 && cp <= 0x1787) ||
        (cp >= 0x1789 && cp <= 0x178C) || (cp >= 0x178E && cp <= 0x1793) ||
        (cp >= 0x1795 && cp <= 0x1798) || (cp >= 0x179B && cp <= 0x179D) ||
        cp == 0x17A0 || cp == 0x17A2 || cp == 0x17A7 ||
        cp == 0x17AB || cp == 0x17AC || cp == 0x17AF;
}

fn next_grapheme(s: const u8[:], at: i64) -> i64, i64 {
    if at < 0 || at >= s.len { return at, 0; }
    let cp, n = utf8_decode(s, at);
    let first = unicode_properties(cp);
    var last = first & 15;
    var width = first >> 7;
    var pict = (first & 16) != 0;
    var after_pict_zwj = false;
    var coeng = cp == 0x17D2;
    var emoji_width_join = pict;
    var prefix = 0;
    var ri = last == GCB_REGIONAL_INDICATOR;
    var indic = if ((first >> 5) & 3) == 1 { 1 } else { 0 };
    var end = at + n;
    while end < s.len {
        if s[end] >= 32 && s[end] <= 126 && last != GCB_PREPEND { break; }
        let next, len = utf8_decode(s, end);
        let props = unicode_properties(next);
        let kind = props & 15;
        let incb = (props >> 5) & 3;
        let emoji_join = after_pict_zwj && (props & 16) != 0;
        if !join_break_classes(last, kind, ri, emoji_join, indic == 2 && incb == 1) { break; }
        if incb == 1 { indic = 1; }
        else if incb == 3 && indic > 0 { indic = 2; }
        else if incb == 0 { indic = 0; }
        // GB11 accepts arbitrary Extend marks before the joiner. A
        // combining accent still breaks the terminal emoji ligature.
        if emoji_join && !emoji_width_join {
            prefix = width;
            width += props >> 7;
        } else if emoji_join || (pict && emoji_width_join && (next == 0xFE0F || is_emoji_modifier(next))) ||
            (next == 0xFE0F && is_keycap_base(cp)) {
            width = prefix + 2;
        } else if !coeng || !coeng_letter(next) {
            width += props >> 7;
        }
        coeng = next == 0x17D2 || (coeng && (next == 0x200D || next == 0x034F ||
            (next >= 0xFE00 && next <= 0xFE0F)));
        if (props & 16) != 0 { emoji_width_join = true; }
        else if kind != GCB_ZWJ && next != 0xFE0F && !is_emoji_modifier(next) {
            emoji_width_join = false;
        }
        after_pict_zwj = pict && kind == GCB_ZWJ;
        if kind != GCB_EXTEND { pict = (props & 16) != 0; }
        ri = !ri && kind == GCB_REGIONAL_INDICATOR;
        last = kind;
        end += len;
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
