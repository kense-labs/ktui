// Borrowed, styled text. Raw content is a convenience alternative to a span list.
namespace ktui;

struct Span {
    content: const u8[:] = "",
    style:   Style       = Style { .. },
}

struct Line {
    spans:         const Span[:],
    content:       const u8[:] = "",
    style:         Style       = Style { .. },
    alignment:     Alignment   = Alignment.Left,
    has_alignment: bool        = false,
}

struct Text {
    lines:     const Line[:],
    content:   const u8[:] = "",
    style:     Style       = Style { .. },
    alignment: Alignment   = Alignment.Left,
}

fn span(content: const u8[:]) -> Span {
    let out = Span { content: content, .. };
    return out;
}
fn styled_span(content: const u8[:], style: Style) -> Span {
    let out = Span { content: content, style: style };
    return out;
}
fn raw_line(content: const u8[:]) -> Line {
    let out = Line { content: content, .. };
    return out;
}
fn styled_line(content: const u8[:], style: Style) -> Line {
    let out = Line { content: content, style: style, .. };
    return out;
}
fn spanned_line(spans: const Span[:]) -> Line {
    let out = Line { spans: spans, .. };
    return out;
}
fn aligned_line(line: Line, alignment: Alignment) -> Line {
    var out = line;
    out.alignment = alignment;
    out.has_alignment = true;
    return out;
}
fn raw_text(content: const u8[:]) -> Text {
    let out = Text { content: content, .. };
    return out;
}
fn text_from_lines(lines: const Line[:]) -> Text {
    let out = Text { lines: lines, .. };
    return out;
}
fn styled_text(text: Text, style: Style) -> Text {
    var out = text;
    out.style = style;
    return out;
}

fn contains_bytes(haystack: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > haystack.len { return false; }
    for i in 0..(haystack.len - needle.len + 1) {
        if haystack[i..i + needle.len] == needle { return true; }
    }
    return false;
}

fn line_width(line: Line) -> i64 {
    if line.spans.len == 0 { return string_width(line.content); }
    var width = 0;
    for part in line.spans { width += string_width(part.content); }
    return width;
}

fn text_width(text: Text) -> i64 {
    var widest = 0;
    if text.lines.len == 0 {
        each_split(text.content, '\n') { line_content =>
            let width = string_width(line_content);
            if width > widest { widest = width; }
        };
        return widest;
    }
    for line in text.lines {
        let width = line_width(line);
        if width > widest { widest = width; }
    }
    return widest;
}

fn text_height(text: Text) -> i64 {
    if text.lines.len > 0 { return text.lines.len; }
    if text.content.len == 0 { return 1; }
    var lines = 1;
    for byte in text.content { if byte == '\n' { lines++; } }
    return lines;
}

fn line_style(text_style: Style, line: Line) -> Style { text_style.patch(line.style) }

fn each_line_glyph<F>(line: Line, base: Style) {
    let inherited = base.patch(line.style);
    if line.spans.len == 0 {
        var at = 0;
        while at < line.content.len {
            let cp, len = utf8_decode(line.content, at);
            F(cp, inherited);
            at += len;
        }
        return;
    }
    for part in line.spans {
        let part_style = inherited.patch(part.style);
        var at = 0;
        while at < part.content.len {
            let cp, len = utf8_decode(part.content, at);
            F(cp, part_style);
            at += len;
        }
    }
}
