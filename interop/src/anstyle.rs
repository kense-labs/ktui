use crate::{Color, Modifier as M, Style};
use ::anstyle::{
    Ansi256Color, AnsiColor, Color as Native, Effects as E, RgbColor, Style as NativeStyle,
};
use std::fmt;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum TryFromColorError {
    Ansi,
    Ansi256,
    RgbColor,
}

impl fmt::Display for TryFromColorError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(match self {
            Self::Ansi => "expected a named 4-bit color",
            Self::Ansi256 => "expected an indexed color",
            Self::RgbColor => "expected an RGB color",
        })
    }
}
impl std::error::Error for TryFromColorError {}

const NAMED: [AnsiColor; 16] = {
    use AnsiColor::*;
    [
        Black,
        Red,
        Green,
        Yellow,
        Blue,
        Magenta,
        Cyan,
        White,
        BrightBlack,
        BrightRed,
        BrightGreen,
        BrightYellow,
        BrightBlue,
        BrightMagenta,
        BrightCyan,
        BrightWhite,
    ]
};

impl From<AnsiColor> for Color {
    fn from(c: AnsiColor) -> Self {
        Self::ANSI[NAMED.iter().position(|&v| v == c).unwrap()]
    }
}
impl TryFrom<Color> for AnsiColor {
    type Error = TryFromColorError;
    fn try_from(c: Color) -> Result<Self, Self::Error> {
        Color::ANSI
            .iter()
            .position(|&v| v == c)
            .map(|i| NAMED[i])
            .ok_or(TryFromColorError::Ansi)
    }
}
impl From<Ansi256Color> for Color {
    fn from(c: Ansi256Color) -> Self {
        Self::Indexed(c.index())
    }
}
impl TryFrom<Color> for Ansi256Color {
    type Error = TryFromColorError;
    fn try_from(c: Color) -> Result<Self, Self::Error> {
        if let Color::Indexed(i) = c {
            Ok(Self(i))
        } else {
            Err(TryFromColorError::Ansi256)
        }
    }
}
impl From<RgbColor> for Color {
    fn from(c: RgbColor) -> Self {
        Self::Rgb(c.r(), c.g(), c.b())
    }
}
impl TryFrom<Color> for RgbColor {
    type Error = TryFromColorError;
    fn try_from(c: Color) -> Result<Self, Self::Error> {
        if let Color::Rgb(r, g, b) = c {
            Ok(Self(r, g, b))
        } else {
            Err(TryFromColorError::RgbColor)
        }
    }
}
impl From<Native> for Color {
    fn from(c: Native) -> Self {
        match c {
            Native::Ansi(v) => v.into(),
            Native::Ansi256(v) => v.into(),
            Native::Rgb(v) => v.into(),
        }
    }
}

impl Color {
    /// anstyle has no explicit reset channel.
    pub fn to_anstyle(self) -> Option<Native> {
        Some(match self {
            Self::Reset => return None,
            Self::Rgb(r, g, b) => Native::Rgb(RgbColor(r, g, b)),
            Self::Indexed(i) => Native::Ansi256(Ansi256Color(i)),
            named => Native::Ansi(NAMED[named.ansi() as usize]),
        })
    }
}
impl From<Color> for Native {
    /// Panics for an explicit reset, as in the upstream conversion. Use
    /// Color::to_anstyle for input that may contain reset channels.
    fn from(c: Color) -> Self {
        c.to_anstyle()
            .expect("anstyle cannot represent an explicit reset")
    }
}

const EFFECTS: [(M, E); 12] = [
    (M::BOLD, E::BOLD),
    (M::DIM, E::DIMMED),
    (M::ITALIC, E::ITALIC),
    (M::UNDERLINED, E::UNDERLINE),
    (M::UNDER_CURLED, E::CURLY_UNDERLINE),
    (M::DOUBLE_UNDERLINED, E::DOUBLE_UNDERLINE),
    (M::UNDER_DOTTED, E::DOTTED_UNDERLINE),
    (M::UNDER_DASHED, E::DASHED_UNDERLINE),
    (M::SLOW_BLINK, E::BLINK),
    (M::REVERSED, E::INVERT),
    (M::HIDDEN, E::HIDDEN),
    (M::CROSSED_OUT, E::STRIKETHROUGH),
];
impl From<E> for M {
    fn from(e: E) -> Self {
        EFFECTS
            .iter()
            .filter(|(_, flag)| e.contains(*flag))
            .map(|(bit, _)| *bit)
            .collect()
    }
}
impl From<M> for E {
    fn from(m: M) -> Self {
        let mut e = Self::new();
        for (bit, flag) in EFFECTS {
            if m.contains(bit) {
                e |= flag;
            }
        }
        if m.contains(M::RAPID_BLINK) {
            e |= Self::BLINK;
        }
        e
    }
}
impl From<NativeStyle> for Style {
    fn from(s: NativeStyle) -> Self {
        let mut add_modifier = M::from(s.get_effects());
        let lines = add_modifier & M::ALL_UNDERLINES;
        let mut sub_modifier = M::empty();
        if !lines.is_empty() {
            let first = M::from_bits_retain(1 << lines.bits().trailing_zeros());
            add_modifier = (add_modifier - lines) | first;
            sub_modifier = M::ALL_UNDERLINES - first;
        }
        Self {
            fg: s.get_fg_color().map(Into::into),
            bg: s.get_bg_color().map(Into::into),
            underline_color: s.get_underline_color().map(Into::into),
            add_modifier,
            sub_modifier,
        }
    }
}
impl Style {
    /// Return None if any channel contains an explicit reset. Native styles
    /// only carry enabled effects, so removed modifiers are omitted.
    pub fn to_anstyle(self) -> Option<NativeStyle> {
        if [self.fg, self.bg, self.underline_color].contains(&Some(Color::Reset)) {
            return None;
        }
        Some(
            NativeStyle::new()
                .fg_color(self.fg.map(Into::into))
                .bg_color(self.bg.map(Into::into))
                .underline_color(self.underline_color.map(Into::into))
                .effects(self.add_modifier.into()),
        )
    }
}
impl From<Style> for NativeStyle {
    /// Panics on explicit resets. See Style::to_anstyle for the checked form.
    fn from(s: Style) -> Self {
        s.to_anstyle()
            .expect("anstyle cannot represent an explicit reset")
    }
}

#[test]
fn checked_conversion() {
    assert_eq!(Color::Reset.to_anstyle(), None);
    assert_eq!(
        Style {
            bg: Some(Color::Reset),
            ..Style::default()
        }
        .to_anstyle(),
        None
    );
    assert_eq!(
        AnsiColor::try_from(Color::Indexed(0)),
        Err(TryFromColorError::Ansi)
    );
    assert_eq!(
        RgbColor::try_from(Color::White),
        Err(TryFromColorError::RgbColor)
    );
    assert_eq!(
        Ansi256Color::try_from(Color::Black),
        Err(TryFromColorError::Ansi256)
    );
    for c in Color::ANSI {
        assert_eq!(Color::from(Native::from(c)), c);
    }
}
