// Colors and composable text styles.
namespace ktui;

enum Color {
    Reset,
    Black,
    Red,
    Green,
    Yellow,
    Blue,
    Magenta,
    Cyan,
    Gray,
    DarkGray,
    LightRed,
    LightGreen,
    LightYellow,
    LightBlue,
    LightMagenta,
    LightCyan,
    White,
    Rgb { r: u8, g: u8, b: u8 },
    Indexed { index: u8 },
}

let BOLD:        u16 = 1;
let DIM:         u16 = 2;
let ITALIC:      u16 = 4;
let UNDERLINED:  u16 = 8;
let SLOW_BLINK:  u16 = 16;
let RAPID_BLINK: u16 = 32;
let REVERSED:    u16 = 64;
let HIDDEN:      u16 = 128;
let CROSSED_OUT: u16 = 256;

let UNDER_CURLED:      u16 = 512;
let DOUBLE_UNDERLINED: u16 = 1024;
let UNDER_DOTTED:      u16 = 2048;
let UNDER_DASHED:      u16 = 4096;
let ALL_UNDERLINES:    u16 = UNDERLINED | UNDER_CURLED | DOUBLE_UNDERLINED | UNDER_DOTTED | UNDER_DASHED;

struct Style {
    fg:              Color = Color.Reset,
    bg:              Color = Color.Reset,
    underline_color: Color = Color.Reset,
    add_modifier:    u16   = 0,
    sub_modifier:    u16   = 0,
    // Explicit reset overrides an inherited color. An unset channel inherits.
    reset_colors: u8 = 0,
}

let RESET_FG:        u8  = 1;
let RESET_BG:        u8  = 2;
let RESET_UNDERLINE: u8  = 4;
let ALL_MODIFIERS:   u16 = BOLD | DIM | ITALIC | ALL_UNDERLINES | SLOW_BLINK | RAPID_BLINK |
    REVERSED | HIDDEN | CROSSED_OUT;

fn style() -> Style { Style { .. } }
fn reset_style() -> Style {
    Style { sub_modifier: ALL_MODIFIERS, reset_colors: RESET_FG | RESET_BG | RESET_UNDERLINE, .. }
}
fn fg(s: Style, color: Color) -> Style {
    var out = s;
    out.fg = color;
    if color == Color.Reset { out.reset_colors |= RESET_FG; }
    else { out.reset_colors &= ~RESET_FG; }
    return out;
}
fn bg(s: Style, color: Color) -> Style {
    var out = s;
    out.bg = color;
    if color == Color.Reset { out.reset_colors |= RESET_BG; }
    else { out.reset_colors &= ~RESET_BG; }
    return out;
}
fn underline_color(s: Style, color: Color) -> Style {
    var out = s;
    out.underline_color = color;
    if color == Color.Reset { out.reset_colors |= RESET_UNDERLINE; }
    else { out.reset_colors &= ~RESET_UNDERLINE; }
    return out;
}
fn underline(s: Style, color: Color) -> Style {
    return add_modifier(underline_color(s, color), UNDERLINED);
}
fn add_modifier(s: Style, modifier: u16) -> Style {
    var out = s;
    var selected = modifier;
    if (modifier & ALL_UNDERLINES) != 0 {
        out.add_modifier &= ~ALL_UNDERLINES;
        out.sub_modifier |= ALL_UNDERLINES;
        selected &= ~ALL_UNDERLINES;
        let kinds = [UNDERLINED, UNDER_CURLED, DOUBLE_UNDERLINED, UNDER_DOTTED, UNDER_DASHED];
        for kind in kinds {
            if (modifier & kind) != 0 { selected |= kind; break; }
        }
    }
    out.add_modifier |= selected;
    out.sub_modifier &= ~selected;
    return out;
}
// Directly constructed styles can name several underline types. A removal
// wins over the selected underline without reviving a lower-priority type.
fn normalize_underlines(s: Style) -> Style {
    let lines = s.add_modifier & ALL_UNDERLINES;
    if lines == 0 { return s; }
    var out = s;
    let chosen = lines & (~lines + 1);
    let kept = chosen & ~s.sub_modifier;
    out.add_modifier = (s.add_modifier & ~ALL_UNDERLINES) | kept;
    out.sub_modifier |= ALL_UNDERLINES & ~kept;
    return out;
}

fn remove_modifier(s: Style, modifier: u16) -> Style {
    var out = normalize_underlines(s);
    out.sub_modifier |= modifier;
    out.add_modifier &= ~modifier;
    return out;
}
fn styled(color: Color) -> Style { fg(style(), color) }
fn on(s: Style, color: Color) -> Style { bg(s, color) }
fn bold(s: Style) -> Style { add_modifier(s, BOLD) }
fn dim(s: Style) -> Style { add_modifier(s, DIM) }
fn italic(s: Style) -> Style { add_modifier(s, ITALIC) }
fn underlined(s: Style) -> Style { add_modifier(s, UNDERLINED) }
fn reversed(s: Style) -> Style { add_modifier(s, REVERSED) }

fn patch(base: Style, incoming: Style) -> Style {
    let other = normalize_underlines(incoming);
    var out = normalize_underlines(base);
    if other.fg != Color.Reset || (other.reset_colors & RESET_FG) != 0 {
        out = fg(out, other.fg);
    }
    if other.bg != Color.Reset || (other.reset_colors & RESET_BG) != 0 {
        out = bg(out, other.bg);
    }
    if other.underline_color != Color.Reset || (other.reset_colors & RESET_UNDERLINE) != 0 {
        out = underline_color(out, other.underline_color);
    }
    out.add_modifier = (out.add_modifier & ~other.sub_modifier) | other.add_modifier;
    out.sub_modifier = (out.sub_modifier & ~other.add_modifier) | other.sub_modifier;
    return out;
}

fn effective_modifiers(s: Style) -> u16 { s.add_modifier & ~s.sub_modifier }

fn color_from_u32(value: u32) -> Color {
    return Color.Rgb { r: ((value >> 16) & 255) as u8, g: ((value >> 8) & 255) as u8, b: (value & 255) as u8 };
}

fn parse_color(input: const u8[:]) -> Color, bool {
    if input.len == 7 && input[0] == '#' {
        var rgb = 0;
        for byte in input[1..] {
            let digit = parse_digit(byte, 16);
            if digit < 0 || digit >= 16 { return Color.Reset, false; }
            rgb = rgb * 16 + digit;
        }
        return color_from_u32(rgb as u32), true;
    }
    if input.len > 0 && (input[0] == '+' || (input[0] >= '0' && input[0] <= '9')) {
        let start = if input[0] == '+' { 1 } else { 0 };
        if start == input.len { return Color.Reset, false; }
        var number = 0;
        for byte in input[start..] {
            if byte < '0' || byte > '9' { return Color.Reset, false; }
            number = number * 10 + byte - '0';
            if number > 255 { return Color.Reset, false; }
        }
        let indexed: Color = Color.Indexed { index: number as u8 };
        return indexed, true;
    }
    var name: u8[>..] = [];
    for c in input {
        if c == ' ' || c == '-' || c == '_' { continue; }
        if c >= 'A' && c <= 'Z' { name.push(c + 32); } else { name.push(c); }
    }
    var prefix = 0;
    if name.len >= 6 && name[..6] == "bright" { prefix = 6; }
    else if name.len >= 5 && name[..5] == "light" { prefix = 5; }
    let base = name[prefix..];
    let light = prefix > 0;
    if base == "black" { return (if light { Color.DarkGray } else { Color.Black }), true; }
    if base == "red" { return (if light { Color.LightRed } else { Color.Red }), true; }
    if base == "green" { return (if light { Color.LightGreen } else { Color.Green }), true; }
    if base == "yellow" { return (if light { Color.LightYellow } else { Color.Yellow }), true; }
    if base == "blue" { return (if light { Color.LightBlue } else { Color.Blue }), true; }
    if base == "magenta" { return (if light { Color.LightMagenta } else { Color.Magenta }), true; }
    if base == "cyan" { return (if light { Color.LightCyan } else { Color.Cyan }), true; }
    if base == "gray" || base == "grey" || base == "silver" {
        return (if light { Color.White } else { Color.Gray }), true;
    }
    if base == "white" { return Color.White, true; }
    if name == "darkgray" || name == "darkgrey" || name == "darksilver" { return Color.DarkGray, true; }
    return Color.Reset, name == "reset";
}

fn has_modifier(s: Style, mask: u16) -> bool { (s.add_modifier & mask) == mask && (s.sub_modifier & mask) != mask }
fn under_curled(s: Style) -> Style { add_modifier(s, UNDER_CURLED) }
fn double_underlined(s: Style) -> Style { add_modifier(s, DOUBLE_UNDERLINED) }
fn under_dotted(s: Style) -> Style { add_modifier(s, UNDER_DOTTED) }
fn under_dashed(s: Style) -> Style { add_modifier(s, UNDER_DASHED) }
fn slow_blink(s: Style) -> Style { add_modifier(s, SLOW_BLINK) }
fn rapid_blink(s: Style) -> Style { add_modifier(s, RAPID_BLINK) }
fn hidden(s: Style) -> Style { add_modifier(s, HIDDEN) }
fn crossed_out(s: Style) -> Style { add_modifier(s, CROSSED_OUT) }
