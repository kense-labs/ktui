use super::*;
use crate::style::Modifier;
use std::ops::Range;

#[derive(Debug, Default, Clone, Copy, Eq, PartialEq, Hash, strum::Display, strum::EnumString)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub enum ListDirection {
    #[default]
    TopToBottom,
    BottomToTop,
}
#[derive(Debug, Default, Clone, Eq, PartialEq, Hash, strum::Display, strum::EnumString)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub enum ListHighlightSpacing {
    Always,
    #[default]
    WhenSelected,
    Never,
}
#[derive(Debug, Default, Clone, Copy, Eq, PartialEq, Hash)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub enum SelectionMode {
    #[default]
    Clamp,
    Wrap,
}
#[cfg(feature = "serde")]
impl SelectionMode {
    fn is_clamp(&self) -> bool {
        *self == Self::Clamp
    }
}
#[derive(Debug, Default, Clone, Copy, Eq, PartialEq, Hash)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub struct ListState {
    offset: usize,
    selected: Option<usize>,
    #[cfg_attr(feature = "serde", serde(skip))]
    item_count: Option<usize>,
    #[cfg_attr(
        feature = "serde",
        serde(default, skip_serializing_if = "SelectionMode::is_clamp")
    )]
    selection_mode: SelectionMode,
    #[cfg_attr(
        feature = "serde",
        serde(default, skip_serializing_if = "std::ops::Not::not")
    )]
    following_last: bool,
}
macro_rules! state_field {
    ($field:ident,$with:ident,$change:ident,$t:ty) => {
        pub const fn $field(&self) -> $t {
            self.$field
        }
        pub const fn $with(mut self, value: $t) -> Self {
            self.$field = value;
            self
        }
        pub const fn $change(&mut self) -> &mut $t {
            &mut self.$field
        }
    };
}
impl ListState {
    state_field!(offset, with_offset, offset_mut, usize);
    state_field!(selected, with_selected, selected_mut, Option<usize>);
    state_field!(item_count, with_item_count, item_count_mut, Option<usize>);
    state_field!(
        selection_mode,
        with_selection_mode,
        selection_mode_mut,
        SelectionMode
    );
    pub const fn select(&mut self, v: Option<usize>) {
        self.following_last = false;
        self.selected = v;
        if v.is_none() {
            self.offset = 0
        }
    }
    pub const fn follow_last(&mut self) {
        self.select_last();
        self.following_last = true
    }
    pub const fn with_follow_last(mut self) -> Self {
        self.follow_last();
        self
    }
    pub const fn is_following_last(&self) -> bool {
        self.following_last
    }
    const fn normalize(&mut self) {
        if let Some(n) = self.item_count {
            if n == 0 {
                self.selected = None;
                self.offset = 0
            } else if let Some(i) = self.selected
                && i >= n
            {
                self.selected = Some(n - 1)
            }
        }
    }
    pub const fn select_first(&mut self) {
        self.select(Some(0));
        self.normalize()
    }
    pub const fn select_last(&mut self) {
        let last = match self.item_count {
            Some(n) => n.saturating_sub(1),
            None => usize::MAX,
        };
        self.select(Some(last));
        self.normalize()
    }
    pub fn select_next(&mut self) {
        if self.selected.is_none() {
            self.select_first()
        } else {
            self.scroll_down_by(1)
        }
    }
    pub fn select_previous(&mut self) {
        if self.selected.is_none() {
            self.select_last()
        } else {
            self.scroll_up_by(1)
        }
    }
    pub fn scroll_down_by(&mut self, n: u16) {
        self.move_by(n, true)
    }
    pub fn scroll_up_by(&mut self, n: u16) {
        self.move_by(n, false)
    }
    fn move_by(&mut self, n: u16, down: bool) {
        self.normalize();
        let from = self.selected.unwrap_or_default();
        let step = usize::from(n);
        let index = match (self.selection_mode, self.item_count) {
            (SelectionMode::Wrap, Some(count)) if count != 0 => {
                let m = count as u128;
                let advance = if down {
                    step as u128
                } else {
                    m - step as u128 % m
                };
                ((from as u128 + advance) % m) as usize
            }
            _ if down => from.saturating_add(step),
            _ => from.saturating_sub(step),
        };
        self.select(Some(index));
        self.normalize()
    }
}

#[derive(Debug, Clone, Eq, PartialEq, Hash)]
pub struct ListItem<'a> {
    content: Text<'a>,
    style: Style,
}
impl<'a> ListItem<'a> {
    pub fn new<T: Into<Text<'a>>>(v: T) -> Self {
        Self {
            content: v.into(),
            style: Style::new(),
        }
    }
    pub fn style<S: Into<Style>>(mut self, s: S) -> Self {
        self.style = s.into();
        self
    }
    pub const fn height(&self) -> usize {
        self.content.height()
    }
    pub fn width(&self) -> usize {
        self.content.width()
    }
}
impl<'a, T: Into<Text<'a>>> From<T> for ListItem<'a> {
    fn from(v: T) -> Self {
        Self::new(v)
    }
}
impl Styled for ListItem<'_> {
    type Item = Self;
    fn style(&self) -> Style {
        self.style
    }
    fn set_style<S: Into<Style>>(self, s: S) -> Self {
        self.style(s)
    }
}
#[derive(Debug, Default, Clone, Eq, PartialEq, Hash)]
pub struct List<'a> {
    block: Option<Block<'a>>,
    items: Vec<ListItem<'a>>,
    style: Style,
    direction: ListDirection,
    highlight_style: Style,
    highlight_symbol: Option<Line<'a>>,
    repeat_highlight_symbol: bool,
    highlight_spacing: ListHighlightSpacing,
    scroll_padding: usize,
}
styled_widget!(List);
impl<'a> List<'a> {
    pub fn new<I: IntoIterator>(it: I) -> Self
    where
        I::Item: Into<ListItem<'a>>,
    {
        Self::default().items(it)
    }
    pub fn items<I: IntoIterator>(mut self, it: I) -> Self
    where
        I::Item: Into<ListItem<'a>>,
    {
        self.items = it.into_iter().map(Into::into).collect();
        self
    }
    pub fn highlight_symbol<T: Into<Line<'a>>>(mut self, v: T) -> Self {
        self.highlight_symbol = Some(v.into());
        self
    }
    pub fn highlight_style<S: Into<Style>>(mut self, v: S) -> Self {
        self.highlight_style = v.into();
        self
    }
    pub const fn repeat_highlight_symbol(mut self, v: bool) -> Self {
        self.repeat_highlight_symbol = v;
        self
    }
    pub const fn highlight_spacing(mut self, v: ListHighlightSpacing) -> Self {
        self.highlight_spacing = v;
        self
    }
    pub const fn direction(mut self, v: ListDirection) -> Self {
        self.direction = v;
        self
    }
    pub const fn scroll_padding(mut self, v: usize) -> Self {
        self.scroll_padding = v;
        self
    }
    pub const fn len(&self) -> usize {
        self.items.len()
    }
    pub const fn is_empty(&self) -> bool {
        self.items.is_empty()
    }
}
impl<'a, T: Into<ListItem<'a>>> FromIterator<T> for List<'a> {
    fn from_iter<I: IntoIterator<Item = T>>(it: I) -> Self {
        Self::new(it)
    }
}

// The initial window admits a row when its content fits. The cost of
// advancing past a row includes both margins. Lists have no margins.
pub(super) fn window(
    n: usize,
    offset: usize,
    selected: Option<usize>,
    capacity: usize,
    padding: usize,
    table: bool,
    height: impl Fn(usize) -> (usize, usize),
) -> Range<usize> {
    if n == 0 {
        return 0..0;
    }
    let mut start = offset.min(n - 1);
    let selected = selected.map(|i| i.min(n - 1));
    if table {
        start = start.min(selected.unwrap_or(start))
    }
    let mut end = start;
    let mut used = 0;
    while end < n {
        let (body, full) = height(end);
        if body + used > capacity {
            break;
        }
        used += full;
        end += 1;
    }
    let cost = |i| height(i).1;
    let target = selected
        .map(|i| {
            // Expand outwards. Large padding should not cause scans of unrelated rows.
            let mut total = cost(i);
            let (mut lo, mut hi) = (i, i);
            for _ in 0..padding.min(n - 1) {
                if lo == 0 && hi == n - 1 {
                    break;
                }
                if lo > 0 {
                    total += cost(lo - 1)
                }
                if hi < n - 1 {
                    total += cost(hi + 1)
                }
                if total > capacity {
                    break;
                }
                lo = lo.saturating_sub(1);
                hi = (hi + 1).min(n - 1);
            }
            if hi >= end {
                hi
            } else if lo < start {
                lo
            } else {
                i
            }
        })
        .or_else(|| (!table).then_some(start));
    if let Some(i) = target {
        if i >= end {
            // Jump directly to the maximal suffix ending at the selected item.
            let lower = start;
            end = i + 1;
            start = end;
            used = 0;
            while start > lower && cost(start - 1) <= capacity - used {
                start -= 1;
                used += cost(start)
            }
            // An oversized target retains its offset without drawing the next item.
            if start > i {
                start = i;
                end = i;
            }
        } else if i < start {
            let upper = end;
            start = i;
            end = i;
            used = 0;
            while end < upper && cost(end) <= capacity - used {
                used += cost(end);
                end += 1
            }
        }
    }
    if table && used < capacity && end < n {
        end += 1
    }
    start..end
}
impl Widget for &List<'_> {
    fn render(self, r: Rect, b: &mut Buffer) {
        StatefulWidget::render(self, r, b, &mut ListState::default())
    }
}
impl StatefulWidget for List<'_> {
    type State = ListState;
    fn render(self, r: Rect, b: &mut Buffer, state: &mut Self::State) {
        StatefulWidget::render(&self, r, b, state)
    }
}
impl StatefulWidget for &List<'_> {
    type State = ListState;
    fn render(self, r: Rect, b: &mut Buffer, state: &mut Self::State) {
        state.item_count = Some(self.len());
        if state.following_last {
            state.selected = self.len().checked_sub(1)
        }
        state.normalize();
        let area = r.intersection(b.area);
        if area.is_empty() {
            return;
        }
        b.set_style(area, self.style);
        self.block.as_ref().render(area, b);
        let area = self.block.inner_if_some(area);
        if area.is_empty() || self.is_empty() {
            return;
        }
        let visible = window(
            self.len(),
            state.offset,
            state.selected,
            area.height.into(),
            self.scroll_padding,
            false,
            |i| {
                let h = self.items[i].height();
                (h, h)
            },
        );
        state.offset = visible.start;
        let show = match self.highlight_spacing {
            ListHighlightSpacing::Always => true,
            ListHighlightSpacing::Never => false,
            ListHighlightSpacing::WhenSelected => state.selected.is_some(),
        };
        let marker = self.highlight_symbol.as_ref().filter(|_| show);
        let width = marker.map_or(0, |line| area.width.min(line.width() as u16));
        let blank = Line::raw(" ".repeat(width.into()));
        let mut consumed = 0;
        for i in visible {
            let item = &self.items[i];
            let h = item.height() as u16;
            let y = match self.direction {
                ListDirection::TopToBottom => area.y + consumed,
                ListDirection::BottomToTop => area.bottom() - consumed - h,
            };
            consumed += h;
            let row = Rect::new(area.x, y, area.width, h);
            b.set_style(row, self.style.patch(item.style));
            (&item.content).render(Rect::new(area.x + width, y, area.width - width, h), b);
            let selected = state.selected == Some(i);
            if selected {
                b.set_style(row, self.highlight_style)
            }
            if let Some(prefix) = marker {
                for j in 0..h {
                    let line = if selected && (self.repeat_highlight_symbol || j == 0) {
                        prefix
                    } else {
                        &blank
                    };
                    line.render(Rect::new(area.x, y + j, width, 1), b);
                }
            }
        }
    }
}

#[derive(Debug, Clone, Eq, PartialEq, Hash)]
pub struct Tabs<'a> {
    block: Option<Block<'a>>,
    titles: Vec<Line<'a>>,
    selected: Option<usize>,
    style: Style,
    highlight_style: Style,
    divider: Span<'a>,
    padding_left: Line<'a>,
    padding_right: Line<'a>,
}
styled_widget!(Tabs);
impl Default for Tabs<'_> {
    fn default() -> Self {
        Self {
            block: None,
            titles: vec![],
            selected: None,
            style: Style::new(),
            highlight_style: Style::new().add_modifier(Modifier::REVERSED),
            divider: Span::raw("│"),
            padding_left: Line::raw(" "),
            padding_right: Line::raw(" "),
        }
    }
}
impl<'a> Tabs<'a> {
    pub fn new<I: IntoIterator>(it: I) -> Self
    where
        I::Item: Into<Line<'a>>,
    {
        Self::default().titles(it)
    }
    pub fn titles<I: IntoIterator>(mut self, it: I) -> Self
    where
        I::Item: Into<Line<'a>>,
    {
        self.titles = it.into_iter().map(Into::into).collect();
        self.selected = self
            .titles
            .len()
            .checked_sub(1)
            .map(|last| self.selected.unwrap_or_default().min(last));
        self
    }
    pub fn select<T: Into<Option<usize>>>(mut self, v: T) -> Self {
        self.selected = v.into();
        self
    }
    pub fn highlight_style<S: Into<Style>>(mut self, s: S) -> Self {
        self.highlight_style = s.into();
        self
    }
    pub fn divider<T: Into<Span<'a>>>(mut self, d: T) -> Self {
        self.divider = d.into();
        self
    }
    pub fn padding<L: Into<Line<'a>>, R: Into<Line<'a>>>(self, l: L, r: R) -> Self {
        self.padding_left(l).padding_right(r)
    }
    pub fn padding_left<T: Into<Line<'a>>>(mut self, l: T) -> Self {
        self.padding_left = l.into();
        self
    }
    pub fn padding_right<T: Into<Line<'a>>>(mut self, r: T) -> Self {
        self.padding_right = r.into();
        self
    }
}
impl<'a, T: Into<Line<'a>>> FromIterator<T> for Tabs<'a> {
    fn from_iter<I: IntoIterator<Item = T>>(it: I) -> Self {
        Self::new(it)
    }
}
impl Widget for &Tabs<'_> {
    fn render(self, r: Rect, b: &mut Buffer) {
        let area = r.intersection(b.area);
        if area.is_empty() {
            return;
        }
        b.set_style(area, self.style);
        self.block.as_ref().render(area, b);
        let r = self.block.inner_if_some(area);
        if r.is_empty() {
            return;
        }
        let mut x = r.x;
        for (i, title) in self.titles.iter().enumerate() {
            if i > 0 {
                x = b.set_span(x, r.y, &self.divider, r.right() - x).0
            }
            x = b.set_line(x, r.y, &self.padding_left, r.right() - x).0;
            let start = x;
            x = b.set_line(x, r.y, title, r.right() - x).0;
            if self.selected == Some(i) {
                b.set_style(Rect::new(start, r.y, x - start, 1), self.highlight_style)
            }
            x = b.set_line(x, r.y, &self.padding_right, r.right() - x).0;
            if x == r.right() {
                break;
            }
        }
    }
}
