//! Ratatui logo and mascot widgets using shared data from ktui.
use crate::prelude::{Buffer, Color, Rect, Text, Widget};

include!(concat!(env!("OUT_DIR"), "/branding.rs"));

#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
#[non_exhaustive]
pub enum RatatuiLogoSize {
    #[default]
    Tiny,
    Small,
}

#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct RatatuiLogo {
    size: RatatuiLogoSize,
}

impl RatatuiLogo {
    pub const fn new(size: RatatuiLogoSize) -> Self {
        Self { size }
    }
    #[must_use]
    pub const fn size(self, size: RatatuiLogoSize) -> Self {
        let _ = self;
        Self { size }
    }
    pub const fn tiny() -> Self {
        Self::new(RatatuiLogoSize::Tiny)
    }
    pub const fn small() -> Self {
        Self::new(RatatuiLogoSize::Small)
    }
}

impl Widget for RatatuiLogo {
    fn render(self, area: Rect, buf: &mut Buffer) {
        let area = area.intersection(buf.area);
        if area.is_empty() {
            return;
        }
        let logo = match self.size {
            RatatuiLogoSize::Tiny => TINY_LOGO,
            RatatuiLogoSize::Small => SMALL_LOGO,
        };
        Text::raw(logo).render(area, buf);
    }
}
impl Widget for &RatatuiLogo {
    fn render(self, area: Rect, buf: &mut Buffer) {
        (*self).render(area, buf);
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum MascotEyeColor {
    #[default]
    Default,
    Red,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct RatatuiMascot {
    eye_state: MascotEyeColor,
}

impl Default for RatatuiMascot {
    fn default() -> Self {
        Self {
            eye_state: MascotEyeColor::Default,
        }
    }
}

impl RatatuiMascot {
    pub fn new() -> Self {
        Self::default()
    }
    #[must_use]
    pub const fn set_eye(self, rat_eye: MascotEyeColor) -> Self {
        Self { eye_state: rat_eye }
    }
    const fn color_for(&self, key: u8) -> Option<Color> {
        let idx = match key {
            b'r' => 252,
            b'h' => 231,
            b't' => 232,
            b'b' => 237,
            b'c' => 248,
            b'e' => match self.eye_state {
                MascotEyeColor::Default => 236,
                MascotEyeColor::Red => 196,
            },
            _ => return None,
        };
        Some(Color::Indexed(idx))
    }
}

impl Widget for RatatuiMascot {
    fn render(self, area: Rect, buf: &mut Buffer) {
        let area = area.intersection(buf.area);
        if area.is_empty() {
            return;
        }
        for (row, pair) in MASCOT_ROWS.chunks_exact(2).enumerate() {
            let Some(y) = area.top().checked_add(row as u16) else {
                continue;
            };
            if y >= area.bottom() {
                continue;
            }
            for (col, (a, b)) in pair[0].bytes().zip(pair[1].bytes()).enumerate() {
                let Some(x) = area.left().checked_add(col as u16) else {
                    continue;
                };
                if x >= area.right() {
                    continue;
                }
                let (fg, bg) = match (a, b) {
                    (b' ', b' ') => (None, None),
                    (c, b' ') | (b' ', c) => (self.color_for(c), None),
                    (b't', b'b') => (self.color_for(b'b'), self.color_for(b't')),
                    (b't', c) | (c, b't') => (self.color_for(c), self.color_for(b't')),
                    (c1, c2) => (self.color_for(c1), self.color_for(c2)),
                };
                let symbol = match (a, b) {
                    (b' ', b' ') => None,
                    (b't', b't') => Some(' '),
                    (_, b' ' | b't') => Some('▀'),
                    (b' ' | b't', _) => Some('▄'),
                    (c, d) if c == d => Some('█'),
                    _ => Some('▀'),
                };
                let cell = &mut buf[(x, y)];
                if let Some(fg) = fg {
                    cell.fg = fg;
                }
                if let Some(bg) = bg {
                    cell.bg = bg;
                }
                if let Some(ch) = symbol {
                    cell.set_char(ch);
                }
            }
        }
    }
}
impl Widget for &RatatuiMascot {
    fn render(self, area: Rect, buf: &mut Buffer) {
        (*self).render(area, buf);
    }
}
