use super::*;
use crate::layout::{Constraint, Flex, Layout};
use collections::window;

#[derive(Debug, Default, Clone, Eq, PartialEq, Hash, strum::EnumString, strum::Display)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub enum TableHighlightSpacing {
    Always,
    #[default]
    WhenSelected,
    Never,
}

#[derive(Debug, Default, Clone, Copy, Eq, PartialEq, Hash)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub struct TableState {
    offset: usize,
    selected: Option<usize>,
    selected_column: Option<usize>,
}
impl TableState {
    pub const fn new() -> Self {
        Self {
            offset: 0,
            selected: None,
            selected_column: None,
        }
    }
    pub const fn with_offset(mut self, n: usize) -> Self {
        self.offset = n;
        self
    }
    pub fn with_selected<T: Into<Option<usize>>>(mut self, n: T) -> Self {
        self.selected = n.into();
        self
    }
    pub fn with_selected_column<T: Into<Option<usize>>>(mut self, n: T) -> Self {
        self.selected_column = n.into();
        self
    }
    pub fn with_selected_cell<T: Into<Option<(usize, usize)>>>(mut self, n: T) -> Self {
        (self.selected, self.selected_column) = n.into().unzip();
        self
    }
    pub const fn offset(&self) -> usize {
        self.offset
    }
    pub const fn offset_mut(&mut self) -> &mut usize {
        &mut self.offset
    }
    pub const fn selected(&self) -> Option<usize> {
        self.selected
    }
    pub const fn selected_column(&self) -> Option<usize> {
        self.selected_column
    }
    pub const fn selected_cell(&self) -> Option<(usize, usize)> {
        match (self.selected, self.selected_column) {
            (Some(i), Some(j)) => Some((i, j)),
            _ => None,
        }
    }
    pub const fn selected_mut(&mut self) -> &mut Option<usize> {
        &mut self.selected
    }
    pub const fn selected_column_mut(&mut self) -> &mut Option<usize> {
        &mut self.selected_column
    }
    pub const fn select(&mut self, n: Option<usize>) {
        self.selected = n;
        if n.is_none() {
            self.offset = 0
        }
    }
    pub const fn select_column(&mut self, n: Option<usize>) {
        self.selected_column = n
    }
    pub const fn select_cell(&mut self, n: Option<(usize, usize)>) {
        if let Some((i, j)) = n {
            self.select(Some(i));
            self.select_column(Some(j))
        } else {
            *self = Self::new()
        }
    }
    pub fn select_next(&mut self) {
        self.selected = Some(self.selected.map_or(0, |n| n.saturating_add(1)))
    }
    pub fn select_next_column(&mut self) {
        self.selected_column = Some(self.selected_column.map_or(0, |n| n.saturating_add(1)))
    }
    pub fn select_previous(&mut self) {
        self.selected = Some(self.selected.map_or(usize::MAX, |n| n.saturating_sub(1)))
    }
    pub fn select_previous_column(&mut self) {
        self.selected_column = Some(
            self.selected_column
                .map_or(usize::MAX, |n| n.saturating_sub(1)),
        )
    }
    pub const fn select_first(&mut self) {
        self.select(Some(0))
    }
    pub const fn select_first_column(&mut self) {
        self.select_column(Some(0))
    }
    pub const fn select_last(&mut self) {
        self.select(Some(usize::MAX))
    }
    pub const fn select_last_column(&mut self) {
        self.select_column(Some(usize::MAX))
    }
    pub fn scroll_up_by(&mut self, n: u16) {
        self.select(Some(
            self.selected.unwrap_or_default().saturating_sub(n.into()),
        ))
    }
    pub fn scroll_down_by(&mut self, n: u16) {
        self.select(Some(
            self.selected.unwrap_or_default().saturating_add(n.into()),
        ))
    }
    pub fn scroll_left_by(&mut self, n: u16) {
        self.select_column(Some(
            self.selected_column
                .unwrap_or_default()
                .saturating_sub(n.into()),
        ))
    }
    pub fn scroll_right_by(&mut self, n: u16) {
        self.select_column(Some(
            self.selected_column
                .unwrap_or_default()
                .saturating_add(n.into()),
        ))
    }
}

#[derive(Debug, Default, Clone, Eq, PartialEq, Hash)]
pub struct Cell<'a> {
    content: Text<'a>,
    style: Style,
    column_span: u16,
}
impl<'a> Cell<'a> {
    pub fn new<T: Into<Text<'a>>>(t: T) -> Self {
        Self::default().content(t).column_span(1)
    }
    pub fn content<T: Into<Text<'a>>>(mut self, t: T) -> Self {
        self.content = t.into();
        self
    }
    pub const fn column_span(mut self, n: u16) -> Self {
        self.column_span = n;
        self
    }
    pub fn style<S: Into<Style>>(mut self, s: S) -> Self {
        self.style = s.into();
        self
    }
}
impl<'a, T: Into<Text<'a>>> From<T> for Cell<'a> {
    fn from(t: T) -> Self {
        Self::new(t)
    }
}
impl Styled for Cell<'_> {
    type Item = Self;
    fn style(&self) -> Style {
        self.style
    }
    fn set_style<S: Into<Style>>(self, s: S) -> Self {
        self.style(s)
    }
}
#[derive(Debug, Default, Clone, Eq, PartialEq, Hash)]
pub struct Row<'a> {
    cells: Vec<Cell<'a>>,
    height: u16,
    top_margin: u16,
    bottom_margin: u16,
    style: Style,
}
impl<'a> Row<'a> {
    pub fn new<I: IntoIterator>(it: I) -> Self
    where
        I::Item: Into<Cell<'a>>,
    {
        Self::default().height(1).cells(it)
    }
    pub fn cells<I: IntoIterator>(mut self, it: I) -> Self
    where
        I::Item: Into<Cell<'a>>,
    {
        self.cells = it.into_iter().map(Into::into).collect();
        self
    }
    pub const fn height(mut self, n: u16) -> Self {
        self.height = n;
        self
    }
    pub const fn top_margin(mut self, n: u16) -> Self {
        self.top_margin = n;
        self
    }
    pub const fn bottom_margin(mut self, n: u16) -> Self {
        self.bottom_margin = n;
        self
    }
    pub fn style<S: Into<Style>>(mut self, s: S) -> Self {
        self.style = s.into();
        self
    }
    fn full_height(&self) -> u16 {
        self.height
            .saturating_add(self.top_margin)
            .saturating_add(self.bottom_margin)
    }
    fn draw(&self, r: Rect, b: &mut Buffer, cols: &[Rect], spacing: u16) {
        let mut remaining = cols;
        for cell in &self.cells {
            if remaining.is_empty() {
                break;
            }
            if cell.column_span == 0 {
                continue;
            }
            let (group, tail) = remaining.split_at(remaining.len().min(cell.column_span.into()));
            remaining = tail;
            let width = group
                .iter()
                .fold(spacing.saturating_mul((group.len() - 1) as u16), |n, c| {
                    n.saturating_add(c.width)
                });
            let dest = Rect::new(r.x.saturating_add(group[0].x), r.y, width, r.height);
            b.set_style(dest, cell.style);
            (&cell.content).render(dest, b);
        }
    }
}
impl Styled for Row<'_> {
    type Item = Self;
    fn style(&self) -> Style {
        self.style
    }
    fn set_style<S: Into<Style>>(self, s: S) -> Self {
        self.style(s)
    }
}
impl<'a, T: Into<Cell<'a>>> FromIterator<T> for Row<'a> {
    fn from_iter<I: IntoIterator<Item = T>>(it: I) -> Self {
        Self::new(it)
    }
}

#[derive(Debug, Clone, Eq, PartialEq, Hash)]
pub struct Table<'a> {
    rows: Vec<Row<'a>>,
    header: Option<Row<'a>>,
    footer: Option<Row<'a>>,
    widths: Vec<Constraint>,
    column_spacing: u16,
    block: Option<Block<'a>>,
    style: Style,
    row_highlight_style: Style,
    column_highlight_style: Style,
    cell_highlight_style: Style,
    highlight_symbol: Text<'a>,
    highlight_spacing: TableHighlightSpacing,
    flex: Flex,
    scroll_padding: usize,
}
impl Default for Table<'_> {
    fn default() -> Self {
        Self {
            rows: vec![],
            header: None,
            footer: None,
            widths: vec![],
            column_spacing: 1,
            block: None,
            style: Style::new(),
            row_highlight_style: Style::new(),
            column_highlight_style: Style::new(),
            cell_highlight_style: Style::new(),
            highlight_symbol: Text::default(),
            highlight_spacing: TableHighlightSpacing::default(),
            flex: Flex::Start,
            scroll_padding: 0,
        }
    }
}
styled_widget!(Table);
impl<'a> Table<'a> {
    pub fn new<R: IntoIterator, C: IntoIterator>(rows: R, widths: C) -> Self
    where
        R::Item: Into<Row<'a>>,
        C::Item: Into<Constraint>,
    {
        Self::default()
            .widths(widths)
            .rows(rows.into_iter().map(Into::into))
    }
    pub fn rows<I: IntoIterator<Item = Row<'a>>>(mut self, it: I) -> Self {
        self.rows = it.into_iter().collect();
        self
    }
    pub fn header(mut self, r: Row<'a>) -> Self {
        self.header = Some(r);
        self
    }
    pub fn footer(mut self, r: Row<'a>) -> Self {
        self.footer = Some(r);
        self
    }
    pub fn widths<I: IntoIterator>(mut self, it: I) -> Self
    where
        I::Item: Into<Constraint>,
    {
        self.widths = it.into_iter().map(Into::into).collect();
        assert!(
            !self
                .widths
                .iter()
                .any(|w| matches!(w,Constraint::Percentage(p) if *p>100)),
            "Percentages should be between 0 and 100 inclusively."
        );
        self
    }
    pub const fn column_spacing(mut self, n: u16) -> Self {
        self.column_spacing = n;
        self
    }
    pub fn highlight_style<S: Into<Style>>(self, s: S) -> Self {
        self.row_highlight_style(s)
    }
    pub fn row_highlight_style<S: Into<Style>>(mut self, s: S) -> Self {
        self.row_highlight_style = s.into();
        self
    }
    pub fn column_highlight_style<S: Into<Style>>(mut self, s: S) -> Self {
        self.column_highlight_style = s.into();
        self
    }
    pub fn cell_highlight_style<S: Into<Style>>(mut self, s: S) -> Self {
        self.cell_highlight_style = s.into();
        self
    }
    pub fn highlight_symbol<T: Into<Text<'a>>>(mut self, t: T) -> Self {
        self.highlight_symbol = t.into();
        self
    }
    pub const fn highlight_spacing(mut self, v: TableHighlightSpacing) -> Self {
        self.highlight_spacing = v;
        self
    }
    pub const fn flex(mut self, v: Flex) -> Self {
        self.flex = v;
        self
    }
    pub const fn scroll_padding(mut self, n: usize) -> Self {
        self.scroll_padding = n;
        self
    }

    fn sections(&self, r: Rect) -> [Rect; 3] {
        use Constraint::{Length, Min};
        if self.header.is_none() && self.footer.is_none() {
            return [Rect::default(), r, Rect::default()];
        }
        let size = |row: &Option<Row<'_>>| {
            row.as_ref()
                .map_or([0; 3], |s| [s.top_margin, s.height, s.bottom_margin])
        };
        let [a, b, c] = size(&self.header);
        let [d, e, f] = size(&self.footer);
        // Mirror ktui::table_sections. Unpadded bands can be partitioned
        // directly, reserving space for the footer before the header.
        if a | c | d | f == 0 {
            let foot = e.min(r.height);
            let space = r.height - foot;
            let head = b.min(space);
            return [
                Rect { height: head, ..r },
                Rect {
                    y: r.y + head,
                    height: space - head,
                    ..r
                },
                Rect {
                    y: r.y + space,
                    height: foot,
                    ..r
                },
            ];
        }
        let parts = Layout::vertical([
            Length(a),
            Length(b),
            Length(c),
            Min(0),
            Length(d),
            Length(e),
            Length(f),
        ])
        .split(r);
        [parts[1], parts[3], parts[5]]
    }
    fn columns(&self, width: u16, prefix: u16, count: usize) -> Rc<[Rect]> {
        let widths = if self.widths.is_empty() {
            vec![Constraint::Length((usize::from(width) / count.max(1)) as u16); count]
        } else {
            self.widths.clone()
        };
        if widths.is_empty() {
            return Rc::from([]);
        }
        let area = Rect::new(prefix, 0, width - prefix, 1);
        Layout::horizontal(widths)
            .spacing(self.column_spacing)
            .flex(self.flex)
            .split(area)
    }
    fn body(&self, area: Rect, b: &mut Buffer, state: &mut TableState, prefix: u16, cols: &[Rect]) {
        if self.rows.is_empty() {
            return;
        }
        let visible = window(
            self.rows.len(),
            state.offset,
            state.selected,
            area.height.into(),
            self.scroll_padding,
            true,
            |i| {
                let row = &self.rows[i];
                (row.height.into(), row.full_height().into())
            },
        );
        state.offset = visible.start;
        let mut cursor = area.y;
        let mut selected = None;
        for i in visible {
            let row = &self.rows[i];
            let y = cursor.saturating_add(row.top_margin);
            let r = Rect {
                y,
                height: row.height.min(area.bottom().saturating_sub(y)),
                ..area
            };
            cursor = cursor.saturating_add(row.full_height());
            b.set_style(r, row.style);
            if state.selected == Some(i) {
                selected = Some(r);
                if prefix > 0 {
                    (&self.highlight_symbol).render(Rect { width: prefix, ..r }, b)
                }
            }
            row.draw(r, b, cols, self.column_spacing);
        }
        if let Some(r) = selected {
            b.set_style(r, self.row_highlight_style)
        }
        if let Some(col) = state.selected_column.and_then(|j| cols.get(j)) {
            let c = Rect {
                x: area.x + col.x,
                width: col.width,
                ..area
            };
            b.set_style(c, self.column_highlight_style);
            if let Some(r) = selected {
                b.set_style(c.intersection(r), self.cell_highlight_style)
            }
        }
    }
}
impl<'a, T: Into<Row<'a>>> FromIterator<T> for Table<'a> {
    fn from_iter<I: IntoIterator<Item = T>>(it: I) -> Self {
        Self::default().rows(it.into_iter().map(Into::into))
    }
}
impl Widget for &Table<'_> {
    fn render(self, r: Rect, b: &mut Buffer) {
        StatefulWidget::render(self, r, b, &mut TableState::new())
    }
}
impl StatefulWidget for Table<'_> {
    type State = TableState;
    fn render(self, r: Rect, b: &mut Buffer, s: &mut Self::State) {
        StatefulWidget::render(&self, r, b, s)
    }
}
impl StatefulWidget for &Table<'_> {
    type State = TableState;
    fn render(self, r: Rect, b: &mut Buffer, s: &mut TableState) {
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
        let count = self
            .rows
            .iter()
            .chain(&self.header)
            .chain(&self.footer)
            .map(|row| row.cells.len())
            .max()
            .unwrap_or(0);
        if self.rows.is_empty() {
            s.select(None)
        } else if let Some(i) = s.selected {
            s.select(Some(i.min(self.rows.len() - 1)))
        }
        s.selected_column = s
            .selected_column
            .and_then(|i| count.checked_sub(1).map(|last| last.min(i)));
        let show = match self.highlight_spacing {
            TableHighlightSpacing::Always => true,
            TableHighlightSpacing::Never => false,
            TableHighlightSpacing::WhenSelected => s.selected.is_some(),
        };
        let prefix = if show {
            r.width.min(self.highlight_symbol.width() as u16)
        } else {
            0
        };
        let cols = self.columns(r.width, prefix, count);
        let [head, body, foot] = self.sections(r);
        let fixed = |row: &Option<Row<'_>>, area: Rect, b: &mut Buffer| {
            if let Some(row) = row {
                b.set_style(area, row.style);
                row.draw(area, b, &cols, self.column_spacing)
            }
        };
        fixed(&self.header, head, b);
        self.body(body, b, s, prefix, &cols);
        fixed(&self.footer, foot, b);
    }
}
