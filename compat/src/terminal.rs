//! Double-buffered terminal lifecycle, viewports, frames, and inline insertion.
use crate::{
    backend::{Backend, ClearType, ScrollByRegion},
    buffer::{Buffer, Cell, CellWidth},
    layout::{Position, Rect, Size},
    widgets::{StatefulWidget, Widget},
};
use std::{cmp::Ordering, fmt};

#[derive(Debug, Default, Clone, Eq, PartialEq, Hash)]
pub enum Viewport {
    #[default]
    Fullscreen,
    Inline(u16),
    Fixed(Rect),
}

impl fmt::Display for Viewport {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Fullscreen => f.write_str("Fullscreen"),
            Self::Inline(h) => write!(f, "Inline({h})"),
            Self::Fixed(area) => write!(f, "Fixed({area})"),
        }
    }
}

#[derive(Debug, Default, Clone, Eq, PartialEq, Hash)]
pub struct TerminalOptions {
    pub viewport: Viewport,
}

#[derive(Debug, Hash)]
pub struct Frame<'a> {
    cursor_position: Option<Position>,
    viewport_area: Rect,
    buffer: &'a mut Buffer,
    count: usize,
}

#[derive(Debug, Clone, Eq, PartialEq, Hash)]
pub struct CompletedFrame<'a> {
    pub buffer: &'a Buffer,
    pub area: Rect,
    pub count: usize,
}

impl Frame<'_> {
    pub const fn area(&self) -> Rect {
        self.viewport_area
    }
    #[deprecated(since = "0.28.0", note = "use `area()` instead")]
    pub const fn size(&self) -> Rect {
        self.viewport_area
    }
    pub fn render_widget<W: Widget>(&mut self, widget: W, area: Rect) {
        widget.render(area, self.buffer);
    }
    pub fn render_stateful_widget<W: StatefulWidget>(
        &mut self,
        widget: W,
        area: Rect,
        state: &mut W::State,
    ) {
        widget.render(area, self.buffer, state);
    }
    pub fn set_cursor_position<P: Into<Position>>(&mut self, position: P) {
        self.cursor_position = Some(position.into());
    }
    #[deprecated(since = "0.28.0", note = "use `set_cursor_position((x, y))` instead")]
    pub fn set_cursor(&mut self, x: u16, y: u16) {
        self.set_cursor_position(Position { x, y });
    }
    pub const fn buffer_mut(&mut self) -> &mut Buffer {
        self.buffer
    }
    pub const fn count(&self) -> usize {
        self.count
    }
}

#[derive(Debug, Default, Clone, Copy, Eq, PartialEq, Hash)]
enum CursorVisibility {
    #[default]
    Unknown,
    Hidden,
    Visible,
}

#[derive(Debug, Default, Clone, Eq, PartialEq, Hash)]
pub struct Terminal<B: Backend> {
    backend: B,
    buffers: [Buffer; 2],
    current: usize,
    cursor_visibility: CursorVisibility,
    viewport: Viewport,
    viewport_area: Rect,
    last_known_area: Rect,
    last_known_cursor_pos: Position,
    frame_count: usize,
}

impl<B: Backend> Drop for Terminal<B> {
    fn drop(&mut self) {
        if self.cursor_visibility != CursorVisibility::Visible {
            if let Err(err) = self.show_cursor() {
                eprintln!("Failed to show the cursor: {err}");
            }
        }
    }
}

fn compute_inline_size<B: Backend>(
    backend: &mut B,
    height: u16,
    size: Size,
    offset_in_previous_viewport: u16,
    cursor_position: Option<Position>,
) -> Result<(Rect, Position), B::Error> {
    let pos = match cursor_position {
        Some(p) => p,
        None => backend.get_cursor_position()?,
    };
    let mut row = pos.y;
    let max_height = size.height.min(height);
    let lines_after = height
        .saturating_sub(offset_in_previous_viewport)
        .saturating_sub(1);
    backend.append_lines(lines_after)?;
    let available = size.height.saturating_sub(row).saturating_sub(1);
    let missing = lines_after.saturating_sub(available);
    if missing > 0 {
        row = row.saturating_sub(missing);
    }
    row = row.saturating_sub(offset_in_previous_viewport);
    Ok((
        Rect {
            x: 0,
            y: row,
            width: size.width,
            height: max_height,
        },
        pos,
    ))
}

impl<B: Backend> Terminal<B> {
    pub fn new(backend: B) -> Result<Self, B::Error> {
        Self::with_options(
            backend,
            TerminalOptions {
                viewport: Viewport::Fullscreen,
            },
        )
    }

    pub fn with_options(backend: B, options: TerminalOptions) -> Result<Self, B::Error> {
        Self::with_options_inner(backend, options, None)
    }

    pub fn with_cursor_position(
        backend: B,
        options: TerminalOptions,
        cursor_position: Position,
    ) -> Result<Self, B::Error> {
        Self::with_options_inner(backend, options, Some(cursor_position))
    }

    fn with_options_inner(
        mut backend: B,
        options: TerminalOptions,
        inline_cursor_position: Option<Position>,
    ) -> Result<Self, B::Error> {
        let area: Rect = match options.viewport {
            Viewport::Fullscreen | Viewport::Inline(_) => backend.size()?.into(),
            Viewport::Fixed(area) => area,
        };
        let (viewport_area, cursor_pos) = match options.viewport {
            Viewport::Fullscreen => (area, Position::ORIGIN),
            Viewport::Inline(h) => compute_inline_size(
                &mut backend,
                h,
                area.as_size(),
                0,
                inline_cursor_position,
            )?,
            Viewport::Fixed(area) => (area, area.as_position()),
        };
        Ok(Self {
            backend,
            buffers: [Buffer::empty(viewport_area), Buffer::empty(viewport_area)],
            current: 0,
            cursor_visibility: CursorVisibility::Unknown,
            viewport: options.viewport,
            viewport_area,
            last_known_area: area,
            last_known_cursor_pos: cursor_pos,
            frame_count: 0,
        })
    }

    pub const fn backend(&self) -> &B {
        &self.backend
    }
    pub const fn backend_mut(&mut self) -> &mut B {
        self.cursor_visibility = CursorVisibility::Unknown;
        &mut self.backend
    }
    pub fn size(&self) -> Result<Size, B::Error> {
        self.backend.size()
    }

    pub const fn get_frame(&mut self) -> Frame<'_> {
        let count = self.frame_count;
        Frame {
            cursor_position: None,
            viewport_area: self.viewport_area,
            buffer: self.current_buffer_mut(),
            count,
        }
    }

    pub const fn current_buffer_mut(&mut self) -> &mut Buffer {
        &mut self.buffers[self.current]
    }

    pub fn flush(&mut self) -> Result<(), B::Error> {
        let prev = &self.buffers[1 - self.current];
        let curr = &self.buffers[self.current];
        let mut last_pos = None;
        let updates = prev.diff_iter(curr).inspect(|(col, row, _)| {
            last_pos = Some(Position { x: *col, y: *row });
        });
        self.backend.draw(updates)?;
        if let Some(pos) = last_pos {
            self.last_known_cursor_pos = pos;
        }
        Ok(())
    }

    pub fn swap_buffers(&mut self) {
        self.buffers[1 - self.current].reset();
        self.current = 1 - self.current;
    }

    pub fn hide_cursor(&mut self) -> Result<(), B::Error> {
        self.backend.hide_cursor()?;
        self.cursor_visibility = CursorVisibility::Hidden;
        Ok(())
    }

    pub fn show_cursor(&mut self) -> Result<(), B::Error> {
        self.backend.show_cursor()?;
        self.cursor_visibility = CursorVisibility::Visible;
        Ok(())
    }

    #[deprecated(since = "0.28.0", note = "use `get_cursor_position()` instead")]
    pub fn get_cursor(&mut self) -> Result<(u16, u16), B::Error> {
        let Position { x, y } = self.get_cursor_position()?;
        Ok((x, y))
    }
    #[deprecated(since = "0.28.0", note = "use `set_cursor_position((x, y))` instead")]
    pub fn set_cursor(&mut self, x: u16, y: u16) -> Result<(), B::Error> {
        self.set_cursor_position(Position { x, y })
    }

    pub fn get_cursor_position(&mut self) -> Result<Position, B::Error> {
        self.backend.get_cursor_position()
    }

    pub fn set_cursor_position<P: Into<Position>>(&mut self, position: P) -> Result<(), B::Error> {
        let position = position.into();
        self.backend.set_cursor_position(position)?;
        self.last_known_cursor_pos = position;
        Ok(())
    }

    pub fn clear(&mut self) -> Result<(), B::Error> {
        match self.viewport {
            Viewport::Fullscreen => self.clear_viewport(),
            Viewport::Inline(_) | Viewport::Fixed(_) => {
                if self.backend.save_cursor_position()? {
                    self.clear_viewport()?;
                    self.backend.restore_cursor_position()
                } else {
                    let original = self.backend.get_cursor_position()?;
                    self.clear_viewport()?;
                    self.backend.set_cursor_position(original)
                }
            }
        }
    }

    fn clear_viewport(&mut self) -> Result<(), B::Error> {
        match self.viewport {
            Viewport::Fullscreen => self.backend.clear_region(ClearType::All)?,
            Viewport::Inline(_) => {
                self.backend
                    .set_cursor_position(self.viewport_area.as_position())?;
                self.backend.clear_region(ClearType::AfterCursor)?;
            }
            Viewport::Fixed(_) => {
                let area = self.viewport_area;
                if !area.is_empty() {
                    let size = self.backend.size()?;
                    let full_w = area.x == 0 && area.width == size.width;
                    if full_w && area.bottom() == size.height {
                        self.backend.set_cursor_position(area.as_position())?;
                        self.backend.clear_region(ClearType::AfterCursor)?;
                    } else if full_w {
                        for y in area.top()..area.bottom() {
                            self.backend.set_cursor_position(Position { x: 0, y })?;
                            self.backend.clear_region(ClearType::CurrentLine)?;
                        }
                    } else {
                        let clear_cell = Cell::default();
                        self.backend
                            .draw(area.positions().map(|p| (p.x, p.y, &clear_cell)))?;
                    }
                }
            }
        }
        self.buffers[1 - self.current].reset();
        Ok(())
    }

    fn set_viewport_area(&mut self, area: Rect) {
        self.buffers[self.current].resize(area);
        self.buffers[1 - self.current].resize(area);
        self.viewport_area = area;
    }

    pub fn resize(&mut self, area: Rect) -> Result<(), B::Error> {
        let (mut next_area, restore_cursor) = match self.viewport {
            Viewport::Inline(h) => {
                let offset = self
                    .last_known_cursor_pos
                    .y
                    .saturating_sub(self.viewport_area.top());
                let (a, pos) = compute_inline_size(&mut self.backend, h, area.as_size(), offset, None)?;
                (a, Some(pos))
            }
            Viewport::Fixed(_) | Viewport::Fullscreen => (area, None),
        };
        if next_area.width < self.viewport_area.width {
            match self.viewport {
                Viewport::Inline(_) => {}
                Viewport::Fullscreen => next_area.y = 0,
                Viewport::Fixed(_) => {
                    next_area.y = 0;
                    self.backend.clear_region(ClearType::All)?;
                }
            }
        }
        self.set_viewport_area(next_area);
        self.clear_viewport()?;
        if let Some(pos) = restore_cursor {
            self.backend.set_cursor_position(pos)?;
        }
        self.last_known_area = area;
        Ok(())
    }

    pub fn autoresize(&mut self) -> Result<(), B::Error> {
        if matches!(self.viewport, Viewport::Fullscreen | Viewport::Inline(_)) {
            let area: Rect = self.size()?.into();
            if area != self.last_known_area {
                self.resize(area)?;
            }
        }
        Ok(())
    }

    pub fn set_viewport_height(&mut self, new_height: u16) -> Result<(), B::Error> {
        let Viewport::Inline(height) = &mut self.viewport else {
            return Ok(());
        };
        if *height == new_height {
            return Ok(());
        }
        *height = new_height;
        let clamped = new_height.min(self.last_known_area.height);
        let old_h = self.viewport_area.height;
        self.clear()?;
        let new_y = match clamped.cmp(&old_h) {
            Ordering::Greater => {
                let overflow = self
                    .viewport_area
                    .y
                    .saturating_add(clamped)
                    .saturating_sub(self.last_known_area.height);
                if overflow > 0 {
                    self.set_cursor_position(Position::new(
                        0,
                        self.last_known_area.height.saturating_sub(1),
                    ))?;
                    self.backend.append_lines(overflow)?;
                    self.viewport_area.y.saturating_sub(overflow)
                } else {
                    self.viewport_area.y
                }
            }
            _ => self.viewport_area.y,
        };
        self.set_viewport_area(Rect {
            height: clamped,
            y: new_y,
            ..self.viewport_area
        });
        self.clear()
    }

    pub fn draw<F>(&mut self, render_callback: F) -> Result<CompletedFrame<'_>, B::Error>
    where
        F: FnOnce(&mut Frame),
    {
        self.try_draw(|frame| {
            render_callback(frame);
            Ok::<(), B::Error>(())
        })
    }

    pub fn try_draw<F, E>(&mut self, render_callback: F) -> Result<CompletedFrame<'_>, B::Error>
    where
        F: FnOnce(&mut Frame) -> Result<(), E>,
        E: Into<B::Error>,
    {
        self.autoresize()?;
        let mut frame = self.get_frame();
        render_callback(&mut frame).map_err(Into::into)?;
        let cursor_position = frame.cursor_position;
        self.apply_buffer_with_cursor(cursor_position)
    }

    pub fn apply_buffer(&mut self) -> Result<CompletedFrame<'_>, B::Error> {
        self.apply_buffer_with_cursor(None)
    }

    pub fn apply_buffer_with_cursor(
        &mut self,
        cursor_position: Option<Position>,
    ) -> Result<CompletedFrame<'_>, B::Error> {
        self.flush()?;
        match cursor_position {
            None => self.hide_cursor()?,
            Some(pos) => {
                if self.cursor_visibility != CursorVisibility::Visible {
                    self.backend.show_cursor()?;
                }
                self.set_cursor_position(pos)?;
            }
        }
        self.swap_buffers();
        self.backend.flush()?;
        if cursor_position.is_some() {
            self.cursor_visibility = CursorVisibility::Visible;
        }
        let completed = CompletedFrame {
            buffer: &self.buffers[1 - self.current],
            area: self.last_known_area,
            count: self.frame_count,
        };
        self.frame_count = self.frame_count.wrapping_add(1);
        Ok(completed)
    }
}

impl<B: ScrollByRegion> Terminal<B> {
    pub fn insert_before<F>(&mut self, mut height: u16, draw_fn: F) -> Result<(), B::Error>
    where
        F: FnOnce(&mut Buffer),
    {
        if !matches!(self.viewport, Viewport::Inline(_)) || self.last_known_area.height == 0 {
            return Ok(());
        }
        let mut buffer = Buffer::empty(Rect::new(0, 0, self.viewport_area.width, height));
        draw_fn(&mut buffer);
        let mut cells = buffer.content.as_slice();
        if self.viewport_area.height == self.last_known_area.height {
            let mut first = true;
            while !cells.is_empty() {
                cells = self.draw_inserted_lines(0, 1, cells, !first)?;
                first = false;
                self.backend.scroll_region_up(0..1, 1)?;
            }
            let w = usize::from(self.viewport_area.width);
            let top = self.buffers[1 - self.current].content[0..w].to_vec();
            self.draw_inserted_lines(0, 1, &top, true)?;
            return Ok(());
        }
        let top = self.viewport_area.top();
        let bottom = self.viewport_area.bottom();
        let screen_bottom = self.last_known_area.bottom();
        if bottom < screen_bottom {
            let to_draw = height.min(screen_bottom - bottom);
            self.backend.scroll_region_down(top..bottom + to_draw, to_draw)?;
            cells = self.draw_inserted_lines(top, to_draw, cells, true)?;
            self.set_viewport_area(Rect {
                y: top + to_draw,
                ..self.viewport_area
            });
            height -= to_draw;
        }
        let top = self.viewport_area.top();
        while height > 0 {
            let to_draw = height.min(top);
            self.backend.scroll_region_up(0..top, to_draw)?;
            cells = self.draw_inserted_lines(top - to_draw, to_draw, cells, true)?;
            height -= to_draw;
        }
        Ok(())
    }

    fn draw_inserted_lines<'a>(
        &mut self,
        y_offset: u16,
        lines: u16,
        cells: &'a [Cell],
        skip_empty: bool,
    ) -> Result<&'a [Cell], B::Error> {
        let w = usize::from(self.last_known_area.width);
        let (to_draw, rest) = cells.split_at(w * usize::from(lines));
        if lines > 0 {
            let mut hidden = 0u16;
            let iter = to_draw
                .iter()
                .enumerate()
                .filter(|(i, c)| {
                    let visible = hidden == 0 || i % w == 0;
                    hidden = if visible { c.cell_width() } else { hidden }.saturating_sub(1);
                    visible
                })
                .filter(|(_, c)| !skip_empty || **c != Cell::EMPTY)
                .map(|(i, c)| ((i % w) as u16, y_offset + (i / w) as u16, c));
            self.backend.draw(iter)?;
            self.backend.flush()?;
        }
        Ok(rest)
    }
}
