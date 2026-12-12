namespace ktui;

enum LogoSize { Tiny, Small }
struct RatatuiLogo { size: LogoSize = LogoSize.Tiny }
enum MascotEyeColor { Default, Red }
struct RatatuiMascot { eye: MascotEyeColor = MascotEyeColor.Default }

fn render_logo(buf: Buffer&, target: Rect, logo: RatatuiLogo) {
    let text = if logo.size == LogoSize.Tiny { TINY_LOGO } else { SMALL_LOGO };
    render_paragraph(buf, target.intersection(buf.area), paragraph(text));
}

fn mascot_color(key: u8, eye: MascotEyeColor) -> Color {
    if key == ' ' { return Color.Reset; }
    let number = match key {
        'r' => 252, 'h' => 231, 't' => 232, 'b' => 237, 'c' => 248,
        _ => if eye == MascotEyeColor.Red { 196 } else { 236 },
    };
    return Color.Indexed { index: number as u8 };
}

fn render_mascot(buf: Buffer&, target: Rect, mascot: RatatuiMascot) {
    let area = target.intersection(buf.area);
    for row in 16 {
        if row >= area.height { break; }
        let upper = MASCOT_ROWS[row * 2];
        let lower = MASCOT_ROWS[row * 2 + 1];
        for col in area.width {
            if col >= upper.len || col >= lower.len { break; }
            let a = upper[col];
            let b = lower[col];
            if a == ' ' && b == ' ' { continue; }
            let invert = a == ' ' || (a == 't' && b != ' ');
            let fg = mascot_color((if invert { b } else { a }), mascot.eye);
            let bg = mascot_color((if invert { a } else { b }), mascot.eye);
            let glyph = if a == 't' && b == 't' { " " } else if b == ' ' || b == 't' { "▀" }
                else if invert { "▄" } else if a == b { "█" } else { "▀" };
            // A transparent half leaves the existing cell background intact.
            let paint = if a == ' ' || b == ' ' { styled(fg) } else { styled(fg).on(bg) };
            buf.set_grapheme(area.x + col, area.y + row, glyph, 1, paint);
        }
    }
}
fn render_widget(frame: Frame&, logo: RatatuiLogo, area: Rect) { render_logo(frame.buffer, area, logo); }
fn render_widget(frame: Frame&, logo: RatatuiLogo) { frame.render_widget(logo, frame.area()); }
fn render_widget(frame: Frame&, mascot: RatatuiMascot, area: Rect) { render_mascot(frame.buffer, area, mascot); }
fn render_widget(frame: Frame&, mascot: RatatuiMascot) { frame.render_widget(mascot, frame.area()); }
