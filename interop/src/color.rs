use super::Color;
use std::{fmt, str::FromStr};

impl Color {
    pub const fn from_u32(value: u32) -> Self {
        let [_, r, g, b] = value.to_be_bytes();
        Self::Rgb(r, g, b)
    }
}
impl From<[u8; 3]> for Color {
    fn from([r, g, b]: [u8; 3]) -> Self {
        Self::Rgb(r, g, b)
    }
}
impl From<[u8; 4]> for Color {
    fn from([r, g, b, _]: [u8; 4]) -> Self {
        Self::Rgb(r, g, b)
    }
}
impl From<(u8, u8, u8)> for Color {
    fn from((r, g, b): (u8, u8, u8)) -> Self {
        Self::Rgb(r, g, b)
    }
}
impl From<(u8, u8, u8, u8)> for Color {
    fn from((r, g, b, _): (u8, u8, u8, u8)) -> Self {
        Self::Rgb(r, g, b)
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub struct ParseColorError;
impl fmt::Display for ParseColorError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("Failed to parse Colors")
    }
}
impl std::error::Error for ParseColorError {}
impl fmt::Display for Color {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Rgb(r, g, b) => write!(f, "#{r:02X}{g:02X}{b:02X}"),
            Self::Indexed(i) => write!(f, "{i}"),
            named => write!(f, "{named:?}"),
        }
    }
}
impl FromStr for Color {
    type Err = ParseColorError;
    fn from_str(s: &str) -> Result<Self, Self::Err> {
        if let Ok(n) = s.parse::<u8>() {
            return Ok(Self::Indexed(n));
        }
        if let Some(hex) = s.strip_prefix('#') {
            if hex.len() != 6 {
                return Err(ParseColorError);
            }
            let channel = |i| {
                u8::from_str_radix(hex.get(i..i + 2).ok_or(ParseColorError)?, 16)
                    .map_err(|_| ParseColorError)
            };
            return Ok(Self::Rgb(channel(0)?, channel(2)?, channel(4)?));
        }
        let name = s
            .to_lowercase()
            .replace([' ', '-', '_'], "")
            .replace("bright", "light")
            .replace("grey", "gray")
            .replace("silver", "gray");
        match name.as_str() {
            "reset" => Ok(Self::Reset),
            "lightblack" => Ok(Self::DarkGray),
            "lightwhite" | "lightgray" => Ok(Self::White),
            _ => Self::ANSI
                .into_iter()
                .find(|c| c.to_string().eq_ignore_ascii_case(&name))
                .ok_or(ParseColorError),
        }
    }
}
#[cfg(feature = "serde")]
impl serde::Serialize for Color {
    fn serialize<S: serde::Serializer>(&self, s: S) -> Result<S::Ok, S::Error> {
        s.collect_str(self)
    }
}
#[cfg(feature = "serde")]
impl<'de> serde::Deserialize<'de> for Color {
    fn deserialize<D: serde::Deserializer<'de>>(d: D) -> Result<Self, D::Error> {
        #[derive(serde::Deserialize)]
        #[serde(untagged)]
        enum Wire {
            Name(String),
            Legacy(Legacy),
        }
        #[derive(serde::Deserialize)]
        enum Legacy {
            Rgb([u8; 3]),
            Indexed(u8),
        }
        match Wire::deserialize(d)? {
            Wire::Name(s) => s.parse().map_err(serde::de::Error::custom),
            Wire::Legacy(Legacy::Rgb(rgb)) => Ok(rgb.into()),
            Wire::Legacy(Legacy::Indexed(index)) => Ok(Self::Indexed(index)),
        }
    }
}

#[cfg(feature = "palette")]
mod conversions {
    use super::Color;
    use palette::{Clamp, FromColor, Hsl, Hsluv, LinSrgb, Srgb, stimulus::IntoStimulus};
    impl Color {
        pub fn from_hsl(hsl: Hsl) -> Self {
            Srgb::from_color(hsl.clamp()).into()
        }
        pub fn from_hsluv(hsluv: Hsluv) -> Self {
            Srgb::from_color(hsluv.clamp()).into()
        }
    }
    impl<T: IntoStimulus<u8>> From<Srgb<T>> for Color {
        fn from(c: Srgb<T>) -> Self {
            Self::from(c.into_format::<u8>().into_components())
        }
    }
    impl<T> From<LinSrgb<T>> for Color
    where
        T: IntoStimulus<u8>
            + palette::num::Real
            + palette::num::Powf
            + palette::num::MulSub
            + palette::num::Arithmetics
            + palette::num::PartialCmp
            + Clone,
        T::Mask: palette::bool_mask::LazySelect<T>,
    {
        fn from(c: LinSrgb<T>) -> Self {
            Self::from(Srgb::from_linear(c))
        }
    }
}
