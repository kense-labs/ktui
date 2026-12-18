// Portable encoding shared with interop/ktui-style. Never copy enum memory
// across languages. A missing channel must remain distinct from a reset.
namespace ktui;

let RECORD_COLORS = [
    Color.Black, Color.Red, Color.Green, Color.Yellow, Color.Blue, Color.Magenta, Color.Cyan, Color.Gray,
    Color.DarkGray, Color.LightRed, Color.LightGreen, Color.LightYellow,
    Color.LightBlue, Color.LightMagenta, Color.LightCyan, Color.White];

fn style_record(s: Style) -> u8[16] {
    var out: u8[16] = [0; 16];
    for color, i in [s.fg, s.bg, s.underline_color] {
        let n = 4 * i;
        match color {
            Reset => { if (s.reset_colors & (1 << i)) != 0 { out[n] = 1; } },
            Indexed c => { out[n] = 18; out[n + 1] = c.index; },
            Rgb c => {
                out[n] = 19;
                out[n + 1] = c.r;
                out[n + 2] = c.g;
                out[n + 3] = c.b;
            },
            _ => {
                for named, j in RECORD_COLORS {
                    if named == color { out[n] = (j + 2) as u8; break; }
                }
            },
        }
    }
    for bits, i in [s.add_modifier, s.sub_modifier] {
        out[12 + i * 2] = (bits & 255) as u8;
        out[13 + i * 2] = (bits >> 8) as u8;
    }
    return out;
}

fn style_from_record(bytes: const u8[:]) -> Style, bool {
    if bytes.len != 16 { return style(), false; }
    var s = style();
    for i in 3 {
        let n = 4 * i;
        let tag = bytes[n];
        if tag > 19 || (tag < 19 && (bytes[n + 2] != 0 || bytes[n + 3] != 0)) ||
            (tag < 18 && bytes[n + 1] != 0) { return style(), false; }
        if tag == 0 { continue; }
        var color: Color = Color.Reset;
        if tag == 19 { color = Color.Rgb { bytes[n + 1], bytes[n + 2], bytes[n + 3] }; }
        else if tag == 18 { color = Color.Indexed { index: bytes[n + 1] }; }
        else if tag > 1 { color = RECORD_COLORS[tag - 2]; }
        if i == 0 { s = fg(s, color); }
        else if i == 1 { s = bg(s, color); }
        else { s = underline_color(s, color); }
    }
    s.add_modifier = bytes[12] | ((bytes[13] as u16) << 8);
    s.sub_modifier = bytes[14] | ((bytes[15] as u16) << 8);
    if ((s.add_modifier | s.sub_modifier) & ~ALL_MODIFIERS) != 0 { return style(), false; }
    return s, true;
}
