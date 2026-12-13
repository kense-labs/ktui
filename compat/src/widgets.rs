//! Widgets render into a positioned grid. Implement on a reference for reusable widgets.
use crate::{
    buffer::{CellDiffOption, CellWidth},
    prelude::{Alignment, Buffer, Line, Rect, Span, Style, Styled, Text},
};
use std::{borrow::Cow, rc::Rc, sync::Arc};
use unicode_truncate::UnicodeTruncateStr;

pub trait Widget {
    fn render(self, area: Rect, buf: &mut Buffer)
    where
        Self: Sized;
}
pub trait StatefulWidget {
    type State: ?Sized;
    fn render(self, area: Rect, buf: &mut Buffer, state: &mut Self::State);
}
impl<T: Widget> Widget for Option<T> {
    fn render(self, r: Rect, b: &mut Buffer) {
        if let Some(w) = self {
            w.render(r, b)
        }
    }
}

#[cfg(feature = "unstable-widget-ref")]
mod by_ref {
    use super::*;
    pub trait WidgetRef {
        fn render_ref(&self, area: Rect, buf: &mut Buffer);
    }
    pub trait StatefulWidgetRef {
        type State: ?Sized;
        fn render_ref(&self, area: Rect, buf: &mut Buffer, state: &mut Self::State);
    }
    impl<W> WidgetRef for &W
    where
        for<'a> &'a W: Widget,
    {
        fn render_ref(&self, r: Rect, b: &mut Buffer) {
            Widget::render(*self, r, b)
        }
    }
    impl<W: WidgetRef> WidgetRef for Option<W> {
        fn render_ref(&self, r: Rect, b: &mut Buffer) {
            if let Some(w) = self {
                w.render_ref(r, b)
            }
        }
    }
    impl WidgetRef for &str {
        fn render_ref(&self, r: Rect, b: &mut Buffer) {
            Widget::render(*self, r, b)
        }
    }
    impl WidgetRef for String {
        fn render_ref(&self, r: Rect, b: &mut Buffer) {
            self.as_str().render(r, b)
        }
    }
    impl<W, S: ?Sized> StatefulWidgetRef for &W
    where
        for<'a> &'a W: StatefulWidget<State = S>,
    {
        type State = S;
        fn render_ref(&self, r: Rect, b: &mut Buffer, s: &mut S) {
            StatefulWidget::render(*self, r, b, s)
        }
    }
    pub trait FrameExt {
        fn render_widget_ref<W: WidgetRef>(&mut self, widget: W, area: Rect);
        fn render_stateful_widget_ref<W: StatefulWidgetRef>(
            &mut self,
            widget: W,
            area: Rect,
            state: &mut W::State,
        );
    }
    impl FrameExt for crate::terminal::Frame<'_> {
        fn render_widget_ref<W: WidgetRef>(&mut self, widget: W, area: Rect) {
            widget.render_ref(area, self.buffer_mut());
        }
        fn render_stateful_widget_ref<W: StatefulWidgetRef>(
            &mut self,
            widget: W,
            area: Rect,
            state: &mut W::State,
        ) {
            widget.render_ref(area, self.buffer_mut(), state);
        }
    }
}
#[cfg(feature = "unstable-widget-ref")]
pub use by_ref::{FrameExt, StatefulWidgetRef, WidgetRef};

macro_rules! borrowed_pointer {
    ($kind:ident) => {
        impl<'a, T: ?Sized> Widget for &'a $kind<T>
        where
            &'a T: Widget,
        {
            fn render(self, r: Rect, b: &mut Buffer) {
                Widget::render(self.as_ref(), r, b)
            }
        }
    };
}
borrowed_pointer!(Box);
borrowed_pointer!(Rc);
borrowed_pointer!(Arc);
impl<T: ToOwned + ?Sized> Widget for Cow<'_, T>
where
    for<'a> &'a T: Widget,
{
    fn render(self, r: Rect, b: &mut Buffer) {
        Widget::render(self.as_ref(), r, b)
    }
}
impl<'a, T: ToOwned + ?Sized> Widget for &'a Cow<'_, T>
where
    &'a T: Widget,
{
    fn render(self, r: Rect, b: &mut Buffer) {
        Widget::render(self.as_ref(), r, b)
    }
}

macro_rules! owned_widget{
    ($($ty:ty),*)=>{$(
        impl Widget for $ty {
            fn render(self,r:Rect,b:&mut Buffer){Widget::render(&self,r,b)}
        }
    )*}
}
owned_widget!(String, Span<'_>, Line<'_>, Text<'_>, Clear, Fill<'_>);
impl Widget for &String {
    fn render(self, r: Rect, b: &mut Buffer) {
        self.as_str().render(r, b)
    }
}
impl Widget for &str {
    fn render(self, r: Rect, b: &mut Buffer) {
        let r = r.intersection(b.area);
        if !r.is_empty() {
            b.set_stringn(r.x, r.y, self, r.width.into(), Style::new());
        }
    }
}
impl Widget for &Span<'_> {
    fn render(self, r: Rect, b: &mut Buffer) {
        let r = r.intersection(b.area);
        if r.is_empty() {
            return;
        }
        let mut x = r.x;
        for (i, g) in self.styled_graphemes(Style::new()).enumerate() {
            let w = g.symbol.cell_width();
            if w > r.right() - x {
                break;
            }
            // Leading zero-width clusters share the first cell with the first
            // visible glyph. Later zero-width clusters attach to the preceding cell.
            let append = i != 0 && (x == r.x || w == 0);
            let target = if w == 0 && x > r.x { x - 1 } else { x };
            let cell = &mut b[(target, r.y)];
            if append {
                cell.append_symbol(g.symbol)
            } else {
                cell.set_symbol(g.symbol);
            }
            cell.set_style(g.style);
            for offset in 1..w {
                b[(x + offset, r.y)].reset()
            }
            x += w;
        }
    }
}
impl Widget for &Line<'_> {
    fn render(self, r: Rect, b: &mut Buffer) {
        render_line(self, r, b, None)
    }
}
impl Widget for &Text<'_> {
    fn render(self, r: Rect, b: &mut Buffer) {
        let clipped = r.intersection(b.area);
        b.set_style(clipped, self.style);
        for (row, line) in clipped.rows().zip(&self.lines) {
            render_line(line, row, b, self.alignment)
        }
    }
}

fn render_line(line: &Line<'_>, r: Rect, b: &mut Buffer, parent: Option<Alignment>) {
    let mut row = r.intersection(b.area);
    if row.is_empty() {
        return;
    }
    let width = line.width();
    if width == 0 {
        return;
    }
    row.height = 1;
    b.set_style(row, line.style);
    let available = usize::from(row.width);
    let delta = width.abs_diff(available);
    let shift = match line.alignment.or(parent).unwrap_or_default() {
        Alignment::Left => 0,
        Alignment::Center => delta / 2,
        Alignment::Right => delta,
    };
    let mut skip = if width > available { shift } else { 0 };
    let mut x = if width > available {
        row.x
    } else {
        row.x + shift as u16
    };
    for span in &line.spans {
        if x >= row.right() {
            break;
        }
        let len = span.width();
        if skip >= len {
            skip -= len;
            continue;
        }
        let visible = len - skip;
        let mut area = Rect::new(x, row.y, row.right() - x, 1);
        if skip == 0 {
            span.render(area, b);
        } else {
            // A wide grapheme bisected by the left edge leaves a gap.
            let (tail, actual) = span.content.unicode_truncate_start(visible);
            let gap = visible.saturating_sub(actual).min(area.width.into()) as u16;
            area.x += gap;
            area.width -= gap;
            Span::styled(tail, span.style).render(area, b);
            skip = 0;
        }
        x += visible.min((row.right() - x).into()) as u16;
    }
}

#[derive(Debug, Default, Clone, Eq, PartialEq, Hash)]
pub struct Clear;
impl Widget for &Clear {
    fn render(self, r: Rect, b: &mut Buffer) {
        let clipped = r.intersection(b.area);
        if clipped.is_empty() {
            return;
        }
        for row in clipped.rows() {
            if row.x > b.area.x {
                let left = &mut b[(row.x - 1, row.y)];
                if left.cell_width() > 1 {
                    left.set_symbol(" ");
                    if matches!(left.diff_option, CellDiffOption::ForcedWidth(_)) {
                        left.set_diff_option(CellDiffOption::None);
                    }
                }
            }
            for p in row.positions() {
                b[p].reset()
            }
        }
    }
}
#[derive(Debug, Default, Clone, Eq, PartialEq, Hash)]
pub struct Fill<'a> {
    symbol: Cow<'a, str>,
    style: Style,
}
impl<'a> Fill<'a> {
    pub fn new<S: Into<Cow<'a, str>>>(s: S) -> Self {
        Self::default().symbol(s)
    }
    #[must_use]
    pub fn symbol<S: Into<Cow<'a, str>>>(mut self, s: S) -> Self {
        self.symbol = s.into();
        assert!(!self.symbol.is_empty(), "Fill symbol must not be empty");
        self
    }
    #[must_use]
    pub fn style<S: Into<Style>>(mut self, s: S) -> Self {
        self.style = s.into();
        self
    }
}
impl Styled for Fill<'_> {
    type Item = Self;
    fn style(&self) -> Style {
        self.style
    }
    fn set_style<S: Into<Style>>(self, s: S) -> Self {
        self.style(s)
    }
}
impl Widget for &Fill<'_> {
    fn render(self, r: Rect, b: &mut Buffer) {
        if self.symbol.is_empty() {
            return;
        }
        for p in r.intersection(b.area).positions() {
            b[p].set_symbol(&self.symbol).set_style(self.style);
        }
    }
}
mod block;
pub use block::{Block, BlockExt, BorderType, Borders, Padding, TitlePosition};
mod shadow;
pub use shadow::{CellEffect, Dimmed, Shadow, dimmed};
macro_rules! styled_widget {
    ($name:ident) => {
        owned_widget!($name<'_>);
        impl<'a> $name<'a> {
            pub fn block(mut self, block: Block<'a>) -> Self {
                self.block = Some(block);
                self
            }
            pub fn style<S: Into<Style>>(mut self, s: S) -> Self {
                self.style = s.into();
                self
            }
        }
        impl Styled for $name<'_> {
            type Item = Self;
            fn style(&self) -> Style {
                self.style
            }
            fn set_style<S: Into<Style>>(self, s: S) -> Self {
                self.style(s)
            }
        }
    };
}
mod indicators;
pub use indicators::{Gauge, LineGauge, RenderDirection, Sparkline, SparklineBar};
mod paragraph;
pub use paragraph::{Paragraph, Wrap};
mod collections;
pub use collections::{
    List, ListDirection, ListHighlightSpacing, ListItem, ListState, SelectionMode, Tabs,
};
mod scrollbar;
pub use scrollbar::{ScrollDirection, Scrollbar, ScrollbarOrientation, ScrollbarState};
mod table;
pub use table::{Cell, Row, Table, TableHighlightSpacing, TableState};
mod barchart;
pub use barchart::{Bar, BarChart, BarGroup};
mod branding;
pub use branding::{MascotEyeColor, RatatuiLogo, RatatuiLogoSize, RatatuiMascot};
pub mod canvas;
mod chart;
pub use chart::{Axis, Chart, Dataset, GraphType, LegendPosition};
