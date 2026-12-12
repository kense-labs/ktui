use crate::{Color, Modifier as M, Style};
use ::termwiz::cell::{Blink, CellAttributes, Intensity, Underline};
use ::termwiz::color::{AnsiColor, ColorAttribute, ColorSpec, LinearRgba, RgbColor, SrgbaTuple};

pub trait IntoTermwiz<T> {
    fn into_termwiz(self) -> T;
}
pub trait FromTermwiz<T> {
    fn from_termwiz(value: T) -> Self;
}

impl IntoTermwiz<ColorAttribute> for Color {
    fn into_termwiz(self) -> ColorAttribute {
        match self {
            Self::Reset => ColorAttribute::Default,
            Self::Rgb(r, g, b) => ColorAttribute::TrueColorWithDefaultFallback((r, g, b).into()),
            Self::Indexed(i) => ColorAttribute::PaletteIndex(i),
            other => ColorAttribute::PaletteIndex(other.ansi()),
        }
    }
}
impl FromTermwiz<AnsiColor> for Color {
    fn from_termwiz(v: AnsiColor) -> Self {
        Self::ANSI[u8::from(v) as usize]
    }
}
impl FromTermwiz<ColorAttribute> for Color {
    fn from_termwiz(v: ColorAttribute) -> Self {
        match v {
            ColorAttribute::Default => Self::Reset,
            ColorAttribute::PaletteIndex(i) => Self::Indexed(i),
            ColorAttribute::TrueColorWithDefaultFallback(rgb)
            | ColorAttribute::TrueColorWithPaletteFallback(rgb, _) => Self::from_termwiz(rgb),
        }
    }
}
impl FromTermwiz<ColorSpec> for Color {
    fn from_termwiz(v: ColorSpec) -> Self {
        match v {
            ColorSpec::Default => Self::Reset,
            ColorSpec::PaletteIndex(i) => Self::Indexed(i),
            ColorSpec::TrueColor(rgb) => Self::from_termwiz(rgb),
        }
    }
}
impl FromTermwiz<SrgbaTuple> for Color {
    fn from_termwiz(v: SrgbaTuple) -> Self {
        let (r, g, b, _) = v.to_srgb_u8();
        Self::Rgb(r, g, b)
    }
}
impl FromTermwiz<RgbColor> for Color {
    fn from_termwiz(v: RgbColor) -> Self {
        let (r, g, b) = v.to_tuple_rgb8();
        Self::Rgb(r, g, b)
    }
}
impl FromTermwiz<LinearRgba> for Color {
    fn from_termwiz(v: LinearRgba) -> Self {
        Self::from_termwiz(v.to_srgb())
    }
}
impl FromTermwiz<Intensity> for M {
    fn from_termwiz(v: Intensity) -> Self {
        match v {
            Intensity::Normal => M::empty(),
            Intensity::Bold => M::BOLD,
            Intensity::Half => M::DIM,
        }
    }
}
impl FromTermwiz<Underline> for M {
    fn from_termwiz(v: Underline) -> Self {
        match v {
            Underline::None => M::empty(),
            Underline::Single => M::UNDERLINED,
            Underline::Double => M::DOUBLE_UNDERLINED,
            Underline::Curly => M::UNDER_CURLED,
            Underline::Dotted => M::UNDER_DOTTED,
            Underline::Dashed => M::UNDER_DASHED,
        }
    }
}
impl FromTermwiz<Blink> for M {
    fn from_termwiz(v: Blink) -> Self {
        match v {
            Blink::None => M::empty(),
            Blink::Slow => M::SLOW_BLINK,
            Blink::Rapid => M::RAPID_BLINK,
        }
    }
}
impl FromTermwiz<CellAttributes> for Style {
    fn from_termwiz(v: CellAttributes) -> Self {
        let line = M::from_termwiz(v.underline());
        let mut add_modifier = M::from_termwiz(v.intensity()) | line | M::from_termwiz(v.blink());
        for (enabled, bit) in [
            (v.italic(), M::ITALIC),
            (v.reverse(), M::REVERSED),
            (v.strikethrough(), M::CROSSED_OUT),
            (v.invisible(), M::HIDDEN),
        ] {
            add_modifier.set(bit, enabled);
        }
        Self {
            fg: Some(Color::from_termwiz(v.foreground())),
            bg: Some(Color::from_termwiz(v.background())),
            underline_color: Some(Color::from_termwiz(v.underline_color())),
            add_modifier,
            sub_modifier: if line.is_empty() {
                M::empty()
            } else {
                M::ALL_UNDERLINES - line
            },
        }
    }
}
#[test]
fn palette_and_underline() {
    assert_eq!(Color::from_termwiz(AnsiColor::Silver), Color::Gray);
    assert_eq!(
        Color::from_termwiz(Color::Gray.into_termwiz()),
        Color::Indexed(7)
    );
    let mut attrs = CellAttributes::default();
    attrs.set_underline(Underline::Dashed);
    let style = Style::from_termwiz(attrs);
    assert_eq!(style.add_modifier, M::UNDER_DASHED);
    assert_eq!(style.sub_modifier, M::ALL_UNDERLINES - M::UNDER_DASHED);
}
