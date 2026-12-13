//! Backend traits and in-memory `TestBackend`.
use crate::{
    buffer::{Buffer, Cell, CellWidth},
    layout::{Position, Rect, Size},
    text::Line,
};
use std::{
    convert::Infallible,
    fmt::{self, Write},
    iter,
    ops::Range,
};

#[derive(Debug, strum::Display, strum::EnumString, Clone, Copy, Eq, PartialEq, Hash)]
pub enum ClearType {
    All,
    AfterCursor,
    BeforeCursor,
    CurrentLine,
    UntilNewLine,
}

#[derive(Debug, Clone, Copy, Eq, PartialEq, Hash)]
pub struct WindowSize {
    pub columns_rows: Size,
    pub pixels: Size,
}

pub trait Backend {
    type Error: std::error::Error;

    fn draw<'a, I>(&mut self, content: I) -> Result<(), Self::Error>
    where
        I: Iterator<Item = (u16, u16, &'a Cell)>;

    fn append_lines(&mut self, _n: u16) -> Result<(), Self::Error> {
        Ok(())
    }

    fn hide_cursor(&mut self) -> Result<(), Self::Error>;
    fn show_cursor(&mut self) -> Result<(), Self::Error>;
    fn get_cursor_position(&mut self) -> Result<Position, Self::Error>;
    fn set_cursor_position<P: Into<Position>>(&mut self, position: P) -> Result<(), Self::Error>;

    fn save_cursor_position(&mut self) -> Result<bool, Self::Error> {
        Ok(false)
    }
    fn restore_cursor_position(&mut self) -> Result<(), Self::Error> {
        Ok(())
    }

    #[deprecated(since = "0.28.0", note = "use `get_cursor_position()` instead")]
    fn get_cursor(&mut self) -> Result<(u16, u16), Self::Error> {
        let Position { x, y } = self.get_cursor_position()?;
        Ok((x, y))
    }
    #[deprecated(since = "0.28.0", note = "use `set_cursor_position((x, y))` instead")]
    fn set_cursor(&mut self, x: u16, y: u16) -> Result<(), Self::Error> {
        self.set_cursor_position(Position { x, y })
    }

    fn clear(&mut self) -> Result<(), Self::Error>;
    fn clear_region(&mut self, clear_type: ClearType) -> Result<(), Self::Error>;
    fn size(&self) -> Result<Size, Self::Error>;
    fn window_size(&mut self) -> Result<WindowSize, Self::Error>;
    fn flush(&mut self) -> Result<(), Self::Error>;
}

pub trait ScrollByRegion: Backend {
    fn scroll_region_up(
        &mut self,
        region: Range<u16>,
        line_count: u16,
    ) -> Result<(), Self::Error>;
    fn scroll_region_down(
        &mut self,
        region: Range<u16>,
        line_count: u16,
    ) -> Result<(), Self::Error>;
}

#[derive(Debug, Clone, Eq, PartialEq, Hash)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub struct TestBackend {
    buffer: Buffer,
    scrollback: Buffer,
    cursor: bool,
    pos: (u16, u16),
    saved_pos: Option<(u16, u16)>,
    cursor_position_queries: usize,
    show_cursor_calls: usize,
    hide_cursor_calls: usize,
}

fn buffer_view(buffer: &Buffer) -> String {
    let mut view = String::with_capacity(buffer.content.len() + usize::from(buffer.area.height) * 3);
    if buffer.area.width == 0 {
        return view;
    }
    for cells in buffer.content.chunks(usize::from(buffer.area.width)) {
        let mut overwritten = Vec::new();
        let mut skip: u16 = 0;
        view.push('"');
        for (x, c) in cells.iter().enumerate() {
            let sym = c.symbol();
            if skip == 0 {
                view.push_str(sym);
            } else {
                overwritten.push((x, sym));
            }
            skip = skip.max(c.cell_width()).saturating_sub(1);
        }
        view.push('"');
        if !overwritten.is_empty() {
            let _ = write!(&mut view, " Hidden by multi-width symbols: {overwritten:?}");
        }
        view.push('\n');
    }
    view
}

impl TestBackend {
    pub fn new(width: u16, height: u16) -> Self {
        Self {
            buffer: Buffer::empty(Rect::new(0, 0, width, height)),
            scrollback: Buffer::empty(Rect::new(0, 0, width, 0)),
            cursor: false,
            pos: (0, 0),
            saved_pos: None,
            cursor_position_queries: 0,
            show_cursor_calls: 0,
            hide_cursor_calls: 0,
        }
    }

    #[must_use]
    pub fn with_lines<'line, Lines>(lines: Lines) -> Self
    where
        Lines: IntoIterator,
        Lines::Item: Into<Line<'line>>,
    {
        let buffer = Buffer::with_lines(lines);
        let scrollback = Buffer::empty(Rect {
            width: buffer.area.width,
            ..Rect::ZERO
        });
        Self {
            buffer,
            scrollback,
            cursor: false,
            pos: (0, 0),
            saved_pos: None,
            cursor_position_queries: 0,
            show_cursor_calls: 0,
            hide_cursor_calls: 0,
        }
    }

    pub const fn buffer(&self) -> &Buffer {
        &self.buffer
    }
    pub const fn cursor_visible(&self) -> bool {
        self.cursor
    }
    pub const fn cursor_position(&self) -> Position {
        Position {
            x: self.pos.0,
            y: self.pos.1,
        }
    }
    pub const fn cursor_position_query_count(&self) -> usize {
        self.cursor_position_queries
    }
    pub const fn show_cursor_count(&self) -> usize {
        self.show_cursor_calls
    }
    pub const fn hide_cursor_count(&self) -> usize {
        self.hide_cursor_calls
    }
    pub const fn scrollback(&self) -> &Buffer {
        &self.scrollback
    }

    pub fn resize(&mut self, width: u16, height: u16) {
        self.buffer.resize(Rect::new(0, 0, width, height));
        let sh = self.scrollback.area.height;
        self.scrollback.resize(Rect::new(0, 0, width, sh));
    }

    #[track_caller]
    pub fn assert_buffer(&self, expected: &Buffer) {
        assert_eq!(&self.buffer, expected);
    }
    #[track_caller]
    pub fn assert_scrollback(&self, expected: &Buffer) {
        assert_eq!(&self.scrollback, expected);
    }
    #[track_caller]
    pub fn assert_scrollback_empty(&self) {
        let expected = Buffer {
            area: Rect {
                width: self.scrollback.area.width,
                ..Rect::ZERO
            },
            content: Vec::new(),
        };
        self.assert_scrollback(&expected);
    }
    #[track_caller]
    pub fn assert_buffer_lines<'line, Lines>(&self, expected: Lines)
    where
        Lines: IntoIterator,
        Lines::Item: Into<Line<'line>>,
    {
        self.assert_buffer(&Buffer::with_lines(expected));
    }
    #[track_caller]
    pub fn assert_scrollback_lines<'line, Lines>(&self, expected: Lines)
    where
        Lines: IntoIterator,
        Lines::Item: Into<Line<'line>>,
    {
        self.assert_scrollback(&Buffer::with_lines(expected));
    }
    #[track_caller]
    pub fn assert_cursor_position<P: Into<Position>>(&mut self, position: P) {
        let actual = self.get_cursor_position().unwrap();
        assert_eq!(actual, position.into());
    }
}

impl fmt::Display for TestBackend {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&buffer_view(&self.buffer))
    }
}

fn append_to_scrollback(scrollback: &mut Buffer, cells: impl IntoIterator<Item = Cell>) {
    scrollback.content.extend(cells);
    let width = usize::from(scrollback.area.width);
    if width == 0 {
        return;
    }
    let new_height = (scrollback.content.len() / width).min(usize::from(u16::MAX));
    let keep_from = scrollback
        .content
        .len()
        .saturating_sub(width * usize::from(u16::MAX));
    scrollback.content.drain(0..keep_from);
    scrollback.area.height = new_height as u16;
}

impl Backend for TestBackend {
    type Error = Infallible;

    fn draw<'a, I>(&mut self, content: I) -> Result<(), Infallible>
    where
        I: Iterator<Item = (u16, u16, &'a Cell)>,
    {
        for (x, y, c) in content {
            self.buffer[(x, y)] = c.clone();
        }
        Ok(())
    }
    fn hide_cursor(&mut self) -> Result<(), Infallible> {
        self.cursor = false;
        self.hide_cursor_calls += 1;
        Ok(())
    }
    fn show_cursor(&mut self) -> Result<(), Infallible> {
        self.cursor = true;
        self.show_cursor_calls += 1;
        Ok(())
    }
    fn get_cursor_position(&mut self) -> Result<Position, Infallible> {
        self.cursor_position_queries += 1;
        Ok(self.pos.into())
    }
    fn set_cursor_position<P: Into<Position>>(&mut self, position: P) -> Result<(), Infallible> {
        self.pos = position.into().into();
        Ok(())
    }
    fn save_cursor_position(&mut self) -> Result<bool, Infallible> {
        self.saved_pos = Some(self.pos);
        Ok(true)
    }
    fn restore_cursor_position(&mut self) -> Result<(), Infallible> {
        if let Some(pos) = self.saved_pos {
            self.pos = pos;
        }
        Ok(())
    }
    fn clear(&mut self) -> Result<(), Infallible> {
        self.buffer.reset();
        Ok(())
    }
    fn clear_region(&mut self, clear_type: ClearType) -> Result<(), Infallible> {
        let region = match clear_type {
            ClearType::All => return self.clear(),
            ClearType::AfterCursor => {
                let i = self.buffer.index_of(self.pos.0, self.pos.1);
                &mut self.buffer.content[i..]
            }
            ClearType::BeforeCursor => {
                let i = self.buffer.index_of(self.pos.0, self.pos.1);
                &mut self.buffer.content[..=i]
            }
            ClearType::CurrentLine => {
                let start = self.buffer.index_of(0, self.pos.1);
                let end = self.buffer.index_of(self.buffer.area.width - 1, self.pos.1);
                &mut self.buffer.content[start..=end]
            }
            ClearType::UntilNewLine => {
                let start = self.buffer.index_of(self.pos.0, self.pos.1);
                let end = self.buffer.index_of(self.buffer.area.width - 1, self.pos.1);
                &mut self.buffer.content[start..=end]
            }
        };
        for cell in region {
            cell.reset();
        }
        Ok(())
    }
    fn append_lines(&mut self, line_count: u16) -> Result<(), Infallible> {
        let Position { x: cur_x, y: cur_y } = self.get_cursor_position()?;
        let Rect { width, height, .. } = self.buffer.area;
        let new_x = cur_x.saturating_add(1).min(width.saturating_sub(1));
        let max_y = height.saturating_sub(1);
        let after = max_y.saturating_sub(cur_y);
        if line_count > after {
            let scroll_by = usize::from(line_count - after);
            let w = usize::from(width);
            let from_buf = self.buffer.content.len().min(w * scroll_by);
            append_to_scrollback(
                &mut self.scrollback,
                self.buffer
                    .content
                    .splice(0..from_buf, iter::repeat_with(Default::default).take(from_buf)),
            );
            self.buffer.content.rotate_left(from_buf);
            append_to_scrollback(
                &mut self.scrollback,
                iter::repeat_with(Default::default).take(w * scroll_by - from_buf),
            );
        }
        let new_y = cur_y.saturating_add(line_count).min(max_y);
        self.set_cursor_position(Position::new(new_x, new_y))
    }
    fn size(&self) -> Result<Size, Infallible> {
        Ok(self.buffer.area.as_size())
    }
    fn window_size(&mut self) -> Result<WindowSize, Infallible> {
        Ok(WindowSize {
            columns_rows: self.buffer.area.as_size(),
            pixels: Size::new(640, 480),
        })
    }
    fn flush(&mut self) -> Result<(), Infallible> {
        Ok(())
    }
}

impl ScrollByRegion for TestBackend {
    fn scroll_region_up(&mut self, region: Range<u16>, scroll_by: u16) -> Result<(), Infallible> {
        let w = usize::from(self.buffer.area.width);
        let start = w * usize::from(region.start.min(self.buffer.area.height));
        let end = w * usize::from(region.end.min(self.buffer.area.height));
        let len = end - start;
        let delta = w * usize::from(scroll_by);
        if start > 0 {
            if delta >= len {
                self.buffer.content[start..end].fill_with(Default::default);
            } else {
                self.buffer.content[start..end].rotate_left(delta);
                self.buffer.content[end - delta..end].fill_with(Default::default);
            }
            return Ok(());
        }
        let take = len.min(delta);
        append_to_scrollback(
            &mut self.scrollback,
            self.buffer
                .content
                .splice(0..take, iter::repeat_with(Default::default).take(take)),
        );
        if delta < len {
            self.buffer.content[start..end].rotate_left(take);
        } else {
            append_to_scrollback(
                &mut self.scrollback,
                iter::repeat_with(Default::default).take(delta - len),
            );
        }
        Ok(())
    }

    fn scroll_region_down(&mut self, region: Range<u16>, scroll_by: u16) -> Result<(), Infallible> {
        let w = usize::from(self.buffer.area.width);
        let start = w * usize::from(region.start.min(self.buffer.area.height));
        let end = w * usize::from(region.end.min(self.buffer.area.height));
        let len = end - start;
        let delta = w * usize::from(scroll_by);
        if delta >= len {
            self.buffer.content[start..end].fill_with(Default::default);
        } else {
            self.buffer.content[start..end].rotate_right(delta);
            self.buffer.content[start..start + delta].fill_with(Default::default);
        }
        Ok(())
    }
}
