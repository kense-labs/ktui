use crate::{Color, Modifier, Style};
use ::termion::color as c;
use std::fmt;

pub trait FromTermion<T> {
    fn from_termion(value: T) -> Self;
}
pub trait IntoTermion<T> {
    fn into_termion(self) -> T;
}

// Termion uses distinct unit types for the named colors. Delegate formatting
// to those types so NO_COLOR has the same effect as on a native Fg or Bg.
macro_rules! colors {
    ($($name:ident => $native:ident),*) => {
        $(impl FromTermion<c::$native> for Color {
            fn from_termion(_:c::$native)->Self { Self::$name }
        })*
        impl c::Color for Color {
            fn write_fg(&self,f:&mut fmt::Formatter<'_>)->fmt::Result {
                match *self {
                    $(Self::$name => c::$native.write_fg(f),)*
                    Self::Indexed(i)=>c::AnsiValue(i).write_fg(f),
                    Self::Rgb(r,g,b)=>c::Rgb(r,g,b).write_fg(f),
                }
            }
            fn write_bg(&self,f:&mut fmt::Formatter<'_>)->fmt::Result {
                match *self {
                    $(Self::$name => c::$native.write_bg(f),)*
                    Self::Indexed(i)=>c::AnsiValue(i).write_bg(f),
                    Self::Rgb(r,g,b)=>c::Rgb(r,g,b).write_bg(f),
                }
            }
        }
    };
}
colors!(Reset=>Reset,Black=>Black,Red=>Red,Green=>Green,Yellow=>Yellow,
    Blue=>Blue,Magenta=>Magenta,Cyan=>Cyan,Gray=>White,DarkGray=>LightBlack,
    LightRed=>LightRed,LightGreen=>LightGreen,LightYellow=>LightYellow,
    LightBlue=>LightBlue,LightMagenta=>LightMagenta,LightCyan=>LightCyan,White=>LightWhite);

impl FromTermion<c::AnsiValue> for Color {
    fn from_termion(value: c::AnsiValue) -> Self {
        Self::Indexed(value.0)
    }
}
impl FromTermion<c::Rgb> for Color {
    fn from_termion(c::Rgb(r, g, b): c::Rgb) -> Self {
        Self::Rgb(r, g, b)
    }
}
impl FromTermion<Color> for Color {
    fn from_termion(value: Color) -> Self {
        value
    }
}
impl<T: c::Color> FromTermion<c::Fg<T>> for Style
where
    Color: FromTermion<T>,
{
    fn from_termion(value: c::Fg<T>) -> Self {
        Self {
            fg: Some(Color::from_termion(value.0)),
            ..Self::default()
        }
    }
}
impl<T: c::Color> FromTermion<c::Bg<T>> for Style
where
    Color: FromTermion<T>,
{
    fn from_termion(value: c::Bg<T>) -> Self {
        Self {
            bg: Some(Color::from_termion(value.0)),
            ..Self::default()
        }
    }
}
impl FromTermion<::termion::style::Reset> for Modifier {
    fn from_termion(_: ::termion::style::Reset) -> Self {
        Self::empty()
    }
}
impl IntoTermion<c::Fg<Color>> for Color {
    fn into_termion(self) -> c::Fg<Color> {
        c::Fg(self)
    }
}
impl IntoTermion<c::Bg<Color>> for Color {
    fn into_termion(self) -> c::Bg<Color> {
        c::Bg(self)
    }
}
#[test]
fn channels() {
    assert_eq!(Style::from_termion(c::Fg(c::White)).fg, Some(Color::Gray));
    assert_eq!(
        Style::from_termion(c::Bg(c::LightBlack)).bg,
        Some(Color::DarkGray)
    );
    let fg: c::Fg<Color> = Color::White.into_termion();
    assert_eq!(fg.to_string(), c::Fg(c::LightWhite).to_string());
    let bg: c::Bg<Color> = Color::Indexed(7).into_termion();
    assert_eq!(bg.to_string(), c::Bg(c::AnsiValue(7)).to_string());
}
