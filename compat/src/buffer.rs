//! Positioned cell grids and ordered frame updates.
use crate::{prelude::*, symbols::merge::MergeStrategy, text::graphemes};
use compact_str::CompactString;
use std::{
    fmt,
    hash::{Hash, Hasher},
    num::NonZeroU16,
    ops::{Index, IndexMut},
};
use unicode_width::UnicodeWidthStr;

#[derive(Debug, Default, Clone, Copy, Hash, Eq, PartialEq)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub enum CellDiffOption {
    #[default]
    None,
    Skip,
    AlwaysUpdate,
    ForcedWidth(NonZeroU16),
}

#[derive(Debug, Default, Clone)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub struct Cell {
    symbol: Option<CompactString>,
    pub fg: Color,
    pub bg: Color,
    #[cfg(feature = "underline-color")]
    pub underline_color: Color,
    pub modifier: Modifier,
    pub diff_option: CellDiffOption,
    pub skip: bool,
}
impl Cell {
    pub const EMPTY: Self = Self {
        symbol: None,
        fg: Color::Reset,
        bg: Color::Reset,
        #[cfg(feature = "underline-color")]
        underline_color: Color::Reset,
        modifier: Modifier::empty(),
        diff_option: CellDiffOption::None,
        skip: false,
    };
    pub const fn new(symbol: &'static str) -> Self {
        Self {
            symbol: Some(CompactString::const_new(symbol)),
            ..Self::EMPTY
        }
    }
    pub fn symbol(&self) -> &str {
        self.symbol.as_deref().unwrap_or(" ")
    }
    pub(crate) fn append_symbol(&mut self, s: &str) {
        self.symbol.get_or_insert_default().push_str(s);
    }
    pub fn set_symbol(&mut self, s: &str) -> &mut Self {
        self.symbol = Some(s.into());
        self
    }
    pub fn set_char(&mut self, ch: char) -> &mut Self {
        self.set_symbol(ch.encode_utf8(&mut [0; 4]))
    }
    pub fn merge_symbol(&mut self, s: &str, strategy: MergeStrategy) -> &mut Self {
        self.symbol = Some(
            match &self.symbol {
                Some(old) => strategy.merge(old, s),
                None => s,
            }
            .into(),
        );
        self
    }
    pub const fn set_fg(&mut self, c: Color) -> &mut Self {
        self.fg = c;
        self
    }
    pub const fn set_bg(&mut self, c: Color) -> &mut Self {
        self.bg = c;
        self
    }
    pub const fn set_skip(&mut self, b: bool) -> &mut Self {
        self.skip = b;
        self
    }
    pub const fn set_diff_option(&mut self, p: CellDiffOption) -> &mut Self {
        self.diff_option = p;
        self
    }
    pub fn set_style<S: Into<Style>>(&mut self, style: S) -> &mut Self {
        let s = style.into();
        if let Some(c) = s.fg {
            self.fg = c
        }
        if let Some(c) = s.bg {
            self.bg = c
        }
        #[cfg(feature = "underline-color")]
        if let Some(c) = s.underline_color {
            self.underline_color = c
        }
        self.modifier.insert(s.add_modifier);
        self.modifier.remove(s.sub_modifier);
        self
    }
    pub const fn style(&self) -> Style {
        Style {
            fg: Some(self.fg),
            bg: Some(self.bg),
            #[cfg(feature = "underline-color")]
            underline_color: Some(self.underline_color),
            add_modifier: self.modifier,
            sub_modifier: Modifier::empty(),
        }
    }
    pub fn reset(&mut self) {
        *self = Self::EMPTY
    }
    fn key(&self) -> (&str, Style, CellDiffOption, bool) {
        (self.symbol(), self.style(), self.diff_option, self.skip)
    }
}
impl PartialEq for Cell {
    fn eq(&self, rhs: &Self) -> bool {
        self.key() == rhs.key()
    }
}
impl Eq for Cell {}
impl Hash for Cell {
    fn hash<H: Hasher>(&self, h: &mut H) {
        self.key().hash(h)
    }
}
impl From<char> for Cell {
    fn from(c: char) -> Self {
        let mut v = Self::EMPTY;
        v.set_char(c);
        v
    }
}
pub trait CellWidth {
    fn cell_width(&self) -> u16;
}
impl CellWidth for str {
    fn cell_width(&self) -> u16 {
        debug_assert!(self.len() != 1 || !self.as_bytes()[0].is_ascii_control());
        self.width() as u16
    }
}
impl CellWidth for Cell {
    fn cell_width(&self) -> u16 {
        if let CellDiffOption::ForcedWidth(w) = self.diff_option {
            return w.get();
        }
        let s = self.symbol();
        let w = s.cell_width();
        if w > 1 && graphemes(s).nth(1).is_some() {
            1
        } else {
            w
        }
    }
}

#[derive(Clone, Default, Hash, PartialEq, Eq)]
#[cfg_attr(feature = "serde", derive(serde::Serialize, serde::Deserialize))]
pub struct Buffer {
    pub area: Rect,
    pub content: Vec<Cell>,
}
impl Buffer {
    pub fn empty(area: Rect) -> Self {
        Self::filled(area, Cell::EMPTY)
    }
    pub fn filled(area: Rect, cell: Cell) -> Self {
        Self {
            area,
            content: vec![cell; area.area() as usize],
        }
    }
    pub fn with_lines<'a, I: IntoIterator>(lines: I) -> Self
    where
        I::Item: Into<Line<'a>>,
    {
        let lines: Vec<_> = lines.into_iter().map(Into::into).collect();
        let w = lines.iter().map(Line::width).max().unwrap_or(0) as u16;
        let mut out = Self::empty(Rect::new(0, 0, w, lines.len() as u16));
        for (y, line) in lines.iter().enumerate() {
            out.set_line(0, y as u16, line, w);
        }
        out
    }
    pub const fn area(&self) -> &Rect {
        &self.area
    }
    pub fn content(&self) -> &[Cell] {
        &self.content
    }
    fn offset(&self, p: Position) -> Option<usize> {
        let r = self.area;
        r.contains(p)
            .then(|| usize::from(p.y - r.y) * usize::from(r.width) + usize::from(p.x - r.x))
    }
    pub fn cell<P: Into<Position>>(&self, p: P) -> Option<&Cell> {
        self.content.get(self.offset(p.into())?)
    }
    pub fn cell_mut<P: Into<Position>>(&mut self, p: P) -> Option<&mut Cell> {
        let i = self.offset(p.into())?;
        self.content.get_mut(i)
    }
    pub fn get(&self, x: u16, y: u16) -> &Cell {
        &self[(x, y)]
    }
    pub fn get_mut(&mut self, x: u16, y: u16) -> &mut Cell {
        &mut self[(x, y)]
    }
    pub fn index_of(&self, x: u16, y: u16) -> usize {
        self.offset((x, y).into()).expect("position outside buffer")
    }
    pub fn pos_of(&self, i: usize) -> (u16, u16) {
        assert!(i < self.content.len());
        let w = self.area.width as usize;
        (self.area.x + (i % w) as u16, self.area.y + (i / w) as u16)
    }
    pub fn set_string<T: AsRef<str>, S: Into<Style>>(&mut self, x: u16, y: u16, s: T, style: S) {
        self.set_stringn(x, y, s, usize::MAX, style);
    }
    pub fn set_stringn<T: AsRef<str>, S: Into<Style>>(
        &mut self,
        mut x: u16,
        y: u16,
        s: T,
        max_width: usize,
        style: S,
    ) -> (u16, u16) {
        let Some(mut i) = self.offset((x, y).into()) else {
            return (x, y);
        };
        let mut left = max_width.min((self.area.right() - x) as usize);
        let style = style.into();
        for glyph in graphemes(s.as_ref()) {
            if left == 0 {
                break;
            }
            if glyph.contains(char::is_control) {
                continue;
            }
            let width = glyph.width();
            if width == 0 {
                continue;
            }
            if width > left {
                break;
            }
            self.content[i].set_symbol(glyph).set_style(style);
            self.content[i + 1..i + width].fill(Cell::EMPTY);
            i += width;
            left -= width;
            x += width as u16;
        }
        (x, y)
    }
    pub fn set_line(
        &mut self,
        mut x: u16,
        y: u16,
        line: &Line<'_>,
        mut max_width: u16,
    ) -> (u16, u16) {
        for span in &line.spans {
            if max_width == 0 {
                break;
            }
            let (end, _) = self.set_stringn(
                x,
                y,
                &span.content,
                max_width.into(),
                line.style.patch(span.style),
            );
            max_width -= end - x;
            x = end;
        }
        (x, y)
    }
    pub fn set_span(&mut self, x: u16, y: u16, span: &Span<'_>, max_width: u16) -> (u16, u16) {
        self.set_stringn(x, y, &span.content, max_width.into(), span.style)
    }
    pub fn set_style<S: Into<Style>>(&mut self, area: Rect, s: S) {
        let style = s.into();
        for p in self.area.intersection(area).positions() {
            self[p].set_style(style);
        }
    }
    pub fn reset(&mut self) {
        self.content.fill(Cell::EMPTY)
    }
    pub fn resize(&mut self, area: Rect) {
        self.content.resize(area.area() as usize, Cell::EMPTY);
        self.area = area;
    }
    pub fn merge(&mut self, other: &Self) {
        let mut result = Self::empty(self.area.union(other.area));
        for src in [&*self, other] {
            for row in src.area.intersection(result.area).rows() {
                if row.width == 0 {
                    continue;
                }
                let a = src.index_of(row.x, row.y);
                let b = result.index_of(row.x, row.y);
                let n = usize::from(row.width);
                result.content[b..b + n].clone_from_slice(&src.content[a..a + n]);
            }
        }
        *self = result;
    }
    pub fn diff<'a>(&self, other: &'a Self) -> Vec<(u16, u16, &'a Cell)> {
        self.diff_iter(other).collect()
    }
    pub fn diff_iter<'a, 'b>(&'a self, other: &'b Self) -> BufferDiff<'a, 'b> {
        let a = self.area;
        let b = other.area;
        assert!(
            (a.x, a.y, a.width) == (b.x, b.y, b.width),
            "buffer areas must have the same x, y, and width: prev={a:?}, next={b:?}"
        );
        BufferDiff {
            previous: self,
            current: other,
            indices: None,
        }
    }
}
impl<P: Into<Position>> Index<P> for Buffer {
    type Output = Cell;
    fn index(&self, p: P) -> &Cell {
        self.cell(p).expect("position outside buffer")
    }
}
impl<P: Into<Position>> IndexMut<P> for Buffer {
    fn index_mut(&mut self, p: P) -> &mut Cell {
        self.cell_mut(p).expect("position outside buffer")
    }
}

unsafe extern "C" {
    fn ktui_changes(
        w: i64,
        h: i64,
        prev: *const u8,
        plen: i64,
        next: *const u8,
        nlen: i64,
        out: *mut i64,
        cap: i64,
    ) -> i64;
}
// Wire format shared with unpack_frame in bridge.k. Strings are length
// prefixed so even embedded NULs and extended graphemes survive the call.
fn encode(cells: &[Cell]) -> Vec<u8> {
    let mut bytes = Vec::with_capacity(25 * cells.len());
    for c in cells {
        let (tag, width) = match c.diff_option {
            CellDiffOption::None => (0, 0),
            CellDiffOption::Skip => (1, 0),
            CellDiffOption::AlwaysUpdate => (2, 0),
            CellDiffOption::ForcedWidth(n) => (3, n.get()),
        };
        let s = c.symbol().as_bytes();
        // Bitflags can retain unknown bits. Pass those separately so the
        // public style decoder can continue to reject noncanonical records.
        let mut record = c.style().to_bytes();
        let reserved = record[13] & 0xe0;
        record[13] &= 0x1f;
        bytes.extend(record);
        bytes.extend([tag, reserved | c.skip as u8]);
        bytes.extend(width.to_le_bytes());
        bytes.extend(
            u32::try_from(s.len())
                .expect("cell exceeds wire size")
                .to_le_bytes(),
        );
        bytes.extend(s);
    }
    bytes
}
#[derive(Debug)]
pub struct BufferDiff<'a, 'b> {
    previous: &'a Buffer,
    current: &'b Buffer,
    indices: Option<std::vec::IntoIter<i64>>,
}
fn changes(prev: &Buffer, next: &Buffer) -> std::vec::IntoIter<i64> {
    let w = prev.area.width;
    let h = prev.area.height.min(next.area.height);
    let n = usize::from(w) * usize::from(h);
    // Equality alone is insufficient when a cell explicitly requests a repaint.
    if prev.content[..n]
        .iter()
        .zip(&next.content[..n])
        .all(|(a, b)| b.diff_option != CellDiffOption::AlwaysUpdate && a == b)
    {
        return Vec::new().into_iter();
    }
    let a = encode(&prev.content[..n]);
    let b = encode(&next.content[..n]);
    let mut indices = vec![0; n];
    let count = {
        let _guard = crate::RUNTIME.lock().unwrap();
        // K only borrows the slices during this call, under the runtime lock.
        unsafe {
            ktui_changes(
                w.into(),
                h.into(),
                a.as_ptr(),
                a.len() as i64,
                b.as_ptr(),
                b.len() as i64,
                indices.as_mut_ptr(),
                n as i64,
            )
        }
    };
    assert!(
        (0..=n as i64).contains(&count),
        "invalid ktui diff result {count}"
    );
    indices.truncate(count as usize);
    indices.into_iter()
}
impl<'b> Iterator for BufferDiff<'_, 'b> {
    type Item = (u16, u16, &'b Cell);
    fn next(&mut self) -> Option<Self::Item> {
        let i = self
            .indices
            .get_or_insert_with(|| changes(self.previous, self.current))
            .next()? as usize;
        let (x, y) = self.current.pos_of(i);
        Some((x, y, &self.current.content[i]))
    }
}
impl fmt::Debug for Buffer {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "Buffer {{\n    area: {:?}", self.area)?;
        if self.area.is_empty() {
            return f.write_str("\n}");
        }
        f.write_str(",\n    content: [\n")?;
        let mut styles = String::new();
        let mut last = None;
        for (y, row) in self.content.chunks(self.area.width.into()).enumerate() {
            let mut hidden = Vec::new();
            let mut left = 0;
            f.write_str("        \"")?;
            for (x, c) in row.iter().enumerate() {
                if left > 0 {
                    hidden.push((x, c.symbol()))
                } else {
                    f.write_str(c.symbol())?
                }
                left = left.max(c.cell_width()).saturating_sub(1);
                if last != Some(c.style()) {
                    use fmt::Write;
                    last = Some(c.style());
                    write!(
                        styles,
                        "        x: {x}, y: {y}, fg: {:?}, bg: {:?}, ",
                        c.fg, c.bg
                    )?;
                    #[cfg(feature = "underline-color")]
                    write!(styles, "underline: {:?}, ", c.underline_color)?;
                    writeln!(styles, "modifier: {:?},", c.modifier)?;
                }
            }
            f.write_str("\",")?;
            if !hidden.is_empty() {
                write!(f, " // hidden by multi-width symbols: {hidden:?}")?
            }
            writeln!(f)?;
        }
        write!(f, "    ],\n    styles: [\n{styles}    ]\n}}")
    }
}
