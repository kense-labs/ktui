use super::*;
use crate::{
    style::Color,
    symbols::{DOT, Marker, bar, block as blocks, braille, line, pixel},
};

#[derive(Debug, Default, Clone, PartialEq)]
pub struct Gauge<'a> {
    block: Option<Block<'a>>,
    ratio: f64,
    label: Option<Span<'a>>,
    use_unicode: bool,
    style: Style,
    gauge_style: Style,
}
#[derive(Debug, Clone, PartialEq)]
pub struct LineGauge<'a> {
    block: Option<Block<'a>>,
    ratio: f64,
    label: Option<Line<'a>>,
    style: Style,
    filled_symbol: &'a str,
    unfilled_symbol: &'a str,
    filled_style: Style,
    unfilled_style: Style,
}
impl Default for LineGauge<'_> {
    fn default() -> Self {
        Self {
            block: None,
            ratio: 0.,
            label: None,
            style: Style::new(),
            filled_symbol: line::HORIZONTAL,
            unfilled_symbol: line::HORIZONTAL,
            filled_style: Style::new(),
            unfilled_style: Style::new(),
        }
    }
}
macro_rules! gauge {
    ($name:ident,$label:ident) => {
        styled_widget!($name);
        impl<'a> $name<'a> {
            pub fn ratio(mut self, v: f64) -> Self {
                assert!(
                    (0.0..=1.0).contains(&v),
                    "Ratio should be between 0 and 1 inclusively."
                );
                self.ratio = v;
                self
            }
            pub fn label<T: Into<$label<'a>>>(mut self, t: T) -> Self {
                self.label = Some(t.into());
                self
            }
        }
        impl Widget for &$name<'_> {
            fn render(self, r: Rect, b: &mut Buffer) {
                let area = r.intersection(b.area);
                if area.is_empty() {
                    return;
                }
                b.set_style(area, self.style);
                self.block.as_ref().render(area, b);
                let inner = self.block.inner_if_some(area);
                if !inner.is_empty() {
                    self.draw(inner, b)
                }
            }
        }
    };
}
gauge!(Gauge, Span);
gauge!(LineGauge, Line);
impl Gauge<'_> {
    pub fn percent(self, v: u16) -> Self {
        assert!(
            v <= 100,
            "Percentage should be between 0 and 100 inclusively."
        );
        self.ratio(f64::from(v) / 100.)
    }
    pub fn gauge_style<S: Into<Style>>(mut self, s: S) -> Self {
        self.gauge_style = s.into();
        self
    }
    pub const fn use_unicode(mut self, v: bool) -> Self {
        self.use_unicode = v;
        self
    }
    fn draw(&self, r: Rect, b: &mut Buffer) {
        let style = self.gauge_style;
        b.set_style(r, style);
        let fallback;
        let label = match &self.label {
            Some(v) => v,
            None => {
                fallback = Span::raw(format!("{}%", (100. * self.ratio).round()));
                &fallback
            }
        };
        let w = r.width.min(label.width() as u16);
        let x = r.x + (r.width - w) / 2;
        let y = r.y + r.height / 2;
        let progress = self.ratio * f64::from(r.width);
        let end = r.x
            + if self.use_unicode {
                progress.floor()
            } else {
                progress.round()
            } as u16;
        let ticks = (progress.fract() * 8.).round() as usize;
        let fg = style.fg.unwrap_or_default();
        let bg = style.bg.unwrap_or_default();
        for j in r.y..r.bottom() {
            for i in r.x..end {
                let cell = &mut b[(i, j)];
                if j == y && (x..x + w).contains(&i) {
                    cell.set_symbol(" ").set_fg(bg).set_bg(fg);
                } else {
                    cell.set_symbol(blocks::FULL).set_fg(fg).set_bg(bg);
                }
            }
            if self.use_unicode && ticks != 0 && end < r.right() {
                b[(end, j)].set_symbol(blocks::NINE_LEVELS.at(ticks));
            }
        }
        b.set_span(x, y, label, w);
    }
}
impl<'a> LineGauge<'a> {
    pub const fn line_set(self, v: line::Set<'a>) -> Self {
        self.filled_symbol(v.horizontal)
            .unfilled_symbol(v.horizontal)
    }
    pub const fn filled_symbol(mut self, s: &'a str) -> Self {
        self.filled_symbol = s;
        self
    }
    pub const fn unfilled_symbol(mut self, s: &'a str) -> Self {
        self.unfilled_symbol = s;
        self
    }
    pub fn filled_style<S: Into<Style>>(mut self, s: S) -> Self {
        self.filled_style = s.into();
        self
    }
    pub fn unfilled_style<S: Into<Style>>(mut self, s: S) -> Self {
        self.unfilled_style = s.into();
        self
    }
    pub fn gauge_style<S: Into<Style>>(self, s: S) -> Self {
        let s = s.into();
        self.filled_style(s.fg(s.fg.unwrap_or_default()).bg(Color::Reset))
            .unfilled_style(s.fg(s.bg.unwrap_or_default()).bg(Color::Reset))
    }
    fn draw(&self, r: Rect, b: &mut Buffer) {
        let fallback;
        let label = match &self.label {
            Some(v) => v,
            None => {
                fallback = Line::raw(format!("{:3.0}%", 100. * self.ratio));
                &fallback
            }
        };
        let start = b.set_line(r.x, r.y, label, r.width).0.saturating_add(1);
        let filled = (f64::from(r.right().saturating_sub(start)) * self.ratio) as u16;
        for x in start..r.right() {
            let (symbol, style) = if x - start < filled {
                (self.filled_symbol, self.filled_style)
            } else {
                (self.unfilled_symbol, self.unfilled_style)
            };
            b[(x, r.y)].set_symbol(symbol).set_style(style);
        }
    }
}
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq, Hash, strum::Display, strum::EnumString)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub enum RenderDirection {
    #[default]
    LeftToRight,
    RightToLeft,
}

#[derive(Debug, Default, Copy, Clone, Eq, PartialEq)]
pub struct SparklineBar {
    value: Option<u64>,
    style: Option<Style>,
}
impl SparklineBar {
    pub fn style<S: Into<Option<Style>>>(mut self, s: S) -> Self {
        self.style = s.into();
        self
    }
}
impl From<Option<u64>> for SparklineBar {
    fn from(value: Option<u64>) -> Self {
        Self { value, style: None }
    }
}
impl From<u64> for SparklineBar {
    fn from(v: u64) -> Self {
        Some(v).into()
    }
}
impl From<&u64> for SparklineBar {
    fn from(v: &u64) -> Self {
        (*v).into()
    }
}
impl From<&Option<u64>> for SparklineBar {
    fn from(v: &Option<u64>) -> Self {
        (*v).into()
    }
}

#[derive(Debug, Clone, Eq, PartialEq)]
struct AbsentValueSymbol(String);
#[derive(Debug, Clone, Eq, PartialEq)]
pub struct Sparkline<'a> {
    block: Option<Block<'a>>,
    style: Style,
    absent_value_style: Style,
    absent_value_symbol: AbsentValueSymbol,
    data: Vec<SparklineBar>,
    max: Option<u64>,
    bar_set: bar::Set<'a>,
    direction: RenderDirection,
    marker: Marker,
}
impl Default for Sparkline<'_> {
    fn default() -> Self {
        Self {
            block: None,
            style: Style::new(),
            absent_value_style: Style::new(),
            absent_value_symbol: AbsentValueSymbol(" ".into()),
            data: vec![],
            max: None,
            bar_set: bar::NINE_LEVELS,
            direction: RenderDirection::LeftToRight,
            marker: Marker::Bar,
        }
    }
}
styled_widget!(Sparkline);
impl<'a> Sparkline<'a> {
    pub fn absent_value_style<S: Into<Style>>(mut self, s: S) -> Self {
        self.absent_value_style = s.into();
        self
    }
    pub fn absent_value_symbol(mut self, s: impl Into<String>) -> Self {
        self.absent_value_symbol = AbsentValueSymbol(s.into());
        self
    }
    pub fn data<T: IntoIterator>(mut self, data: T) -> Self
    where
        T::Item: Into<SparklineBar>,
    {
        self.data = data.into_iter().map(Into::into).collect();
        self
    }
    pub const fn max(mut self, v: u64) -> Self {
        self.max = Some(v);
        self
    }
    pub const fn bar_set(mut self, s: bar::Set<'a>) -> Self {
        self.bar_set = s;
        self
    }
    pub const fn direction(mut self, v: RenderDirection) -> Self {
        self.direction = v;
        self
    }
    pub const fn marker(mut self, v: Marker) -> Self {
        self.marker = v;
        self
    }
    fn draw_ticks(&self, cell: &mut crate::buffer::Cell, n: usize) {
        match self.marker {
            Marker::HalfBlock => {
                cell.set_symbol([" ", "▄", "█"][n]);
            }
            Marker::Block => {
                cell.set_symbol([" ", blocks::FULL][n]);
            }
            Marker::Dot => {
                cell.set_symbol([" ", DOT][n]);
            }
            Marker::Custom(ch) => {
                cell.set_char([' ', ch][n]);
            }
            _ => {
                cell.set_symbol(self.bar_set.at(n));
            }
        }
    }
}
impl Widget for &Sparkline<'_> {
    fn render(self, r: Rect, b: &mut Buffer) {
        let area = r.intersection(b.area);
        if area.is_empty() {
            return;
        }
        self.block.as_ref().render(area, b);
        let r = self.block.inner_if_some(area);
        if r.is_empty() {
            return;
        }
        let maximum = self
            .max
            .unwrap_or_else(|| self.data.iter().filter_map(|v| v.value).max().unwrap_or(1));
        let (levels, table): (usize, Option<&[char]>) = match self.marker {
            Marker::Braille => (4, Some(&braille::BRAILLE)),
            Marker::Quadrant => (2, Some(&pixel::QUADRANTS)),
            Marker::Sextant => (3, Some(&pixel::SEXTANTS)),
            Marker::Octant => (4, Some(&pixel::OCTANTS)),
            Marker::HalfBlock => (2, None),
            Marker::Bar => (8, None),
            _ => (1, None),
        };
        let capacity = levels * usize::from(r.height);
        let scale = |v: SparklineBar| {
            let value = v.value.unwrap_or_default().min(maximum);
            (u128::from(value) * capacity as u128)
                .checked_div(maximum.into())
                .unwrap_or(0) as usize
        };
        let reverse = self.direction == RenderDirection::RightToLeft;
        let stride = if table.is_some() { 2 } else { 1 };
        for (col, chunk) in self.data.chunks(stride).take(r.width.into()).enumerate() {
            let x = if reverse {
                r.right() - 1 - col as u16
            } else {
                r.x + col as u16
            };
            let mut samples = [chunk[0], chunk.get(1).copied().unwrap_or_default()];
            if reverse && stride == 2 {
                samples.swap(0, 1)
            }
            // A shared cell takes the style of its rightmost present sample.
            let Some(item) = samples.iter().rev().find(|s| s.value.is_some()) else {
                let style = self.style.patch(self.absent_value_style);
                for y in r.y..r.bottom() {
                    b[(x, y)]
                        .set_symbol(&self.absent_value_symbol.0)
                        .set_style(style);
                }
                continue;
            };
            let style = self.style.patch(item.style.unwrap_or_default());
            let heights = samples.map(scale);
            for (row, y) in (r.y..r.bottom()).rev().enumerate() {
                let cell = b[(x, y)].set_style(style);
                let ticks = heights.map(|h| h.saturating_sub(row * levels).min(levels));
                if let Some(chars) = table {
                    let mut mask = 0;
                    for (side, n) in ticks.into_iter().enumerate() {
                        for k in levels - n..levels {
                            mask |= 1 << (2 * k + side);
                        }
                    }
                    cell.set_char(chars[mask]);
                } else {
                    self.draw_ticks(cell, ticks[0]);
                }
            }
        }
    }
}
