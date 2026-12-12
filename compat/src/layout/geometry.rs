#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Hash)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub struct Rect {
    pub x: u16,
    pub y: u16,
    pub width: u16,
    pub height: u16,
}
impl Rect {
    pub const fn new(x: u16, y: u16, w: u16, h: u16) -> Self {
        Self {
            x,
            y,
            width: x.saturating_add(w) - x,
            height: y.saturating_add(h) - y,
        }
    }
}
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Hash)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub struct Margin {
    pub horizontal: u16,
    pub vertical: u16,
}
impl Margin {
    pub const fn new(horizontal: u16, vertical: u16) -> Self {
        Self {
            horizontal,
            vertical,
        }
    }
}

use super::{Constraint, Flex, Layout, TryFromSliceError};
use std::{
    fmt,
    ops::{Add, AddAssign, Neg, Range, Sub, SubAssign},
};

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Hash)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
#[derive(strum::EnumString)]
pub enum HorizontalAlignment {
    #[default]
    Left,
    Center,
    Right,
}
pub type Alignment = HorizontalAlignment;
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Hash)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
#[derive(strum::EnumString)]
pub enum VerticalAlignment {
    #[default]
    Top,
    Center,
    Bottom,
}

macro_rules! pair {
    ($name:ident,$t:ty,$x:ident,$y:ident) => {
        #[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Hash, PartialOrd, Ord)]
        #[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
        pub struct $name {
            pub $x: $t,
            pub $y: $t,
        }
        impl $name {
            pub const ZERO: Self = Self::new(0, 0);
            pub const MIN: Self = Self::new(<$t>::MIN, <$t>::MIN);
            pub const MAX: Self = Self::new(<$t>::MAX, <$t>::MAX);
            pub const fn new($x: $t, $y: $t) -> Self {
                Self { $x, $y }
            }
        }
        impl From<($t, $t)> for $name {
            fn from((a, b): ($t, $t)) -> Self {
                Self::new(a, b)
            }
        }
        impl From<$name> for ($t, $t) {
            fn from(v: $name) -> Self {
                (v.$x, v.$y)
            }
        }
    };
}
pair!(Position, u16, x, y);
pair!(Offset, i32, x, y);
pair!(Size, u16, width, height);
impl Position {
    pub const ORIGIN: Self = Self::ZERO;
    pub fn offset(self, delta: Offset) -> Self {
        self + delta
    }
}
impl Size {
    pub const fn area(self) -> u32 {
        self.width as u32 * self.height as u32
    }
}
impl From<Position> for Offset {
    fn from(p: Position) -> Self {
        Self::new(p.x.into(), p.y.into())
    }
}
impl From<u16> for Margin {
    fn from(n: u16) -> Self {
        Self::new(n, n)
    }
}
impl From<Rect> for Position {
    fn from(r: Rect) -> Self {
        r.as_position()
    }
}
impl From<Rect> for Size {
    fn from(r: Rect) -> Self {
        r.as_size()
    }
}
impl From<(Position, Size)> for Rect {
    fn from((p, s): (Position, Size)) -> Self {
        Self::new(p.x, p.y, s.width, s.height)
    }
}
impl From<Size> for Rect {
    fn from(s: Size) -> Self {
        (Position::ORIGIN, s).into()
    }
}

impl Rect {
    pub const ZERO: Self = Self::new(0, 0, 0, 0);
    pub const MIN: Self = Self::ZERO;
    pub const MAX: Self = Self::new(0, 0, u16::MAX, u16::MAX);
    pub const fn area(self) -> u32 {
        self.as_size().area()
    }
    pub const fn is_empty(self) -> bool {
        self.width == 0 || self.height == 0
    }
    pub const fn left(self) -> u16 {
        self.x
    }
    pub const fn top(self) -> u16 {
        self.y
    }
    pub const fn right(self) -> u16 {
        self.x.saturating_add(self.width)
    }
    pub const fn bottom(self) -> u16 {
        self.y.saturating_add(self.height)
    }
    pub const fn as_position(self) -> Position {
        Position::new(self.x, self.y)
    }
    pub const fn as_size(self) -> Size {
        Size::new(self.width, self.height)
    }
    pub const fn resize(self, s: Size) -> Self {
        Self::new(self.x, self.y, s.width, s.height)
    }
    pub const fn inner(self, m: Margin) -> Self {
        let w = m.horizontal.saturating_mul(2);
        let h = m.vertical.saturating_mul(2);
        if self.width < w || self.height < h {
            return Self::ZERO;
        }
        Self {
            x: self.x.saturating_add(m.horizontal),
            y: self.y.saturating_add(m.vertical),
            width: self.width - w,
            height: self.height - h,
        }
    }
    pub const fn outer(self, m: Margin) -> Self {
        let x = self.x.saturating_sub(m.horizontal);
        let y = self.y.saturating_sub(m.vertical);
        Self::new(
            x,
            y,
            self.right().saturating_add(m.horizontal) - x,
            self.bottom().saturating_add(m.vertical) - y,
        )
    }
    pub fn union(self, b: Self) -> Self {
        let x = self.x.min(b.x);
        let y = self.y.min(b.y);
        Self::new(
            x,
            y,
            self.right().max(b.right()) - x,
            self.bottom().max(b.bottom()) - y,
        )
    }
    pub fn intersection(self, b: Self) -> Self {
        let x = self.x.max(b.x);
        let y = self.y.max(b.y);
        Self::new(
            x,
            y,
            self.right().min(b.right()).saturating_sub(x),
            self.bottom().min(b.bottom()).saturating_sub(y),
        )
    }
    pub const fn intersects(self, b: Self) -> bool {
        !self.is_empty()
            && !b.is_empty()
            && self.x < b.right()
            && b.x < self.right()
            && self.y < b.bottom()
            && b.y < self.bottom()
    }
    pub const fn contains(self, p: Position) -> bool {
        p.x >= self.x && p.x < self.right() && p.y >= self.y && p.y < self.bottom()
    }
    pub fn clamp(self, b: Self) -> Self {
        let w = self.width.min(b.width);
        let h = self.height.min(b.height);
        Self::new(
            self.x.clamp(b.x, b.right().saturating_sub(w)),
            self.y.clamp(b.y, b.bottom().saturating_sub(h)),
            w,
            h,
        )
    }
    pub fn offset(self, o: Offset) -> Self {
        self + o
    }
    pub const fn rows(self) -> Rows {
        Rows::new(self)
    }
    pub const fn columns(self) -> Columns {
        Columns::new(self)
    }
    pub const fn positions(self) -> Positions {
        Positions::new(self)
    }
    pub fn layout<const N: usize>(self, l: &Layout) -> [Self; N] {
        l.areas(self)
    }
    pub fn layout_vec(self, l: &Layout) -> Vec<Self> {
        l.split(self).to_vec()
    }
    pub fn try_layout<const N: usize>(self, l: &Layout) -> Result<[Self; N], TryFromSliceError> {
        l.try_areas(self)
    }
    pub fn centered_horizontally(self, c: Constraint) -> Self {
        Layout::horizontal([c]).flex(Flex::Center).areas::<1>(self)[0]
    }
    pub fn centered_vertically(self, c: Constraint) -> Self {
        Layout::vertical([c]).flex(Flex::Center).areas::<1>(self)[0]
    }
    pub fn centered(self, w: Constraint, h: Constraint) -> Self {
        self.centered_horizontally(w).centered_vertically(h)
    }
}

fn shift(p: Position, size: Size, d: Offset, sign: i64) -> Position {
    let axis = |v: u16, n: u16, delta: i32| {
        (i64::from(v) + sign * i64::from(delta)).clamp(0, i64::from(u16::MAX - n)) as u16
    };
    Position::new(axis(p.x, size.width, d.x), axis(p.y, size.height, d.y))
}
impl Neg for Offset {
    type Output = Self;
    fn neg(self) -> Self {
        Self::new(-self.x, -self.y)
    }
}
macro_rules! translate {
    ($t:ty,$move:expr) => {
        impl Add<Offset> for $t {
            type Output = Self;
            fn add(self, o: Offset) -> Self {
                ($move)(self, o, 1)
            }
        }
        impl Sub<Offset> for $t {
            type Output = Self;
            fn sub(self, o: Offset) -> Self {
                ($move)(self, o, -1)
            }
        }
        impl Add<$t> for Offset {
            type Output = $t;
            fn add(self, r: $t) -> $t {
                r + self
            }
        }
        impl AddAssign<Offset> for $t {
            fn add_assign(&mut self, o: Offset) {
                *self = *self + o;
            }
        }
        impl SubAssign<Offset> for $t {
            fn sub_assign(&mut self, o: Offset) {
                *self = *self - o;
            }
        }
    };
}
translate!(Position, |p, o, s| shift(p, Size::ZERO, o, s));
translate!(Rect, |r: Rect, o, s| Rect::from((
    shift(r.as_position(), r.as_size(), o, s),
    r.as_size()
)));

macro_rules! strips {
    ($name:ident,$start:ident,$end:ident,$length:ident) => {
        #[derive(Debug, Clone)]
        #[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
        pub struct $name {
            area: Rect,
            range: Range<u16>,
        }
        impl $name {
            pub const fn new(area: Rect) -> Self {
                Self {
                    area,
                    range: area.$start..area.$end(),
                }
            }
            fn at(&self, i: u16) -> Rect {
                Rect {
                    $start: i,
                    $length: 1,
                    ..self.area
                }
            }
        }
        impl Iterator for $name {
            type Item = Rect;
            fn next(&mut self) -> Option<Rect> {
                let i = self.range.next()?;
                Some(self.at(i))
            }
            fn size_hint(&self) -> (usize, Option<usize>) {
                self.range.size_hint()
            }
        }
        impl DoubleEndedIterator for $name {
            fn next_back(&mut self) -> Option<Rect> {
                let i = self.range.next_back()?;
                Some(self.at(i))
            }
        }
    };
}
strips!(Rows, y, bottom, height);
strips!(Columns, x, right, width);
#[derive(Debug, Clone)]
pub struct Positions {
    area: Rect,
    index: u32,
}
impl Positions {
    pub const fn new(area: Rect) -> Self {
        Self {
            area: Rect::new(area.x, area.y, area.width, area.height),
            index: 0,
        }
    }
}
impl Iterator for Positions {
    type Item = Position;
    fn next(&mut self) -> Option<Position> {
        if self.index >= self.area.area() {
            return None;
        }
        let w = u32::from(self.area.width);
        let i = self.index;
        self.index += 1;
        Some(Position::new(
            self.area.x + (i % w) as u16,
            self.area.y + (i / w) as u16,
        ))
    }
    fn size_hint(&self) -> (usize, Option<usize>) {
        let n = (self.area.area() - self.index) as usize;
        (n, Some(n))
    }
}

impl fmt::Display for Rect {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}+{}+{}", self.as_size(), self.x, self.y)
    }
}
impl fmt::Display for Margin {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}x{}", self.horizontal, self.vertical)
    }
}
impl fmt::Display for Position {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "({}, {})", self.x, self.y)
    }
}
impl fmt::Display for Size {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}x{}", self.width, self.height)
    }
}
