// Constraint-based one-dimensional layout with ratatui-style flex placement.
namespace ktui;

enum Direction { Horizontal, Vertical }
enum Flex { Start, End, Center, SpaceBetween, SpaceAround, SpaceEvenly, Legacy }

// Only governs the final half-hundredth ties in fixed Start and
// weighted SpaceBetween. It does not change feasibility or LP costs.
enum LayoutTies { Ratatui, Rational }

enum Constraint {
    Length { value: u16 },
    Percentage { value: u16 },
    Ratio { numerator: u32, denominator: u32 },
    Min { value: u16 },
    Max { value: u16 },
    Fill { weight: u16 },
}

struct Layout {
    direction:   Direction = Direction.Vertical,
    constraints: const Constraint[:],
    margin:      Margin     = Margin { .. },
    flex:        Flex       = Flex.Start,
    spacing:     i64        = 0,
    ties:        LayoutTies = LayoutTies.Ratatui,
}

fn length(value: i64) -> Constraint { Constraint.Length { value: value as u16 } }
fn percentage(value: i64) -> Constraint { Constraint.Percentage { value: value as u16 } }
fn ratio(numerator: i64, denominator: i64) -> Constraint {
    assert(denominator >= 0);
    return Constraint.Ratio { numerator: numerator as u32, denominator: denominator as u32 };
}
fn constraint_min(value: i64) -> Constraint { Constraint.Min { value: value as u16 } }
fn constraint_max(value: i64) -> Constraint { Constraint.Max { value: value as u16 } }
fn fill(weight: i64 = 1) -> Constraint { Constraint.Fill { weight: weight as u16 } }
fn horizontal(constraints: const Constraint[:]) -> Layout {
    Layout { direction: Direction.Horizontal, constraints: constraints, .. }
}
fn vertical(constraints: const Constraint[:]) -> Layout {
    Layout { direction: Direction.Vertical, constraints: constraints, .. }
}
fn with_margin(layout: Layout, margin: Margin) -> Layout {
    var out = layout;
    out.margin = margin;
    return out;
}
fn with_spacing(layout: Layout, spacing: i64) -> Layout {
    assert(spacing >= -65535 && spacing <= 65535);
    var out = layout;
    out.spacing = spacing;
    return out;
}
fn with_overlap(layout: Layout, overlap: i64) -> Layout {
    assert(overlap >= 0 && overlap <= 65535);
    var out = layout;
    out.spacing = -overlap;
    return out;
}
fn with_ties(layout: Layout, ties: LayoutTies) -> Layout {
    var out = layout;
    out.ties = ties;
    return out;
}
fn with_flex(layout: Layout, flex: Flex) -> Layout {
    var out = layout;
    out.flex = flex;
    return out;
}

fn constraint_is_flex(c: Constraint) -> bool {
    match c {
        Min => true,
        Max => true,
        Fill => true,
        _ => false,
    }
}

fn constraint_weight(c: Constraint) -> i64 {
    match c {
        Min => 1,
        Max => 1,
        Fill f => f.weight,
        _ => 0,
    }
}

fn constraint_cap(c: Constraint) -> i64 {
    match c {
        Max m => m.value,
        _ => -1,
    }
}

// Preserve fractional boundaries until projection onto terminal columns or rows.
struct LayoutShare {
    priority: i64 = 0,
    target:   f64 = 0.0,
    size:     f64 = 0.0,
    weight:   f64 = 0.0,
}

fn layout_share(c: Constraint, available: f64, legacy: bool) -> LayoutShare {
    match c {
        // The upstream lower bound is signed i16. Above i16::MAX it
        // is vacuous. Legacy retains its weaker unsigned size preference.
        Min m => {
            if m.value <= 32767 { LayoutShare { target: m.value, weight: (if legacy { 0.0 } else { 1.0 }), .. } }
            else if legacy { LayoutShare { priority: 4, target: m.value, .. } }
            else { LayoutShare { priority: 5, weight: 1.0, .. } }
        },
        Length l => LayoutShare { priority: 1, target: l.value, .. },
        Percentage p => LayoutShare { priority: 2, target: available * p.value / 100.0, .. },
        Ratio r => LayoutShare { priority: 3, target: available * r.numerator /
            (if r.denominator == 0 { 1 } else { r.denominator as i64 }), .. },
        Max m => LayoutShare { priority: 4, target: m.value, .. },
        Fill f => LayoutShare { priority: 5, weight: (if f.weight == 0 { 0.000001 } else { 1.0 * f.weight }), .. },
    }
}

fn allocate_sizes(items: LayoutShare[>..<]&, budget: f64, legacy: bool) -> f64 {
    var left = budget;
    for rank in 5 {
        var total = 0.0;
        var active = 0;
        for item in items {
            if item.priority == rank { total += item.target; active++; }
        }
        if active == 0 { continue; }
        if total <= left || legacy {
            for item, i in items {
                if item.priority != rank { continue; }
                let take = if item.target < left { item.target } else { left };
                items[i].size = take;
                left -= take;
            }
        } else if rank != 0 && items[0].priority == rank && items[items.len - 1].priority == rank && active == 2 && items.len > 2 {
            // Min has its own proportional growth rule. For other separated ends, shrinking either side has the same adjacent-size cost.
            let last = items.len - 1;
            let right = if items[last].target < left { items[last].target } else { left };
            items[last].size = right;
            items[0].size = left - right;
            return 0.0;
        } else {
            // Freeze each satisfied upper bound before sharing the rest.
            while active > 0 {
                let level = left / active;
                var frozen = 0;
                for item, i in items {
                    if item.priority != rank { continue; }
                    if item.target <= level {
                        items[i].size = item.target;
                        items[i].priority = -1;
                        left -= item.target;
                        frozen++;
                    }
                }
                if frozen == 0 {
                    for item, i in items {
                        if item.priority == rank { items[i].size = level; }
                    }
                    break;
                }
                active -= frozen;
            }
            return 0.0;
        }
        if left <= 0.0 { return 0.0; }
    }
    // Min participates in the same weighted pool as Fill, with a lower bound.
    var weight = 0.0;
    var pool = left;
    for item in items {
        if item.weight > 0.0 { weight += item.weight; pool += item.size; }
    }
    if weight == 0.0 { return left; }
    while weight > 0.0 {
        let unit = pool / weight;
        var changed = false;
        for item, i in items {
            if item.weight > 0.0 && item.size > unit * item.weight {
                pool -= item.size;
                weight -= item.weight;
                items[i].weight = 0.0;
                changed = true;
            }
        }
        if !changed {
            for item, i in items {
                if item.weight > 0.0 { items[i].size = unit * item.weight; }
            }
            break;
        }
    }
    return 0.0;
}

// With fixed overlap, both outside panes must cover at least one overlap
// or a neighboring endpoint leaves the viewport. Reserve these widths
// before spending the budget on ordered Legacy targets. A single Fill
// has no proportional penalty. Coupled fills need the full solver.
fn allocate_legacy_overlap(items: LayoutShare[>..<]&, extent: i64, depth: i64) -> bool {
    if depth > extent { return false; }
    let last = items.len - 1;
    var fills = 0;
    for item in items {
        if item.weight > 0.0 { fills++; }
    }
    if fills > 1 { return false; }
    // The full budget includes last gaps. Two are reserved above.
    var left = 1.0 * (extent + depth * (last - 2));
    for item, i in items {
        items[i].size = if i == 0 || i == last { 1.0 * depth } else { 0.0 };
    }
    for rank in 5 {
        for item, i in items {
            if item.priority != rank || item.size >= item.target { continue; }
            let need = item.target - item.size;
            let take = if need < left { need } else { left };
            items[i].size += take;
            left -= take;
            if left <= 0.0 { return true; }
        }
    }
    // Grow the latest eligible pane first, carrying excess to the next
    // cheapest target. Exceeding Max costs more than growing Length.
    for rank in [5, 0, 3, 2, 1, 4] {
        for step in items.len {
            let i = last - step;
            if items[i].priority != rank { continue; }
            let room = extent - items[i].size;
            let take = if room < left { room } else { left };
            items[i].size += take;
            left -= take;
            if left <= 0.0 { return true; }
        }
    }
    true
}

fn layout_boundary(value: f64, extent: i64) -> i64 {
    if value <= 0.0 { return 0; }
    if value >= extent { return extent; }
    let hundredths = (value * 100.0 + 0.5) as! i64;
    return (hundredths + 50) / 100;
}

fn layout_rect(area: Rect, horizontal_axis: bool, start: i64, end: i64) -> Rect {
    let span = if end > start { end - start } else { 0 };
    if horizontal_axis { return rect(area.x + start, area.y, span, area.height); }
    return rect(area.x, area.y + start, area.width, span);
}

// With only isolated Lengths and zero separators, adjacent variation is
// twice the allocated budget minus the two end sizes. Maximize the ends
// first, breaking equal-cost ties from the trailing edge inward.
fn project_isolated(items: LayoutShare[>..<]&, budget: f64) -> bool {
    let last = items.len - 1;
    var total = 0.0;
    var previous = false;
    for item in items {
        if item.priority == 0 && item.target == 0.0 { previous = false; continue; }
        if item.priority != 1 { return false; }
        let positive = item.target > 0.0;
        if previous && positive { return false; }
        previous = positive;
        total += item.target;
    }
    if total <= budget { return false; }
    var left = budget;
    for step in items.len {
        let i = if step == 0 { last } else if step == 1 { 0 } else { last + 1 - step };
        let take = if items[i].target < left { items[i].target } else { left };
        items[i].size = take;
        left -= take;
        if left == 0.0 { break; }
    }
    true
}

// Two equal-priority end panes with a stronger middle target exhaust the budget.
// The outer panes share the remaining shortfall. Minimize the sum of
// adjacent size differences by projecting the middle size onto the
// feasible interval for the first pane. Legacy fills the first pane first.
fn project_flanks(items: LayoutShare[>..<]&, budget: f64, overlap: f64, legacy: bool) -> bool {
    if items.len != 3 { return false; }
    let rank = items[0].priority;
    if rank < 1 || rank > 3 || items[1].priority >= rank || items[2].priority != rank {
        return false;
    }
    let a = items[0].target;
    let b = items[1].target;
    let c = items[2].target;
    if budget < b || budget >= a + b + c || a < overlap || b < overlap || c < overlap { return false; }
    let free = budget - b;
    if free < 2.0 * overlap { return false; }
    let low = if free - c > overlap { free - c } else { overlap };
    let high = if free - overlap < a { free - overlap } else { a };
    let first = if legacy || b > high { high } else if b < low { low } else { b };
    items[0].size = first;
    items[1].size = b;
    items[2].size = free - first;
    return true;
}

// Recognize fixed-length shortages before constructing floating-point
// shares. Keep the existing tie order for isolated targets and flanks.
fn needs_length_runs(spec: Layout, budget: i64) -> bool {
    var total = 0;
    var minima = 0;
    var min_count = 0;
    var secondary = false;
    let distributed_overlap = spec.flex == Flex.SpaceAround && spec.spacing < 0 && spec.constraints.len >= 22;
    var isolated = true;
    var previous = false;
    for c in spec.constraints {
        match c {
            Length l => {
                total += l.value;
                if previous && l.value > 0 { isolated = false; }
                previous = l.value > 0;
            },
            Min m => {
                if m.value > 32767 { return false; }
                min_count++;
                minima += m.value;
                if minima > budget && !distributed_overlap { return false; }
                previous = false;
            },
            // A lower-priority pane separates runs even when its
            // allocated width is zero. Keep it in the variation model.
            _ => { secondary = true; isolated = false; previous = false; },
        }
    }
    // Equalizing a short Min may pay for overlap even if every minimum
    // fits without it. Check this before allocating the free space.
    if distributed_overlap && !secondary && around_overlap_can_grow(spec.constraints.len, min_count) { return true; }
    return total + minima > budget && (spec.constraints.len == 3 || distributed_overlap || !isolated || minima > 0 || budget == 0);
}

fn wrapped_minimum(c: Constraint) -> bool {
    match c { Min m => m.value > 32767, _ => false, }
}

fn solve_layout(layout: Layout, target: Rect) -> Rect[>..] {
    var result: Rect[>..] = [];
    let count = layout.constraints.len;
    if count == 0 { return result; }
    let area = target.inner(layout.margin);
    let axis = layout.direction == Direction.Horizontal;
    let extent = if axis { area.right() as i64 - area.x } else { area.bottom() as i64 - area.y };
    // Both endpoints are bounded by the same coordinate, even with
    // overlap. Preserve the cross axis and skip all constraint allocation.
    if extent == 0 {
        result.resize(count, layout_rect(area, axis, 0, 0));
        return result;
    }
    // Ratatui narrows the Min lower bound to signed i16. Above 32767
    // the bound is redundant for nonnegative pane sizes. Outside Legacy
    // the remaining growth and pair costs are exactly those of Min(0).
    // Normalize before choosing a solver, keeping the borrowed cache key.
    if layout.flex != Flex.Legacy {
        for c in layout.constraints {
            if !c.wrapped_minimum() { continue; }
            var normalized: Constraint[>..] = [];
            for item in layout.constraints {
                normalized.push(if item.wrapped_minimum() { constraint_min(0) } else { item });
            }
            return layout.with_constraints(normalized).solve_inner_layout(area, extent);
        }
    }
    return layout.solve_inner_layout(area, extent);
}

fn solve_inner_layout(layout: Layout, area: Rect, extent: i64) -> Rect[>..] {
    var result: Rect[>..] = [];
    let count = layout.constraints.len;
    let axis = layout.direction == Direction.Horizontal;
    let legacy = layout.flex == Flex.Legacy;
    let spacing = if layout.spacing < -32767 { -32767 } else if layout.spacing > 32767 { 32767 } else { layout.spacing };
    if spacing <= -extent && supports_full_overlap(layout, extent) {
        result.resize(count, layout_rect(area, axis, 0, extent));
        return result;
    }
    if count >= 2 && count <= 65535 {
        let fitting = solve_fitting_fills(layout, area, extent, spacing);
        if fitting.len == count { return fitting; }
    }
    if !legacy && spacing >= 0 && count >= 16 && count <= 65535 {
        let weighted = solve_heavy_fills(layout, area, extent, spacing);
        if weighted.len == count { return weighted; }
    }
    let internal = count - 1;
    let basis = extent - spacing * internal;
    var reserved = spacing * internal;
    if spacing > 0 {
        if layout.flex == Flex.SpaceEvenly { reserved = spacing * (count + 1); }
        if layout.flex == Flex.SpaceAround { reserved = spacing * 2 * count; }
    }
    if layout.flex == Flex.SpaceEvenly || layout.flex == Flex.SpaceAround {
        if reserved < 0 { reserved = 0; }
    }
    if layout.flex == Flex.SpaceAround && count > 1 && spacing > 0 {
        // Sharing the shortfall across outer gaps can preserve every
        // target even when the reserved double spacing would shrink panes.
        if count >= 11 && extent >= count * spacing {
            let exact = solve_peaks(layout, area, extent, spacing);
            if exact.len == count { return exact; }
        }
        var min_total = 0;
        for c in layout.constraints {
            match c { Min m => { if m.value <= 32767 { min_total += m.value; } }, _ => {}, }
        }
        if min_total + reserved > extent {
            reserved = extent - min_total;
            if reserved < spacing * count { reserved = spacing * count; }
        }
    }
    if reserved > extent { reserved = extent; }
    let run_candidate = !legacy && count >= 3 &&
        !(layout.flex == Flex.SpaceAround && spacing > 0 && count >= 11);
    let contested = run_candidate && count >= 4 && needs_length_runs(layout, extent - reserved);
    if contested {
        let exact = solve_peaks(layout, area, extent, spacing);
        if exact.len == count { return exact; }
    }
    var minimums = 0.0;
    var secondary_count = 0;
    var first_zero = -1;
    var last_zero = -1;
    var zero_count = 0;
    var positive_weight = false;
    var items: LayoutShare[>..<] = [];
    for c in layout.constraints {
        var share = layout_share(c, (if basis > 0 { 1.0 * basis } else { 0.0 }), legacy);
        if share.priority == 0 { minimums += share.target; }
        if share.priority >= 2 && share.priority <= 4 { secondary_count++; }
        if share.target > extent { share.target = 1.0 * extent; }
        if share.weight == 0.000001 {
            if first_zero < 0 { first_zero = items.len; }
            last_zero = items.len;
            zero_count++;
        } else if share.weight > 0.0 { positive_weight = true; }
        items.push(share);
    }
    let budget = 1.0 * (extent - reserved);
    if minimums > budget && count >= 3 {
        let exact = solve_minimums(layout, area, extent - reserved, spacing);
        if exact.len == count { return exact; }
    }
    let overlap = if reserved < 0 { -1.0 * spacing } else { 0.0 };
    let isolated = count >= 4 && !legacy && budget > 0.0 &&
        (spacing >= 0 || layout.flex != Flex.SpaceAround || count <= 21) &&
        project_isolated(items, budget);
    let projected = project_flanks(items, budget, overlap, legacy) ||
        isolated;
    if !projected && run_candidate && count == 3 && needs_length_runs(layout, extent - reserved) {
        let exact = solve_peaks(layout, area, extent, spacing);
        if exact.len == count { return exact; }
    }
    var secondary_conflict = false;
    if secondary_count >= 2 && !projected && !legacy && count >= 3 && minimums < budget && basis > 0 {
        let rank = shortage_rank(items, budget);
        if rank > 0 {
            let exact = solve_secondary(layout, area, items, rank, basis, extent - reserved, spacing);
            if exact.len == count { return exact; }
            secondary_conflict = true;
        }
    }
    let ordered = !projected && legacy && count >= 3 && spacing < 0 &&
        allocate_legacy_overlap(items, extent, -spacing);
    let left = if projected || ordered { 0.0 } else { allocate_sizes(items, budget, legacy) };
    if !legacy && !positive_weight && zero_count >= 2 && items[first_zero].size > 0.0 {
        if zero_count == 2 && spacing >= 0 {
            balance_zero_pair(items, first_zero, last_zero, items[first_zero].size + items[last_zero].size);
        } else if zero_count < count || spacing < 0 {
            let runs = solve_zero_runs(layout, area, basis, extent - reserved, spacing);
            if runs.len == count { return runs; }
            let exact = solve_conflict(layout, area, extent, spacing);
            if exact.len == count { return exact; }
        }
    }
    // Legacy must first distribute any remaining width.
    if !legacy && !projected && count >= 3 && extent > 0 && basis > 0 &&
        (secondary_conflict || (contested && spacing < 0) || conflicts(layout, items, extent, spacing)) {
        let exact = solve_conflict(layout, area, extent, spacing);
        if exact.len == count { return exact; }
    }
    var gap = 1.0 * spacing;
    var cursor = 0.0;
    let space = reserved + left;
    match layout.flex {
        Legacy => {
            if left > 0.0 {
                var grow = count - 1;
                var best = -1;
                for item, i in items {
                    let rank = if item.priority == 0 { 5 } else if item.priority == 4 { -1 } else { item.priority };
                    if rank >= best { best = rank; grow = i; }
                }
                items[grow].size += left;
            }
        },
        Start => {},
        End => { cursor = left; },
        Center => { cursor = left / 2.0; },
        SpaceBetween => { if internal > 0 { gap = space / internal; } },
        SpaceEvenly => { gap = space / (count + 1); cursor = gap; },
        SpaceAround => { cursor = space / (2 * count); gap = 2.0 * cursor; },
    }
    // Legacy assigns the remainder above. Its ordered allocation is valid
    // only if every pane still fits after that growth and each overlap.
    let check_edges = if legacy { count >= 3 } else { count == 2 || left > 0.0 || isolated };
    if gap < 0.0 && count >= 2 && check_edges {
        // A pair can spend its entire budget and still overrun an edge
        // when overlap exceeds one pane. Check it even with no slack.
        // Alignment can move the last pane outside the viewport even
        // when the unaligned allocation fits. Check the actual gaps.
        var pos = cursor;
        for item in items {
            if pos < -0.000001 || pos + item.size > extent + 0.000001 {
                let exact = solve_conflict(layout, area, extent, spacing);
                if exact.len == count { return exact; }
                break;
            }
            pos += item.size + gap;
        }
    }
    if gap < 0.0 {
        if gap < -1.0 * extent { gap = -1.0 * extent; }
        // Bound each cumulative end before subtracting overlap. Carry any excess
        // forward so a clipped allocation remains available to the next segment.
        var pos = cursor;
        var carry = 0.0;
        for item, i in items {
            let desired = item.size + carry;
            let limit = extent - pos;
            let size = if desired > limit { limit } else { desired };
            items[i].size = size;
            carry = desired - size;
            pos += size + gap;
            if pos < 0.0 { pos = 0.0; }
        }
    }
    for item, i in items {
        if cursor < 0.0 { cursor = 0.0; }
        if cursor > extent { cursor = 1.0 * extent; }
        let start = layout_boundary(cursor, extent);
        cursor += item.size;
        if i < internal && cursor + gap < 0.0 { cursor = -gap; }
        result.push(layout_rect(area, axis, start, layout_boundary(cursor, extent)));
        cursor += gap;
    }
    return result;
}

// Builders return a new layout, borrowing the supplied constraint slice.
fn new_layout(direction: Direction, constraints: const Constraint[:]) -> Layout {
    Layout { direction: direction, constraints: constraints, .. }
}
fn with_direction(layout: Layout, direction: Direction) -> Layout {
    var result = layout;
    result.direction = direction;
    result
}
fn with_constraints(layout: Layout, constraints: const Constraint[:]) -> Layout {
    var result = layout;
    result.constraints = constraints;
    result
}
fn with_margin(layout: Layout, n: u16) -> Layout { layout.with_margin(Margin { n, n }) }
fn with_horizontal_margin(layout: Layout, n: u16) -> Layout {
    layout.with_margin(Margin { n, layout.margin.vertical })
}
fn with_vertical_margin(layout: Layout, n: u16) -> Layout {
    layout.with_margin(Margin { layout.margin.horizontal, n })
}
fn from_lengths(values: const i64[:]) -> Constraint[>..] {
    var out: Constraint[>..] = [];
    for v in values { out.push(length(v)); }
    out
}
fn from_percentages(values: const i64[:]) -> Constraint[>..] {
    var out: Constraint[>..] = [];
    for v in values { out.push(percentage(v)); }
    out
}
fn from_ratios(values: const i64[2][:]) -> Constraint[>..] {
    var out: Constraint[>..] = [];
    for pair in values { out.push(ratio(pair[0], pair[1])); }
    out
}
fn from_mins(values: const i64[:]) -> Constraint[>..] {
    var out: Constraint[>..] = [];
    for v in values { out.push(constraint_min(v)); }
    out
}
fn from_maxes(values: const i64[:]) -> Constraint[>..] {
    var out: Constraint[>..] = [];
    for v in values { out.push(constraint_max(v)); }
    out
}
fn from_fills(values: const i64[:]) -> Constraint[>..] {
    var out: Constraint[>..] = [];
    for v in values { out.push(fill(v)); }
    out
}

fn perpendicular(d: Direction) -> Direction {
    if d == Direction.Horizontal { Direction.Vertical } else { Direction.Horizontal }
}
