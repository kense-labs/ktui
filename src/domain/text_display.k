// Plain display drops styling. Span and Line flatten embedded line breaks,
// while Text inserts one LF between logical rows, including empty rows.
namespace ktui;

fn write_display(out: u8[>..]&, part: Span) {
    each_text_line(part.content) { s => out.append(s); };
}

fn write_display(out: u8[>..]&, line: Line) {
    if line.spans.len == 0 { write_display(out, span(line.content)); }
    for part in line.spans { write_display(out, part); }
}

fn write_display(out: u8[>..]&, text: Text) {
    if text.lines.len == 0 && !text.explicit_lines {
        var first = true;
        each_text_line(text.content) { s =>
            if !first { out.push('\n'); }
            first = false;
            out.append(s);
        };
    }
    for line, i in text.lines {
        if i > 0 { out.push('\n'); }
        write_display(out, line);
    }
}

fn write_display(out: u8[>..]&, mask: Masked) {
    for i in mask.count { push_utf8(out, mask.mask_char); }
}

fn write_display(out: u8[>..]&, doc: const OwnedText&) {
    for row, i in doc.lines {
        if i > 0 { out.push('\n'); }
        for part in doc.spans[row.first..doc.line_end(i)] {
            write_display(out, span(doc.bytes[part.start..part.end]));
        }
    }
}

fn write_display<T>(out: u8[>..]&, source: T) { format(out, source); }

fn default_display<T>(out: u8[>..]&, source: T) { write_display(out, source); }

fn display(doc: const OwnedText&) -> u8[>..] {
    var out: u8[>..] = [];
    write_display(out, doc);
    return out;
}
fn to_span<F>(doc: const OwnedText&) {
    let bytes = display(doc);
    F(span(bytes));
}
fn to_line<F>(doc: const OwnedText&) {
    let bytes = display(doc);
    F(raw_line(bytes));
}
fn to_text<F>(doc: const OwnedText&) {
    let bytes = display(doc);
    F(raw_text(bytes));
}

fn display<T>(source: T) -> u8[>..] { display(source, default_display) }
fn to_span<T, F>(source: T) { to_span(source, default_display, F); }
fn to_line<T, F>(source: T) { to_line(source, default_display, F); }
fn to_text<T, F>(source: T) { to_text(source, default_display, F); }

// Supply a writer for application-defined types. The writer appends to an
// empty buffer and the consumer borrows it for one call.
fn display<T, W>(source: T) -> u8[>..] {
    var out: u8[>..] = [];
    W(out, source);
    return out;
}

fn to_span<T, W, F>(source: T) {
    let bytes = display(source, W);
    F(span(bytes));
}

fn to_line<T, W, F>(source: T) {
    let bytes = display(source, W);
    F(raw_line(bytes));
}

fn to_text<T, W, F>(source: T) {
    let bytes = display(source, W);
    F(raw_text(bytes));
}
