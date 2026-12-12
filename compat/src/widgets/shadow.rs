use super::*;
use crate::{layout::Offset, style::Modifier, symbols::shade};
use std::{
    fmt,
    hash::{Hash, Hasher},
    panic::{RefUnwindSafe, UnwindSafe},
};

pub trait CellEffect: fmt::Debug + Send + Sync + UnwindSafe + RefUnwindSafe {
    fn apply(&self, shadow_area: Rect, base_area: Rect, buf: &mut Buffer);
}
#[derive(Clone, Debug, Default)]
enum Effect {
    #[default]
    Overlay,
    Symbol(&'static str),
    Custom(Arc<dyn CellEffect>),
}
impl PartialEq for Effect {
    fn eq(&self, rhs: &Self) -> bool {
        match (self, rhs) {
            (Self::Overlay, Self::Overlay) => true,
            (Self::Symbol(a), Self::Symbol(b)) => a == b,
            (Self::Custom(a), Self::Custom(b)) => Arc::ptr_eq(a, b),
            _ => false,
        }
    }
}
impl Eq for Effect {}
impl Hash for Effect {
    fn hash<H: Hasher>(&self, h: &mut H) {
        std::mem::discriminant(self).hash(h);
        match self {
            Self::Overlay => {}
            Self::Symbol(s) => s.hash(h),
            Self::Custom(c) => Arc::as_ptr(c).cast::<()>().hash(h),
        }
    }
}
#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub struct Shadow {
    effect: Effect,
    style: Style,
    offset: Offset,
}
impl Default for Shadow {
    fn default() -> Self {
        Self {
            effect: Effect::Overlay,
            style: Style::new(),
            offset: Offset::new(1, 1),
        }
    }
}
impl Shadow {
    pub fn overlay() -> Self {
        Self::default()
    }
    pub fn symbol(s: &'static str) -> Self {
        Self {
            effect: Effect::Symbol(s),
            ..Self::default()
        }
    }
    pub fn block() -> Self {
        Self::symbol(shade::FULL)
    }
    pub fn light_shade() -> Self {
        Self::symbol(shade::LIGHT)
    }
    pub fn medium_shade() -> Self {
        Self::symbol(shade::MEDIUM)
    }
    pub fn dark_shade() -> Self {
        Self::symbol(shade::DARK)
    }
    pub fn custom<F: CellEffect + 'static>(effect: F) -> Self {
        Self {
            effect: Effect::Custom(Arc::new(effect)),
            ..Self::default()
        }
    }
    pub fn new<F: CellEffect + 'static>(effect: F) -> Self {
        Self::custom(effect)
    }
    pub fn style<S: Into<Style>>(mut self, s: S) -> Self {
        self.style = s.into();
        self
    }
    pub const fn offset(mut self, o: Offset) -> Self {
        self.offset = o;
        self
    }
}
impl Styled for Shadow {
    type Item = Self;
    fn style(&self) -> Style {
        self.style
    }
    fn set_style<S: Into<Style>>(self, s: S) -> Self {
        self.style(s)
    }
}
impl Widget for &Shadow {
    fn render(self, r: Rect, b: &mut Buffer) {
        let dest = r.offset(self.offset).intersection(b.area);
        for p in dest.positions().filter(|&p| !r.contains(p)) {
            b[p].set_style(self.style);
            if let Effect::Symbol(s) = self.effect {
                b[p].set_symbol(s);
            }
        }
        if let Effect::Custom(effect) = &self.effect {
            effect.apply(dest, r, b)
        }
    }
}
#[derive(Debug, Default, Copy, Clone, Hash, Eq, PartialEq)]
pub struct Dimmed;
pub const fn dimmed() -> Dimmed {
    Dimmed
}
impl CellEffect for Dimmed {
    fn apply(&self, dest: Rect, base: Rect, b: &mut Buffer) {
        for p in dest.positions().filter(|&p| !base.contains(p)) {
            b[p].modifier.insert(Modifier::DIM);
            use crate::style::Color;
            b[p].bg = match b[p].bg {
                Color::Rgb(red, green, blue) => Color::Rgb(red / 2, green / 2, blue / 2),
                _ => Color::Black,
            };
        }
    }
}
