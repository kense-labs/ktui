use super::*;
use crate::symbols::scrollbar::{DOUBLE_HORIZONTAL, DOUBLE_VERTICAL, Set};

#[derive(Debug, Default, Clone, Eq, PartialEq, Hash, strum::Display, strum::EnumString)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub enum ScrollbarOrientation {
    #[default]
    VerticalRight,
    VerticalLeft,
    HorizontalBottom,
    HorizontalTop,
}
impl ScrollbarOrientation {
    pub const fn is_vertical(&self) -> bool {
        matches!(self, Self::VerticalRight | Self::VerticalLeft)
    }
    pub const fn is_horizontal(&self) -> bool {
        !self.is_vertical()
    }
    const fn symbols(&self) -> Set<'static> {
        if self.is_vertical() {
            DOUBLE_VERTICAL
        } else {
            DOUBLE_HORIZONTAL
        }
    }
}
#[derive(Debug, Default, Clone, Copy, Eq, PartialEq, Hash, strum::Display, strum::EnumString)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub enum ScrollDirection {
    #[default]
    Forward,
    Backward,
}

#[derive(Debug, Default, Clone, Copy, Eq, PartialEq, Hash)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub struct ScrollbarState {
    content_length: usize,
    position: usize,
    viewport_content_length: usize,
}
impl ScrollbarState {
    pub const fn new(content_length: usize) -> Self {
        Self {
            content_length,
            position: 0,
            viewport_content_length: 0,
        }
    }
    pub const fn position(mut self, v: usize) -> Self {
        self.position = v;
        self
    }
    pub const fn content_length(mut self, v: usize) -> Self {
        self.content_length = v;
        self
    }
    pub const fn viewport_content_length(mut self, v: usize) -> Self {
        self.viewport_content_length = v;
        self
    }
    pub const fn get_position(&self) -> usize {
        self.position
    }
    pub const fn get_content_length(&self) -> usize {
        self.content_length
    }
    pub const fn get_viewport_content_length(&self) -> usize {
        self.viewport_content_length
    }
    const fn limit(&self) -> usize {
        self.content_length
            .saturating_sub(match self.viewport_content_length {
                0 => 1,
                n => n,
            })
    }
    pub const fn is_at_start(&self) -> bool {
        self.position == 0
    }
    pub const fn is_at_end(&self) -> bool {
        self.position >= self.limit()
    }
    pub const fn first(&mut self) {
        self.position = 0
    }
    pub const fn last(&mut self) {
        self.position = self.limit()
    }
    pub const fn prev(&mut self) {
        self.position = self.position.saturating_sub(1)
    }
    pub fn next(&mut self) {
        self.position = self.position.saturating_add(1).min(self.limit())
    }
    pub fn scroll(&mut self, direction: ScrollDirection) {
        match direction {
            ScrollDirection::Forward => self.next(),
            ScrollDirection::Backward => self.prev(),
        }
    }
    fn thumb(&self, axis: usize, track: usize) -> std::ops::Range<usize> {
        let view = match self.viewport_content_length {
            0 => axis,
            v => v,
        };
        let last = self.content_length - 1;
        let extent = last as u128 + view as u128;
        // Widen before multiplication so even a usize::MAX document is safe.
        let scaled = |v: usize, n: usize, d: u128| ((v as u128 * n as u128 + d / 2) / d) as usize;
        let size = scaled(view, track, extent).clamp(1, track);
        let room = track - size;
        let limit = self.content_length.saturating_sub(view);
        let start = if limit == 0 {
            scaled(self.position.min(last), track, extent).min(room)
        } else {
            scaled(self.position.min(limit), room, limit as u128)
        };
        start..start + size
    }
}
#[derive(Debug, Clone, Eq, PartialEq, Hash)]
pub struct Scrollbar<'a> {
    orientation: ScrollbarOrientation,
    thumb_style: Style,
    thumb_symbol: &'a str,
    track_style: Style,
    track_symbol: Option<&'a str>,
    begin_symbol: Option<&'a str>,
    begin_style: Style,
    end_symbol: Option<&'a str>,
    end_style: Style,
}
impl Default for Scrollbar<'_> {
    fn default() -> Self {
        Self::new(ScrollbarOrientation::default())
    }
}
impl<'a> Scrollbar<'a> {
    pub const fn new(orientation: ScrollbarOrientation) -> Self {
        let set = orientation.symbols();
        Self {
            orientation,
            thumb_symbol: set.thumb,
            track_symbol: Some(set.track),
            begin_symbol: Some(set.begin),
            end_symbol: Some(set.end),
            thumb_style: Style::new(),
            track_style: Style::new(),
            begin_style: Style::new(),
            end_style: Style::new(),
        }
    }
    pub const fn orientation(self, v: ScrollbarOrientation) -> Self {
        let set = v.symbols();
        self.orientation_and_symbol(v, set)
    }
    pub const fn orientation_and_symbol(mut self, v: ScrollbarOrientation, s: Set<'a>) -> Self {
        self.orientation = v;
        self.symbols(s)
    }
    pub const fn symbols(mut self, s: Set<'a>) -> Self {
        self.thumb_symbol = s.thumb;
        if self.track_symbol.is_some() {
            self.track_symbol = Some(s.track)
        }
        if self.begin_symbol.is_some() {
            self.begin_symbol = Some(s.begin)
        }
        if self.end_symbol.is_some() {
            self.end_symbol = Some(s.end)
        }
        self
    }
    pub const fn thumb_symbol(mut self, s: &'a str) -> Self {
        self.thumb_symbol = s;
        self
    }
    pub const fn track_symbol(mut self, s: Option<&'a str>) -> Self {
        self.track_symbol = s;
        self
    }
    pub const fn begin_symbol(mut self, s: Option<&'a str>) -> Self {
        self.begin_symbol = s;
        self
    }
    pub const fn end_symbol(mut self, s: Option<&'a str>) -> Self {
        self.end_symbol = s;
        self
    }
    pub fn thumb_style<S: Into<Style>>(mut self, s: S) -> Self {
        self.thumb_style = s.into();
        self
    }
    pub fn track_style<S: Into<Style>>(mut self, s: S) -> Self {
        self.track_style = s.into();
        self
    }
    pub fn begin_style<S: Into<Style>>(mut self, s: S) -> Self {
        self.begin_style = s.into();
        self
    }
    pub fn end_style<S: Into<Style>>(mut self, s: S) -> Self {
        self.end_style = s.into();
        self
    }
    pub fn style<S: Into<Style>>(self, s: S) -> Self {
        let style = s.into();
        self.thumb_style(style)
            .track_style(style)
            .begin_style(style)
            .end_style(style)
    }
}
impl StatefulWidget for Scrollbar<'_> {
    type State = ScrollbarState;
    fn render(self, r: Rect, b: &mut Buffer, state: &mut Self::State) {
        use ScrollbarOrientation::*;
        let r = r.intersection(b.area);
        if r.is_empty() || state.content_length == 0 {
            return;
        }
        let axis = if self.orientation.is_vertical() {
            r.height
        } else {
            r.width
        };
        let track = axis
            .saturating_sub(self.begin_symbol.map_or(0, CellWidth::cell_width))
            .saturating_sub(self.end_symbol.map_or(0, CellWidth::cell_width));
        if track == 0 {
            return;
        }
        let thumb = state.thumb(axis.into(), track.into());
        let begin = self.begin_symbol.map(|s| (Some(s), self.begin_style));
        let end = self.end_symbol.map(|s| (Some(s), self.end_style));
        let middle = (0..usize::from(track)).map(|i| {
            if thumb.contains(&i) {
                (Some(self.thumb_symbol), self.thumb_style)
            } else {
                (self.track_symbol, self.track_style)
            }
        });
        for (i, (symbol, style)) in begin
            .into_iter()
            .chain(middle)
            .chain(end)
            .take(axis.into())
            .enumerate()
        {
            let Some(s) = symbol else { continue };
            let d = i as u16;
            let (x, y) = match self.orientation {
                VerticalRight => (r.right() - 1, r.y + d),
                VerticalLeft => (r.x, r.y + d),
                HorizontalTop => (r.x + d, r.y),
                HorizontalBottom => (r.x + d, r.bottom() - 1),
            };
            b.set_string(x, y, s, style);
        }
    }
}
