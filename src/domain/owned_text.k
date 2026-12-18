// Mutable text stores offsets, never slices into growable arrays. A read
// builds borrowed descriptors for the duration of the caller's callback.
namespace ktui;

struct OwnedLine {
    first:         i64,
    style:         Style     = Style { .. },
    alignment:     Alignment = Alignment.Left,
    has_alignment: bool      = false,
}

struct OwnedSpan { start: i64, end: i64, style: Style }

root struct OwnedText {
    style:     Style          = Style { .. },
    alignment: Alignment      = Alignment.Left,
    lines:     OwnedLine[>..] = [],
    spans:     OwnedSpan[>..] = [],
    bytes:     u8[>..]        = [],
}

fn clear(doc: OwnedText&) {
    doc.lines.clear();
    doc.spans.clear();
    doc.bytes.clear();
    doc.style = Style { .. };
    doc.alignment = Alignment.Left;
}

fn push_span(doc: OwnedText&, part: Span) {
    if doc.lines.len == 0 { doc.lines.push(OwnedLine { first: 0, .. }); }
    let start = doc.bytes.len;
    doc.bytes.append(part.content);
    doc.spans.push(OwnedSpan { start, doc.bytes.len, part.style });
}

fn push_line(doc: OwnedText&, line: Line) {
    doc.lines.push(OwnedLine { doc.spans.len, line.style, line.alignment, line.has_alignment });
    if line.spans.len > 0 {
        for part in line.spans { doc.push_span(part); }
    } else if line.content.len > 0 {
        // Line::raw flattens multiple input lines into separate spans.
        each_text_line(line.content) { s => doc.push_span(span(s)); };
    }
}

fn append_owned(part: Span, doc: OwnedText&) {
    doc.push_span(part);
}

fn append_owned(line: Line, doc: OwnedText&) {
    doc.push_line(line);
}

fn append_owned(text: Text, doc: OwnedText&) {
    doc.style = text.style;
    doc.alignment = text.alignment;
    if text.lines.len == 0 && !text.explicit_lines {
        each_text_line(text.content) { s => doc.push_line(raw_line(s)); };
    }
    for line in text.lines { doc.push_line(line); }
}

fn line_end(doc: const OwnedText&, row: i64) -> i64 {
    assert(row >= 0 && row < doc.lines.len);
    if row + 1 < doc.lines.len { doc.lines[row + 1].first } else { doc.spans.len }
}

fn line_spans_mut(doc: OwnedText&, row: i64) -> OwnedSpan[:] {
    let end = doc.line_end(row);
    doc.spans[doc.lines[row].first..end]
}

fn lines_mut(doc: OwnedText&) -> OwnedLine[:] { doc.lines[..] }

// Clip before adding to keep very large offsets and counts in range.
// Row and span indices in the borrowed view start at zero.
fn with_text_window<F>(doc: const OwnedText&, first: i64, count: i64) {
    let start = if first < 0 { 0 } else if first > doc.lines.len { doc.lines.len } else { first };
    let available = doc.lines.len - start;
    let take = if count < 0 { 0 } else if count > available { available } else { count };
    let stop = start + take;
    let base = if start < doc.lines.len { doc.lines[start].first } else { doc.spans.len };
    let end = if stop < doc.lines.len { doc.lines[stop].first } else { doc.spans.len };
    var spans: Span[>..] = [];
    for part in doc.spans[base..end] {
        spans.push(styled_span(doc.bytes[part.start..part.end], part.style));
    }
    var lines: Line[>..] = [];
    for i in start..stop {
        let row = doc.lines[i];
        lines.push(Line { spans: spans[row.first - base..doc.line_end(i) - base], style: row.style,
            alignment: row.alignment, has_alignment: row.has_alignment, .. });
    }
    F(text_from_lines(lines).styled_text(doc.style).aligned_text(doc.alignment));
}

fn with_text<F>(doc: const OwnedText&) {
    doc.with_text_window(0, doc.lines.len, F);
}

// A source view may borrow this document. Finish reading it before
// replacing the backing arrays.
fn into_owned<T>(source: T, doc: OwnedText&) {
    if doc.lines.len == 0 {
        doc.style = Style { .. };
        doc.alignment = Alignment.Left;
        source.append_owned(doc);
        return;
    }
    var copy = OwnedText { .. };
    source.append_owned(copy);
    doc.clear();
    doc.style = copy.style;
    doc.alignment = copy.alignment;
    doc.lines.append(copy.lines);
    doc.spans.append(copy.spans);
    doc.bytes.append(copy.bytes);
}

// Replacing a span keeps bytes packed, even if the new text is shorter.
// Copy before changing the backing storage so the source may be a view
// of another span in this document.
fn replace_span(doc: OwnedText&, row: i64, column: i64, part: Span) -> bool {
    if row < 0 || row >= doc.lines.len || column < 0 { return false; }
    let first = doc.lines[row].first;
    if column >= doc.line_end(row) - first { return false; }
    let index = first + column;
    let old = doc.spans[index];
    let delta = part.content.len - (old.end - old.start);
    var next: u8[>..] = [];
    next.append(doc.bytes[..old.start]);
    next.append(part.content);
    next.append(doc.bytes[old.end..]);
    doc.spans[index] = OwnedSpan { old.start, old.end + delta, part.style };
    doc.bytes.clear();
    doc.bytes.append(next);
    if delta != 0 {
        for i in (index + 1)..doc.spans.len {
            doc.spans[i].start += delta;
            doc.spans[i].end += delta;
        }
    }
    true
}

fn push_span(doc: OwnedText&, content: const u8[:]) { doc.push_span(span(content)); }
fn push_line(doc: OwnedText&, content: const u8[:]) { doc.push_line(raw_line(content)); }
