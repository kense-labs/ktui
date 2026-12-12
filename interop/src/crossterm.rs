use crate::{Color, Modifier as M, Style};

pub trait IntoCrossterm<T> {
    fn into_crossterm(self) -> T;
}
pub trait FromCrossterm<T> {
    fn from_crossterm(value: T) -> Self;
}

fn normalize(mut style: Style) -> Style {
    let lines = style.add_modifier & M::ALL_UNDERLINES;
    if !lines.is_empty() {
        let first = M::from_bits_retain(1 << lines.bits().trailing_zeros());
        style.add_modifier = (style.add_modifier - lines) | (first - style.sub_modifier);
        style.sub_modifier |= M::ALL_UNDERLINES - first;
    }
    style
}

macro_rules! adapter {
    ($module:ident,$dep:ident) => {
        mod $module {
            use super::*;
            use ::$dep::style::{Attribute as A, Attributes, Color as C, ContentStyle};
            const NAMED: [C; 16] = [
                C::Black,
                C::DarkRed,
                C::DarkGreen,
                C::DarkYellow,
                C::DarkBlue,
                C::DarkMagenta,
                C::DarkCyan,
                C::Grey,
                C::DarkGrey,
                C::Red,
                C::Green,
                C::Yellow,
                C::Blue,
                C::Magenta,
                C::Cyan,
                C::White,
            ];
            const SET: [(M, A); 13] = [
                (M::BOLD, A::Bold),
                (M::DIM, A::Dim),
                (M::ITALIC, A::Italic),
                (M::UNDERLINED, A::Underlined),
                (M::SLOW_BLINK, A::SlowBlink),
                (M::RAPID_BLINK, A::RapidBlink),
                (M::REVERSED, A::Reverse),
                (M::HIDDEN, A::Hidden),
                (M::CROSSED_OUT, A::CrossedOut),
                (M::UNDER_CURLED, A::Undercurled),
                (M::DOUBLE_UNDERLINED, A::DoubleUnderlined),
                (M::UNDER_DOTTED, A::Underdotted),
                (M::UNDER_DASHED, A::Underdashed),
            ];
            const UNSET: [(M, A); 8] = [
                (M::BOLD, A::NoBold),
                (M::DIM, A::NormalIntensity),
                (M::ITALIC, A::NoItalic),
                (M::ALL_UNDERLINES, A::NoUnderline),
                (M::SLOW_BLINK.union(M::RAPID_BLINK), A::NoBlink),
                (M::REVERSED, A::NoReverse),
                (M::HIDDEN, A::NoHidden),
                (M::CROSSED_OUT, A::NotCrossedOut),
            ];

            impl IntoCrossterm<C> for Color {
                fn into_crossterm(self) -> C {
                    match self {
                        Self::Reset => C::Reset,
                        Self::Rgb(r, g, b) => C::Rgb { r, g, b },
                        Self::Indexed(i) => C::AnsiValue(i),
                        other => NAMED[other.ansi() as usize],
                    }
                }
            }
            impl FromCrossterm<C> for Color {
                fn from_crossterm(value: C) -> Self {
                    match value {
                        C::Reset => Self::Reset,
                        C::Rgb { r, g, b } => Self::Rgb(r, g, b),
                        C::AnsiValue(i) => Self::Indexed(i),
                        other => Self::ANSI[NAMED.iter().position(|&c| c == other).unwrap()],
                    }
                }
            }
            impl FromCrossterm<A> for M {
                fn from_crossterm(value: A) -> Self {
                    Self::from_crossterm(Attributes::from(value))
                }
            }
            impl FromCrossterm<Attributes> for M {
                fn from_crossterm(value: Attributes) -> Self {
                    SET.iter()
                        .filter(|(_, a)| value.has(*a))
                        .map(|(bits, _)| *bits)
                        .collect()
                }
            }
            impl FromCrossterm<ContentStyle> for Style {
                fn from_crossterm(value: ContentStyle) -> Self {
                    let mut sub_modifier = M::empty();
                    for (bits, attr) in UNSET {
                        if value.attributes.has(attr) {
                            sub_modifier |= bits;
                        }
                    }
                    if value.attributes.has(A::NormalIntensity) {
                        sub_modifier |= M::BOLD;
                    }
                    normalize(Style {
                        fg: value.foreground_color.map(Color::from_crossterm),
                        bg: value.background_color.map(Color::from_crossterm),
                        underline_color: value.underline_color.map(Color::from_crossterm),
                        add_modifier: M::from_crossterm(value.attributes),
                        sub_modifier,
                    })
                }
            }
            impl IntoCrossterm<ContentStyle> for Style {
                fn into_crossterm(self) -> ContentStyle {
                    let s = normalize(self);
                    let mut attributes = Attributes::default();
                    for (bits, attr) in SET {
                        if s.add_modifier.intersects(bits) {
                            attributes.set(attr);
                        }
                    }
                    for (bits, attr) in UNSET {
                        if bits == M::ALL_UNDERLINES && s.add_modifier.intersects(bits) {
                            continue;
                        }
                        if s.sub_modifier.intersects(bits) {
                            attributes.set(attr);
                        }
                    }
                    ContentStyle {
                        foreground_color: s.fg.map(Color::into_crossterm),
                        background_color: s.bg.map(Color::into_crossterm),
                        underline_color: s.underline_color.map(Color::into_crossterm),
                        attributes,
                    }
                }
            }

            #[test]
            fn round_trip() {
                for c in Color::ANSI
                    .into_iter()
                    .chain([Color::Reset, Color::Rgb(1, 2, 3)])
                    .chain((0..=255).map(Color::Indexed))
                {
                    let native: C = c.into_crossterm();
                    assert_eq!(Color::from_crossterm(native), c);
                }
                for n in 0..=M::all().bits() {
                    let s = Style {
                        add_modifier: M::from_bits(n).unwrap(),
                        ..Default::default()
                    };
                    let native: ContentStyle = s.into_crossterm();
                    assert_eq!(Style::from_crossterm(native), normalize(s));
                }
            }
        }
    };
}
#[cfg(feature = "crossterm")]
adapter!(v29, crossterm);
#[cfg(feature = "crossterm-0-28")]
adapter!(v28, crossterm_028);
