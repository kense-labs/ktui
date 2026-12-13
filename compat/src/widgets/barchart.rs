//! Vertical and horizontal bar charts with grouped bars and styled labels.
use crate::{
    buffer::CellWidth,
    prelude::{Alignment, Buffer, Direction, Line, Rect, Style, Styled, Widget},
    symbols,
    text::graphemes,
    widgets::{Block, BlockExt},
};
use unicode_width::UnicodeWidthStr;

#[derive(Debug, Default, Clone, Eq, PartialEq, Hash)]
pub struct Bar<'a> {
    value: u64,
    label: Option<Line<'a>>,
    style: Style,
    value_style: Style,
    text_value: Option<String>,
}

impl<'a> Bar<'a> {
    pub const fn new(value: u64) -> Self {
        Self {
            value,
            label: None,
            style: Style::new(),
            value_style: Style::new(),
            text_value: None,
        }
    }
    pub fn with_label<T: Into<Line<'a>>>(label: T, value: u64) -> Self {
        Self::new(value).label(label)
    }
    #[must_use]
    pub const fn value(mut self, value: u64) -> Self {
        self.value = value;
        self
    }
    #[must_use]
    pub fn label<T: Into<Line<'a>>>(mut self, label: T) -> Self {
        self.label = Some(label.into());
        self
    }
    #[must_use]
    pub fn style<S: Into<Style>>(mut self, style: S) -> Self {
        self.style = style.into();
        self
    }
    #[must_use]
    pub fn value_style<S: Into<Style>>(mut self, style: S) -> Self {
        self.value_style = style.into();
        self
    }
    #[must_use]
    pub fn text_value<T: Into<String>>(mut self, text_value: T) -> Self {
        self.text_value = Some(text_value.into());
        self
    }

    fn render_value_with_different_styles(
        &self,
        buf: &mut Buffer,
        area: Rect,
        bar_length: usize,
        default_value_style: Style,
        bar_style: Style,
    ) {
        let owned;
        let text = match &self.text_value {
            Some(s) => s.as_str(),
            None => {
                owned = self.value.to_string();
                owned.as_str()
            }
        };
        if text.is_empty() {
            return;
        }
        buf.set_stringn(
            area.x,
            area.y,
            text,
            bar_length,
            default_value_style.patch(self.value_style),
        );
        let mut used = 0usize;
        let mut split = text.len();
        let base = text.as_ptr() as usize;
        for g in graphemes(text).filter(|g| !g.contains(char::is_control)) {
            let w = usize::from(g.cell_width());
            if used.saturating_add(w) > bar_length {
                split = g.as_ptr() as usize - base;
                break;
            }
            used = used.saturating_add(w);
        }
        if split == text.len() {
            return;
        }
        buf.set_stringn(
            area.x.saturating_add(used as u16),
            area.y,
            &text[split..],
            usize::from(area.width).saturating_sub(used),
            bar_style.patch(self.style),
        );
    }

    fn render_value(
        &self,
        buf: &mut Buffer,
        max_width: u16,
        x: u16,
        y: u16,
        default_value_style: Style,
        ticks: u64,
    ) {
        if self.value == 0 {
            return;
        }
        let owned;
        let text = match &self.text_value {
            Some(s) => s.as_str(),
            None => {
                owned = self.value.to_string();
                owned.as_str()
            }
        };
        let width = text.width() as u16;
        if width < max_width || (width == max_width && ticks >= 8) {
            buf.set_string(
                x + (max_width.saturating_sub(width) >> 1),
                y,
                text,
                default_value_style.patch(self.value_style),
            );
        }
    }

    fn render_label(
        &self,
        buf: &mut Buffer,
        max_width: u16,
        x: u16,
        y: u16,
        default_label_style: Style,
    ) {
        let width = self
            .label
            .as_ref()
            .map_or(0, Line::width)
            .min(usize::from(max_width)) as u16;
        let area = Rect {
            x: x + max_width.saturating_sub(width) / 2,
            y,
            width,
            height: 1,
        };
        buf.set_style(area, default_label_style);
        if let Some(label) = &self.label {
            label.render(area, buf);
        }
    }
}

impl Styled for Bar<'_> {
    type Item = Self;
    fn style(&self) -> Style {
        self.style
    }
    fn set_style<S: Into<Style>>(mut self, style: S) -> Self {
        self.style = style.into();
        self
    }
}

#[derive(Debug, Default, Clone, Eq, PartialEq, Hash)]
pub struct BarGroup<'a> {
    label: Option<Line<'a>>,
    bars: Vec<Bar<'a>>,
}

impl<'a> BarGroup<'a> {
    pub fn new<T: Into<Vec<Bar<'a>>>>(bars: T) -> Self {
        Self {
            bars: bars.into(),
            ..Self::default()
        }
    }
    pub fn with_label<T: Into<Line<'a>>, B: Into<Vec<Bar<'a>>>>(label: T, bars: B) -> Self {
        Self {
            label: Some(label.into()),
            bars: bars.into(),
        }
    }
    #[must_use]
    pub fn label<T: Into<Line<'a>>>(mut self, label: T) -> Self {
        self.label = Some(label.into());
        self
    }
    #[must_use]
    pub fn bars(mut self, bars: &[Bar<'a>]) -> Self {
        self.bars = bars.to_vec();
        self
    }
    fn max(&self) -> Option<u64> {
        self.bars.iter().map(|b| b.value).max()
    }
    fn render_label(&self, buf: &mut Buffer, area: Rect, default_label_style: Style) {
        let Some(label) = &self.label else { return };
        let width = label.width().min(usize::from(area.width)) as u16;
        let x = match label.alignment {
            Some(Alignment::Center) => area.x + area.width.saturating_sub(width) / 2,
            Some(Alignment::Right) => area.x + area.width.saturating_sub(width),
            _ => area.x,
        };
        let target = Rect { x, width, ..area };
        buf.set_style(target, default_label_style);
        label.render(target, buf);
    }
}

impl<'a> From<&[(&'a str, u64)]> for BarGroup<'a> {
    fn from(value: &[(&'a str, u64)]) -> Self {
        Self {
            label: None,
            bars: value.iter().map(|&(t, v)| Bar::with_label(t, v)).collect(),
        }
    }
}
impl<'a, const N: usize> From<&[(&'a str, u64); N]> for BarGroup<'a> {
    fn from(value: &[(&'a str, u64); N]) -> Self {
        Self::from(value.as_slice())
    }
}
impl<'a> From<&Vec<(&'a str, u64)>> for BarGroup<'a> {
    fn from(value: &Vec<(&'a str, u64)>) -> Self {
        Self::from(value.as_slice())
    }
}

#[derive(Debug, Clone, Eq, PartialEq, Hash)]
pub struct BarChart<'a> {
    block: Option<Block<'a>>,
    bar_width: u16,
    bar_gap: u16,
    group_gap: u16,
    bar_set: symbols::bar::Set<'a>,
    bar_style: Style,
    value_style: Style,
    label_style: Style,
    style: Style,
    data: Vec<BarGroup<'a>>,
    max: Option<u64>,
    direction: Direction,
}

impl Default for BarChart<'_> {
    fn default() -> Self {
        Self {
            block: None,
            max: None,
            data: Vec::new(),
            bar_style: Style::default(),
            bar_width: 1,
            bar_gap: 1,
            value_style: Style::default(),
            label_style: Style::default(),
            group_gap: 0,
            bar_set: symbols::bar::NINE_LEVELS,
            style: Style::default(),
            direction: Direction::Vertical,
        }
    }
}

styled_widget!(BarChart);

impl<'a> BarChart<'a> {
    pub fn new<T: Into<Vec<Bar<'a>>>>(bars: T) -> Self {
        Self {
            data: Self::non_empty_groups(vec![BarGroup::new(bars.into())]),
            ..Self::default()
        }
    }
    pub fn vertical(bars: impl Into<Vec<Bar<'a>>>) -> Self {
        Self::new(bars)
    }
    pub fn horizontal(bars: impl Into<Vec<Bar<'a>>>) -> Self {
        Self::new(bars).direction(Direction::Horizontal)
    }
    pub fn grouped<T: Into<Vec<BarGroup<'a>>>>(groups: T) -> Self {
        Self {
            data: Self::non_empty_groups(groups.into()),
            ..Self::default()
        }
    }
    fn non_empty_groups(groups: Vec<BarGroup<'a>>) -> Vec<BarGroup<'a>> {
        groups.into_iter().filter(|g| !g.bars.is_empty()).collect()
    }
    #[must_use]
    pub fn data(mut self, data: impl Into<BarGroup<'a>>) -> Self {
        let group = data.into();
        if !group.bars.is_empty() {
            self.data.push(group);
        }
        self
    }
    #[must_use]
    pub const fn max(mut self, max: u64) -> Self {
        self.max = Some(max);
        self
    }
    #[must_use]
    pub fn bar_style<S: Into<Style>>(mut self, style: S) -> Self {
        self.bar_style = style.into();
        self
    }
    #[must_use]
    pub const fn bar_width(mut self, width: u16) -> Self {
        self.bar_width = width;
        self
    }
    #[must_use]
    pub const fn bar_gap(mut self, gap: u16) -> Self {
        self.bar_gap = gap;
        self
    }
    #[must_use]
    pub const fn bar_set(mut self, bar_set: symbols::bar::Set<'a>) -> Self {
        self.bar_set = bar_set;
        self
    }
    #[must_use]
    pub fn value_style<S: Into<Style>>(mut self, style: S) -> Self {
        self.value_style = style.into();
        self
    }
    #[must_use]
    pub fn label_style<S: Into<Style>>(mut self, style: S) -> Self {
        self.label_style = style.into();
        self
    }
    #[must_use]
    pub const fn group_gap(mut self, gap: u16) -> Self {
        self.group_gap = gap;
        self
    }
    #[must_use]
    pub const fn direction(mut self, direction: Direction) -> Self {
        self.direction = direction;
        self
    }

    fn maximum_data_value(&self) -> u64 {
        self.max
            .unwrap_or_else(|| self.data.iter().filter_map(BarGroup::max).max().unwrap_or(0))
            .max(1)
    }

    fn scale_ticks(value: u64, max: u64, max_length: u16) -> u64 {
        let max_ticks = u128::from(max_length) * 8;
        (u128::from(value) * max_ticks / u128::from(max)).min(max_ticks) as u64
    }

    fn group_ticks(&self, available_space: u16, bar_max_length: u16) -> Vec<Vec<u64>> {
        let max = self.maximum_data_value();
        self.data
            .iter()
            .scan(available_space, |space, group| {
                if *space == 0 {
                    return None;
                }
                let n = group.bars.len() as u16;
                let group_width = n * self.bar_width + n.saturating_sub(1) * self.bar_gap;
                let count = if *space > group_width {
                    *space = space.saturating_sub(group_width + self.group_gap + self.bar_gap);
                    Some(n)
                } else {
                    let max_bars = (*space + self.bar_gap) / (self.bar_width + self.bar_gap);
                    if max_bars > 0 {
                        *space = 0;
                        Some(max_bars)
                    } else {
                        None
                    }
                };
                count.map(|k| {
                    group
                        .bars
                        .iter()
                        .take(usize::from(k))
                        .map(|b| Self::scale_ticks(b.value, max, bar_max_length))
                        .collect()
                })
            })
            .collect()
    }

    fn label_info(&self, available_height: u16) -> (bool, bool, u16) {
        if available_height == 0 {
            return (false, false, 0);
        }
        let bar_vis = self
            .data
            .iter()
            .any(|g| g.bars.iter().any(|b| b.label.is_some()));
        if available_height == 1 && bar_vis {
            return (false, true, 1);
        }
        let group_vis = self.data.iter().any(|g| g.label.is_some());
        (group_vis, bar_vis, u16::from(group_vis) + u16::from(bar_vis))
    }

    fn render_horizontal(&self, buf: &mut Buffer, area: Rect) {
        let label_size = (self
            .data
            .iter()
            .flat_map(|g| g.bars.iter().filter_map(|b| b.label.as_ref()))
            .map(Line::width)
            .max()
            .unwrap_or(0) as u16)
            .min(area.width);
        let margin = u16::from(label_size != 0);
        let bars_area = Rect {
            x: area.x + label_size + margin,
            width: area.width.saturating_sub(label_size).saturating_sub(margin),
            ..area
        };
        let group_ticks = self.group_ticks(bars_area.height, bars_area.width);
        let mut bar_y = bars_area.top();
        for (ticks_vec, group) in group_ticks.into_iter().zip(&self.data) {
            for (ticks, bar) in ticks_vec.into_iter().zip(&group.bars) {
                let bar_length = (ticks / 8) as u16;
                let bar_style = self.bar_style.patch(bar.style);
                for dy in 0..self.bar_width {
                    for x in 0..bars_area.width {
                        let sym = if x < bar_length {
                            self.bar_set.full
                        } else {
                            self.bar_set.empty
                        };
                        buf[(bars_area.left() + x, bar_y + dy)]
                            .set_symbol(sym)
                            .set_style(bar_style);
                    }
                }
                let value_area = Rect {
                    y: bar_y + (self.bar_width >> 1),
                    ..bars_area
                };
                if let Some(label) = &bar.label {
                    buf.set_line(area.x, value_area.top(), label, label_size);
                }
                bar.render_value_with_different_styles(
                    buf,
                    value_area,
                    usize::from(bar_length),
                    self.value_style,
                    self.bar_style,
                );
                bar_y += self.bar_gap + self.bar_width;
            }
            let label_y = bar_y - self.bar_gap;
            if self.group_gap > 0 && label_y < bars_area.bottom() {
                group.render_label(
                    buf,
                    Rect {
                        y: label_y,
                        ..bars_area
                    },
                    self.label_style,
                );
                bar_y += self.group_gap;
            }
        }
    }

    fn render_vertical(&self, buf: &mut Buffer, area: Rect) {
        let (group_vis, bar_vis, label_h) = self.label_info(area.height.saturating_sub(1));
        let bars_area = Rect {
            height: area.height.saturating_sub(label_h),
            ..area
        };
        let group_ticks = self.group_ticks(bars_area.width, bars_area.height);
        let mut bar_x = bars_area.left();
        for (ticks_vec, group) in group_ticks.iter().zip(&self.data) {
            for (&ticks, bar) in ticks_vec.iter().zip(&group.bars) {
                let mut rem = ticks;
                let bar_style = self.bar_style.patch(bar.style);
                for j in (0..bars_area.height).rev() {
                    let sym = self.bar_set.at(rem.min(8) as usize);
                    for x in 0..self.bar_width {
                        buf[(bar_x + x, bars_area.top() + j)]
                            .set_symbol(sym)
                            .set_style(bar_style);
                    }
                    rem = rem.saturating_sub(8);
                }
                bar_x += self.bar_gap + self.bar_width;
            }
            bar_x += self.group_gap;
        }
        let mut bar_x = area.left();
        let bar_y = area.bottom() - label_h - 1;
        for (group, ticks_vec) in self.data.iter().zip(&group_ticks) {
            if group.bars.is_empty() {
                continue;
            }
            if group_vis {
                let width = ticks_vec.len() as u16 * (self.bar_width + self.bar_gap) - self.bar_gap;
                group.render_label(
                    buf,
                    Rect {
                        x: bar_x,
                        y: area.bottom() - 1,
                        width,
                        height: 1,
                    },
                    self.label_style,
                );
            }
            for (bar, &ticks) in group.bars.iter().zip(ticks_vec) {
                if bar_vis {
                    bar.render_label(buf, self.bar_width, bar_x, bar_y + 1, self.label_style);
                }
                bar.render_value(buf, self.bar_width, bar_x, bar_y, self.value_style, ticks);
                bar_x += self.bar_gap + self.bar_width;
            }
            bar_x += self.group_gap;
        }
    }
}

impl Widget for &BarChart<'_> {
    fn render(self, area: Rect, buf: &mut Buffer) {
        let area = area.intersection(buf.area);
        if area.is_empty() {
            return;
        }
        buf.set_style(area, self.style);
        self.block.as_ref().render(area, buf);
        let inner = self.block.inner_if_some(area);
        if inner.is_empty() || self.data.is_empty() || self.bar_width == 0 {
            return;
        }
        match self.direction {
            Direction::Horizontal => self.render_horizontal(buf, inner),
            Direction::Vertical => self.render_vertical(buf, inner),
        }
    }
}
