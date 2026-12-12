use super::*;
use crate::symbols::{border, merge::MergeStrategy};
use std::fmt;

bitflags::bitflags! {
    #[derive(Default,Copy,Clone,Eq,PartialEq,Hash)]
    #[cfg_attr(feature="serde",derive(serde::Serialize,serde::Deserialize))]
    pub struct Borders:u8{
        const TOP=1;
        const RIGHT=2;
        const BOTTOM=4;
        const LEFT=8;
        const ALL=15;
    }
}
impl Borders {
    pub const NONE: Self = Self::empty();
}
impl fmt::Debug for Borders {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        if self.is_empty() {
            return f.write_str("NONE");
        }
        if self.is_all() {
            return f.write_str("ALL");
        }
        for (i, (name, _)) in self.iter_names().enumerate() {
            if i != 0 {
                f.write_str(" | ")?
            }
            f.write_str(name)?;
        }
        Ok(())
    }
}
#[macro_export]
macro_rules! border{
    ($($side:ident),* $(,)?)=>{$crate::widgets::Borders::NONE$(.union($crate::widgets::Borders::$side))*}
}
macro_rules! border_types{
    ($($kind:ident => $set:ident),*)=>{
        #[derive(Debug,Default,Copy,Clone,Eq,PartialEq,Hash,strum::Display,strum::EnumString)]
        #[cfg_attr(feature="serde",derive(serde::Serialize,serde::Deserialize))]
        pub enum BorderType{#[default] Plain,$($kind),*}
        impl BorderType{
            pub const fn to_border_set<'a>(self)->border::Set<'a>{
                match self{Self::Plain=>border::PLAIN,$(Self::$kind=>border::$set),*}
            }
            pub const fn border_symbols<'a>(kind:Self)->border::Set<'a>{kind.to_border_set()}
        }
    }
}
border_types!(
    Rounded=>ROUNDED, Double=>DOUBLE, Thick=>THICK,
    LightDoubleDashed=>LIGHT_DOUBLE_DASHED, HeavyDoubleDashed=>HEAVY_DOUBLE_DASHED,
    LightTripleDashed=>LIGHT_TRIPLE_DASHED, HeavyTripleDashed=>HEAVY_TRIPLE_DASHED,
    LightQuadrupleDashed=>LIGHT_QUADRUPLE_DASHED, HeavyQuadrupleDashed=>HEAVY_QUADRUPLE_DASHED,
    QuadrantInside=>QUADRANT_INSIDE,QuadrantOutside=>QUADRANT_OUTSIDE
);

#[derive(Debug, Default, Clone, Copy, Eq, PartialEq, Ord, PartialOrd, Hash)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub struct Padding {
    pub left: u16,
    pub right: u16,
    pub top: u16,
    pub bottom: u16,
}
impl Padding {
    pub const ZERO: Self = Self::uniform(0);
    pub const fn zero() -> Self {
        Self::ZERO
    }
    pub const fn new(left: u16, right: u16, top: u16, bottom: u16) -> Self {
        Self {
            left,
            right,
            top,
            bottom,
        }
    }
    pub const fn symmetric(x: u16, y: u16) -> Self {
        Self::new(x, x, y, y)
    }
    pub const fn uniform(v: u16) -> Self {
        Self::symmetric(v, v)
    }
    pub const fn proportional(v: u16) -> Self {
        Self::symmetric(2 * v, v)
    }
    pub const fn horizontal(v: u16) -> Self {
        Self::symmetric(v, 0)
    }
    pub const fn vertical(v: u16) -> Self {
        Self::symmetric(0, v)
    }
    pub const fn left(v: u16) -> Self {
        Self::new(v, 0, 0, 0)
    }
    pub const fn right(v: u16) -> Self {
        Self::new(0, v, 0, 0)
    }
    pub const fn top(v: u16) -> Self {
        Self::new(0, 0, v, 0)
    }
    pub const fn bottom(v: u16) -> Self {
        Self::new(0, 0, 0, v)
    }
}
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq, Hash, strum::Display, strum::EnumString)]
pub enum TitlePosition {
    #[default]
    Top,
    Bottom,
}
#[derive(Debug, Default, Clone, Eq, PartialEq, Hash)]
pub struct Block<'a> {
    titles: Vec<(Option<TitlePosition>, Line<'a>)>,
    titles_style: Style,
    titles_alignment: Alignment,
    titles_position: TitlePosition,
    borders: Borders,
    border_style: Style,
    border_set: border::Set<'a>,
    style: Style,
    padding: Padding,
    merge_borders: MergeStrategy,
    shadow: Option<Shadow>,
}
impl<'a> Block<'a> {
    pub const fn new() -> Self {
        Self {
            titles: Vec::new(),
            titles_style: Style::new(),
            titles_alignment: Alignment::Left,
            titles_position: TitlePosition::Top,
            borders: Borders::NONE,
            border_style: Style::new(),
            border_set: border::PLAIN,
            style: Style::new(),
            padding: Padding::ZERO,
            merge_borders: MergeStrategy::Replace,
            shadow: None,
        }
    }
    pub const fn bordered() -> Self {
        Self::new().borders(Borders::ALL)
    }
    pub fn title<T: Into<Line<'a>>>(mut self, t: T) -> Self {
        self.titles.push((None, t.into()));
        self
    }
    pub fn title_top<T: Into<Line<'a>>>(mut self, t: T) -> Self {
        self.titles.push((Some(TitlePosition::Top), t.into()));
        self
    }
    pub fn title_bottom<T: Into<Line<'a>>>(mut self, t: T) -> Self {
        self.titles.push((Some(TitlePosition::Bottom), t.into()));
        self
    }
    pub fn title_style<S: Into<Style>>(mut self, s: S) -> Self {
        self.titles_style = s.into();
        self
    }
    pub const fn title_alignment(mut self, a: Alignment) -> Self {
        self.titles_alignment = a;
        self
    }
    pub const fn title_position(mut self, p: TitlePosition) -> Self {
        self.titles_position = p;
        self
    }
    pub fn border_style<S: Into<Style>>(mut self, s: S) -> Self {
        self.border_style = s.into();
        self
    }
    pub fn style<S: Into<Style>>(mut self, s: S) -> Self {
        self.style = s.into();
        self
    }
    pub const fn borders(mut self, v: Borders) -> Self {
        self.borders = v;
        self
    }
    pub const fn border_type(self, v: BorderType) -> Self {
        self.border_set(v.to_border_set())
    }
    pub const fn border_set(mut self, v: border::Set<'a>) -> Self {
        self.border_set = v;
        self
    }
    pub const fn padding(mut self, v: Padding) -> Self {
        self.padding = v;
        self
    }
    pub const fn merge_borders(mut self, v: MergeStrategy) -> Self {
        self.merge_borders = v;
        self
    }
    pub fn shadow(mut self, v: Shadow) -> Self {
        self.shadow = Some(v);
        self
    }

    fn edge(&self, position: TitlePosition) -> u16 {
        let side = match position {
            TitlePosition::Top => Borders::TOP,
            TitlePosition::Bottom => Borders::BOTTOM,
        };
        u16::from(
            self.borders.contains(side)
                || self
                    .titles
                    .iter()
                    .any(|(p, _)| p.unwrap_or(self.titles_position) == position),
        )
    }
    fn sides(&self) -> (u16, u16) {
        (
            self.borders.contains(Borders::LEFT) as u16,
            self.borders.contains(Borders::RIGHT) as u16,
        )
    }
    pub fn horizontal_space(&self) -> (u16, u16) {
        let (l, r) = self.sides();
        (
            self.padding.left.saturating_add(l),
            self.padding.right.saturating_add(r),
        )
    }
    pub fn vertical_space(&self) -> (u16, u16) {
        (
            self.padding
                .top
                .saturating_add(self.edge(TitlePosition::Top)),
            self.padding
                .bottom
                .saturating_add(self.edge(TitlePosition::Bottom)),
        )
    }
    pub fn inner(&self, r: Rect) -> Rect {
        let (l, right) = self.horizontal_space();
        let (t, bottom) = self.vertical_space();
        Rect {
            x: r.x
                .saturating_add(if r.width == 0 { self.padding.left } else { l }),
            y: r.y
                .saturating_add(if r.height == 0 { self.padding.top } else { t }),
            width: r.width.saturating_sub(l).saturating_sub(right),
            height: r.height.saturating_sub(t).saturating_sub(bottom),
        }
    }
    fn outline(&self, r: Rect, b: &mut Buffer) {
        let set = self.border_set;
        let (x, y, last_x, last_y) = (r.x, r.y, r.right() - 1, r.bottom() - 1);
        let mut draw = |x: u16, y: u16, s: &str| {
            b[(x, y)]
                .merge_symbol(s, self.merge_borders)
                .set_style(self.border_style);
        };
        // When combining edges, draw each corner only once.
        let inset = |side| {
            u16::from(self.merge_borders != MergeStrategy::Replace && self.borders.contains(side))
        };
        let xs = x + inset(Borders::LEFT)..=last_x.saturating_sub(inset(Borders::RIGHT));
        let ys = y + inset(Borders::TOP)..=last_y.saturating_sub(inset(Borders::BOTTOM));
        if self.borders.contains(Borders::LEFT) {
            for j in ys.clone() {
                draw(x, j, set.vertical_left)
            }
        }
        if self.borders.contains(Borders::TOP) {
            for i in xs.clone() {
                draw(i, y, set.horizontal_top)
            }
        }
        if self.borders.contains(Borders::RIGHT) {
            for j in ys {
                draw(last_x, j, set.vertical_right)
            }
        }
        if self.borders.contains(Borders::BOTTOM) {
            for i in xs {
                draw(i, last_y, set.horizontal_bottom)
            }
        }
        for (side, i, lower, upper) in [
            (Borders::RIGHT, last_x, set.bottom_right, set.top_right),
            (Borders::LEFT, x, set.bottom_left, set.top_left),
        ] {
            if self.borders.contains(side | Borders::BOTTOM) {
                draw(i, last_y, lower)
            }
            if self.borders.contains(side | Borders::TOP) {
                draw(i, y, upper)
            }
        }
    }
    fn titles(&self, r: Rect, b: &mut Buffer, position: TitlePosition) {
        let (l, right) = self.sides();
        let width = r.width.saturating_sub(l + right);
        let y = if position == TitlePosition::Top {
            r.y
        } else {
            r.bottom() - 1
        };
        for align in [Alignment::Left, Alignment::Center, Alignment::Right] {
            let mut group: Vec<_> = self
                .titles
                .iter()
                .filter(|(p, line)| {
                    p.unwrap_or(self.titles_position) == position
                        && line.alignment.unwrap_or(self.titles_alignment) == align
                })
                .map(|(_, line)| (line, line.width().min(u16::MAX.into()) as u16))
                .collect();
            if group.is_empty() {
                continue;
            }
            let mut x = r.x + l;
            let mut left = width;
            let mut skip = 0;
            let mut clipped = false;
            if align == Alignment::Right {
                group.reverse()
            }
            if align == Alignment::Center {
                let total = group
                    .iter()
                    .fold(0u16, |n, (_, w)| n.saturating_add(*w).saturating_add(1))
                    .saturating_sub(1);
                x += width.saturating_sub(total) / 2;
                skip = total.saturating_sub(width) / 2;
                clipped = total > width;
            }
            for (line, len) in group {
                if left == 0 {
                    break;
                }
                let size = left.min(len).saturating_sub(skip);
                let start = if align == Alignment::Right {
                    x + left - size
                } else {
                    x
                };
                let dest = Rect::new(start, y, size, 1);
                b.set_style(dest, self.titles_style);
                if clipped {
                    let direction = if skip > 0 {
                        Alignment::Right
                    } else {
                        Alignment::Left
                    };
                    line.clone().alignment(direction).render(dest, b);
                } else {
                    line.render(dest, b)
                }
                let advance = size.saturating_add(1);
                skip = skip.saturating_sub(advance);
                left = left.saturating_sub(advance);
                if align != Alignment::Right {
                    x = x.saturating_add(advance)
                }
            }
        }
    }
}
impl Widget for &Block<'_> {
    fn render(self, r: Rect, b: &mut Buffer) {
        let r = r.intersection(b.area);
        if r.is_empty() {
            return;
        }
        b.set_style(r, self.style);
        if !self.borders.is_empty() {
            self.outline(r, b)
        }
        if !self.titles.is_empty() {
            self.titles(r, b, TitlePosition::Top);
            self.titles(r, b, TitlePosition::Bottom);
        }
        if let Some(s) = &self.shadow {
            s.render(r, b)
        }
    }
}
owned_widget!(Block<'_>);
impl Styled for Block<'_> {
    type Item = Self;
    fn style(&self) -> Style {
        self.style
    }
    fn set_style<S: Into<Style>>(self, s: S) -> Self {
        self.style(s)
    }
}
pub trait BlockExt {
    fn inner_if_some(&self, area: Rect) -> Rect;
}
impl BlockExt for Option<Block<'_>> {
    fn inner_if_some(&self, r: Rect) -> Rect {
        self.as_ref().map_or(r, |v| v.inner(r))
    }
}
