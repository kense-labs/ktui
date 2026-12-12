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
    // An explicit empty line list has height zero. Raw "" has one line.
    explicit_lines: bool = false,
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
    let out = Text { lines: lines, explicit_lines: true, .. };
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

fn printable_ascii(s: const u8[:]) -> bool {
    for b in s { if b < 32 || b > 126 { return false; } }
    true
}

// Each control character (or CRLF pair) occupies one logical column for
// span alignment. Rendering filters control graphemes out of terminal output.
fn control_cluster(s: const u8[:], at: i64) -> bool {
    let b = s[at];
    return b < 32 || b == 127 || (b == 194 && at+1 < s.len && s[at+1] >= 128 && s[at+1] <= 159);
}
fn span_width(part: Span) -> i64 {
    if printable_ascii(part.content) { return part.content.len; }
    var total = 0;
    var at = 0;
    while at < part.content.len {
        let next,width = next_grapheme(part.content,at);
        total += if control_cluster(part.content,at) { 1 } else { width };
        at = next;
    }
    total
}
fn line_width(line: Line) -> i64 {
    if line.spans.len == 0 {
        var total = 0;
        each_text_line(line.content) { s => total += span(s).span_width(); };
        return total;
    }
    var width = 0;
    for part in line.spans { width += part.span_width(); }
    return width;
}

// Like Rust str::lines, consume CRLF and omit a final terminator.
fn each_text_line<F>(content: const u8[:]) {
    each_text_line(content,if content.len == 0 { 1 } else { content.len },F);
}

fn each_text_line<F>(content: const u8[:], limit: i64) {
    if limit <= 0 { return; }
    var remaining = limit;
    var start = 0;
    for ch,i in content {
        if ch == '\n' {
            let end = if i > start && content[i-1] == '\r' { i-1 } else { i };
            F(content[start..end]);
            remaining--;
            if remaining == 0 { return; }
            start = i+1;
        }
    }
    if start < content.len || content.len == 0 { F(content[start..]); }
}

fn text_width(text: Text) -> i64 {
    var widest = 0;
    if text.lines.len == 0 {
        each_text_line(text.content) { line_content =>
            let width = span(line_content).span_width();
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
    if text.lines.len > 0 || text.explicit_lines { return text.lines.len; }
    if text.content.len == 0 { return 1; }
    var lines = if text.content[text.content.len-1] == '\n' { 0 } else { 1 };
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

// Retain only the number of Unicode scalars and the replacement character.
struct Masked { count: i64, mask_char: u32 }

fn masked(content: const u8[:], mask_char: u32 = '*') -> Masked {
    var at = 0;
    var count = 0;
    while at < content.len {
        let _, size = utf8_decode(content, at);
        at += size;
        count++;
    }
    return Masked { count: count, mask_char: mask_char };
}

fn value(mask: Masked) -> u8[>..] {
    var out: u8[>..] = [];
    for i in mask.count { push_utf8(out, mask.mask_char); }
    return out;
}

struct StyledGrapheme { symbol: const u8[:], style: Style }
fn each_styled_grapheme<F>(part: Span, base: Style) {
    let st = base.patch(part.style);
    var at = 0;
    while at < part.content.len {
        let end,width = next_grapheme(part.content,at);
        let symbol = part.content[at..end];
        if !control_cluster(part.content,at) { F(StyledGrapheme { symbol,st }); }
        at = end;
    }
}
fn each_styled_grapheme<F>(line: Line, base: Style) {
    let st = base.patch(line.style);
    if line.spans.len == 0 {
        each_text_line(line.content) { s => span(s).each_styled_grapheme(st,F); };
    }
    for part in line.spans { part.each_styled_grapheme(st,F); }
}

fn aligned_text(text: Text, alignment: Alignment) -> Text {
    var out = text;
    out.alignment = alignment;
    out
}
fn patch_style(part: Span, st: Style) -> Span {
    styled_span(part.content,part.style.patch(st))
}
fn patch_style(line: Line, st: Style) -> Line {
    var out = line;
    out.style = line.style.patch(st);
    out
}
fn patch_style(text: Text, st: Style) -> Text {
    text.styled_text(text.style.patch(st))
}
fn reset_style(part: Span) -> Span { part.patch_style(reset_style()) }
fn reset_style(line: Line) -> Line { line.patch_style(reset_style()) }
fn reset_style(text: Text) -> Text { text.patch_style(reset_style()) }

fn into_single_line(s: const u8[:]) -> const u8[:], bool {
    var end = s.len;
    if end > 0 && s[end-1] == '\n' {
        end--;
        if end > 0 && s[end-1] == '\r' { end--; }
    }
    for i in end { if s[i] == '\n' { return s,false; } }
    return s[..end],true;
}

fn is_whitespace(g: StyledGrapheme) -> bool {
    if g.symbol == "​" { return true; } // U+200B
    if g.symbol == " " { return false; } // U+00A0
    var i = 0;
    while i < g.symbol.len {
        let cp, n = utf8_decode(g.symbol,i);
        if !((cp >= 9 && cp <= 13) || cp == 32 || cp == 0x85 || cp == 0xA0 || cp == 0x1680 ||
            (cp >= 0x2000 && cp <= 0x200A) || cp == 0x2028 || cp == 0x2029 ||
            cp == 0x202F || cp == 0x205F || cp == 0x3000) { return false; }
        i += n;
    }
    return true;
}
