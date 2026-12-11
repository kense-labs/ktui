// Constraint-based one-dimensional layout with ratatui-style flex placement.
namespace ktui;

enum Direction { Horizontal, Vertical }
enum Flex { Start, End, Center, SpaceBetween, SpaceAround, SpaceEvenly }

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
    margin:      Margin = Margin { .. },
    flex:        Flex   = Flex.Start,
    spacing:     i64    = 0,
}

fn length(value: i64) -> Constraint { Constraint.Length { value: value as u16 } }
fn percentage(value: i64) -> Constraint { Constraint.Percentage { value: value as u16 } }
fn ratio(numerator: i64, denominator: i64) -> Constraint {
    assert(denominator > 0);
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

fn distribute_proportional(targets: const i64[:], budget: i64, out: i64[>..<]&) {
    if budget <= 0 { return; }
    var total_target = 0;
    for t in targets {
        if t > 0 { total_target += t; }
    }
    if total_target <= 0 { return; }
    if total_target <= budget {
        for t, i in targets {
            if t > 0 { out[i] += t; }
        }
        return;
    }
    var remaining = budget;
    var active: bool[>..<] = [];
    active.resize(targets.len, false);
    var allocated: i64[>..<] = [];
    allocated.resize(targets.len, 0);
    for t, i in targets {
        if t > 0 { active[i] = true; }
    }
    loop {
        if remaining <= 0 { break; }
        var weight_sum = 0;
        for t, i in targets {
            if active[i] && allocated[i] < t { weight_sum += t; }
        }
        if weight_sum == 0 { break; }
        var distributed = 0;
        for t, i in targets {
            if !active[i] || allocated[i] >= t { continue; }
            var add = remaining * t / weight_sum;
            let room = t - allocated[i];
            if add > room { add = room; }
            if add > 0 {
                allocated[i] += add;
                distributed += add;
            }
        }
        remaining -= distributed;
        if distributed == 0 { break; }
    }
    if remaining > 0 {
        var open_weight_sum = 0;
        for t, i in targets {
            if active[i] && allocated[i] < t { open_weight_sum += t; }
        }
        if open_weight_sum > 0 {
            let rem_budget = remaining;
            var rem_used: bool[>..<] = [];
            rem_used.resize(targets.len, false);
            while remaining > 0 {
                var best = -1;
                var best_rem = -1;
                for t, i in targets {
                    if rem_used[i] || !active[i] || allocated[i] >= t { continue; }
                    let rem = (rem_budget * t) % open_weight_sum;
                    if best < 0 || rem > best_rem {
                        best = i;
                        best_rem = rem;
                    }
                }
                if best < 0 { break; }
                allocated[best]++;
                rem_used[best] = true;
                remaining--;
            }
        }
    }
    for v, i in allocated { out[i] += v; }
}

fn distribute_capped_even(caps: const i64[:], active: const bool[:], budget: i64, out: i64[>..<]&) {
    if budget <= 0 { return; }
    var remaining = budget;
    var allocated: i64[>..<] = [];
    allocated.resize(caps.len, 0);
    loop {
        if remaining <= 0 { break; }
        var open_count = 0;
        for is_active, i in active {
            if is_active && allocated[i] < caps[i] { open_count++; }
        }
        if open_count == 0 { break; }
        let share = remaining / open_count;
        if share == 0 {
            for is_active, i in active {
                if remaining == 0 { break; }
                if is_active && allocated[i] < caps[i] {
                    allocated[i]++;
                    remaining--;
                }
            }
            break;
        }
        var distributed = 0;
        for is_active, i in active {
            if !is_active || allocated[i] >= caps[i] { continue; }
            let room = caps[i] - allocated[i];
            let add = if share < room { share } else { room };
            allocated[i] += add;
            distributed += add;
        }
        remaining -= distributed;
        if distributed == 0 { break; }
    }
    for v, i in allocated { out[i] += v; }
}

fn distribute_fill(weights: const i64[:], budget: i64, out: i64[>..<]&) {
    if budget <= 0 { return; }
    var weight_sum = 0;
    for w in weights {
        if w > 0 { weight_sum += w; }
    }
    if weight_sum <= 0 { return; }
    var remaining = budget;
    var remainders: i64[>..<] = [];
    remainders.resize(weights.len, 0);
    for w, i in weights {
        if w <= 0 { continue; }
        let prod = budget * w;
        let q = prod / weight_sum;
        out[i] += q;
        remaining -= q;
        remainders[i] = prod % weight_sum;
    }
    while remaining > 0 {
        var best = -1;
        for w, i in weights {
            if w <= 0 { continue; }
            if best < 0 || remainders[i] > remainders[best] { best = i; }
        }
        if best < 0 { break; }
        out[best]++;
        remainders[best] = -1;
        remaining--;
    }
}

fn distribute_weighted_gaps(weights: const i64[:], budget: i64, gaps: i64[>..<]&) {
    if budget <= 0 { return; }
    var weight_sum = 0;
    for w in weights {
        if w > 0 { weight_sum += w; }
    }
    if weight_sum <= 0 { return; }
    var remaining = budget;
    var remainders: i64[>..<] = [];
    remainders.resize(weights.len, 0);
    for w, i in weights {
        if w <= 0 { continue; }
        let prod = budget * w;
        let q = prod / weight_sum;
        gaps[i] += q;
        remaining -= q;
        remainders[i] = prod % weight_sum;
    }
    while remaining > 0 {
        var best = -1;
        for w, i in weights {
            if w <= 0 { continue; }
            if best < 0 || remainders[i] > remainders[best] { best = i; }
        }
        if best < 0 { break; }
        gaps[best]++;
        remainders[best] = -1;
        remaining--;
    }
}

fn split(layout: Layout, target: Rect) -> Rect[>..] {
    var result: Rect[>..] = [];
    let count = layout.constraints.len;
    if count == 0 { return result; }
    let area = target.inner(layout.margin);
    if area.is_empty() {
        for i in count { result.push(Rect { x: area.x, y: area.y, .. }); }
        return result;
    }
    let horizontal_layout = layout.direction == Direction.Horizontal;
    let extent = if horizontal_layout { area.right() as i64 - area.x } else { area.bottom() as i64 - area.y };
    if extent <= 0 {
        for i in count { result.push(Rect { x: area.x, y: area.y, .. }); }
        return result;
    }
    let total_spacing = layout.spacing * (count - 1);
    let available = if extent > total_spacing { extent - total_spacing } else { 0 };
    var sizes: i64[>..<] = [];
    sizes.resize(count, 0);
    var remaining = available;

    // Stage 1: Min (highest priority)
    var min_targets: i64[>..<] = [];
    min_targets.resize(count, 0);
    var is_min: bool[>..<] = [];
    is_min.resize(count, false);
    var min_sum = 0;
    var min_count = 0;
    for constraint, i in layout.constraints {
        match constraint {
            Min v => {
                is_min[i] = true;
                min_targets[i] = v.value;
                min_sum += v.value;
                min_count++;
            },
            _ => {},
        }
    }
    if min_sum > 0 && remaining > 0 {
        if min_sum <= remaining {
            for t, i in min_targets { sizes[i] += t; }
            remaining -= min_sum;
        } else {
            distribute_proportional(min_targets, remaining, sizes);
            remaining = 0;
        }
    }

    // Stage 2: Length
    var len_targets: i64[>..<] = [];
    len_targets.resize(count, 0);
    var len_sum = 0;
    for constraint, i in layout.constraints {
        match constraint {
            Length v => {
                len_targets[i] = v.value;
                len_sum += v.value;
            },
            _ => {},
        }
    }
    if len_sum > 0 && remaining > 0 {
        if len_sum <= remaining {
            for t, i in len_targets { sizes[i] += t; }
            remaining -= len_sum;
        } else {
            distribute_proportional(len_targets, remaining, sizes);
            remaining = 0;
        }
    }

    // Stage 3: Percentage and Ratio (evaluated against extent, scaled if exceeding remaining)
    var prop_targets: i64[>..<] = [];
    prop_targets.resize(count, 0);
    var prop_sum = 0;
    for constraint, i in layout.constraints {
        var target_size = 0;
        match constraint {
            Percentage v => {
                let pct = if v.value > 100 { 100 } else { v.value as i64 };
                target_size = (extent * pct + 50) / 100;
            },
            Ratio v => {
                if v.denominator > 0 {
                    let denom = v.denominator as i64;
                    let num = if v.numerator > v.denominator { denom } else { v.numerator as i64 };
                    target_size = (extent * num + denom / 2) / denom;
                }
            },
            _ => {},
        }
        prop_targets[i] = target_size;
        prop_sum += target_size;
    }
    if prop_sum > 0 && remaining > 0 {
        if prop_sum <= remaining {
            for t, i in prop_targets { sizes[i] += t; }
            remaining -= prop_sum;
        } else {
            distribute_proportional(prop_targets, remaining, sizes);
            remaining = 0;
        }
    }

    // Stage 4: Max
    var max_caps: i64[>..<] = [];
    max_caps.resize(count, 0);
    var is_max: bool[>..<] = [];
    is_max.resize(count, false);
    var max_sum = 0;
    for constraint, i in layout.constraints {
        match constraint {
            Max v => {
                is_max[i] = true;
                max_caps[i] = v.value;
                max_sum += v.value;
            },
            _ => {},
        }
    }
    if max_sum > 0 && remaining > 0 {
        if max_sum <= remaining {
            for c, i in max_caps { sizes[i] += c; }
            remaining -= max_sum;
        } else {
            distribute_capped_even(max_caps, is_max, remaining, sizes);
            remaining = 0;
        }
    }

    // Stage 5: Fill
    var fill_weights: i64[>..<] = [];
    fill_weights.resize(count, 0);
    var fill_weight_sum = 0;
    for constraint, i in layout.constraints {
        match constraint {
            Fill f => {
                fill_weights[i] = f.weight;
                fill_weight_sum += f.weight;
            },
            _ => {},
        }
    }
    if remaining > 0 && fill_weight_sum > 0 {
        distribute_fill(fill_weights, remaining, sizes);
        remaining = 0;
    }

    // Stage 6: Water-filling growth for Min constraints when leftover space remains
    if remaining > 0 && min_count > 0 {
        loop {
            if remaining <= 0 { break; }
            var smallest = -1;
            for flag, i in is_min {
                if !flag { continue; }
                if smallest < 0 || sizes[i] < smallest { smallest = sizes[i]; }
            }
            if smallest < 0 { break; }
            var next_level = -1;
            var low_count = 0;
            for flag, i in is_min {
                if !flag { continue; }
                if sizes[i] == smallest { low_count++; }
                else if next_level < 0 || sizes[i] < next_level { next_level = sizes[i]; }
            }
            if low_count == 0 { break; }
            if next_level < 0 {
                let add = remaining / low_count;
                var rem = remaining % low_count;
                for flag, i in is_min {
                    if !flag { continue; }
                    if sizes[i] == smallest {
                        sizes[i] += add;
                        if rem > 0 { sizes[i]++; rem--; }
                    }
                }
                remaining = 0;
                break;
            }
            let diff = next_level - smallest;
            let needed = diff * low_count;
            if needed <= remaining {
                for flag, i in is_min {
                    if flag && sizes[i] == smallest { sizes[i] += diff; }
                }
                remaining -= needed;
            } else {
                let add = remaining / low_count;
                var rem = remaining % low_count;
                for flag, i in is_min {
                    if !flag { continue; }
                    if sizes[i] == smallest {
                        sizes[i] += add;
                        if rem > 0 { sizes[i]++; rem--; }
                    }
                }
                remaining = 0;
                break;
            }
        }
    }

    var used = 0;
    for value in sizes { used += value; }
    var free = available - used;
    if free < 0 { free = 0; }
    let total_free = if extent > used { extent - used } else { 0 };

    var gaps: i64[>..<] = [];
    gaps.resize(count + 1, 0);
    if count > 1 {
        if total_spacing <= extent {
            for i in 1..count { gaps[i] = layout.spacing; }
        } else {
            let base_gap = extent / (count - 1);
            var gap_rem = extent % (count - 1);
            for i in 1..count {
                gaps[i] = base_gap;
                if gap_rem > 0 { gaps[i]++; gap_rem--; }
            }
        }
    }

    match layout.flex {
        Start => { gaps[count] += free; },
        End => { gaps[0] += free; },
        Center => {
            gaps[0] += free / 2;
            gaps[count] += free - free / 2;
        },
        SpaceBetween => {
            if count > 1 {
                let add = free / (count - 1);
                var rem = free % (count - 1);
                for i in 1..count {
                    gaps[i] += add;
                    if rem > 0 { gaps[i]++; rem--; }
                }
            } else {
                gaps[count] += free;
            }
        },
        SpaceAround => {
            if count == 1 {
                gaps[0] += free / 2;
                gaps[1] += free - free / 2;
            } else if layout.spacing >= 0 && total_spacing <= extent && total_free / count >= layout.spacing {
                for i in 1..count { gaps[i] = 0; }
                var gap_weights: i64[>..<] = [];
                gap_weights.resize(count + 1, 2);
                gap_weights[0] = 1;
                gap_weights[count] = 1;
                distribute_weighted_gaps(gap_weights, total_free, gaps);
            } else {
                gaps[0] += free / 2;
                gaps[count] += free - free / 2;
            }
        },
        SpaceEvenly => {
            if layout.spacing >= 0 && total_spacing <= extent && total_free / (count + 1) >= layout.spacing {
                for i in 1..count { gaps[i] = 0; }
                let add = total_free / (count + 1);
                var rem = total_free % (count + 1);
                for i in 0..(count + 1) {
                    gaps[i] += add;
                    if rem > 0 { gaps[i]++; rem--; }
                }
            } else {
                gaps[0] += free / 2;
                gaps[count] += free - free / 2;
            }
        },
    }

    let origin = if horizontal_layout { area.x as i64 } else { area.y as i64 };
    let max_coord = origin + extent;
    var cursor = origin + gaps[0];
    for i in count {
        if cursor < origin { cursor = origin; }
        if cursor > max_coord { cursor = max_coord; }
        let clamped_cursor = if cursor > 65535 { 65535 } else { cursor };
        let max_size = max_coord - cursor;
        let item_size = if sizes[i] > max_size { (if max_size > 0 { max_size } else { 0 }) } else { sizes[i] };
        let item = if horizontal_layout {
            Rect { x: clamped_cursor as u16, y: area.y, width: item_size as u16, height: area.height }
        } else {
            Rect { x: area.x, y: clamped_cursor as u16, width: area.width, height: item_size as u16 }
        };
        result.push(item);
        cursor += item_size + gaps[i + 1];
    }
    return result;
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
