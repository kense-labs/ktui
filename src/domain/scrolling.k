// Visible item ranges and scroll positions. Measure returns content and occupied height.
namespace ktui;

fn items_span_height(heights: const i64[:], margins: const i64[:], start: i64, end: i64) -> i64 {
    if start > end || heights.len == 0 { return 0; }
    var total = 0;
    for i in start..(end + 1) {
        total += heights[i];
        if i < end && i < margins.len { total += margins[i]; }
    }
    return total;
}

fn compute_scroll_offset(heights: const i64[:], margins: const i64[:], selected: i64,
    current_offset: i64, max_height: i64, scroll_padding: i64) -> i64 {
    let count = heights.len;
    if count == 0 { return 0; }
    var offset = current_offset;
    if offset < 0 { offset = 0; }
    if offset >= count { offset = count - 1; }
    if selected < 0 || max_height <= 0 { return offset; }
    let sel = if selected >= count { count - 1 } else { selected };
    // Legacy height-array API counts margins between entries only.
    if sel < offset { offset = sel; }
    var total = items_span_height(heights, margins, offset, sel);
    while offset < sel && total > max_height {
        total -= heights[offset];
        if offset < margins.len { total -= margins[offset]; }
        offset++;
    }
    if scroll_padding <= 0 { return offset; }
    if sel - offset < scroll_padding {
        while offset > 0 && sel - offset < scroll_padding {
            total += heights[offset - 1];
            if offset - 1 < margins.len { total += margins[offset - 1]; }
            if total > max_height { break; }
            offset--;
        }
    } else {
        let bottom = if scroll_padding < count - sel { sel + scroll_padding } else { count - 1 };
        total = items_span_height(heights, margins, offset, bottom);
        while offset < sel && total > max_height {
            total -= heights[offset];
            if offset < margins.len { total -= margins[offset]; }
            offset++;
        }
    }
    return offset;
}

fn measured_bounds<W, Measure>(items: const W[:], selected: i64, offset: i64, capacity: i64,
     padding: i64, is_table: bool, partial: bool) -> i64, i64 {
    if items.len == 0 { return 0, 0; }
    assert(selected < items.len);
    let last = items.len - 1;
    var first = if offset < 0 { 0 } else if offset > last { last } else { offset };
    if is_table && selected >= 0 && selected < first { first = selected; }
    var end = first;
    var used = 0;
    while end < items.len {
        let base, full = Measure(items[end]);
        if used + base > capacity { break; }
        used += full;
        end++;
    }
    var target = selected;
    if selected >= 0 && padding > 0 {
        // Grow a symmetric neighbourhood until the next ring no longer fits.
        let base, full = Measure(items[selected]);
        var total = full;
        var lo = selected;
        var hi = selected;
        for radius in padding {
            if lo == 0 && hi == last { break; }
            if lo > 0 {
                let h, cost = Measure(items[lo - 1]);
                total += cost;
            }
            if hi < last {
                let h, cost = Measure(items[hi + 1]);
                total += cost;
            }
            if total > capacity { break; }
            if lo > 0 { lo--; }
            if hi < last { hi++; }
        }
        if hi >= end { target = hi; }
        else if lo < first { target = lo; }
    }
    if target >= end {
        // Jump directly to the longest fitting suffix ending at the target.
        let lower = first;
        end = target + 1;
        first = end;
        used = 0;
        while first > lower {
            let h, cost = Measure(items[first - 1]);
            if used + cost > capacity { break; }
            first--;
            used += cost;
        }
        if first > target { first = target; end = target; }
    } else if target >= 0 && target < first {
        let upper = end;
        first = target;
        end = first;
        used = 0;
        while end < upper {
            let h, cost = Measure(items[end]);
            if used + cost > capacity { break; }
            used += cost;
            end++;
        }
    }
    if partial && used < capacity && end < items.len { end++; }
    return first, end;
}

enum ScrollDirection { Forward, Backward }
struct ScrollbarState {
    content_length:          u64,
    position:                u64 = 0,
    viewport_content_length: u64 = 0,
}

fn scrollbar_state(content_length: u64) -> ScrollbarState {
    ScrollbarState { content_length: content_length, .. }
}
fn scrollbar_end(state: const ScrollbarState&) -> u64 {
    if state.content_length == 0 { return 0; }
    if state.viewport_content_length > 0 {
        let visible = if state.viewport_content_length < state.content_length { state.viewport_content_length } else { state.content_length };
        return state.content_length - visible;
    }
    return state.content_length - 1;
}
fn set_scroll_position(state: ScrollbarState&, position: u64) {
    let end = state.scrollbar_end();
    state.position = if position > end { end } else { position };
}
fn with_scroll_position(state: ScrollbarState, position: u64) -> ScrollbarState {
    var out = state;
    out.position = position;
    return out;
}
fn with_scroll_viewport(state: ScrollbarState, viewport_length: u64) -> ScrollbarState {
    var out = state;
    out.viewport_content_length = viewport_length;
    return out;
}
fn next_scroll(state: ScrollbarState&) {
    let end = state.scrollbar_end();
    if state.position < end { state.position++; } else { state.position = end; }
}
fn previous_scroll(state: ScrollbarState&) { if state.position > 0 { state.position--; } }
fn first_scroll(state: ScrollbarState&) { state.position = 0; }
fn last_scroll(state: ScrollbarState&) { state.position = state.scrollbar_end(); }
fn is_at_scroll_end(state: const ScrollbarState&) -> bool { state.position >= state.scrollbar_end() }
fn scroll(state: ScrollbarState&, direction: ScrollDirection) {
    if direction == ScrollDirection.Forward { state.next_scroll(); } else { state.previous_scroll(); }
}

// Round value * scale / (a + b) without overflowing at u64::MAX.
// Compare half-cell boundaries using base 2^32 limbs. Scale fits in u16.
fn scroll_ratio(value: u64, scale: i64, a: u64, b: u64) -> i64 {
    return scaled_ratio(value, scale, a, b, 1);
}

// Half-cell comparison for rounding, exact boundary for truncation.
// The largest scale is 65535 rows times 65535 levels for custom symbols.
fn scaled_ratio(value: u64, scale: i64, a: u64, b: u64, round_half: i64) -> i64 {
    let mask: u64 = 4294967295;
    let multiplier = if round_half == 0 { 1 } else { 2 };
    let factor = (scale * multiplier) as u64;
    let low = (value & mask) * factor;
    let high = (value >> 32) * factor + (low >> 32);
    var left = 0;
    var right = scale;
    while left < right {
        let mid = (left + right + 1) / 2;
        let threshold = (mid * multiplier - round_half) as u64;
        let rhs_low = ((a & mask) + (b & mask)) * threshold;
        let rhs_high = ((a >> 32) + (b >> 32)) * threshold + (rhs_low >> 32);
        if high > rhs_high || (high == rhs_high && (low & mask) >= (rhs_low & mask)) {
            left = mid;
        } else { right = mid - 1; }
    }
    return left;
}

fn is_at_start(state: const ScrollbarState&) -> bool { state.position == 0 }

// Horizontal scrolling is opt-in. Keep the current offset while the
// selection fits. In a narrow table reserve one cell per visible column
// before handing the window to the constraint solver.
fn table_column_window(count: i64, offset: i64, selected: i64, width: i64,
    spacing: i64, follow: bool) -> i64, i64 {
    assert(count >= 0 && offset >= 0 && offset <= count && width >= 0 && width <= 65535 &&
        spacing >= 0 && spacing <= 65535);
    if width == 0 { return offset, offset; }
    let tracking = follow && selected >= 0 && selected < count;
    if !follow && offset == 0 { return 0, count; }
    let limit = (width + spacing) / (1 + spacing);
    var start = offset;
    if tracking {
        if selected < start { start = selected; }
        if selected - start >= limit { start = selected - limit + 1; }
    }
    let length = count - start;
    return start, if length > limit { start + limit } else { count };
}
