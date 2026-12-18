import ktui from "..";

fn main() {
    // Rust retains Rc results in the caller's thread-local cache.
    ktui::init_layout_cache(0);
}

// Header: x, y, width, height, horizontal/vertical margin, direction,
// flex, signed spacing. Followed by triples (tag, value, denominator).
export fn ktui_layout(data: const i64[:], output: u16[:]) -> i64 {
    if data.len < 9 || data.len % 3 != 0 { return -1; }
    let n = (data.len - 9) / 3;
    if output.len != 4 * (2 * n + 1) { return -2; }
    var cs: ktui::Constraint[>..] = [];
    for i in n {
        let index = 9 + 3 * i;
        let tag = data[index];
        let a = data[index + 1];
        let b = data[index + 2];
        if tag == 0 { cs.push(ktui::length(a)); }
        else if tag == 1 { cs.push(ktui::percentage(a)); }
        else if tag == 2 { cs.push(ktui::ratio(a, b)); }
        else if tag == 3 { cs.push(ktui::constraint_min(a)); }
        else if tag == 4 { cs.push(ktui::constraint_max(a)); }
        else if tag == 5 { cs.push(ktui::fill(a)); }
        else { return -3; }
    }
    let modes = [ktui::Flex.Start, ktui::Flex.End, ktui::Flex.Center, ktui::Flex.SpaceBetween,
        ktui::Flex.SpaceAround, ktui::Flex.SpaceEvenly, ktui::Flex.Legacy];
    if data[7] < 0 || data[7] >= modes.len { return -4; }
    let area = ktui::rect(data[0], data[1], data[2], data[3]);
    let spec = ktui::Layout {
        direction:   if data[6] == 0 { ktui::Direction.Horizontal } else { ktui::Direction.Vertical },
        constraints: cs,
        margin:      ktui::Margin { data[4] as u16, data[5] as u16 },
        flex:        modes[data[7]], spacing: data[8],
    };
    let panes, gaps = spec.split_with_spacers(area);
    if panes.len != n || gaps.len != n + 1 { return -5; }
    for i in (2 * n + 1) {
        let r = if i < n { panes[i] } else { gaps[i - n] };
        output[4 * i] = r.x;
        output[4 * i + 1] = r.y;
        output[4 * i + 2] = r.width;
        output[4 * i + 3] = r.height;
    }
    return 0;
}

// Each UTF-8 cluster consumes at least one byte. A buffer sized to the
// byte count therefore holds all exclusive ends, including control clusters.
export fn ktui_measure(text: const u8[:], ends: i64[:]) -> i64 {
    if ends.len == 0 { return ktui::span(text).span_width(); }
    if ends.len < text.len { return -1; }
    var at = 0;
    var count = 0;
    while at < text.len {
        let next, _ = ktui::next_grapheme(text, at);
        ends[count] = next;
        count++;
        at = next;
    }
    return count;
}

// Packed Rust frames use the existing style record, followed by two
// policy bytes, a little-endian forced width, byte length and UTF-8 bytes.
fn unpack_frame(data: const u8[:], frame: ktui::Buffer&) -> bool {
    frame.literal_skip = true;
    var at = 0;
    for i in frame.area.area() {
        if data.len - at < 24 { return false; }
        let style, ok = ktui::style_from_record(data[at..at + 16]);
        if !ok { return false; }
        let tag = data[at + 16];
        let flags = data[at + 17];
        let skip = (flags & 1) != 0;
        let width = (data[at + 18] as i64) + 256 * (data[at + 19] as i64);
        var size = 0;
        for j in 4 { size = size * 256 + data[at + 23 - j]; }
        at += 24;
        if size > data.len - at { return false; }
        frame.store_symbol(i, data[at..at + size]);
        at += size;
        var policy = ktui::CellDiffOption.None;
        if tag == 1 { policy = ktui::CellDiffOption.Skip; }
        else if tag == 2 { policy = ktui::CellDiffOption.AlwaysUpdate; }
        else if tag == 3 && width > 0 { policy = ktui::CellDiffOption.ForcedWidth { width: width as u16 }; }
        else if tag != 0 { return false; }
        frame.content[i].style = style;
        frame.content[i].style.add_modifier |= ((flags & 0xe0) as u16) << 8;
        frame.content[i].diff_option = policy;
        frame.content[i].skip = skip;
    }
    return at == data.len;
}

export fn ktui_frame_diff(width: i64, height: i64, previous: const u8[:],
                          current: const u8[:], indices: i64[:]) -> i64 {
    if width < 1 || height < 1 || width > 65535 || height > 65535 { return -1; }
    let count = width * height;
    if indices.len != count || previous.len < count * 24 || current.len < count * 24 { return -2; }
    let area = ktui::rect(0, 0, width, height);
    var before = ktui::buffer(area);
    var after = ktui::buffer(area);
    if !unpack_frame(previous, before) || !unpack_frame(current, after) { return -3; }
    var used = 0;
    before.each_diff(after) { update =>
        if used < indices.len { indices[used] = (update.y as i64) * width + update.x; }
        used++;
    };
    return used;
}

// Each result is an offset into the Unicode box drawing block. Rust can
// then borrow a static str without keeping any K allocations alive.
export fn ktui_box_merges(out: u8[:]) -> i64 {
    if out.len != 128 + 2 * 128 * 128 { return -1; }
    for i in 128 {
        let a, valid = ktui::border_parts((0x2500 + i) as u32);
        out[i] = if valid { 1 } else { 0 };
        if !valid { continue; }
        for j in 128 {
            let b, other = ktui::border_parts((0x2500 + j) as u32);
            if !other { continue; }
            for mode, k in [ktui::MergeStrategy.Exact, ktui::MergeStrategy.Fuzzy] {
                let parts = ktui::merge_border_parts(
                    ktui::BorderParts { a[0], a[1], a[2], a[3] },
                    ktui::BorderParts { b[0], b[1], b[2], b[3] }, mode);
                let cp, ok = ktui::codepoint_for_border(parts);
                out[128 + (128 * k + i) * 128 + j] = if ok { (cp - 0x2500) as u8 } else { j as u8 };
            }
        }
    }
    return 0;
}

// The low 16 bits carry the display width. Bit 16 marks a breakable
// separator. Only ranges cross back to the caller, which owns the text.
export fn ktui_wrap_ranges(width: i64, trim: i64, tokens: const i64[:], output: i64[:]) -> i64 {
    if width < 1 || width > 65535 { return -1; }
    var glyphs: ktui::Glyph[>..] = [];
    for token in tokens {
        let size = token & 65535;
        if token < 0 || token > 131071 || size > width { return -2; }
        glyphs.push(ktui::Glyph { width: size, is_whitespace: token >= 65536, .. });
    }
    let rows = ktui::wrap_glyphs(glyphs, width, trim != 0, true);
    if rows.len > output.len / 2 { return -3; }
    for row, i in rows {
        output[2 * i] = row.start;
        output[2 * i + 1] = row.end;
    }
    return rows.len;
}
