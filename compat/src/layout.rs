#[cfg(feature = "layout-cache")]
use lru::LruCache;
use std::{array::TryFromSliceError, rc::Rc};
#[cfg(feature = "layout-cache")]
use std::{cell::RefCell, num::NonZeroUsize};
mod geometry;
pub use geometry::*;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Default)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
#[derive(strum::EnumString)]
pub enum Direction {
    Horizontal,
    #[default]
    Vertical,
}
impl Direction {
    pub const fn perpendicular(self) -> Self {
        match self {
            Self::Horizontal => Self::Vertical,
            Self::Vertical => Self::Horizontal,
        }
    }
}
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Default)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
#[derive(strum::EnumString, strum::EnumIs)]
pub enum Flex {
    #[default]
    Start,
    End,
    Center,
    SpaceBetween,
    SpaceAround,
    SpaceEvenly,
    Legacy,
}
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
#[derive(strum::EnumIs)]
pub enum Constraint {
    Length(u16),
    Percentage(u16),
    Ratio(u32, u32),
    Min(u16),
    Max(u16),
    Fill(u16),
}
impl Default for Constraint {
    fn default() -> Self {
        Self::Percentage(100)
    }
}
impl From<u16> for Constraint {
    fn from(n: u16) -> Self {
        Self::Length(n)
    }
}
impl From<&Constraint> for Constraint {
    fn from(c: &Constraint) -> Self {
        *c
    }
}
macro_rules! constraints {
    ($($method:ident => $variant:ident),*) => {
        $(pub fn $method(items:impl IntoIterator<Item=u16>)->Vec<Self>{items.into_iter().map(Self::$variant).collect()})*
    }
}
impl Constraint {
    constraints!(from_lengths=>Length,from_percentages=>Percentage,from_maxes=>Max,from_mins=>Min,from_fills=>Fill);
    pub fn from_ratios(items: impl IntoIterator<Item = (u32, u32)>) -> Vec<Self> {
        items.into_iter().map(|(a, b)| Self::Ratio(a, b)).collect()
    }
    fn encode(self) -> [i64; 3] {
        match self {
            Self::Length(x) => [0, x.into(), 0],
            Self::Percentage(x) => [1, x.into(), 0],
            Self::Ratio(a, b) => [2, a.into(), b.into()],
            Self::Min(x) => [3, x.into(), 0],
            Self::Max(x) => [4, x.into(), 0],
            Self::Fill(x) => [5, x.into(), 0],
        }
    }
}
#[derive(Debug, Clone, PartialEq, Eq, Hash)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub enum Spacing {
    Space(u16),
    Overlap(u16),
}
impl Default for Spacing {
    fn default() -> Self {
        Self::Space(0)
    }
}
impl From<u16> for Spacing {
    fn from(x: u16) -> Self {
        Self::Space(x)
    }
}
impl From<i16> for Spacing {
    fn from(x: i16) -> Self {
        if x < 0 {
            Self::Overlap(x.unsigned_abs())
        } else {
            Self::Space(x as u16)
        }
    }
}
impl From<i32> for Spacing {
    fn from(x: i32) -> Self {
        Self::from(x.clamp(-32768, 32767) as i16)
    }
}

#[derive(Debug, Default, Clone, PartialEq, Eq, Hash)]
#[must_use]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub struct Layout {
    direction: Direction,
    constraints: Vec<Constraint>,
    margin: Margin,
    flex: Flex,
    spacing: Spacing,
}
type Split = (Rc<[Rect]>, Rc<[Rect]>);
#[cfg(feature = "layout-cache")]
type Cache = LruCache<(Rect, Layout), Split>;
#[cfg(feature = "layout-cache")]
thread_local! {static CACHE:RefCell<Cache>=RefCell::new(Cache::new(NonZeroUsize::new(Layout::DEFAULT_CACHE_SIZE).unwrap()));}
impl Layout {
    pub const DEFAULT_CACHE_SIZE: usize = 500;
    #[cfg(feature = "layout-cache")]
    pub fn init_cache(size: NonZeroUsize) {
        CACHE.with_borrow_mut(|c| c.resize(size));
    }
    pub fn new<I: IntoIterator>(direction: Direction, items: I) -> Self
    where
        I::Item: Into<Constraint>,
    {
        Self::default().direction(direction).constraints(items)
    }
    pub fn horizontal<I: IntoIterator>(items: I) -> Self
    where
        I::Item: Into<Constraint>,
    {
        Self::new(Direction::Horizontal, items)
    }
    pub fn vertical<I: IntoIterator>(items: I) -> Self
    where
        I::Item: Into<Constraint>,
    {
        Self::new(Direction::Vertical, items)
    }
    pub fn constraints<I: IntoIterator>(mut self, items: I) -> Self
    where
        I::Item: Into<Constraint>,
    {
        self.constraints = items.into_iter().map(Into::into).collect();
        self
    }
    pub const fn direction(mut self, value: Direction) -> Self {
        self.direction = value;
        self
    }
    pub const fn flex(mut self, value: Flex) -> Self {
        self.flex = value;
        self
    }
    pub fn spacing(mut self, value: impl Into<Spacing>) -> Self {
        self.spacing = value.into();
        self
    }
    pub const fn margin(mut self, value: u16) -> Self {
        self.margin = Margin::new(value, value);
        self
    }
    pub const fn horizontal_margin(mut self, value: u16) -> Self {
        self.margin.horizontal = value;
        self
    }
    pub const fn vertical_margin(mut self, value: u16) -> Self {
        self.margin.vertical = value;
        self
    }
    pub fn areas<const N: usize>(&self, area: Rect) -> [Rect; N] {
        self.try_areas(area).unwrap_or_else(|_| {
            panic!(
                "invalid number of rects: expected {N}, found {}",
                self.constraints.len()
            )
        })
    }
    pub fn try_areas<const N: usize>(&self, area: Rect) -> Result<[Rect; N], TryFromSliceError> {
        self.split(area).as_ref().try_into()
    }
    pub fn spacers<const N: usize>(&self, area: Rect) -> [Rect; N] {
        self.split_with_spacers(area)
            .1
            .as_ref()
            .try_into()
            .expect("invalid number of rects")
    }
    pub fn split(&self, area: Rect) -> Rc<[Rect]> {
        self.split_with_spacers(area).0
    }
    pub fn split_with_spacers(&self, area: Rect) -> Split {
        #[cfg(not(feature = "layout-cache"))]
        {
            self.solve(area)
        }
        #[cfg(feature = "layout-cache")]
        CACHE.with_borrow_mut(|c| {
            c.get_or_insert((area, self.clone()), || self.solve(area))
                .clone()
        })
    }
    fn solve(&self, area: Rect) -> Split {
        let n = self.constraints.len();
        let mut input = Vec::with_capacity(9 + 3 * n);
        let spacing = match self.spacing {
            Spacing::Space(x) => i64::from(x),
            Spacing::Overlap(x) => -i64::from(x),
        };
        input.extend([
            area.x.into(),
            area.y.into(),
            area.width.into(),
            area.height.into(),
            self.margin.horizontal.into(),
            self.margin.vertical.into(),
            self.direction as i64,
            self.flex as i64,
            spacing,
        ]);
        input.extend(self.constraints.iter().flat_map(|c| c.encode()));
        let mut output = vec![0u16; 4 * (2 * n + 1)];

        unsafe extern "C" {
            fn ktui_split(data: *mut i64, len: i64, out: *mut u16, count: i64) -> i64;
        }
        let status = {
            let _lock = crate::RUNTIME.lock().unwrap();
            // SAFETY: distinct buffers stay alive for this synchronous call. The
            // shim initializes, invokes and exits K on one thread under the lock.
            unsafe {
                ktui_split(
                    input.as_mut_ptr(),
                    input.len() as i64,
                    output.as_mut_ptr(),
                    output.len() as i64,
                )
            }
        };
        assert_eq!(status, 0, "invalid ktui layout exchange");
        let rects: Vec<_> = output
            .as_chunks::<4>()
            .0
            .iter()
            .map(|r| Rect::new(r[0], r[1], r[2], r[3]))
            .collect();
        (Rc::from(&rects[..n]), Rc::from(&rects[n..]))
    }
}

macro_rules! display_name {
    ($($name:ty),*)=>{$(impl std::fmt::Display for $name{
        fn fmt(&self,f:&mut std::fmt::Formatter<'_>)->std::fmt::Result{write!(f,"{self:?}")}
    })*}
}
display_name!(
    Constraint,
    Direction,
    Flex,
    HorizontalAlignment,
    VerticalAlignment
);

impl AsRef<Self> for Constraint {
    fn as_ref(&self) -> &Self {
        self
    }
}
