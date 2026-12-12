//! Borrowed or owned styled text, measured and segmented by ktui.
use crate::{
    layout::Alignment,
    style::{Style, Styled},
};
use std::{
    borrow::Cow,
    fmt,
    ops::{Add, AddAssign},
};
use unicode_width::UnicodeWidthStr;

fn measure(text: &str, ends: &mut [i64]) -> usize {
    unsafe extern "C" {
        fn ktui_text(data: *const u8, len: i64, ends: *mut i64, capacity: i64) -> i64;
    }
    let result = {
        let _lock = crate::RUNTIME.lock().unwrap();
        // SAFETY: these disjoint slices live until the synchronous call returns.
        // K reads text and writes only within the supplied end-index capacity.
        unsafe {
            ktui_text(
                text.as_ptr(),
                text.len() as i64,
                ends.as_mut_ptr(),
                ends.len() as i64,
            )
        }
    };
    result.try_into().expect("invalid ktui text buffer")
}

#[derive(Default, Clone, PartialEq, Eq, Hash)]
pub struct Span<'a> {
    pub style: Style,
    pub content: Cow<'a, str>,
}
#[derive(Default, Clone, PartialEq, Eq, Hash)]
pub struct Line<'a> {
    pub style: Style,
    pub alignment: Option<Alignment>,
    pub spans: Vec<Span<'a>>,
}
#[derive(Default, Clone, PartialEq, Eq, Hash)]
pub struct Text<'a> {
    pub alignment: Option<Alignment>,
    pub style: Style,
    pub lines: Vec<Line<'a>>,
}
#[derive(Debug, Default, Clone, PartialEq, Eq, Hash)]
pub struct StyledGrapheme<'a> {
    pub symbol: &'a str,
    pub style: Style,
}
impl<'a> StyledGrapheme<'a> {
    pub fn new(symbol: &'a str, style: impl Into<Style>) -> Self {
        Self {
            symbol,
            style: style.into(),
        }
    }
    pub fn is_whitespace(&self) -> bool {
        self.symbol == "\u{200b}"
            || self.symbol != "\u{a0}" && self.symbol.chars().all(char::is_whitespace)
    }
}

macro_rules! styled {
    ($name:ident) => {
        impl Styled for $name<'_> {
            type Item = Self;
            fn style(&self) -> Style {
                self.style
            }
            fn set_style<S: Into<Style>>(mut self, style: S) -> Self {
                self.style = style.into();
                self
            }
        }
    };
}
styled!(StyledGrapheme);
macro_rules! content {
    ($name:ident,$to:ident,$method:ident) => {
        styled!($name);
        impl $name<'_> {
            pub fn style(self, style: impl Into<Style>) -> Self {
                self.set_style(style)
            }
            pub fn patch_style(mut self, style: impl Into<Style>) -> Self {
                self.style = self.style.patch(style);
                self
            }
            pub fn reset_style(self) -> Self {
                self.patch_style(Style::reset())
            }
            pub fn width(&self) -> usize {
                UnicodeWidthStr::width(self)
            }
        }
        pub trait $to {
            fn $method(&self) -> $name<'_>;
        }
        impl<T: fmt::Display> $to for T {
            fn $method(&self) -> $name<'_> {
                $name::raw(self.to_string())
            }
        }
    };
}
content!(Span, ToSpan, to_span);
content!(Line, ToLine, to_line);
content!(Text, ToText, to_text);

impl<'a> Span<'a> {
    pub fn raw(content: impl Into<Cow<'a, str>>) -> Self {
        Self::styled(content, Style::new())
    }
    pub fn styled(content: impl Into<Cow<'a, str>>, style: impl Into<Style>) -> Self {
        Self {
            content: content.into(),
            style: style.into(),
        }
    }
    pub fn content(mut self, value: impl Into<Cow<'a, str>>) -> Self {
        self.content = value.into();
        self
    }
    pub fn into_owned(self) -> Span<'static> {
        Span::styled(self.content.into_owned(), self.style)
    }
    pub fn into_left_aligned_line(self) -> Line<'a> {
        Line::from(self).left_aligned()
    }
    pub fn into_centered_line(self) -> Line<'a> {
        Line::from(self).centered()
    }
    pub fn into_right_aligned_line(self) -> Line<'a> {
        Line::from(self).right_aligned()
    }
    pub fn styled_graphemes(
        &self,
        base: impl Into<Style>,
    ) -> impl Iterator<Item = StyledGrapheme<'_>> {
        let style = base.into().patch(self.style);
        graphemes(&self.content)
            .filter(|s| !s.contains(char::is_control))
            .map(move |symbol| StyledGrapheme { symbol, style })
    }
}
pub(crate) fn graphemes(s: &str) -> impl Iterator<Item = &str> {
    let ascii = s.is_ascii() && !s.contains("\r\n");
    let mut ends = if ascii { Vec::new() } else { vec![0; s.len()] };
    let count = if ascii {
        s.len()
    } else {
        measure(s, &mut ends)
    };
    let mut start = 0;
    (0..count).map(move |i| {
        let end = if ascii { i + 1 } else { ends[i] as usize };
        let symbol = &s[start..end];
        start = end;
        symbol
    })
}
impl UnicodeWidthStr for Span<'_> {
    fn width(&self) -> usize {
        let s = self.content.as_ref();
        if s.is_ascii() && !s.contains("\r\n") {
            s.len()
        } else {
            measure(s, &mut [])
        }
    }
    fn width_cjk(&self) -> usize {
        self.content.as_ref().width_cjk()
    }
}
impl<'a, T: Into<Cow<'a, str>>> From<T> for Span<'a> {
    fn from(s: T) -> Self {
        Self::raw(s)
    }
}
impl<'b, 'a: 'b> From<&'b Span<'a>> for Span<'b> {
    fn from(s: &'b Span<'a>) -> Self {
        Self::styled(s.content.as_ref(), s.style)
    }
}
impl fmt::Display for Span<'_> {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        for line in self.content.lines() {
            f.write_str(line)?;
        }
        Ok(())
    }
}
impl<'a> Add for Span<'a> {
    type Output = Line<'a>;
    fn add(self, b: Self) -> Line<'a> {
        Line::from(vec![self, b])
    }
}

// Keep borrowed substrings borrowed and avoid cloning a single owned line.
fn split_lines<'a>(input: Cow<'a, str>) -> Vec<Cow<'a, str>> {
    match input {
        Cow::Borrowed(s) => s.lines().map(Cow::Borrowed).collect(),
        Cow::Owned(mut s) => {
            let mut lines = s.lines();
            let Some(first) = lines.next() else {
                return vec![];
            };
            if lines.next().is_none() {
                s.truncate(first.len());
                vec![Cow::Owned(s)]
            } else {
                s.lines().map(|v| Cow::Owned(v.to_owned())).collect()
            }
        }
    }
}
impl<'a> Line<'a> {
    pub fn raw(s: impl Into<Cow<'a, str>>) -> Self {
        Self::from_iter(split_lines(s.into()))
    }
    pub fn styled(s: impl Into<Cow<'a, str>>, style: impl Into<Style>) -> Self {
        Self::raw(s).style(style)
    }
    pub fn spans<I: IntoIterator>(mut self, items: I) -> Self
    where
        I::Item: Into<Span<'a>>,
    {
        self.spans = items.into_iter().map(Into::into).collect();
        self
    }
    pub fn push_span(&mut self, s: impl Into<Span<'a>>) {
        self.spans.push(s.into())
    }
    pub fn styled_graphemes(
        &self,
        base: impl Into<Style>,
    ) -> impl Iterator<Item = StyledGrapheme<'_>> {
        let style = base.into().patch(self.style);
        self.spans
            .iter()
            .flat_map(move |s| s.styled_graphemes(style))
    }
}
impl UnicodeWidthStr for Line<'_> {
    fn width(&self) -> usize {
        self.spans.iter().map(Span::width).sum()
    }
    fn width_cjk(&self) -> usize {
        self.spans.iter().map(Span::width_cjk).sum()
    }
}
impl<'a> Text<'a> {
    pub fn raw(s: impl Into<Cow<'a, str>>) -> Self {
        let content = s.into();
        if content.is_empty() {
            return Self::from(Line::default());
        }
        Self::from_iter(split_lines(content))
    }
    pub fn styled(s: impl Into<Cow<'a, str>>, style: impl Into<Style>) -> Self {
        Self::raw(s).patch_style(style)
    }
    pub const fn height(&self) -> usize {
        self.lines.len()
    }
    pub fn push_line(&mut self, line: impl Into<Line<'a>>) {
        self.lines.push(line.into())
    }
    pub fn push_span(&mut self, s: impl Into<Span<'a>>) {
        if let Some(last) = self.lines.last_mut() {
            last.push_span(s)
        } else {
            self.lines.push(Line::from(s.into()))
        }
    }
}
impl UnicodeWidthStr for Text<'_> {
    fn width(&self) -> usize {
        self.lines.iter().map(Line::width).max().unwrap_or_default()
    }
    fn width_cjk(&self) -> usize {
        self.lines
            .iter()
            .map(Line::width_cjk)
            .max()
            .unwrap_or_default()
    }
}

macro_rules! collection {
    ($outer:ident,$inner:ident,$field:ident) => {
        impl<'a> $outer<'a> {
            pub fn alignment(mut self, a: Alignment) -> Self {
                self.alignment = Some(a);
                self
            }
            pub fn left_aligned(self) -> Self {
                self.alignment(Alignment::Left)
            }
            pub fn right_aligned(self) -> Self {
                self.alignment(Alignment::Right)
            }
            pub fn centered(self) -> Self {
                self.alignment(Alignment::Center)
            }
            pub fn iter(&self) -> std::slice::Iter<'_, $inner<'a>> {
                self.$field.iter()
            }
            pub fn iter_mut(&mut self) -> std::slice::IterMut<'_, $inner<'a>> {
                self.$field.iter_mut()
            }
            pub fn into_owned(self) -> $outer<'static> {
                $outer {
                    alignment: self.alignment,
                    style: self.style,
                    $field: self.$field.into_iter().map($inner::into_owned).collect(),
                }
            }
        }
        impl<'a> IntoIterator for $outer<'a> {
            type Item = $inner<'a>;
            type IntoIter = std::vec::IntoIter<Self::Item>;
            fn into_iter(self) -> Self::IntoIter {
                self.$field.into_iter()
            }
        }
        impl<'a, 'b> IntoIterator for &'b $outer<'a> {
            type Item = &'b $inner<'a>;
            type IntoIter = std::slice::Iter<'b, $inner<'a>>;
            fn into_iter(self) -> Self::IntoIter {
                self.iter()
            }
        }
        impl<'a, 'b> IntoIterator for &'b mut $outer<'a> {
            type Item = &'b mut $inner<'a>;
            type IntoIter = std::slice::IterMut<'b, $inner<'a>>;
            fn into_iter(self) -> Self::IntoIter {
                self.iter_mut()
            }
        }
        impl<'a, T: Into<$inner<'a>>> FromIterator<T> for $outer<'a> {
            fn from_iter<I: IntoIterator<Item = T>>(it: I) -> Self {
                Self {
                    $field: it.into_iter().map(Into::into).collect(),
                    ..Self::default()
                }
            }
        }
        impl<'a, T: Into<$inner<'a>>> Extend<T> for $outer<'a> {
            fn extend<I: IntoIterator<Item = T>>(&mut self, it: I) {
                self.$field.extend(it.into_iter().map(Into::into));
            }
        }
        impl<'a> From<&'a str> for $outer<'a> {
            fn from(s: &'a str) -> Self {
                Self::raw(s)
            }
        }
        impl<'a> From<&'a String> for $outer<'a> {
            fn from(s: &'a String) -> Self {
                Self::raw(s)
            }
        }
        impl<'a> From<Cow<'a, str>> for $outer<'a> {
            fn from(s: Cow<'a, str>) -> Self {
                Self::raw(s)
            }
        }
        impl From<String> for $outer<'_> {
            fn from(s: String) -> Self {
                Self::raw(s)
            }
        }
        impl<'a> From<Vec<$inner<'a>>> for $outer<'a> {
            fn from(items: Vec<$inner<'a>>) -> Self {
                Self {
                    $field: items,
                    ..Self::default()
                }
            }
        }
        impl<'a> From<$inner<'a>> for $outer<'a> {
            fn from(item: $inner<'a>) -> Self {
                vec![item].into()
            }
        }
        impl<'a, T: Clone + Into<$inner<'a>>> From<&[T]> for $outer<'a> {
            fn from(items: &[T]) -> Self {
                items.iter().cloned().collect()
            }
        }
        impl<'b, 'a: 'b> From<&'b $outer<'a>> for $outer<'b> {
            fn from(s: &'b $outer<'a>) -> Self {
                Self {
                    style: s.style,
                    alignment: s.alignment,
                    $field: s.iter().map($inner::from).collect(),
                }
            }
        }
        impl<'a> AddAssign<$inner<'a>> for $outer<'a> {
            fn add_assign(&mut self, t: $inner<'a>) {
                self.$field.push(t)
            }
        }
        impl<'a> Add<$inner<'a>> for $outer<'a> {
            type Output = Self;
            fn add(mut self, t: $inner<'a>) -> Self {
                self += t;
                self
            }
        }
    };
}
collection!(Line, Span, spans);
collection!(Text, Line, lines);
impl<'a> From<Span<'a>> for Text<'a> {
    fn from(s: Span<'a>) -> Self {
        Line::from(s).into()
    }
}
impl From<Line<'_>> for String {
    fn from(l: Line<'_>) -> Self {
        l.spans.into_iter().map(|s| s.content).collect()
    }
}
impl<'a> Add for Line<'a> {
    type Output = Text<'a>;
    fn add(self, b: Self) -> Text<'a> {
        vec![self, b].into()
    }
}
impl AddAssign for Text<'_> {
    fn add_assign(&mut self, t: Self) {
        self.lines.extend(t.lines)
    }
}
impl Add for Text<'_> {
    type Output = Self;
    fn add(mut self, t: Self) -> Self {
        self += t;
        self
    }
}
impl fmt::Display for Line<'_> {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        for s in self {
            write!(f, "{s}")?
        }
        Ok(())
    }
}
impl fmt::Display for Text<'_> {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        for (i, l) in self.iter().enumerate() {
            if i > 0 {
                writeln!(f)?
            }
            write!(f, "{l}")?
        }
        Ok(())
    }
}

#[derive(Default, Clone, PartialEq, Eq, Hash)]
pub struct Masked<'a> {
    inner: Cow<'a, str>,
    mask_char: char,
}
impl<'a> Masked<'a> {
    pub fn new(s: impl Into<Cow<'a, str>>, mask_char: char) -> Self {
        Self {
            inner: s.into(),
            mask_char,
        }
    }
    pub const fn mask_char(&self) -> char {
        self.mask_char
    }
    pub fn value(&self) -> Cow<'a, str> {
        Cow::Owned(self.inner.chars().map(|_| self.mask_char).collect())
    }
}
impl fmt::Display for Masked<'_> {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.value())
    }
}
impl fmt::Debug for Masked<'_> {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        fmt::Display::fmt(self, f)
    }
}
impl<'a> From<Masked<'a>> for Cow<'a, str> {
    fn from(m: Masked<'a>) -> Self {
        m.value()
    }
}
impl<'a> From<&'a Masked<'a>> for Cow<'a, str> {
    fn from(m: &'a Masked<'a>) -> Self {
        m.value()
    }
}
impl<'a> From<Masked<'a>> for Text<'a> {
    fn from(m: Masked<'a>) -> Self {
        Self::raw(m.value())
    }
}
impl<'a> From<&'a Masked<'_>> for Text<'a> {
    fn from(m: &'a Masked<'_>) -> Self {
        Self::raw(m.to_string())
    }
}

fn alignment_suffix(a: Option<Alignment>) -> &'static str {
    match a {
        None => "",
        Some(Alignment::Left) => ".left_aligned()",
        Some(Alignment::Center) => ".centered()",
        Some(Alignment::Right) => ".right_aligned()",
    }
}
impl fmt::Debug for Span<'_> {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        if self.content.is_empty() {
            f.write_str("Span::default()")?
        } else {
            write!(f, "Span::from({:?})", self.content)?
        }
        self.style.debug_suffix(f)
    }
}
impl fmt::Debug for Line<'_> {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self.spans.as_slice() {
            [] => f.write_str("Line::default()")?,
            [s] if s.style == Style::new() => write!(f, "Line::from(\"{}\")", s.content)?,
            [s] => write!(f, "Line::from({s:?})")?,
            spans => write!(f, "Line::from_iter({spans:?})")?,
        }
        self.style.debug_suffix(f)?;
        f.write_str(alignment_suffix(self.alignment))
    }
}
impl fmt::Debug for Text<'_> {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self.lines.as_slice() {
            [] => f.write_str("Text::default()")?,
            [line] => write!(f, "Text::from({line:?})")?,
            lines => write!(f, "Text::from_iter({lines:?})")?,
        }
        self.style.debug_suffix(f)?;
        f.write_str(alignment_suffix(self.alignment))
    }
}
