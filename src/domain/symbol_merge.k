// Box Drawing symbols decomposed into right/up/left/down line styles.
namespace ktui;

enum MergeStrategy { Replace, Exact, Fuzzy }

let LINE_NOTHING:              u8 = 0;
let LINE_PLAIN:                u8 = 1;
let LINE_ROUNDED:              u8 = 2;
let LINE_DOUBLE:               u8 = 3;
let LINE_THICK:                u8 = 4;
let LINE_DOUBLE_DASH:          u8 = 5;
let LINE_DOUBLE_DASH_THICK:    u8 = 6;
let LINE_TRIPLE_DASH:          u8 = 7;
let LINE_TRIPLE_DASH_THICK:    u8 = 8;
let LINE_QUADRUPLE_DASH:       u8 = 9;
let LINE_QUADRUPLE_DASH_THICK: u8 = 10;

struct BorderParts { right: u8, up: u8, left: u8, down: u8 }

fn border_parts(cp: u32) -> u8[4], bool {
    let parts: u8[4] = match cp {
        0x2500 => [1, 0, 1, 0],
        0x2501 => [4, 0, 4, 0],
        0x2502 => [0, 1, 0, 1],
        0x2503 => [0, 4, 0, 4],
        0x2504 => [7, 0, 7, 0],
        0x2505 => [8, 0, 8, 0],
        0x2506 => [0, 7, 0, 7],
        0x2507 => [0, 8, 0, 8],
        0x2508 => [9, 0, 9, 0],
        0x2509 => [10, 0, 10, 0],
        0x250A => [0, 9, 0, 9],
        0x250B => [0, 10, 0, 10],
        0x250C => [1, 0, 0, 1],
        0x250D => [4, 0, 0, 1],
        0x250E => [1, 0, 0, 4],
        0x250F => [4, 0, 0, 4],
        0x2510 => [0, 0, 1, 1],
        0x2511 => [0, 0, 4, 1],
        0x2512 => [0, 0, 1, 4],
        0x2513 => [0, 0, 4, 4],
        0x2514 => [1, 1, 0, 0],
        0x2515 => [4, 1, 0, 0],
        0x2516 => [1, 4, 0, 0],
        0x2517 => [4, 4, 0, 0],
        0x2518 => [0, 1, 1, 0],
        0x2519 => [0, 1, 4, 0],
        0x251A => [0, 4, 1, 0],
        0x251B => [0, 4, 4, 0],
        0x251C => [1, 1, 0, 1],
        0x251D => [4, 1, 0, 1],
        0x251E => [1, 4, 0, 1],
        0x251F => [1, 1, 0, 4],
        0x2520 => [1, 4, 0, 4],
        0x2521 => [4, 4, 0, 1],
        0x2522 => [4, 1, 0, 4],
        0x2523 => [4, 4, 0, 4],
        0x2524 => [0, 1, 1, 1],
        0x2525 => [0, 1, 4, 1],
        0x2526 => [0, 4, 1, 1],
        0x2527 => [0, 1, 1, 4],
        0x2528 => [0, 4, 1, 4],
        0x2529 => [0, 4, 4, 1],
        0x252A => [0, 1, 4, 4],
        0x252B => [0, 4, 4, 4],
        0x252C => [1, 0, 1, 1],
        0x252D => [1, 0, 4, 1],
        0x252E => [4, 0, 1, 1],
        0x252F => [4, 0, 4, 1],
        0x2530 => [1, 0, 1, 4],
        0x2531 => [1, 0, 4, 4],
        0x2532 => [4, 0, 1, 4],
        0x2533 => [4, 0, 4, 4],
        0x2534 => [1, 1, 1, 0],
        0x2535 => [1, 1, 4, 0],
        0x2536 => [4, 1, 1, 0],
        0x2537 => [4, 1, 4, 0],
        0x2538 => [1, 4, 1, 0],
        0x2539 => [1, 4, 4, 0],
        0x253A => [4, 4, 1, 0],
        0x253B => [4, 4, 4, 0],
        0x253C => [1, 1, 1, 1],
        0x253D => [1, 1, 4, 1],
        0x253E => [4, 1, 1, 1],
        0x253F => [4, 1, 4, 1],
        0x2540 => [1, 4, 1, 1],
        0x2541 => [1, 1, 1, 4],
        0x2542 => [1, 4, 1, 4],
        0x2543 => [1, 4, 4, 1],
        0x2544 => [4, 4, 1, 1],
        0x2545 => [1, 1, 4, 4],
        0x2546 => [4, 1, 1, 4],
        0x2547 => [4, 4, 4, 1],
        0x2548 => [4, 1, 4, 4],
        0x2549 => [1, 4, 4, 4],
        0x254A => [4, 4, 1, 4],
        0x254B => [4, 4, 4, 4],
        0x254C => [5, 0, 5, 0],
        0x254D => [6, 0, 6, 0],
        0x254E => [0, 5, 0, 5],
        0x254F => [0, 6, 0, 6],
        0x2550 => [3, 0, 3, 0],
        0x2551 => [0, 3, 0, 3],
        0x2552 => [3, 0, 0, 1],
        0x2553 => [1, 0, 0, 3],
        0x2554 => [3, 0, 0, 3],
        0x2555 => [0, 0, 3, 1],
        0x2556 => [0, 0, 1, 3],
        0x2557 => [0, 0, 3, 3],
        0x2558 => [3, 1, 0, 0],
        0x2559 => [1, 3, 0, 0],
        0x255A => [3, 3, 0, 0],
        0x255B => [0, 1, 3, 0],
        0x255C => [0, 3, 1, 0],
        0x255D => [0, 3, 3, 0],
        0x255E => [3, 1, 0, 1],
        0x255F => [1, 3, 0, 3],
        0x2560 => [3, 3, 0, 3],
        0x2561 => [0, 1, 3, 1],
        0x2562 => [0, 3, 1, 3],
        0x2563 => [0, 3, 3, 3],
        0x2564 => [3, 0, 3, 1],
        0x2565 => [1, 0, 1, 3],
        0x2566 => [3, 0, 3, 3],
        0x2567 => [3, 1, 3, 0],
        0x2568 => [1, 3, 1, 0],
        0x2569 => [3, 3, 3, 0],
        0x256A => [3, 1, 3, 1],
        0x256B => [1, 3, 1, 3],
        0x256C => [3, 3, 3, 3],
        0x256D => [2, 0, 0, 2],
        0x256E => [0, 0, 2, 2],
        0x256F => [0, 2, 2, 0],
        0x2570 => [2, 2, 0, 0],
        0x2574 => [0, 0, 1, 0],
        0x2575 => [0, 1, 0, 0],
        0x2576 => [1, 0, 0, 0],
        0x2577 => [0, 0, 0, 1],
        0x2578 => [0, 0, 4, 0],
        0x2579 => [0, 4, 0, 0],
        0x257A => [4, 0, 0, 0],
        0x257B => [0, 0, 0, 4],
        0x257C => [4, 0, 1, 0],
        0x257D => [0, 1, 0, 4],
        0x257E => [1, 0, 4, 0],
        0x257F => [0, 4, 0, 1],
        _ => { return [0, 0, 0, 0], false; },
    };
    return parts, true;
}

fn merged_line(previous: u8, next: u8) -> u8 { if next == LINE_NOTHING { previous } else { next } }
fn border_has_style(parts: BorderParts, style: u8) -> bool {
    parts.right == style || parts.up == style || parts.left == style || parts.down == style
}
fn replace_border_style(parts: BorderParts, from: u8, to: u8) -> BorderParts {
    BorderParts {
        right: if parts.right == from { to } else { parts.right },
        up:    if parts.up == from { to } else { parts.up },
        left:  if parts.left == from { to } else { parts.left },
        down:  if parts.down == from { to } else { parts.down },
    }
}
fn is_straight_border(parts: BorderParts) -> bool {
    parts.up == parts.down && parts.left == parts.right &&
        (parts.up == LINE_NOTHING || parts.left == LINE_NOTHING)
}
fn is_corner_border(parts: BorderParts) -> bool {
    (parts.up == parts.right && parts.down == LINE_NOTHING && parts.left == LINE_NOTHING) ||
    (parts.right == parts.down && parts.up == LINE_NOTHING && parts.left == LINE_NOTHING) ||
    (parts.down == parts.left && parts.up == LINE_NOTHING && parts.right == LINE_NOTHING) ||
    (parts.up == parts.left && parts.down == LINE_NOTHING && parts.right == LINE_NOTHING)
}
fn codepoint_for_border(parts: BorderParts) -> u32, bool {
    let raw = [parts.right, parts.up, parts.left, parts.down];
    for cp in 0x2500..0x2571 {
        let candidate, ok = border_parts(cp as u32);
        if ok && candidate == raw { return cp as u32, true; }
    }
    for cp in 0x2574..0x2580 {
        let candidate, ok = border_parts(cp as u32);
        if ok && candidate == raw { return cp as u32, true; }
    }
    return 0, false;
}

fn merge_border_parts(previous: BorderParts, next: BorderParts, strategy: MergeStrategy) -> BorderParts {
    if strategy == MergeStrategy.Replace { return next; }
    var merged = BorderParts {
        right: merged_line(previous.right, next.right), up: merged_line(previous.up, next.up),
        left:  merged_line(previous.left, next.left), down: merged_line(previous.down, next.down),
    };
    if strategy == MergeStrategy.Exact { return merged; }
    if !merged.is_straight_border() {
        merged = merged.replace_border_style(LINE_DOUBLE_DASH, LINE_PLAIN)
            .replace_border_style(LINE_TRIPLE_DASH, LINE_PLAIN)
            .replace_border_style(LINE_QUADRUPLE_DASH, LINE_PLAIN)
            .replace_border_style(LINE_DOUBLE_DASH_THICK, LINE_THICK)
            .replace_border_style(LINE_TRIPLE_DASH_THICK, LINE_THICK)
            .replace_border_style(LINE_QUADRUPLE_DASH_THICK, LINE_THICK);
    }
    if !merged.is_corner_border() { merged = merged.replace_border_style(LINE_ROUNDED, LINE_PLAIN); }
    if merged.border_has_style(LINE_DOUBLE) && merged.border_has_style(LINE_THICK) {
        if next.border_has_style(LINE_DOUBLE) { merged = merged.replace_border_style(LINE_THICK, LINE_DOUBLE); }
        else { merged = merged.replace_border_style(LINE_DOUBLE, LINE_THICK); }
    }
    let cp, representable = codepoint_for_border(merged);
    if !representable {
        if next.border_has_style(LINE_DOUBLE) { merged = merged.replace_border_style(LINE_PLAIN, LINE_DOUBLE); }
        else { merged = merged.replace_border_style(LINE_DOUBLE, LINE_PLAIN); }
    }
    return merged;
}

fn merge_symbols(previous: const u8[:], next: const u8[:], strategy: MergeStrategy) -> u8[>..] {
    var out: u8[>..] = [];
    if strategy == MergeStrategy.Replace { out.append(next); return out; }
    if previous.len == 0 || next.len == 0 { out.append(next); return out; }
    let previous_cp, previous_len = utf8_decode(previous, 0);
    let next_cp, next_len = utf8_decode(next, 0);
    if previous_len != previous.len || next_len != next.len { out.append(next); return out; }
    let old_parts, old_ok = border_parts(previous_cp);
    let new_parts, new_ok = border_parts(next_cp);
    if !old_ok && new_ok { out.append(previous); return out; }
    if !new_ok { out.append(next); return out; }
    let merged = merge_border_parts(BorderParts { old_parts[0], old_parts[1], old_parts[2], old_parts[3] },
        BorderParts { new_parts[0], new_parts[1], new_parts[2], new_parts[3] }, strategy);
    let cp, ok = codepoint_for_border(merged);
    if ok { push_utf8(out, cp); } else { out.append(next); }
    return out;
}

fn merge_cell_symbol(target: Cell&, next: const u8[:], strategy: MergeStrategy) {
    if next.len == 0 { return; }
    let next_cp, next_len = utf8_decode(next, 0);
    let next_parts, next_is_border = border_parts(next_cp);
    if target.symbol == " " && next_is_border && next_len == next.len {
        var inline: u8[..CELL_SYMBOL_CAP] = "";
        inline.append(next);
        target.symbol = inline;
        target.skip = false;
        return;
    }
    let merged = merge_symbols(target.symbol, next, strategy);
    target.extra = 0;
    target.chunks = 0;
    target.extended_width = 0;
    var inline: u8[..CELL_SYMBOL_CAP] = "";
    inline.append(merged);
    target.symbol = inline;
    target.skip = false;
}

fn merge_buffer_symbol(buf: Buffer&, x: i64, y: i64, next: const u8[:], strategy: MergeStrategy) {
    if !buf.in_bounds(x, y) { return; }
    buf.clear_wide_around(x, y);
    let index = buf.index_of(x, y);
    if next.len > CELL_SYMBOL_CAP || buf.content[index].chunks > 0 {
        let existing = buf.symbol_at(x, y);
        let merged = merge_symbols(existing, next, strategy);
        buf.set_symbol(x, y, merged);
    } else {
        buf.content[index].merge_cell_symbol(next, strategy);
    }
}
