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

struct Style {
    fg:              Color = Color.Reset,
    bg:              Color = Color.Reset,
    underline_color: Color = Color.Reset,
    add_modifier:    u16   = 0,
    sub_modifier:    u16   = 0,
}

fn style() -> Style { Style { .. } }
fn fg(s: Style, color: Color) -> Style {
    var out = s;
    out.fg = color;
    return out;
}
fn bg(s: Style, color: Color) -> Style {
    var out = s;
    out.bg = color;
    return out;
}
fn underline(s: Style, color: Color) -> Style {
    var out = s;
    out.underline_color = color;
    out.add_modifier |= UNDERLINED;
    out.sub_modifier &= ~UNDERLINED;
    return out;
}
fn add_modifier(s: Style, modifier: u16) -> Style {
    var out = s;
    out.add_modifier |= modifier;
    out.sub_modifier &= ~modifier;
    return out;
}
fn remove_modifier(s: Style, modifier: u16) -> Style {
    var out = s;
    out.sub_modifier |= modifier;
    out.add_modifier &= ~modifier;
    return out;
}
fn styled(color: Color) -> Style { Style { fg: color, .. } }
fn on(s: Style, color: Color) -> Style { bg(s, color) }
fn bold(s: Style) -> Style { add_modifier(s, BOLD) }
fn dim(s: Style) -> Style { add_modifier(s, DIM) }
fn italic(s: Style) -> Style { add_modifier(s, ITALIC) }
fn underlined(s: Style) -> Style { add_modifier(s, UNDERLINED) }
fn reversed(s: Style) -> Style { add_modifier(s, REVERSED) }

fn patch(base: Style, other: Style) -> Style {
    var out = base;
    if other.fg != Color.Reset { out.fg = other.fg; }
    if other.bg != Color.Reset { out.bg = other.bg; }
    if other.underline_color != Color.Reset { out.underline_color = other.underline_color; }
    out.add_modifier = (out.add_modifier | other.add_modifier) & ~other.sub_modifier;
    out.sub_modifier = (out.sub_modifier | other.sub_modifier) & ~other.add_modifier;
    return out;
}

fn effective_modifiers(s: Style) -> u16 { s.add_modifier & ~s.sub_modifier }
