//! Terminal colors, modifier masks and composable styles.
use crate::text::Span;
pub use ktui_style::{Color, Modifier, ParseColorError};
use std::borrow::Cow;

#[derive(Default, Clone, Copy, PartialEq, Eq, Hash)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub struct Style {
    #[cfg_attr(feature = "serde", serde(skip_serializing_if = "Option::is_none"))]
    pub fg: Option<Color>,
    #[cfg_attr(feature = "serde", serde(skip_serializing_if = "Option::is_none"))]
    pub bg: Option<Color>,
    #[cfg(feature = "underline-color")]
    #[cfg_attr(feature = "serde", serde(skip_serializing_if = "Option::is_none"))]
    pub underline_color: Option<Color>,
    #[cfg_attr(
        feature = "serde",
        serde(
            default,
            skip_serializing_if = "Modifier::is_empty",
            deserialize_with = "read_mask"
        )
    )]
    pub add_modifier: Modifier,
    #[cfg_attr(
        feature = "serde",
        serde(
            default,
            skip_serializing_if = "Modifier::is_empty",
            deserialize_with = "read_mask"
        )
    )]
    pub sub_modifier: Modifier,
}
#[cfg(feature = "serde")]
fn read_mask<'de, D: serde::Deserializer<'de>>(d: D) -> Result<Modifier, D::Error> {
    use serde::Deserialize;
    Ok(Option::<Modifier>::deserialize(d)?.unwrap_or_default())
}

impl Style {
    pub const fn new() -> Self {
        Self {
            fg: None,
            bg: None,
            #[cfg(feature = "underline-color")]
            underline_color: None,
            add_modifier: Modifier::empty(),
            sub_modifier: Modifier::empty(),
        }
    }
    pub const fn reset() -> Self {
        Self {
            fg: Some(Color::Reset),
            bg: Some(Color::Reset),
            #[cfg(feature = "underline-color")]
            underline_color: Some(Color::Reset),
            add_modifier: Modifier::empty(),
            sub_modifier: Modifier::all(),
        }
    }
    pub const fn fg(mut self, c: Color) -> Self {
        self.fg = Some(c);
        self
    }
    pub const fn bg(mut self, c: Color) -> Self {
        self.bg = Some(c);
        self
    }
    #[cfg(feature = "underline-color")]
    pub const fn underline_color(mut self, c: Color) -> Self {
        self.underline_color = Some(c);
        self
    }

    pub const fn add_modifier(mut self, mut m: Modifier) -> Self {
        let kinds = Modifier::ALL_UNDERLINES;
        let bits = m.intersection(kinds).bits();
        if bits != 0 {
            // The least significant requested bit is the highest-priority underline.
            let chosen = Modifier::from_bits_retain(1u16 << bits.trailing_zeros());
            m = m.difference(kinds).union(chosen);
            self.add_modifier = self.add_modifier.difference(kinds);
            self.sub_modifier = self.sub_modifier.union(kinds);
        }
        self.add_modifier = self.add_modifier.union(m);
        self.sub_modifier = self.sub_modifier.difference(m);
        self
    }
    const fn normalized(self) -> Self {
        let removed = self.sub_modifier.intersection(Modifier::ALL_UNDERLINES);
        let mut result =
            self.add_modifier(self.add_modifier.intersection(Modifier::ALL_UNDERLINES));
        result.add_modifier = result.add_modifier.difference(removed);
        result.sub_modifier = result.sub_modifier.union(removed);
        result
    }
    pub const fn remove_modifier(self, m: Modifier) -> Self {
        let mut s = self.normalized();
        s.add_modifier = s.add_modifier.difference(m);
        s.sub_modifier = s.sub_modifier.union(m);
        s
    }
    pub const fn has_modifier(self, m: Modifier) -> bool {
        self.add_modifier.contains(m) && !self.sub_modifier.contains(m)
    }
    #[must_use]
    pub fn patch(self, other: impl Into<Self>) -> Self {
        let base = self.normalized();
        let top = other.into().normalized();
        Self {
            fg: top.fg.or(base.fg),
            bg: top.bg.or(base.bg),
            #[cfg(feature = "underline-color")]
            underline_color: top.underline_color.or(base.underline_color),
            add_modifier: (base.add_modifier - top.sub_modifier) | top.add_modifier,
            sub_modifier: (base.sub_modifier - top.add_modifier) | top.sub_modifier,
        }
    }
    pub fn to_bytes(self) -> [u8; 16] {
        ktui_style::Style::from(self).to_bytes()
    }
    pub fn from_bytes(bytes: &[u8]) -> Option<Self> {
        let record = ktui_style::Style::from_bytes(bytes)?;
        #[cfg(not(feature = "underline-color"))]
        if record.underline_color.is_some() {
            return None;
        }
        Some(Self {
            fg: record.fg,
            bg: record.bg,
            #[cfg(feature = "underline-color")]
            underline_color: record.underline_color,
            add_modifier: record.add_modifier,
            sub_modifier: record.sub_modifier,
        })
    }
}
impl From<Style> for ktui_style::Style {
    fn from(s: Style) -> Self {
        Self {
            fg: s.fg,
            bg: s.bg,
            add_modifier: s.add_modifier,
            sub_modifier: s.sub_modifier,
            #[cfg(feature = "underline-color")]
            underline_color: s.underline_color,
            #[cfg(not(feature = "underline-color"))]
            underline_color: None,
        }
    }
}
impl From<Color> for Style {
    fn from(f: Color) -> Self {
        Self::new().fg(f)
    }
}
impl From<Modifier> for Style {
    fn from(m: Modifier) -> Self {
        Self::new().add_modifier(m)
    }
}
impl From<(Color, Color)> for Style {
    fn from((f, b): (Color, Color)) -> Self {
        Self::from(f).bg(b)
    }
}
impl From<(Color, Modifier)> for Style {
    fn from((f, m): (Color, Modifier)) -> Self {
        Self::from(f).add_modifier(m)
    }
}
impl From<(Modifier, Modifier)> for Style {
    fn from((a, r): (Modifier, Modifier)) -> Self {
        Self::from(a).remove_modifier(r)
    }
}
impl From<(Color, Color, Modifier)> for Style {
    fn from((f, b, m): (Color, Color, Modifier)) -> Self {
        Self::from((f, b)).add_modifier(m)
    }
}
impl From<(Color, Color, Modifier, Modifier)> for Style {
    fn from((f, b, m, r): (Color, Color, Modifier, Modifier)) -> Self {
        Self::from((f, b, m)).remove_modifier(r)
    }
}

pub trait Styled {
    type Item;
    fn style(&self) -> Style;
    fn set_style<S: Into<Style>>(self, style: S) -> Self::Item;
}
impl Styled for Style {
    type Item = Style;
    fn style(&self) -> Style {
        *self
    }
    fn set_style<S: Into<Style>>(self, style: S) -> Self {
        style.into()
    }
}
macro_rules! colors {
    ($($c:ident $f:ident $b:ident),*)=>{$(
        fn $f(self)->T{self.fg(Color::$c)}
        fn $b(self)->T{self.bg(Color::$c)}
    )*}
}
macro_rules! modifiers {
    ($($m:ident $on:ident $off:ident),*)=>{$(
        fn $on(self)->T{self.add_modifier(Modifier::$m)}
        fn $off(self)->T{self.remove_modifier(Modifier::$m)}
    )*}
}
macro_rules! const_colors {
    ($($c:ident $f:ident $b:ident),*)=>{$(
        pub const fn $f(self)->Self{self.fg(Color::$c)}
        pub const fn $b(self)->Self{self.bg(Color::$c)}
    )*}
}
macro_rules! const_modifiers {
    ($($m:ident $on:ident $off:ident),*)=>{$(
        pub const fn $on(self)->Self{self.add_modifier(Modifier::$m)}
        pub const fn $off(self)->Self{self.remove_modifier(Modifier::$m)}
    )*}
}
macro_rules! shorthands {
    ($colors:ident,$modifiers:ident)=>{
    $colors!(Black black on_black,Red red on_red,Green green on_green,Yellow yellow on_yellow,
        Blue blue on_blue,Magenta magenta on_magenta,Cyan cyan on_cyan,Gray gray on_gray,
        DarkGray dark_gray on_dark_gray,LightRed light_red on_light_red,LightGreen light_green on_light_green,
        LightYellow light_yellow on_light_yellow,LightBlue light_blue on_light_blue,
        LightMagenta light_magenta on_light_magenta,LightCyan light_cyan on_light_cyan,White white on_white);
    $modifiers!(BOLD bold not_bold,DIM dim not_dim,ITALIC italic not_italic,
        SLOW_BLINK slow_blink not_slow_blink,RAPID_BLINK rapid_blink not_rapid_blink,
        REVERSED reversed not_reversed,HIDDEN hidden not_hidden,CROSSED_OUT crossed_out not_crossed_out);
    }
}
impl Style {
    shorthands!(const_colors, const_modifiers);
    pub const fn underlined(self) -> Self {
        self.add_modifier(Modifier::UNDERLINED)
    }
    pub const fn under_curled(self) -> Self {
        self.add_modifier(Modifier::UNDER_CURLED)
    }
    pub const fn under_dotted(self) -> Self {
        self.add_modifier(Modifier::UNDER_DOTTED)
    }
    pub const fn under_dashed(self) -> Self {
        self.add_modifier(Modifier::UNDER_DASHED)
    }
    pub const fn double_underlined(self) -> Self {
        self.add_modifier(Modifier::DOUBLE_UNDERLINED)
    }
    pub const fn not_underlined(self) -> Self {
        self.remove_modifier(Modifier::ALL_UNDERLINES)
    }
}
pub trait Stylize<'a, T>: Sized {
    fn fg<C: Into<Color>>(self, c: C) -> T;
    fn bg<C: Into<Color>>(self, c: C) -> T;
    fn reset(self) -> T;
    fn add_modifier(self, m: Modifier) -> T;
    fn remove_modifier(self, m: Modifier) -> T;
    shorthands!(colors, modifiers);
    fn underlined(self) -> T {
        self.add_modifier(Modifier::UNDERLINED)
    }
    fn under_curled(self) -> T {
        self.add_modifier(Modifier::UNDER_CURLED)
    }
    fn under_dotted(self) -> T {
        self.add_modifier(Modifier::UNDER_DOTTED)
    }
    fn under_dashed(self) -> T {
        self.add_modifier(Modifier::UNDER_DASHED)
    }
    fn double_underlined(self) -> T {
        self.add_modifier(Modifier::DOUBLE_UNDERLINED)
    }
    fn not_underlined(self) -> T {
        self.remove_modifier(Modifier::ALL_UNDERLINES)
    }
}
impl<T, U: Styled<Item = T>> Stylize<'_, T> for U {
    fn fg<C: Into<Color>>(self, c: C) -> T {
        let s = self.style().fg(c.into());
        self.set_style(s)
    }
    fn bg<C: Into<Color>>(self, c: C) -> T {
        let s = self.style().bg(c.into());
        self.set_style(s)
    }
    fn reset(self) -> T {
        self.set_style(Style::reset())
    }
    fn add_modifier(self, m: Modifier) -> T {
        let s = self.style().add_modifier(m);
        self.set_style(s)
    }
    fn remove_modifier(self, m: Modifier) -> T {
        let s = self.style().remove_modifier(m);
        self.set_style(s)
    }
}
impl<'a> Styled for &'a str {
    type Item = Span<'a>;
    fn style(&self) -> Style {
        Style::new()
    }
    fn set_style<S: Into<Style>>(self, s: S) -> Self::Item {
        Span::styled(self, s)
    }
}
impl<'a> Styled for Cow<'a, str> {
    type Item = Span<'a>;
    fn style(&self) -> Style {
        Style::new()
    }
    fn set_style<S: Into<Style>>(self, s: S) -> Self::Item {
        Span::styled(self, s)
    }
}
impl Styled for String {
    type Item = Span<'static>;
    fn style(&self) -> Style {
        Style::new()
    }
    fn set_style<S: Into<Style>>(self, s: S) -> Self::Item {
        Span::styled(self, s)
    }
}
macro_rules! scalar {
    ($($ty:ty),*)=>{$(impl Styled for $ty {
        type Item=Span<'static>;
        fn style(&self)->Style{Style::new()}
        fn set_style<S:Into<Style>>(self,s:S)->Self::Item{Span::styled(self.to_string(),s)}
    })*}
}
scalar!(
    char, bool, u8, u16, u32, u64, u128, usize, i8, i16, i32, i64, i128, isize, f32, f64
);

pub mod palette {
    include!(concat!(env!("OUT_DIR"), "/palette.rs"));
}

#[cfg(feature = "anstyle")]
impl From<anstyle::Style> for Style {
    fn from(s: anstyle::Style) -> Self {
        let s = ktui_style::Style::from(s);
        Self {
            fg: s.fg,
            bg: s.bg,
            #[cfg(feature = "underline-color")]
            underline_color: s.underline_color,
            add_modifier: s.add_modifier,
            sub_modifier: s.sub_modifier,
        }
    }
}
#[cfg(feature = "anstyle")]
impl From<Style> for anstyle::Style {
    fn from(s: Style) -> Self {
        ktui_style::Style::from(s).into()
    }
}

impl Style {
    pub(crate) fn debug_suffix(self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        for (channel, color) in [
            ("fg", self.fg),
            ("bg", self.bg),
            #[cfg(feature = "underline-color")]
            ("underline_color", self.underline_color),
        ] {
            let Some(c) = color else { continue };
            if channel == "underline_color"
                || matches!(c, Color::Reset | Color::Indexed(_) | Color::Rgb(..))
            {
                write!(f, ".{channel}(Color::{c:?})")?;
            } else {
                let name = c
                    .to_string()
                    .to_lowercase()
                    .replace("light", "light_")
                    .replace("dark", "dark_");
                let prefix = if channel == "bg" { "on_" } else { "" };
                write!(f, ".{prefix}{name}()")?;
            }
        }
        let s = self.normalized();
        for (name, _) in s.add_modifier.iter_names() {
            write!(f, ".{}()", name.to_lowercase())?;
        }
        let mut handled = s.add_modifier.intersects(Modifier::ALL_UNDERLINES);
        for (name, m) in s.sub_modifier.iter_names() {
            if !m.intersects(Modifier::ALL_UNDERLINES) {
                write!(f, ".not_{}()", name.to_lowercase())?;
            } else if !handled {
                if s.sub_modifier.contains(Modifier::ALL_UNDERLINES) {
                    f.write_str(".not_underlined()")?;
                    handled = true;
                } else {
                    write!(f, ".remove_modifier(Modifier::{name})")?;
                }
            }
        }
        Ok(())
    }
}
impl std::fmt::Debug for Style {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str("Style::new()")?;
        self.debug_suffix(f)
    }
}
