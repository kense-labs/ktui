use crate::{Color, Modifier as M, Style};
use ::termina::escape::csi::{SgrAttributes, SgrModifiers as S};
use ::termina::style::{Blink, ColorSpec, Intensity, RgbColor, Underline};

pub trait IntoTermina<T> {
    fn into_termina(self) -> T;
}
pub trait FromTermina<T> {
    fn from_termina(value: T) -> Self;
}
impl IntoTermina<ColorSpec> for Color {
    fn into_termina(self) -> ColorSpec {
        match self {
            Self::Reset => ColorSpec::Reset,
            Self::Rgb(r, g, b) => ColorSpec::TrueColor(RgbColor::new(r, g, b).into()),
            Self::Indexed(i) => ColorSpec::PaletteIndex(i),
            other => ColorSpec::PaletteIndex(other.ansi()),
        }
    }
}
impl FromTermina<ColorSpec> for Color {
    fn from_termina(value: ColorSpec) -> Self {
        match value {
            ColorSpec::Reset => Self::Reset,
            ColorSpec::TrueColor(rgb) => Self::Rgb(rgb.red, rgb.green, rgb.blue),
            ColorSpec::PaletteIndex(i) => Self::ANSI
                .get(i as usize)
                .copied()
                .unwrap_or(Self::Indexed(i)),
        }
    }
}

impl IntoTermina<SgrAttributes> for Style {
    fn into_termina(self) -> SgrAttributes {
        let set = self.add_modifier - self.sub_modifier;
        let clear = self.sub_modifier - self.add_modifier;
        let mut modifiers = S::empty();
        for (bits, attr) in [
            (M::BOLD, S::INTENSITY_BOLD),
            (M::DIM, S::INTENSITY_DIM),
            (M::ITALIC, S::ITALIC),
            (M::UNDERLINED, S::UNDERLINE_SINGLE),
            (M::DOUBLE_UNDERLINED, S::UNDERLINE_DOUBLE),
            (M::UNDER_CURLED, S::UNDERLINE_CURLY),
            (M::UNDER_DOTTED, S::UNDERLINE_DOTTED),
            (M::UNDER_DASHED, S::UNDERLINE_DASHED),
            (M::SLOW_BLINK, S::BLINK_SLOW),
            (M::RAPID_BLINK, S::BLINK_RAPID),
            (M::REVERSED, S::REVERSE),
            (M::HIDDEN, S::INVISIBLE),
            (M::CROSSED_OUT, S::STRIKE_THROUGH),
        ] {
            if set.intersects(bits) {
                modifiers |= attr;
            }
        }
        for (bits, attr) in [
            (M::BOLD | M::DIM, S::INTENSITY_NORMAL),
            (M::ITALIC, S::NO_ITALIC),
            (M::SLOW_BLINK | M::RAPID_BLINK, S::BLINK_NONE),
            (M::REVERSED, S::NO_REVERSE),
            (M::HIDDEN, S::NO_INVISIBLE),
            (M::CROSSED_OUT, S::NO_STRIKE_THROUGH),
        ] {
            if clear.intersects(bits) {
                modifiers |= attr;
            }
        }
        if clear.intersects(M::ALL_UNDERLINES) && !set.intersects(M::ALL_UNDERLINES) {
            modifiers |= S::UNDERLINE_NONE;
        }
        SgrAttributes {
            foreground: self.fg.map(Color::into_termina),
            background: self.bg.map(Color::into_termina),
            underline_color: self.underline_color.map(Color::into_termina),
            modifiers,
            ..Default::default()
        }
    }
}
impl FromTermina<Intensity> for M {
    fn from_termina(v: Intensity) -> Self {
        match v {
            Intensity::Normal => M::empty(),
            Intensity::Bold => M::BOLD,
            Intensity::Dim => M::DIM,
        }
    }
}
impl FromTermina<Underline> for M {
    fn from_termina(v: Underline) -> Self {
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
impl FromTermina<Blink> for M {
    fn from_termina(v: Blink) -> Self {
        match v {
            Blink::None => M::empty(),
            Blink::Slow => M::SLOW_BLINK,
            Blink::Rapid => M::RAPID_BLINK,
        }
    }
}
#[test]
fn palette_and_modifiers() {
    for i in 0..=255 {
        let c = Color::from_termina(ColorSpec::PaletteIndex(i));
        assert_eq!(c.into_termina(), ColorSpec::PaletteIndex(i));
    }
    let s = Style {
        add_modifier: M::UNDER_CURLED,
        sub_modifier: M::UNDERLINED | M::DIM,
        ..Style::default()
    };
    assert_eq!(
        s.into_termina().modifiers,
        S::UNDERLINE_CURLY | S::INTENSITY_NORMAL
    );
}
