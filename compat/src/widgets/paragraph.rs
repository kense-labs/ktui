use super::*;
use crate::text::StyledGrapheme;
use std::ops::Range;

#[derive(Debug, Default, Clone, Copy, Eq, PartialEq, Hash)]
pub struct Wrap {
    pub trim: bool,
}
#[derive(Debug, Default, Clone, Eq, PartialEq, Hash)]
pub struct Paragraph<'a> {
    block: Option<Block<'a>>,
    style: Style,
    wrap: Option<Wrap>,
    text: Text<'a>,
    vertical_scroll: usize,
    horizontal_scroll: usize,
    alignment: Alignment,
}
styled_widget!(Paragraph);
unsafe extern "C" {
    fn ktui_wrap(
        width: i64,
        trim: i64,
        tokens: *const i64,
        len: i64,
        out: *mut i64,
        capacity: i64,
    ) -> i64;
}

struct RowSource<'a> {
    glyphs: Vec<StyledGrapheme<'a>>,
    rows: Vec<Range<usize>>,
    alignment: Alignment,
}

impl<'a> Paragraph<'a> {
    pub fn new<T: Into<Text<'a>>>(text: T) -> Self {
        let text = text.into();
        Self {
            alignment: text.alignment.unwrap_or_default(),
            text,
            ..Self::default()
        }
    }
    pub const fn wrap(mut self, w: Wrap) -> Self {
        self.wrap = Some(w);
        self
    }
    pub const fn scroll(mut self, offset: (usize, usize)) -> Self {
        self.vertical_scroll = offset.0;
        self.horizontal_scroll = offset.1;
        self
    }
    pub const fn alignment(mut self, v: Alignment) -> Self {
        self.alignment = v;
        self
    }
    pub const fn left_aligned(self) -> Self {
        self.alignment(Alignment::Left)
    }
    pub const fn centered(self) -> Self {
        self.alignment(Alignment::Center)
    }
    pub const fn right_aligned(self) -> Self {
        self.alignment(Alignment::Right)
    }
    #[cfg(feature = "unstable-rendered-line-info")]
    pub fn line_width(&self) -> usize {
        let (l, r) = self
            .block
            .as_ref()
            .map(Block::horizontal_space)
            .unwrap_or_default();
        self.text
            .width()
            .saturating_add(l.into())
            .saturating_add(r.into())
    }
    #[cfg(feature = "unstable-rendered-line-info")]
    pub fn line_count(&self, width: u16) -> usize {
        if width == 0 {
            return 0;
        }
        let ((l, r), (t, b)) = self
            .block
            .as_ref()
            .map(|v| (v.horizontal_space(), v.vertical_space()))
            .unwrap_or_default();
        let width = width.saturating_sub(l).saturating_sub(r);
        let n = if width == 0 {
            0
        } else if self.wrap.is_none() {
            self.text.height()
        } else {
            self.text
                .iter()
                .map(|line| self.compose(line, width).rows.len())
                .sum()
        };
        n.saturating_add(t.into()).saturating_add(b.into())
    }
    fn compose<'s>(&self, line: &'s Line<'_>, width: u16) -> RowSource<'s> {
        let alignment = line.alignment.unwrap_or(self.alignment);
        let mut glyphs = Vec::new();
        let mut tokens = Vec::new();
        let mut space = width;
        let mut skip = if alignment == Alignment::Left {
            self.horizontal_scroll
        } else {
            0
        };
        for g in line.styled_graphemes(self.text.style) {
            let w = g.symbol.cell_width();
            if w > width {
                continue;
            }
            if self.wrap.is_some() {
                tokens.push(i64::from(w) | (i64::from(g.is_whitespace()) << 16));
            } else {
                if w > space {
                    break;
                }
                if skip > 0 && skip >= w.into() {
                    skip -= usize::from(w);
                    continue;
                }
                skip = 0;
                space -= w;
            }
            glyphs.push(g);
        }
        let rows = if let Some(wrap) = self.wrap {
            breaks(width, wrap.trim, &tokens)
        } else {
            std::iter::once(0..glyphs.len()).collect()
        };
        RowSource {
            glyphs,
            rows,
            alignment,
        }
    }
}
fn breaks(width: u16, trim: bool, tokens: &[i64]) -> Vec<Range<usize>> {
    // Same fast path as wrap_glyphs. Only scan a bounded prefix, and
    // preserve the K path for any row needing whitespace trimming.
    if tokens.len() <= usize::from(width)
        && (!trim || tokens.first().is_none_or(|v| *v < 65536))
        && tokens.iter().map(|v| v & 65535).sum::<i64>() <= i64::from(width)
    {
        return std::iter::once(0..tokens.len()).collect();
    }
    let mut result = vec![0i64; 2 * (tokens.len() + 1)];
    let count = {
        let _guard = crate::RUNTIME.lock().unwrap();
        // The bridge borrows input and writes at most result.len() integers.
        unsafe {
            ktui_wrap(
                width.into(),
                trim.into(),
                tokens.as_ptr(),
                tokens.len() as i64,
                result.as_mut_ptr(),
                result.len() as i64,
            )
        }
    };
    assert!(
        (1..=result.len() as i64 / 2).contains(&count),
        "invalid K wrap result {count}"
    );
    result[..2 * count as usize]
        .as_chunks::<2>()
        .0
        .iter()
        .map(|p| {
            assert!(0 <= p[0] && p[0] <= p[1] && p[1] <= tokens.len() as i64);
            p[0] as usize..p[1] as usize
        })
        .collect()
}
impl Widget for &Paragraph<'_> {
    fn render(self, r: Rect, b: &mut Buffer) {
        let r = r.intersection(b.area);
        b.set_style(r, self.style);
        self.block.as_ref().render(r, b);
        let area = self.block.inner_if_some(r);
        if area.is_empty() {
            return;
        }
        b.set_style(area, self.style);
        let mut y = area.y;
        let mut skip = self.vertical_scroll;
        for line in &self.text.lines {
            if skip > 0 && self.wrap.is_none() {
                skip -= 1;
                continue;
            }
            let source = self.compose(line, area.width);
            for range in source.rows {
                if skip > 0 {
                    skip -= 1;
                    continue;
                }
                let row = &source.glyphs[range];
                let width = row
                    .iter()
                    .map(|g| g.symbol.cell_width())
                    .fold(0u16, u16::saturating_add);
                let mut x = area.x
                    + match source.alignment {
                        Alignment::Left => 0,
                        Alignment::Center => (area.width / 2).saturating_sub(width / 2),
                        Alignment::Right => area.width.saturating_sub(width),
                    };
                for g in row {
                    let w = g.symbol.cell_width();
                    if w == 0 {
                        continue;
                    }
                    if w > area.right() - x {
                        break;
                    }
                    b[(x, y)].set_symbol(g.symbol).set_style(g.style);
                    x += w;
                }
                y += 1;
                if y == area.bottom() {
                    return;
                }
            }
        }
    }
}
