//! A fixed-width terminal style record shared with ktui's K implementation.
//! Adapters are optional. No terminal needs to be opened to convert a style.

use bitflags::bitflags;
mod color;
pub use color::ParseColorError;

/// Named colors and indexed colors have distinct reset/round-trip behavior.
#[derive(Debug, Copy, Clone, Eq, PartialEq, Hash, Default)]
pub enum Color {
    #[default]
    Reset,
    Black,
    Red,
    Green,
    Yellow,
    Blue,
    Magenta,
    Cyan,
    Gray,
    DarkGray,
    LightRed,
    LightGreen,
    LightYellow,
    LightBlue,
    LightMagenta,
    LightCyan,
    White,
    Indexed(u8),
    Rgb(u8, u8, u8),
}

impl Color {
    pub const ANSI: [Self; 16] = [
        Self::Black,
        Self::Red,
        Self::Green,
        Self::Yellow,
        Self::Blue,
        Self::Magenta,
        Self::Cyan,
        Self::Gray,
        Self::DarkGray,
        Self::LightRed,
        Self::LightGreen,
        Self::LightYellow,
        Self::LightBlue,
        Self::LightMagenta,
        Self::LightCyan,
        Self::White,
    ];
    fn ansi(self) -> u8 {
        Self::ANSI
            .iter()
            .position(|&c| c == self)
            .expect("named color") as u8
    }
}

bitflags! {
    #[derive(Clone, Copy, Default, Eq, PartialEq, Hash)]
    #[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
    pub struct Modifier: u16 {
        const BOLD = 1;
        const DIM = 2;
        const ITALIC = 4;
        const UNDERLINED = 8;
        const SLOW_BLINK = 16;
        const RAPID_BLINK = 32;
        const REVERSED = 64;
        const HIDDEN = 128;
        const CROSSED_OUT = 256;
        const UNDER_CURLED = 512;
        const DOUBLE_UNDERLINED = 1024;
        const UNDER_DOTTED = 2048;
        const UNDER_DASHED = 4096;
    }
}

impl Modifier {
    pub const ALL_UNDERLINES: Self = Self::from_bits_retain(8 | 512 | 1024 | 2048 | 4096);
}

impl std::fmt::Debug for Modifier {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        if self.is_empty() {
            return f.write_str("NONE");
        }
        bitflags::parser::to_writer(self, f)
    }
}

#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub struct Style {
    pub fg: Option<Color>,
    pub bg: Option<Color>,
    pub underline_color: Option<Color>,
    pub add_modifier: Modifier,
    pub sub_modifier: Modifier,
}

impl Style {
    /// Channels are foreground, background and underline followed by two LE masks.
    pub fn to_bytes(self) -> [u8; 16] {
        let mut bytes = [0; 16];
        for (chunk, value) in
            bytes
                .as_chunks_mut::<4>()
                .0
                .iter_mut()
                .zip([self.fg, self.bg, self.underline_color])
        {
            chunk.copy_from_slice(&match value {
                None => [0; 4],
                Some(Color::Reset) => [1, 0, 0, 0],
                Some(Color::Indexed(i)) => [18, i, 0, 0],
                Some(Color::Rgb(r, g, b)) => [19, r, g, b],
                Some(c) => [2 + c.ansi(), 0, 0, 0],
            });
        }
        bytes[12..14].copy_from_slice(&self.add_modifier.bits().to_le_bytes());
        bytes[14..].copy_from_slice(&self.sub_modifier.bits().to_le_bytes());
        bytes
    }

    /// Reject partial, noncanonical or unknown records.
    pub fn from_bytes(bytes: &[u8]) -> Option<Self> {
        let bytes: &[u8; 16] = bytes.try_into().ok()?;
        let mut style = Self::default();
        for (chunk, channel) in bytes.as_chunks::<4>().0.iter().zip([
            &mut style.fg,
            &mut style.bg,
            &mut style.underline_color,
        ]) {
            *channel = match *chunk {
                [0, 0, 0, 0] => None,
                [1, 0, 0, 0] => Some(Color::Reset),
                [tag @ 2..=17, 0, 0, 0] => Some(Color::ANSI[tag as usize - 2]),
                [18, i, 0, 0] => Some(Color::Indexed(i)),
                [19, r, g, b] => Some(Color::Rgb(r, g, b)),
                _ => return None,
            };
        }
        style.add_modifier = Modifier::from_bits(u16::from_le_bytes([bytes[12], bytes[13]]))?;
        style.sub_modifier = Modifier::from_bits(u16::from_le_bytes([bytes[14], bytes[15]]))?;
        Some(style)
    }
}

#[cfg(any(feature = "crossterm", feature = "crossterm-0-28"))]
mod crossterm;
#[cfg(any(feature = "crossterm", feature = "crossterm-0-28"))]
pub use crossterm::*;
#[cfg(all(unix, feature = "termion"))]
mod termion;
#[cfg(all(unix, feature = "termion"))]
pub use termion::*;
#[cfg(feature = "termina")]
mod termina;
#[cfg(feature = "termina")]
pub use termina::*;
#[cfg(feature = "termwiz")]
mod termwiz;
#[cfg(feature = "termwiz")]
pub use termwiz::*;

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn record() {
        let bytes = [19, 1, 2, 3, 1, 0, 0, 0, 18, 254, 0, 0, 1, 0, 0, 1];
        let s = Style {
            fg: Some(Color::Rgb(1, 2, 3)),
            bg: Some(Color::Reset),
            underline_color: Some(Color::Indexed(254)),
            add_modifier: Modifier::BOLD,
            sub_modifier: Modifier::CROSSED_OUT,
        };
        assert_eq!(s.to_bytes(), bytes);
        assert_eq!(Some(s), Style::from_bytes(&bytes));
        for n in 0..16 {
            assert!(Style::from_bytes(&bytes[..n]).is_none());
        }
        for tag in 0..=255 {
            let mut bad = [0; 16];
            bad[0] = tag;
            assert_eq!(Style::from_bytes(&bad).is_some(), tag < 20);
            bad[2] = 1;
            assert_eq!(Style::from_bytes(&bad).is_some(), tag == 19);
        }
        assert!(Style::from_bytes(&[255; 16]).is_none());
    }
}

#[cfg(feature = "anstyle")]
mod anstyle;
#[cfg(feature = "anstyle")]
pub use anstyle::TryFromColorError;
