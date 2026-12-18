// Cached layout queries and collection-oriented convenience APIs.
namespace ktui;

fn split_with_spacers(layout: Layout, target: Rect) -> Rect[>..], Rect[>..] {
    let segments = layout.split(target);
    let area = target.inner(layout.margin);
    let axis = layout.direction == Direction.Horizontal;
    var gaps: Rect[>..] = [];
    var previous = 0;
    for item in segments {
        let start = if axis { item.x as i64 - area.x } else { item.y as i64 - area.y };
        gaps.push(layout_rect(area, axis, previous, start));
        previous = start + (if axis { item.width } else { item.height });
    }
    let extent = if axis { area.right() as i64 - area.x } else { area.bottom() as i64 - area.y };
    gaps.push(layout_rect(area, axis, previous, extent));
    return segments, gaps;
}

fn spacers(layout: Layout, target: Rect) -> Rect[>..] {
    let segments, gaps = layout.split_with_spacers(target);
    return gaps;
}

fn split_horizontal(area: Rect, constraints: const Constraint[:]) -> Rect[>..] {
    horizontal(constraints).split(area)
}

fn split_vertical(area: Rect, constraints: const Constraint[:]) -> Rect[>..] {
    vertical(constraints).split(area)
}

fn centered_horizontally(area: Rect, width: Constraint) -> Rect {
    let chunks = horizontal([width]).with_flex(Flex.Center).split(area);
    if chunks.len == 0 { return Rect { .. }; }
    return chunks[0];
}

fn centered_vertically(area: Rect, height: Constraint) -> Rect {
    let chunks = vertical([height]).with_flex(Flex.Center).split(area);
    if chunks.len == 0 { return Rect { .. }; }
    return chunks[0];
}

fn centered(area: Rect, width: Constraint, height: Constraint) -> Rect {
    return area.centered_horizontally(width).centered_vertically(height);
}

// Fixed-array callers can pass their output as a slice. On a count mismatch
// leave the caller's array untouched and avoid populating the layout cache.
fn try_areas(layout: Layout, target: Rect, out: Rect[:]) -> bool {
    if out.len != layout.constraints.len { return false; }
    let result = layout.split(target);
    for item, i in result { out[i] = item; }
    true
}
fn areas(layout: Layout, target: Rect, out: Rect[:]) {
    let ok = layout.try_areas(target, out);
    assert(ok);
}
fn layout_vec(target: Rect, spec: Layout) -> Rect[>..] { spec.split(target) }
fn try_layout(target: Rect, spec: Layout, out: Rect[:]) -> bool { spec.try_areas(target, out) }
fn layout(target: Rect, spec: Layout, out: Rect[:]) { spec.areas(target, out); }
