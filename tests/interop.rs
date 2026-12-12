// Compile only inside the pinned reference fixture in tests/interop.py.
use ktui_style::{Color as K, Modifier as KM, Style as KS};
use ratatui_core::style::{Color as R, Modifier as RM, Style as RS};
use ratatui_crossterm::crossterm::style::{Color as C, ContentStyle};
use ratatui_termina::termina::style::ColorSpec;
use ratatui_termwiz::termwiz::color::ColorAttribute;
use std::io::Write;

fn check_style(k: KS, r: RS) {
    assert_eq!(k.add_modifier.bits(), r.add_modifier.bits());
    assert_eq!(k.sub_modifier.bits(), r.sub_modifier.bits());
    for (a, b) in [
        (k.fg, r.fg),
        (k.bg, r.bg),
        (k.underline_color, r.underline_color),
    ] {
        assert_eq!(format!("{a:?}"), format!("{b:?}"));
    }
}

fn main() {
    use ktui_style::{
        FromCrossterm, FromTermina, FromTermion, FromTermwiz, IntoCrossterm, IntoTermina,
        IntoTermwiz,
    };
    use ratatui_crossterm::{FromCrossterm as _, IntoCrossterm as _};
    use ratatui_termina::{FromTermina as _, IntoTermina as _};
    use ratatui_termion::{FromTermion as _, termion::color as ion};
    use ratatui_termwiz::{FromTermwiz as _, IntoTermwiz as _};
    let named = [
        R::Black,
        R::Red,
        R::Green,
        R::Yellow,
        R::Blue,
        R::Magenta,
        R::Cyan,
        R::Gray,
        R::DarkGray,
        R::LightRed,
        R::LightGreen,
        R::LightYellow,
        R::LightBlue,
        R::LightMagenta,
        R::LightCyan,
        R::White,
    ];
    for (k, r) in K::ANSI
        .into_iter()
        .zip(named)
        .chain([
            (K::Reset, R::Reset),
            (K::Rgb(25, 17, 252), R::Rgb(25, 17, 252)),
        ])
        .chain((0..=255).map(|i| (K::Indexed(i), R::Indexed(i))))
    {
        assert_eq!(
            anstyle::AnsiColor::try_from(k).ok(),
            anstyle::AnsiColor::try_from(r).ok()
        );
        assert_eq!(
            anstyle::Ansi256Color::try_from(k).ok(),
            anstyle::Ansi256Color::try_from(r).ok()
        );
        assert_eq!(
            anstyle::RgbColor::try_from(k).ok(),
            anstyle::RgbColor::try_from(r).ok()
        );
        if r != R::Reset {
            assert_eq!(anstyle::Color::from(k), anstyle::Color::from(r));
        }
        let a: C = k.into_crossterm();
        assert_eq!(a, r.into_crossterm());
        let b: ColorSpec = k.into_termina();
        assert_eq!(b, r.into_termina());
        assert_eq!(
            format!("{:?}", K::from_termina(b)),
            format!("{:?}", R::from_termina(b))
        );
        let c: ColorAttribute = k.into_termwiz();
        assert_eq!(c, r.into_termwiz());
        assert_eq!(
            format!("{:?}", K::from_termwiz(c)),
            format!("{:?}", R::from_termwiz(c))
        );
    }
    for i in 0..=255 {
        check_style(
            KS::from_termion(ion::Fg(ion::AnsiValue(i))),
            RS::from_termion(ion::Fg(ion::AnsiValue(i))),
        );
        check_style(
            KS::from_termion(ion::Bg(ion::Rgb(i, 11, 42))),
            RS::from_termion(ion::Bg(ion::Rgb(i, 11, 42))),
        );
    }
    {
        use ratatui_termwiz::termwiz::cell::{Blink, CellAttributes, Intensity, Underline};
        for line in [
            Underline::None,
            Underline::Single,
            Underline::Double,
            Underline::Curly,
            Underline::Dotted,
            Underline::Dashed,
        ] {
            for blink in [Blink::None, Blink::Slow, Blink::Rapid] {
                for intensity in [Intensity::Normal, Intensity::Bold, Intensity::Half] {
                    for flags in 0..16 {
                        let mut c = CellAttributes::default();
                        c.set_intensity(intensity)
                            .set_blink(blink)
                            .set_underline(line)
                            .set_invisible(flags & 1 != 0)
                            .set_reverse(flags & 2 != 0)
                            .set_strikethrough(flags & 4 != 0)
                            .set_italic(flags & 8 != 0)
                            .set_foreground(ColorAttribute::PaletteIndex(4))
                            .set_underline_color(ColorAttribute::PaletteIndex(253));
                        check_style(KS::from_termwiz(c.clone()), RS::from_termwiz(c));
                    }
                }
            }
        }
    }
    {
        use ratatui_termina::termina::style::{Blink, Intensity, Underline};
        for v in [Intensity::Normal, Intensity::Bold, Intensity::Dim] {
            assert_eq!(KM::from_termina(v).bits(), RM::from_termina(v).bits());
        }
        for v in [
            Underline::None,
            Underline::Single,
            Underline::Double,
            Underline::Curly,
            Underline::Dotted,
            Underline::Dashed,
        ] {
            assert_eq!(KM::from_termina(v).bits(), RM::from_termina(v).bits());
        }
        for v in [Blink::None, Blink::Slow, Blink::Rapid] {
            assert_eq!(KM::from_termina(v).bits(), RM::from_termina(v).bits());
        }
    }
    let mut out = std::io::BufWriter::new(std::io::stdout().lock());
    for n in 0..8192u16 {
        let i = n as u8;
        let k = KS {
            fg: match n % 18 {
                0 => None,
                1 => Some(K::Reset),
                j => Some(K::ANSI[j as usize - 2]),
            },
            bg: Some(K::Indexed(i)),
            underline_color: Some(K::Rgb(255, 0, i)),
            add_modifier: KM::from_bits(n).unwrap(),
            sub_modifier: KM::from_bits(8191 - n).unwrap(),
        };
        let mut r = RS::default();
        r.fg = match n % 18 {
            0 => None,
            1 => Some(R::Reset),
            j => Some(named[j as usize - 2]),
        };
        r.bg = Some(R::Indexed(i));
        r.underline_color = Some(R::Rgb(255, 0, i));
        r.add_modifier = RM::from_bits(n).unwrap();
        r.sub_modifier = RM::from_bits(8191 - n).unwrap();
        assert_eq!(
            anstyle::Effects::from(k.add_modifier),
            anstyle::Effects::from(r.add_modifier)
        );
        if r.fg == Some(R::Reset) {
            assert_eq!(k.to_anstyle(), None);
        } else {
            let ansi = anstyle::Style::from(r);
            assert_eq!(k.to_anstyle(), Some(ansi));
            check_style(KS::from(ansi), RS::from(ansi));
        }
        let native: ContentStyle = k.into_crossterm();
        assert_eq!(native, r.into_crossterm());
        assert_eq!(k.into_termina(), r.into_termina());
        check_style(KS::from_crossterm(native), RS::from_crossterm(native));
        let bytes = k.to_bytes();
        assert_eq!(KS::from_bytes(&bytes), Some(k));
        out.write_all(&bytes).unwrap();
    }
    out.flush().unwrap();
}
