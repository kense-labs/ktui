// Weighted linear constraints for contested layout space. Objectives and strengths
// follow ratatui-core/layout/layout.rs (RATATUI-LICENSE.txt).
namespace ktui;

struct LayoutTerm { col: i64, coefficient: f64 }
struct LayoutRule { first: i64, end: i64, bound: f64, cost: f64, equality: bool }
root struct LayoutProgram {
    extent:    f64, last: i64,
    terms:     LayoutTerm[>..] = [],
    rules:     LayoutRule[>..] = [],
    penalties: i64             = 0,
    compact:   bool            = false,
    omitted:   bool            = false,
}

// Coordinates are relative to the area. Boundary 0 is fixed at 0 and the
// last boundary is fixed at extent. Even intervals are gaps, odd ones panes.
fn endpoint(p: LayoutProgram&, col: i64, coefficient: f64) -> f64 {
    if col == p.last { return coefficient * p.extent; }
    if col > 0 { p.terms.push(LayoutTerm { col, coefficient }); }
    return 0.0;
}
fn interval(p: LayoutProgram&, edge: i64, scale: f64) -> f64 {
    let end = p.endpoint(edge + 1, scale);
    let start = p.endpoint(edge, -scale);
    return end + start;
}
fn rule(p: LayoutProgram&, first: i64, b: f64, cost: f64, equality: bool) {
    p.rules.push(LayoutRule { first, p.terms.len, b, cost, equality });
    if cost > 0.0 { p.penalties++; }
}
fn prefer(p: LayoutProgram&, edge: i64, size: f64, cost: f64) {
    let first = p.terms.len;
    let fixed = p.interval(edge, 1.0);
    p.rule(first, size - fixed, cost, true);
}
fn minimum(p: LayoutProgram&, edge: i64, size: f64, cost: f64) {
    let first = p.terms.len;
    let fixed = p.interval(edge, -1.0);
    p.rule(first, -size - fixed, cost, false);
}
fn proportional(p: LayoutProgram&, a: i64, b: i64, left: f64, right: f64, cost: f64) {
    let first = p.terms.len;
    let ca = p.interval(a, left);
    let cb = p.interval(b, -right);
    p.rule(first, -ca - cb, cost, true);
}

fn flex_rules(p: LayoutProgram&, n: i64, flex: Flex, spacing: f64) {
    let space = 100100100.0;
    let empty = 1001000999.0;
    let last = 2 * n;
    if flex == Flex.SpaceBetween || flex == Flex.SpaceAround || flex == Flex.SpaceEvenly {
        let between = flex == Flex.SpaceBetween;
        let around = flex == Flex.SpaceAround && n > 1;
        let first = if between || around { 1 } else { 0 };
        for i in first..(n + 1 - first) {
            if p.compact && i > first { break; }
            for j in (i + 1)..(n + 1 - first) { p.proportional(2 * i, 2 * j, 1.0, 1.0, space); }
        }
        if p.compact && n + 1 - 2 * first > 2 { p.omitted = true; }
        if around {
            p.proportional(2, 0, 1.0, 2.0, space);
            p.proportional(2, last, 1.0, 2.0, space);
        }
        let low = if between { 1 } else { 0 };
        for i in low..(n + 1 - low) {
            p.minimum(2 * i, spacing, space);
            p.prefer(2 * i, p.extent, 10.0);
        }
        if between {
            p.prefer(0, 0.0, empty);
            if n == 1 { p.prefer(last, p.extent, 100.0); }
            else { p.prefer(last, 0.0, empty); }
        }
        return;
    }
    for i in 1..n { p.prefer(2 * i, spacing, space); }
    if flex == Flex.Legacy || flex == Flex.Start { p.prefer(0, 0.0, empty); }
    else { p.prefer(0, p.extent, 100.0); }
    if flex == Flex.Legacy || flex == Flex.End { p.prefer(last, 0.0, empty); }
    else { p.prefer(last, p.extent, 100.0); }
    if flex == Flex.Center { p.proportional(0, last, 1.0, 1.0, space); }
}

fn segment_rules(p: LayoutProgram&, spec: Layout, spacing: f64) {
    let n = spec.constraints.len;
    let legacy = spec.flex == Flex.Legacy;
    let basis = p.extent - spacing * (n - 1);
    var weights: f64[>..] = [];
    for c, i in spec.constraints {
        let edge = i * 2 + 1;
        let share = layout_share(c, basis, legacy);
        weights.push(share.weight);
        match c {
            Min m => {
                // Upstream converts the required minimum to signed i16.
                if m.value <= 32767 { p.minimum(edge, m.value, 100000000.0); }
                if legacy { p.prefer(edge, m.value, 10000.0); }
                else { p.prefer(edge, p.extent, 1000.0); }
            },
            Max m => {
                let first = p.terms.len;
                let fixed = p.interval(edge, 1.0);
                p.rule(first, m.value - fixed, 100000000.0, false);
                p.prefer(edge, m.value, 10000.0);
            },
            Length => p.prefer(edge, share.target, 10000000.0),
            Percentage => p.prefer(edge, share.target, 1000000.0),
            Ratio => p.prefer(edge, share.target, 100000.0),
            Fill => p.prefer(edge, p.extent, 1000.0),
        }
    }
    var linked = 0;
    for a, i in weights {
        if a == 0.0 { continue; }
        if p.compact && linked > 0 { break; }
        for j in (i + 1)..n {
            if weights[j] <= 0.0 { continue; }
            linked++;
            // Normalize a pair of Fill(0) coefficients before pivoting.
            // The absolute penalty is unchanged, but no tiny pivot has
            // to amplify reduced costs from the much stronger gap rules.
            if a == 0.000001 && weights[j] == a {
                p.proportional(2 * i + 1, 2 * j + 1, 1.0, 1.0, 0.0001);
            } else {
                p.proportional(2 * i + 1, 2 * j + 1, weights[j], a, 100.0);
            }
        }
    }
    if p.compact && linked > 1 { p.omitted = true; }
    if !legacy {
        for i in 1..n { p.proportional(2 * i - 1, 2 * i + 1, 1.0, 1.0, 1.0); }
    }
}

// A dictionary row is basic = rhs - sum(coefficient * nonbasic).
// Column zero is the RHS, row zero is the objective to minimize.
root struct LayoutTableau {
    stride:      i64, height: i64,
    data:        f64[>..] = [],
    active_cols: i64[>..] = [],
    basic:       i64[>..] = [],
    nonbasic:    i64[>..] = [],
    // A soft row has slack - penalty = bound - terms. In a basis
    // containing either variable its opposite can only increase cost.
    // Outside the basis their columns are negatives and their reduced
    // costs sum to the original penalty. Store one orientation of each
    // pair and retain both original ids for Bland's pivot ordering.
    opposite: i64[>..] = [],
    // Keep the second reduced cost explicitly. Subtracting the first
    // from the pair total loses precision near degenerate pivots.
    reverse_cost: f64[>..] = [],
}
fn initialize(t: LayoutTableau&, p: const LayoutProgram&) {
    let cols = t.stride;
    t.data.resize(cols * t.height, 0.0);
    for j in cols { t.nonbasic.push(j); }
    t.basic.push(0);
    let slack = p.last + p.penalties;
    t.opposite.resize(slack + p.rules.len, 0);
    t.reverse_cost.resize(slack + p.rules.len, 0.0);
    var penalty = p.last;
    for r, i in p.rules {
        let offset = (i + 1) * cols;
        t.basic.push(slack + i);
        // Start feasible at zero. For residual z with z(0) <= 0 use
        // |z| = 2 max(0,z) - z and max(0,-z) = max(0,z) - z.
        let sign = if r.bound < 0.0 { -1.0 } else { 1.0 };
        t.data[offset] = sign * r.bound;
        for k in r.first..r.end {
            let term = p.terms[k];
            let v = term.coefficient * sign;
            t.data[offset + term.col] += v;
            if r.equality || sign < 0.0 { t.data[term.col] -= r.cost * v; }
        }
        if r.cost > 0.0 {
            let cost = if r.equality { 2.0 * r.cost } else { r.cost };
            t.opposite[slack + i] = penalty;
            t.opposite[penalty] = slack + i;
            t.reverse_cost[slack + i] = cost;
            penalty++;
        }
    }
}
fn pivot(t: LayoutTableau&, row: i64, col: i64) {
    let width = t.stride;
    let start = row * width;
    let scale = t.data[start + col];
    t.data[start + col] = 1.0;
    // Initially almost all coefficients are zero. Only the support of
    // the pivot row can affect any other row during substitution.
    t.active_cols.clear();
    for j in width {
        if t.data[start + j] != 0.0 {
            t.data[start + j] /= scale;
            t.active_cols.push(j);
        }
    }
    let old = t.basic[row];
    let entering = t.nonbasic[col];
    let reduced = t.data[col];
    if t.opposite[entering] != 0 { t.reverse_cost[entering] += reduced; }
    for j in t.active_cols {
        let id = if j == col { old } else { t.nonbasic[j] };
        if t.opposite[id] != 0 { t.reverse_cost[id] += reduced * t.data[start + j]; }
    }
    for i in t.height {
        if i == row { continue; }
        let offset = i * width;
        let weight = t.data[offset + col];
        if weight == 0.0 { continue; }
        t.data[offset + col] = 0.0;
        for j in t.active_cols { t.data[offset + j] -= weight * t.data[start + j]; }
    }
    t.basic[row] = entering;
    t.nonbasic[col] = old;
}
// Overlapping panes may move backwards. Resolve equivalent bases from
// the trailing endpoint, using the same Bland order for both pivots.
// Penalty and slack ids follow all coordinates in either order.
fn pivot_rank(id: i64, reverse_limit: i64) -> i64 {
    if id < reverse_limit { reverse_limit - id } else { id }
}
fn minimize(t: LayoutTableau&, reverse_limit: i64) -> bool {
    for step in t.height * 10 {
        var entering = 0;
        var candidate = 0;
        for j in 1..t.stride {
            let id = t.nonbasic[j];
            var next = id;
            if t.data[j] >= -0.0000001 {
                if t.opposite[id] == 0 || t.reverse_cost[id] >= -0.0000001 { continue; }
                next = t.opposite[id];
            }
            if entering == 0 || pivot_rank(next, reverse_limit) < pivot_rank(candidate, reverse_limit) { entering = j; candidate = next; }
        }
        if entering == 0 { return true; }
        if candidate != t.nonbasic[entering] {
            t.nonbasic[entering] = candidate;
            t.reverse_cost[candidate] = t.data[entering];
            t.data[entering] = t.reverse_cost[t.opposite[candidate]];
            for i in 1..t.height {
                let index = i * t.stride + entering;
                t.data[index] = -t.data[index];
            }
        }
        var leaving = 0;
        var limit = 0.0;
        for i in 1..t.height {
            let offset = i * t.stride;
            let slope = t.data[offset + entering];
            if slope <= 0.000000001 { continue; }
            let ratio = t.data[offset] / slope;
            if leaving == 0 || ratio < limit - 0.000000001 ||
                (ratio <= limit + 0.000000001 && pivot_rank(t.basic[i], reverse_limit) < pivot_rank(t.basic[leaving], reverse_limit)) {
                leaving = i;
                limit = ratio;
            }
        }
        if leaving == 0 { return false; }
        t.pivot(leaving, entering);
    }
    false
}
// Limit the dictionary itself rather than cutting off at a fixed pane
// count. Pairwise proportional constraints can dominate memory usage.
let LAYOUT_TABLEAU_CELLS = 1048576;

fn pair_count(n: i64, compact: bool) -> i64 {
    if n < 2 { return 0; }
    if compact { return n - 1; }
    return n * (n - 1) / 2;
}

fn fits_layout_tableau(spec: Layout, compact: bool = true) -> bool {
    let n = spec.constraints.len;
    // Each pane needs two coordinate columns and three hard inequalities.
    // Check before multiplying counts or building any pairwise rules.
    if n > 512 { return false; }
    let legacy = spec.flex == Flex.Legacy;
    var weighted = 0;
    var soft = n;
    for c in spec.constraints {
        match c {
            Min m => {
                if m.value <= 32767 { soft++; }
                if !legacy { weighted++; }
            },
            Max => { soft++; },
            Fill => { weighted++; },
            _ => {},
        }
    }
    soft += pair_count(weighted, compact);
    if !legacy { soft += n - 1; }
    match spec.flex {
        SpaceBetween => { soft += pair_count(n - 1, compact) + 2 * n; },
        SpaceAround => { soft += pair_count(n - 1, compact) + 2 * n + 4; },
        SpaceEvenly => { soft += pair_count(n + 1, compact) + 2 * n + 2; },
        Center => { soft += n + 2; },
        _ => { soft += n + 1; },
    }
    return (2 * n + 1) * (3 * n + 1 + soft) <= LAYOUT_TABLEAU_CELLS;
}

// Removing nonnegative pair penalties gives a lower bound. A minimizer
// attaining zero on every omitted term also minimizes the full objective.
// Check before rounding. Unequal panes can be optimal, so retry the full
// program when the certificate fails.
fn omitted_pairs_satisfied(spec: Layout, coords: const f64[:]) -> bool {
    let n = spec.constraints.len;
    if spec.flex == Flex.SpaceEvenly || spec.flex == Flex.SpaceAround || spec.flex == Flex.SpaceBetween {
        let first = if spec.flex == Flex.SpaceEvenly { 0 } else { 1 };
        for i in (first + 1)..(n + 1 - first) {
            let gap = coords[2 * i + 1] - coords[2 * i];
            for j in (i + 1)..(n + 1 - first) {
                let delta = gap - (coords[2 * j + 1] - coords[2 * j]);
                if delta < -0.000000001 || delta > 0.000000001 { return false; }
            }
        }
    }
    var skipped_anchor = false;
    for c, i in spec.constraints {
        let a = layout_share(c, 0.0, spec.flex == Flex.Legacy).weight;
        if a == 0.0 { continue; }
        if !skipped_anchor { skipped_anchor = true; continue; }
        let width = coords[2 * i + 2] - coords[2 * i + 1];
        for j in (i + 1)..n {
            let b = layout_share(spec.constraints[j], 0.0, spec.flex == Flex.Legacy).weight;
            if b == 0.0 { continue; }
            let delta = b * width - a * (coords[2 * j + 2] - coords[2 * j + 1]);
            if delta < -0.000000001 || delta > 0.000000001 { return false; }
        }
    }
    return true;
}

// Floor(scale * prefix / total) without constructing the product. The
// fractional Fill(0) weight can raise total to 4.3e15 after scaling.
// Each binary step leaves a remainder below total before the next bit.
fn weighted_prefix(scale: i64, prefix: i64, total: i64) -> i64 {
    if scale == 0 || prefix == 0 { return 0; }
    if prefix <= 9223372036854775807 / scale { return scale * prefix / total; }
    // Split scale into whole pools and a remainder. Below sqrt(i64::MAX)
    // even the largest remainder times prefix fits a signed word.
    if total <= 3037000499 {
        return scale / total * prefix + (scale % total) * prefix / total;
    }
    var bit = 1;
    while bit <= scale / 2 { bit *= 2; }
    var value = 0;
    var remainder = 0;
    while bit > 0 {
        remainder *= 2;
        if (scale & bit) != 0 { remainder += prefix; }
        value = 2 * value + remainder / total;
        remainder %= total;
        bit /= 2;
    }
    return value;
}

fn fixed_hundredths(c: Constraint, basis: i64) -> f64 {
    match c {
        Ratio r => {
            let den = if r.denominator > 0 { r.denominator as i64 } else { 1 };
            return (100.0 * basis) * (1.0 * r.numerator / den);
        },
        Percentage p => { return (100.0 * basis) * (1.0 * p.value / 100.0); },
        Length l => { return 100.0 * l.value; },
        Max m => { return 100.0 * m.value; },
        _ => { return 0.0; },
    }
}

// When equal-priority ratios exactly fill the area, subtracting their
// binary64 targets in order can leave a small deficit. Shrinking a
// local maximum saves one unit of adjacent variation per lower neighbor.
// Break equal marginal costs in source order.
fn ratio_deficit(cs: const Constraint[:], basis: i64) -> i64, f64 {
    var left = 100.0 * basis;
    var previous = 0.0;
    var best = -3;
    var at = 0;
    for c, i in cs {
        match c { Ratio => {}, _ => { return 0, 0.0; }, }
        let size = fixed_hundredths(c, basis);
        left -= size;
        var gain = 0;
        if i > 0 { gain += if size > previous { 1 } else { -1 }; }
        if i + 1 < cs.len {
            gain += if size > fixed_hundredths(cs[i + 1], basis) { 1 } else { -1 };
        }
        if gain > best && size > 0.0 { best = gain; at = i; }
        previous = size;
    }
    return at, (if left < 0.0 { left } else { 0.0 });
}

// Fixed targets can leave a fractional amount for alignment or gaps.
// Keep one cumulative share of that surplus for both endpoints of each
// pane, so no rounding error from a previous pane can propagate.
fn project_fixed_targets(spec: Layout, area: Rect, extent: i64, basis: i64, unit: i64,
    surplus: i64, edge: i64, gap: i64, spacing: i64) -> Rect[>..] {
    var panes: Rect[>..] = [];
    let n = spec.constraints.len;
    var grow = -1;
    var before = 0;
    var stride = 0;
    var total = 1;
    match spec.flex {
        Start => {},
        End => { before = 1; },
        Center => { before = 1; total = 2; },
        SpaceBetween => { stride = 1; total = n - 1; },
        SpaceEvenly => { before = 1; stride = 1; total = n + 1; },
        SpaceAround => { before = 1; stride = 2; total = 2 * n; },
        // Legacy pins the outer gaps. Prefer the latest weakest
        // target. Exceeding Max costs more than growing Length.
        Legacy => {
            if surplus > 0 {
                var best = -1;
                for c, i in spec.constraints {
                    let rank = match c {
                        Ratio => 3, Percentage => 2, Length => 1, Max => 0, _ => -1,
                    };
                    if rank >= best { grow = i; best = rank; }
                }
            }
        },
    }
    let axis = spec.direction == Direction.Horizontal;
    // Start fixes the leading edge and each internal gap. In that
    // order Ratatui evaluates the ratio coefficient in binary64 and
    // accumulates hundredths. Consult it only at exact half-hundredths
    // that separate two cells. Keep all feasibility decisions integral.
    let anchored = spec.ties == LayoutTies.Ratatui && spec.flex == Flex.Start && unit % 200 == 0;
    // A cell transition at 99/200 needs a denominator divisible by
    // 200. Distributed gaps contribute their own denominator.
    let project = n >= 2 && n <= 12 && spec.ties == LayoutTies.Ratatui &&
        ((anchored && gap != 0) || spec.flex == Flex.End || spec.flex == Flex.Center ||
         distributed_gaps(spec.flex)) && (unit % 200) * total % 200 == 0;
    var ties: i64[>..] = [];
    var reduction = 0.0;
    var from_index = 0;
    if anchored && !project && surplus == 0 {
        let at, loss = ratio_deficit(spec.constraints, basis);
        from_index = at;
        reduction = loss;
    }
    var cursor = 0.0;
    var next = 0;
    var offset = edge * unit;
    for c, i in spec.constraints {
        let prefix = before + i * stride;
        let scaled = weighted_prefix(200 * surplus, prefix, total);
        if gap < 0 && offset + scaled / 200 < 0 {
            panes.clear();
            return panes;
        }
        // A floored share can land on the threshold from above.
        // Test divisibility before projecting either edge independently.
        // A trailing zero target in a distributed layout is one anchor.
        // Keep its rational position even if both binary64 edges drift.
        let num, den = target_fraction(c, basis);
        let exact = project && (num != 0 || i + 1 < n || !distributed_gaps(spec.flex)) &&
            (200 * surplus % total) * prefix % total == 0;
        if exact && (200 * offset + scaled) % (200 * unit) == 99 * unit { ties.push(2 * i); }
        let start = if anchored { next } else { (200 * offset + scaled + 101 * unit) / (200 * unit) };
        offset += num * (unit / den);
        if i == grow { offset += surplus; }
        if gap < 0 && offset + surplus - weighted_prefix(surplus, total - prefix, total) > extent * unit {
            panes.clear();
            return panes;
        }
        var end = (200 * offset + scaled + 101 * unit) / (200 * unit);
        if project {
            if exact && (200 * offset + scaled) % (200 * unit) == 99 * unit { ties.push(2 * i + 1); }
            next = end + gap;
        } else if anchored {
            cursor += fixed_hundredths(c, basis);
            if offset % unit == 99 * (unit / 200) {
                let boundary = if i >= from_index { cursor + reduction } else { cursor };
                let rounded = ((boundary + 0.5) as! i64 + 50) / 100;
                if rounded == end - 1 { end = rounded; }
            }
            next = end + gap;
            cursor += 100.0 * gap;
        }
        panes.push(layout_rect(area, axis, start, end));
        offset += gap * unit;
    }
    if ties.len > 0 { between_ties(spec, area, extent, spacing, ties, panes); }
    return panes;
}

// If every fixed target fits and the proportional sizes meet every Min,
// no priority competes for space. Keep targets in a common integer unit
// and project cumulative weights only at the final cell boundary.
fn solve_fitting_fills(spec: Layout, area: Rect, extent: i64, spacing: i64) -> Rect[>..] {
    var panes: Rect[>..] = [];
    let n = spec.constraints.len;
    let around = spec.flex == Flex.SpaceAround;
    let even = spec.flex == Flex.SpaceEvenly;
    let edge = if spacing > 0 && (around || even) { spacing } else { 0 };
    let gap = if around { 2 * edge } else if even { edge } else { spacing };
    let budget = extent - 2 * edge - (n - 1) * gap;
    if budget <= 0 { return panes; }
    let basis = extent - (n - 1) * spacing;
    var unit = 1;
    var fixed = 0;
    var weight = 0;
    var zeros = 0;
    var minimum = 0;
    for c in spec.constraints {
        match c {
            Fill f => {
                if f.weight == 0 { zeros++; } else { weight += f.weight; }
            },
            Min m => {
                if spec.flex == Flex.Legacy { return panes; }
                if m.value > minimum { minimum = m.value; }
                weight++;
            },
            _ => {
                if n > 32768 && spacing != 0 { return panes; }
                let num, den = target_fraction(c, basis);
                let multiple = if den == 1 { 1 } else { den / layout_gcd(unit, den) };
                // The basis bounds both the pane budget and every fixed
                // target, including overlap. Allow large common denominators
                // while reserving room for two scaled terms and rounding.
                if multiple > 1 {
                    let limit = 9223372036854775807 / (400 * basis + 101);
                    if multiple > limit / unit { return panes; }
                    unit *= multiple;
                }
                fixed = fixed * multiple + num * (unit / den);
                if fixed > budget * unit { return panes; }
            },
        }
    }
    if weight == 0 && zeros == 0 {
        return project_fixed_targets(spec, area, extent, basis, unit, budget * unit - fixed, edge, gap, spacing);
    }
    if fixed == budget * unit { return panes; }
    // A pool consisting only of Fill(0) next to fixed anchors can
    // trade proportionality for lower variation across the anchors.
    if weight == 0 && zeros != n { return panes; }
    let factor = if zeros > 0 { 1000000 } else { 1 };
    let total = weight * factor + zeros;
    let pool = budget * unit - fixed;
    if minimum > budget { return panes; }
    if minimum > 0 && weighted_prefix(pool, factor, total) < minimum * unit { return panes; }

    var ties: i64[>..] = [];
    var prefix = 0;
    var start = edge;
    var offset = edge * unit;
    for c, i in spec.constraints {
        match c {
            Fill f => { prefix += if f.weight == 0 { 1 } else { f.weight * factor }; },
            Min => { prefix += factor; },
            _ => {
                let num, den = target_fraction(c, basis);
                offset += num * (unit / den);
            },
        }
        // With overlap the relaxed solution must fit before rounding.
        // Use the complementary prefix for a ceiling without multiplication.
        let scaled = weighted_prefix(pool * 200, prefix, total);
        if gap < 0 {
            if offset + pool - weighted_prefix(pool, total - prefix, total) > extent * unit ||
                (i + 1 < n && offset + scaled / 200 + gap * unit < 0) {
                panes.clear();
                return panes;
            }
        }
        // Round first to hundredths and then cells. The transition
        // occurs at 99/200, so flooring the scaled prefix is exact.
        let projected = offset * 200 + scaled + 101 * unit;
        let end = projected / (200 * unit);
        if spec.ties == LayoutTies.Ratatui && spec.flex == Flex.SpaceBetween && n <= 12 && i + 1 < n &&
            projected % (200 * unit) == 0 && scaled + weighted_prefix(pool * 200, total - prefix, total) == pool * 200 {
            ties.push(2 * i + 1);
            ties.push(2 * i + 2);
        }
        panes.push(layout_rect(area, spec.direction == Direction.Horizontal, start, end));
        start = end + gap;
        offset += gap * unit;
    }
    if ties.len > 0 { between_ties(spec, area, extent, spacing, ties, panes); }
    return panes;
}

// For a proportional pool wider than the weight threshold, each Min
// receives less than a cell. Its marginal cost stays constant. Compare
// that cost with fixed targets and the optional SpaceAround half-gaps.
// A transfer changes adjacent variation by at most four per column.
fn solve_mixed_fills(spec: Layout, area: Rect, extent: i64, spacing: i64,
    weight: i64, zeros: i64, minima: i64) -> Rect[>..] {
    var panes: Rect[>..] = [];
    let n = spec.constraints.len;
    let around = spec.flex == Flex.SpaceAround;
    let even = spec.flex == Flex.SpaceEvenly;
    let basis = extent - spacing * (n - 1);
    let budget = basis - (if around { spacing } else if even { 2 * spacing } else { 0 });
    if budget <= 0 { return panes; }
    if weight <= 1000000 || (spacing > 0 && n > 32768) {
        return solve_conflict(spec, area, extent, spacing);
    }
    let factor = if zeros == 0 { 1 } else { 1000000 };
    let total = weight * factor + zeros;
    let pool_price = 1000.0 + 100000000.0 * minima * factor / total;
    var unit = 1;
    for c in spec.constraints {
        let _, den = target_fraction(c, basis);
        let multiple = den / layout_gcd(unit, den);
        if multiple > 1000000 / unit { return solve_conflict(spec, area, extent, spacing); }
        unit *= multiple;
    }
    let prices = [10000000.0, 1000000.0, 100000.0, 10000.0, 10.0 + 100100100.0 / n, pool_price];
    var limits = [0, 0, 0, 0, 0, 0];
    var counts = [0, 0, 0, 0, 0, 0];
    fn target(c: Constraint) -> i64, i64 {
        let rank = match c {
            Length => 0, Percentage => 1, Ratio => 2, Max => 3, _ => 5,
        };
        if rank == 5 {
            return rank, match c {
                Fill f => if f.weight == 0 { 1 } else { f.weight * factor },
                _ => factor,
            };
        }
        let num, den = target_fraction(c, basis);
        return rank, num * (unit / den);
    }
    for c in spec.constraints {
        let rank, size = target(c);
        if rank < 5 && size > 0 { limits[rank] += size; counts[rank]++; }
    }
    if around { limits[4] = n * spacing * unit; }
    limits[5] = budget * unit;
    var allocation = [0, 0, 0, 0, 0, 0];
    var left = budget * unit;
    while left > 0 {
        var best = 5;
        for rank in 5 {
            if limits[rank] > 0 && prices[rank] > prices[best] { best = rank; }
        }
        for rank in 6 {
            if rank != best && limits[rank] > 0 && prices[rank] + 4.0 >= prices[best] {
                return solve_conflict(spec, area, extent, spacing);
            }
        }
        if left < limits[best] && counts[best] > 1 {
            return solve_conflict(spec, area, extent, spacing);
        }
        let take = if left < limits[best] { left } else { limits[best] };
        allocation[best] = take;
        limits[best] = 0;
        left -= take;
    }
    let pool = allocation[5];
    let space = n * spacing * unit + allocation[4];
    var fixed = 0;
    var prefix = 0;
    fn boundary(i: i64) -> i64 {
        // Partial SpaceAround gaps only occur with an empty pool.
        // Otherwise each gap offset is an exact multiple of half a cell.
        let scaled = fixed * 200 + weighted_prefix(pool * 200, prefix, total);
        let offset = if around { (2 * i + 1) * space * 100 }
                     else { (i + (if even { 1 } else { 0 })) * spacing * unit * 200 * n };
        let hundredths = (scaled * n + offset + unit * n) / (2 * unit * n);
        return (hundredths + 50) / 100;
    }
    for c, i in spec.constraints {
        let start = boundary(i);
        let rank, size = target(c);
        if rank == 5 { prefix += size; }
        else { fixed += if size < allocation[rank] { size } else { allocation[rank] }; }
        panes.push(layout_rect(area, spec.direction == Direction.Horizontal, start, boundary(i)));
    }
    return panes;
}

// At fixed pane budget B write d[i] = size[i] - B*w[i]/W.
// Summing |w[j]*d[i]-w[i]*d[j]| over pairs crossing from positive
// to negative deviations (including zeros on either side) already
// costs W*sum(d positive). The Min discount is at most 100000000
// per transferred column and adjacent variation can save at most 4.
// Above this threshold even one underfilled Min cannot break the ratio.
fn solve_heavy_fills(spec: Layout, area: Rect, extent: i64, spacing: i64) -> Rect[>..] {
    var empty: Rect[>..] = [];
    var total = 0;
    var minima = 0;
    var variation = 0;
    var previous = 0;
    var minimum = 0;
    var index = -1;
    var mixed = false;
    var zeros = 0;
    for c, i in spec.constraints {
        var weight = 1;
        match c {
            Min m => {
                if m.value > 0 && m.value <= 32767 { minima++; minimum = m.value; index = i; }
            },
            Fill f => {
                if f.weight == 0 { zeros++; mixed = true; }
                weight = f.weight;
            },
            _ => { mixed = true; continue; },
        }
        if previous > 0 {
            variation += if weight > previous { weight - previous } else { previous - weight };
        }
        total += weight;
        previous = weight;
    }
    if minima == 0 { return empty; }
    if mixed {
        // Below 900000 the Min price still exceeds Length even after
        // the proportional discount. Above it a fixed target can win.
        if total < 900000 { return empty; }
        return solve_mixed_fills(spec, area, extent, spacing, total, zeros, minima);
    }
    let n = spec.constraints.len;
    let around = spec.flex == Flex.SpaceAround;
    let even = spec.flex == Flex.SpaceEvenly;
    // At equality the two slopes cancel. Adjacent widths decide the
    // split, so keep every penalty in the bounded solver.
    if total == 1000000 { return solve_conflict(spec, area, extent, spacing); }
    if total < 1000000 {
        // Below the proportional threshold a single Min absorbs the
        // budget until satisfied. Its Fill neighbours reduce the gain
        // of shrinking SpaceAround gaps even while they have zero size.
        if !around || spacing == 0 || minima != 1 { return empty; }
        let degree = if index == 0 || index == n - 1 { 1 } else { 2 };
        let gain = 100000000 - 100 * (total - 1) + 990 - degree;
        if gain * n >= 100100100 || extent >= 2 * n * spacing + minimum { return empty; }
        let budget = if extent > 2 * n * spacing { extent - 2 * n * spacing } else { 0 };
        var sizes: i64[>..] = [];
        sizes.resize(n, 0);
        sizes[index] = budget;
        return project_around(spec, area, sizes, extent - budget, 0);
    }
    var gap = spacing;
    if around {
        // Each Min gets B/W < 1, so its marginal benefit is constant.
        // Reducing the outer half-gaps costs 100100100/n per column.
        let benefit = 990 * total + 100000000 * minima - variation;
        if benefit * n <= 100100100 * total { gap *= 2; }
    }
    let reserved = gap * (if around { n } else if even { n + 1 } else { n - 1 });
    if around && reserved >= extent {
        var zeros: i64[>..] = [];
        zeros.resize(n, 0);
        return project_around(spec, area, zeros, extent, 0);
    }
    if reserved >= extent { return empty; }
    var sizes: i64[>..] = [];
    for c in spec.constraints {
        let weight = match c { Fill f => f.weight as i64, _ => 1, };
        sizes.push((extent - reserved) * weight);
    }
    return project_scaled(spec, area, sizes, total, gap, if even { gap } else { 0 }, around);
}

// At zero width each Fill contributes at most 100*weight to the
// slope of every Min. Even with 65534 Min neighbours, the remaining
// Min price must exceed both Length and the two SpaceAround edge ties
// spread across at least three internal gaps.
const MAX_SECONDARY_WEIGHT = 196605;
fn secondary_weight(c: Constraint) -> i64 {
    match c {
        Fill f => if f.weight == 0 { 1 } else { f.weight },
        _ => 0,
    }
}

// For Min/Length layouts with a deficit, a column removed from an isolated
// interior peak saves two units of adjacent variation, versus one at an end.
// A greedy allocation alone does not prove optimality. Propagate the possible
// slopes of |width[i]-width[i+1]| and require a common marginal cost on every
// shortened pane. A tie permits any slope in [-1,1].
fn peak_certificate(spec: Layout, sizes: const i64[:], marginal: i64) -> bool {
    scaled_peak_certificate(spec, sizes, marginal, 1)
}

// An unequal pair fixes the slope of its absolute difference. At
// equality intersect the propagated interval with [-den,den].
fn edge_slopes(low: i64, high: i64, a: i64, b: i64, den: i64) -> i64, i64 {
    let lower = if a > b { den } else { -den };
    let upper = if a < b { -den } else { den };
    return (if low > lower { low } else { lower }), (if high < upper { high } else { upper });
}

// Widths and slopes share one denominator. Only the final partially
// lowered group can be fractional.
fn scaled_peak_certificate(spec: Layout, sizes: const i64[:], marginal: i64, den: i64) -> bool {
    if sizes.len != spec.constraints.len || den < 1 || den > 65535 || marginal < -2 * den || marginal > 2 * den { return false; }
    var fill_weight = 0;
    var has_minimum = false;
    var low = 0;
    var high = 0;
    for c, i in spec.constraints {
        match c {
            Length l => {
                if sizes[i] < 0 || sizes[i] > l.value * den { return false; }
                // right slope - left slope equals marginal below target,
                // and is at most marginal at a target's absolute-value kink.
                low = if sizes[i] < l.value * den { low + marginal } else { -den };
                // At zero the nonnegative-width constraint permits a
                // larger slope difference (no further shrinking).
                high = if sizes[i] == 0 { den } else { high + marginal };
            },
            Min m => {
                has_minimum = true;
                if m.value > 32767 || sizes[i] != m.value * den { return false; }
                low = -den;
                high = den;
            },
            _ => {
                if sizes[i] != 0 { return false; }
                // Under Length pressure the price of one column exceeds
                // every weaker target, including a Fill paired with all
                // Min panes. The lower bound at zero absorbs the residual.
                fill_weight += secondary_weight(c);
                low = -den;
                high = den;
            },
        }
        if i + 1 == sizes.len { return low <= 0 && high >= 0 && (!has_minimum || fill_weight <= MAX_SECONDARY_WEIGHT); }
        let lower, upper = edge_slopes(low, high, sizes[i], sizes[i + 1], den);
        low = lower;
        high = upper;
        if low > high { return false; }
    }
    false
}

// A horizontal slice through the Length caps is a set of disjoint runs.
// Each column of height added across a run consumes its pane count in
// cells. At each boundary it adds one unit of variation, saves one if
// the adjacent Min already reaches this level, or costs zero at an edge.
struct LengthRun { start: i64, end: i64, height: i64, cost: i64, next: i64 }
struct LengthLevel { end: i64, cap: i64 }

// Use a short list until there are enough runs to justify indexing by
// span. For cost +/-1 the key is twice the span, for +/-2 it is the span.
let SMALL_RUNS = 16;
root struct LengthQueue {
    runs:     LengthRun[>..] = [],
    negative: i64[>..]       = [],
    neutral:  i64            = -1,
    positive: i64[>..]       = [],
}

fn bucket_run(queue: LengthQueue&, index: i64) {
    let r = queue.runs[index];
    let span = r.end - r.start;
    let key = if r.cost == 1 || r.cost == -1 { 2 * span } else { span };
    if r.cost < 0 {
        if queue.negative.len <= key { queue.negative.resize(key + 1, -1); }
        queue.runs[index].next = queue.negative[key];
        queue.negative[key] = index;
    } else if r.cost > 0 {
        if queue.positive.len <= key { queue.positive.resize(key + 1, -1); }
        queue.runs[index].next = queue.positive[key];
        queue.positive[key] = index;
    } else {
        queue.runs[index].next = queue.neutral;
        queue.neutral = index;
    }
}

fn record_run(queue: LengthQueue&, start: i64, end: i64,
    base: i64, top: i64, before: i64, after: i64) {
    // A negative neighbor denotes the outer edge. Split the slice when
    // either neighbor changes from covering a level to being below it.
    var low = base;
    while low < top {
        var high = top;
        var cost = 0;
        for neighbor in [before, after] {
            if neighbor < 0 { continue; }
            if neighbor > low {
                cost--;
                if neighbor < high { high = neighbor; }
            } else { cost++; }
        }
        let index = queue.runs.len;
        queue.runs.push(LengthRun { start, end, high - low, cost, -1 });
        if index == SMALL_RUNS {
            for j in 0..SMALL_RUNS { queue.bucket_run(j); }
        }
        if index >= SMALL_RUNS { queue.bucket_run(index); }
        low = high;
    }
}

// Link runs in allocation order. Positive costs use the trailing pane
// first on ties. Secondary constraints use this order for zero costs
// too. Negative ties consume enclosing runs first.
fn order_small_runs(runs: LengthRun[:], trailing_zero: bool) -> i64 {
    var head = -1;
    // A few runs can span thousands of panes. Bound insertion work
    // by the number of runs and avoid allocating a bucket per pane.
    for i in 0..runs.len {
        let run = runs[i];
        var prev = -1;
        var next = head;
        while next >= 0 {
            let other = runs[next];
            let diff = run.cost * (other.end - other.start) - other.cost * (run.end - run.start);
            if diff < 0 || (diff == 0 && (run.cost < 0 || (run.cost == 0 && !trailing_zero))) { break; }
            prev = next;
            next = other.next;
        }
        runs[i].next = next;
        if prev < 0 { head = i; } else { runs[prev].next = i; }
    }
    return head;
}

fn take_bucket(queue: LengthQueue&, step: i64, trailing_zero: bool = false) -> i64 {
    if queue.runs.len <= SMALL_RUNS { return order_small_runs(queue.runs[..], trailing_zero); }
    if step < queue.negative.len { return queue.negative[step]; }
    let neutral = step == queue.negative.len;
    if neutral && !trailing_zero { return queue.neutral; }
    // Positive costs come last, in descending span order. Reverse
    // only the buckets we actually use to preserve trailing-first ties.
    let key = queue.positive.len + queue.negative.len - step;
    var index = if neutral { queue.neutral } else { queue.positive[key] };
    var head = -1;
    while index >= 0 {
        let next = queue.runs[index].next;
        queue.runs[index].next = head;
        head = index;
        index = next;
    }
    return head;
}

fn distribute_lengths(sizes: i64[:], budget: i64) -> i64, i64 {
    let empty: Constraint[>..] = [];
    distribute_runs(sizes, budget, empty)
}

fn distribute_runs(sizes: i64[:], budget: i64, constraints: const Constraint[:], rank: i64 = 1) -> i64, i64 {
    let n = sizes.len;
    var stack: LengthLevel[>..] = [];
    var queue = LengthQueue { .. };
    var left = budget;
    // Prepending to each bucket reverses traversal order. Scan from
    // the right so disjoint equal-price runs prefer earlier panes.
    var last = n;
    var last_height = 0;
    for step in 0..(n + 1) {
        let i = n - 1 - step;
        var fixed = i < 0;
        if !fixed && constraints.len > 0 {
            match constraints[i] {
                Min => { fixed = true; },
                Length => { fixed = rank > 1; },
                Percentage => { fixed = rank > 1 && rank != 2; },
                Ratio => { fixed = rank > 1 && rank != 3; },
                Max => { fixed = rank > 1 && rank != 4; },
                Fill => { fixed = rank > 1; },
            }
        }
        let cap = if fixed { 0 } else { sizes[i] };
        var end = i + 1;
        // The stack holds increasing caps. Each pop closes a maximal
        // run of available heights above both of its outside neighbors.
        while stack.len > 0 && stack[stack.len - 1].cap > cap {
            let level = stack.pop();
            end = level.end;
            let below = if stack.len == 0 { 0 } else { stack[stack.len - 1].cap };
            let base = if below > cap { below } else { cap };
            let before = if i < 0 { -1 } else if fixed { sizes[i] } else { 0 };
            let after = if end == n { -1 } else if end == last { last_height } else { 0 };
            queue.record_run(i + 1, end, base, level.cap, before, after);
        }
        if fixed && i >= 0 {
            left -= sizes[i];
            if left < 0 { return 0, 0; }
            last = i;
            last_height = sizes[i];
            if i + 1 < n { sizes[i + 1] -= last_height; }
        } else if !fixed {
            if cap > 0 && (stack.len == 0 || stack[stack.len - 1].cap < cap) {
                stack.push(LengthLevel { end, cap });
            }
            // After reading this cap, reuse its slot as a difference.
            // Only the nearest fixed neighbor is needed by later pops.
            sizes[i] = 0;
        }
    }
    // Only the final run may need a fractional level. Accumulate the
    // integral part by range updates to avoid revisiting nested runs.
    for step in 0..(queue.negative.len + 1 + queue.positive.len) {
        var index = queue.take_bucket(step, rank > 1);
        while index >= 0 {
            let run = queue.runs[index];
            let count = run.end - run.start;
            let room = count * run.height;
            if left <= room {
                var level = 0;
                for i in 0..n {
                    level += sizes[i];
                    sizes[i] = level * count;
                    if i >= run.start && i < run.end { sizes[i] += left; }
                }
                return run.cost, count;
            }
            sizes[run.start] += run.height;
            if run.end < n { sizes[run.end] -= run.height; }
            left -= room;
            index = run.next;
        }
    }
    return 0, 0;
}

// No cell can remove more than two units of adjacent variation. A
// single Length between fixed minima does so up to the smaller neighbor.
fn between_capacity(a: i64, cap: i64, b: i64) -> i64 {
    let lower = if a < b { a } else { b };
    if cap < lower { cap } else { lower }
}

// Once capacity is known to cover the budget, assign these cheapest
// intervals from left to right, in the same order as the general queue.
fn fill_between_minima(spec: Layout, sizes: i64[:], available: i64) {
    var left = available;
    var previous = -3;
    var cap = 0;
    for c, i in spec.constraints {
        match c {
            Min => {
                if i - previous == 2 && left > 0 {
                    let room = between_capacity(sizes[i - 2], cap, sizes[i]);
                    sizes[i - 1] = if room < left { room } else { left };
                    left -= sizes[i - 1];
                }
                previous = i;
            },
            _ => { cap = sizes[i]; sizes[i] = 0; },
        }
    }
    assert(left == 0);
}

// At full overlap every pane can cover the entire viewport. All
// pair penalties vanish. SpaceAround must pay for two edge ties, so
// check the weakest pane price against the cost per internal gap.
fn supports_full_overlap(spec: Layout, extent: i64) -> bool {
    let n = spec.constraints.len;
    if spec.flex == Flex.Legacy || spec.flex == Flex.SpaceEvenly || n < 3 { return false; }
    let around = spec.flex == Flex.SpaceAround;
    if around && n < 4 { return false; }
    for c in spec.constraints {
        match c {
            Min m => { if m.value < extent || m.value > 32767 { return false; } },
            Length l => { if l.value < extent || (around && n < 22) { return false; } },
            _ => { return false; },
        }
    }
    true
}

fn around_overlap_can_grow(n: i64, minima: i64) -> bool {
    n <= 65535 && minima > 0 && (992 + 100 * (minima - 1)) * (n - 1) > 200200200
}

// For a fixed pane budget the smallest Min panes rise together. Separating
// two tied panes costs 100 per column, more than either adjacent edge can
// save. Raising k active panes among m minima reduces k*(m-k) pair
// distances. A Length never joins that pool. Each boundary with a
// narrower or equal Length costs one, a taller neighbor saves one.
// Between single and double spacing, one more pane column costs
// 100100100/n in outer-gap penalties and saves 1000-10 in growth costs.
// With overlap the two edge gaps stay at zero. Their two equality
// penalties charge 200200200/(n-1) per column of extra pane width.
fn growing_minimum(c: Constraint, level: i64) -> bool {
    match c { Min m => m.value <= level, _ => false, }
}

fn around_level(spec: Layout, sizes: const i64[:], minima: i64, level: i64, overlap: bool) -> i64, i64, bool {
    let n = sizes.len;
    var active = 0;
    var changes = 0;
    var used = 0;
    var previous = false;
    for size, i in sizes {
        let growing = growing_minimum(spec.constraints[i], level);
        if growing { active++; used += level; } else { used += size; }
        if i > 0 && previous != growing {
            let neighbor = if growing { sizes[i - 1] } else { size };
            changes += if neighbor > level { 1 } else { -1 };
        }
        previous = growing;
    }
    let saving = active * (990 + 100 * (minima - active)) + changes;
    let raise = if overlap { saving * (n - 1) > 200200200 * active }
        else { saving * n > 100100100 * active };
    return used, active, raise;
}

fn solve_around_minima(spec: Layout, area: Rect, extent: i64, gap: i64,
    sizes: i64[:], minima: i64) -> Rect[>..] {
    let n = sizes.len;
    let overlap = gap < 0;
    let lower_gap = if overlap { 0 } else { 2 * gap };
    let lower = if overlap { extent } else { extent - 2 * n * gap };
    let upper = if overlap { extent - (n - 1) * gap } else { extent - n * gap };
    // Each new active pane lowers the pair saving per column by 100.
    // The boundary term per active pane is in [-2,2]. Between Min
    // thresholds it can only decrease as fixed neighbors are passed.
    var low = 0;
    var high = extent + 1;
    while high - low > 1 {
        let mid = (low + high) / 2;
        let used, count, raise = around_level(spec, sizes, minima, mid - 1, overlap);
        let limit = if raise { upper } else { lower };
        if count == 0 || used + count <= limit { low = mid; } else { high = mid; }
    }
    let used, count, raise = around_level(spec, sizes, minima, low, overlap);
    let limit = if raise { upper } else { lower };
    if used < limit {
        // The last step hit a gap bound between two integer levels.
        let extra = limit - used;
        for size, i in sizes {
            sizes[i] = if growing_minimum(spec.constraints[i], low) { low * count + extra } else { size * count };
        }
        return project_scaled(spec, area, sizes, count, (if raise { gap } else { lower_gap }), 0, !overlap);
    }
    if overlap && used > extent {
        return project_overlap_targets(spec, area, extent, used - extent, false, low);
    }
    return project_around(spec, area, sizes, extent - used, low);
}

// Round the absolute half-gap offset to hundredths before rounding to cells.
fn project_around(spec: Layout, area: Rect, sizes: const i64[:], space: i64, low: i64) -> Rect[>..] {
    var result: Rect[>..] = [];
    let n = sizes.len;
    var offset = 0;
    for size, i in sizes {
        let width = if size < low && growing_minimum(spec.constraints[i], low) { low } else { size };
        let hundredths = ((2 * i + 1) * space * 100 + n) / (2 * n);
        let start = offset + (hundredths + 50) / 100;
        result.push(layout_rect(area, spec.direction == Direction.Horizontal, start, start + width));
        offset += width;
    }
    return result;
}

fn solve_peaks(spec: Layout, area: Rect, extent: i64, spacing: i64) -> Rect[>..] {
    var result: Rect[>..] = [];
    let n = spec.constraints.len;
    // At most 65534 other weighted Min panes contribute 100 each. Even
    // together they cannot overcome the Length/Min priority gap.
    if n < 3 || n > 65535 || spacing < -32767 || spacing > 32767 || spec.flex == Flex.Legacy { return result; }
    let around = spec.flex == Flex.SpaceAround && spacing > 0;
    // With half-size edges, reducing all gaps by one column in total
    // costs 10 + 100100100/n until the middle gaps reach spacing.
    // Below eleven panes the gap price outweighs shrinking a Length.
    // Keep a full spacing at each edge and twice that between panes.
    // Outer gaps cannot be negative. SpaceEvenly ties every middle
    // gap to both edges. SpaceAround has only two such ties in total,
    // so their combined price covers at most 20 negative middle gaps.
    let distributed = spacing < 0 && spec.flex == Flex.SpaceAround && n >= 22;
    let pinned = spacing < 0 && (spec.flex == Flex.SpaceEvenly || (spec.flex == Flex.SpaceAround && !distributed));
    let gap = if pinned { 0 } else if around && n < 11 { 2 * spacing } else { spacing };
    let edge = if spec.flex == Flex.SpaceEvenly { gap } else { 0 };
    let reserved = if around { n * gap } else { 2 * edge + (n - 1) * gap };
    var deficit = reserved - extent;
    var minima = 0;
    var secondary = false;
    var mandatory = 0;
    var capacity = 0;
    var previous = -3;
    var sizes: i64[>..] = [];
    for c, i in spec.constraints {
        match c {
            Length l => { sizes.push(l.value); },
            Min m => {
                if m.value > 32767 { return result; }
                minima++;
                mandatory += m.value;
                if i - previous == 2 { capacity += between_capacity(sizes[i - 2], sizes[i - 1], m.value); }
                previous = i;
                sizes.push(m.value);
            },
            _ => { secondary = true; sizes.push(0); },
        }
        deficit += sizes[sizes.len - 1];
    }
    // If every stronger request fits, growth and proportional terms
    // can give remaining space to the secondary panes.
    if secondary && deficit <= 0 { return result; }
    if distributed && deficit <= 0 {
        if around_overlap_can_grow(n, minima) {
            return solve_around_minima(spec, area, extent, spacing, sizes[..], minima);
        }
        // Two edge equalities cost less than shrinking a Length. Keep
        // every target and spread the required overlap over n-1 gaps.
        // Growing a Min must not pay for another unit of overlap.
        let excess = deficit - reserved;
        if excess <= 0 { return result; }
        return project_overlap_targets(spec, area, extent, excess, false);
    }
    if around && minima > 0 && deficit <= 0 && (992 + 100 * (minima - 1)) * n > 100100100 {
        return solve_around_minima(spec, area, extent, spacing, sizes[..], minima);
    }
    if around && n < 11 && deficit <= 0 { return result; }
    if deficit <= 0 {
        // All targets fit. The gap price must dominate even the greatest
        // possible saving from growing a minimum and equalizing Min pairs.
        if !around || -deficit > n * spacing { return result; }
        return project_around(spec, area, sizes[..], n * spacing - deficit, 0);
    }
    if extent < reserved + mandatory { return result; }
    if capacity >= extent - reserved - mandatory {
        fill_between_minima(spec, sizes[..], extent - reserved - mandatory);
        return project_peaks(spec, area, sizes, -2, 1, gap, edge, around);
    }
    let constraints = if minima == 0 { spec.constraints[..0] } else { spec.constraints };
    let price, scale = distribute_runs(sizes[..], extent - reserved, constraints);
    return project_peaks(spec, area, sizes, price, scale, gap, edge, around);
}

fn project_peaks(spec: Layout, area: Rect, sizes: const i64[:], marginal: i64, den: i64,
    spacing: i64, edge: i64, around: bool) -> Rect[>..] {
    var result: Rect[>..] = [];
    if !scaled_peak_certificate(spec, sizes, marginal, den) { return result; }
    return project_scaled(spec, area, sizes, den, spacing, edge, around);
}

// Only the first unsatisfied priority competes for the remaining budget.
// Stronger targets are fixed anchors. Weaker ones still separate runs.
fn shortage_rank(items: const LayoutShare[:], budget: f64) -> i64 {
    var totals = [0.0, 0.0, 0.0, 0.0, 0.0];
    var counts = [0, 0, 0, 0, 0];
    for item in items {
        if item.priority >= 5 { continue; }
        totals[item.priority] += item.target;
        counts[item.priority]++;
    }
    var left = budget;
    for total, rank in totals {
        if left <= 0.000001 { return 0; }
        if total > left + 0.000001 {
            return if rank >= 2 && counts[rank] >= 2 { rank } else { 0 };
        }
        left -= total;
    }
    return 0;
}

fn layout_gcd(a: i64, b: i64) -> i64 {
    var x = a;
    var y = b;
    while y > 0 {
        let remainder = x % y;
        x = y;
        y = remainder;
    }
    x
}

// No pane can consume more than the whole basis. Reduce the fraction
// before scaling so a large, nearly integral ratio stays representable.
fn target_fraction(c: Constraint, basis: i64) -> i64, i64 {
    var num = 0;
    var den = 1;
    match c {
        Length l => { return l.value, 1; },
        Min m => { return m.value, 1; },
        Max m => { return m.value, 1; },
        Percentage p => { num = p.value; den = 100; },
        Ratio r => { num = r.numerator; if r.denominator > 0 { den = r.denominator; } },
        Fill => { return 0, 1; },
    }
    if num >= den { return basis, 1; }
    num *= basis;
    let divisor = layout_gcd(num, den);
    return num / divisor, den / divisor;
}

fn solve_secondary(spec: Layout, area: Rect, items: const LayoutShare[:], rank: i64,
    basis: i64, budget: i64, spacing: i64) -> Rect[>..] {
    var empty: Rect[>..] = [];
    let n = items.len;
    if rank < 2 || rank > 4 || n < 3 || n > 65535 || budget <= 0 || basis < budget ||
        spec.flex == Flex.Legacy || (spacing != 0 && n > 32768) { return empty; }
    let price = if rank == 2 { 1000000 } else if rank == 3 { 100000 } else { 10000 };
    let around = spec.flex == Flex.SpaceAround;
    // Both half-sized edge ties must support the marginal price.
    if around && ((spacing > 0 && (price - 8) * n > 100100100) ||
        (spacing < 0 && (price - 8) * (n - 1) > 200200200)) { return empty; }
    var unit = 1;
    var minima = 0;
    var fill_weight = 0;
    var fills = 0;
    for c, i in spec.constraints {
        match c {
            Min m => {
                if m.value > 32767 { return empty; }
                minima++;
            },
            Fill => { fills++; fill_weight += secondary_weight(c); },
            _ => {},
        }
        if items[i].priority > rank { continue; }
        let _, den = target_fraction(c, basis);
        let factor = den / layout_gcd(unit, den);
        if factor > 1000000 / unit { return empty; }
        unit *= factor;
    }
    // A Fill growing from zero can save 100 for each Min neighbour.
    if minima > 0 && (fill_weight > MAX_SECONDARY_WEIGHT || 1004 + 100 * minima >= price) { return empty; }
    if basis * unit > 1000000000000 { return empty; }
    // At either outer boundary a negative internal gap needs a pane
    // at least as wide as the overlap, unless the outer spacer grows.
    // Moving that space into a weaker target must not increase cost.
    let pinned = spacing < 0 && (around || spec.flex == Flex.SpaceEvenly);
    let depth = if spacing < 0 && !pinned { -spacing } else { 0 };
    var sizes: i64[>..] = [];
    var fixed = 0;
    var total = 0;
    for c, i in spec.constraints {
        var value = 0;
        if items[i].priority <= rank {
            let num, den = target_fraction(c, basis);
            value = num * (unit / den);
        } else if depth > 0 && (i == 0 || i + 1 == n) {
            if items[i].priority == 5 {
                // Fill growth is worth 1000 per cell. Eight Min links
                // cost at most 800, even against a 100-point edge gap.
                if minima > 8 || fills != 1 { return empty; }
            } else if items[i].target < depth { return empty; }
            value = depth * unit;
        }
        if items[i].priority != rank { fixed += value; }
        total += value;
        sizes.push(value);
    }
    if fixed >= budget * unit || total <= budget * unit { return empty; }
    let marginal, den = distribute_runs(sizes[..], budget * unit, spec.constraints, rank);
    if den <= 0 { return empty; }
    var low = 0;
    var high = 0;
    var sum = 0;
    for c, i in spec.constraints {
        let size = sizes[i];
        sum += size;
        if items[i].priority == rank {
            let num, divisor = target_fraction(c, basis);
            let cap = num * (unit / divisor) * den;
            if size < 0 || size > cap { return empty; }
            low = if size < cap { low + marginal } else { -den };
            high = if size == 0 { den } else { high + marginal };
        } else {
            if items[i].priority < rank {
                let num, divisor = target_fraction(c, basis);
                if size != num * (unit / divisor) * den { return empty; }
            } else {
                let required = if i == 0 || i + 1 == n { depth * unit * den } else { 0 };
                if size != required { return empty; }
            }
            low = -den;
            high = den;
        }
        if i + 1 < n {
            let lower, upper = edge_slopes(low, high, sizes[i], sizes[i + 1], den);
            low = lower;
            high = upper;
            if low > high { return empty; }
        }
    }
    if low > 0 || high < 0 || sum != budget * unit * den { return empty; }
    let gap = if pinned { 0 } else if around { 2 * spacing } else { spacing };
    let edge = if spec.flex == Flex.SpaceEvenly { gap } else { 0 };
    return project_scaled(spec, area, sizes, unit * den, gap, edge, around);
}

fn project_scaled(spec: Layout, area: Rect, sizes: const i64[:], den: i64,
    spacing: i64, edge: i64, around: bool) -> Rect[>..] {
    var result: Rect[>..] = [];
    if spacing < 0 {
        // The relaxed optimum remains optimal if every exact endpoint
        // lies in the viewport. Check before rounding or constructing Rects.
        let limit = den * (if spec.direction == Direction.Horizontal {
            area.right() as i64 - area.x
        } else { area.bottom() as i64 - area.y });
        var start = 0;
        for size in sizes {
            if start < 0 || start + size > limit { return result; }
            start += size + spacing * den;
        }
    }
    let half = if around { spacing * 50 } else { edge * 100 };
    var used = 0;
    var cursor = (half + 50) / 100;
    for size in sizes {
        used += size;
        // Round absolute boundaries to hundredths first, then to cells.
        let end = ((100 * used + den / 2) / den + half + 50) / 100;
        result.push(layout_rect(area, spec.direction == Direction.Horizontal, cursor, end));
        used += spacing * den;
        cursor = end + spacing;
    }
    result
}

// When only part of the requested overlap is needed, every internal
// gap is -excess/(n-1). Compute the positions before rounding. A pane
// may start before its predecessor, but neither endpoint may leave the area.
fn project_overlap_targets(spec: Layout, area: Rect, extent: i64, excess: i64,
    minimums_only: bool, floor: i64 = 0) -> Rect[>..] {
    var result: Rect[>..] = [];
    let span = spec.constraints.len - 1;
    if span <= 0 || excess <= 0 { return result; }
    var numerator = 0;
    for c in spec.constraints {
        let size = match c {
            Min m => if m.value < floor { floor } else { m.value as i64 },
            Length l => if minimums_only { 0 } else { l.value as i64 },
            _ => 0,
        };
        if numerator < 0 || numerator + size * span > extent * span {
            var empty: Rect[>..] = [];
            return empty;
        }
        let start = ((100 * numerator + span / 2) / span + 50) / 100;
        result.push(layout_rect(area, spec.direction == Direction.Horizontal, start, start + size));
        numerator += size * span - excess;
    }
    result
}

// With too little room for all Min targets, every Length falls to zero.
// Equalize the remaining panes up to their individual caps. Find the
// integer part of the common level first, then carry the fractional part
// as a ratio so a boundary at exactly 0.495 never drifts below the tie.
fn solve_minimums(spec: Layout, area: Rect, available: i64, spacing: i64) -> Rect[>..] {
    var result: Rect[>..] = [];
    let n = spec.constraints.len;
    if n < 3 || n > 65535 || available <= 0 || spacing < -32767 || spec.flex == Flex.Legacy { return result; }
    var total = 0;
    var low = 0;
    var high = 0;
    var smallest = 32767;
    var count = 0;
    var fill_weight = 0;
    for c in spec.constraints {
        match c {
            Min m => {
                if m.value > 32767 { return result; }
                if m.value == 0 { continue; }
                if high < m.value { high = m.value; }
                if smallest > m.value { smallest = m.value; }
                total += m.value;
                count++;
            },
            _ => { fill_weight += secondary_weight(c); },
        }
    }
    if total <= available || fill_weight > MAX_SECONDARY_WEIGHT { return result; }
    var budget = available;
    var gap = spacing;
    if spacing < 0 {
        if spec.flex == Flex.SpaceEvenly || (spec.flex == Flex.SpaceAround && n == 3) {
            gap = 0;
        } else if spec.flex == Flex.SpaceAround {
            // Two edge ties cost 200200200/(n-1) per column. From four
            // panes on, overlapping costs less than shortening a Min.
            budget -= (n - 1) * spacing;
            if total <= budget {
                // At 22 panes the next column of overlap may also pay
                // for a Length. That regime belongs to solve_peaks.
                // Uniform Min targets have zero pair cost, even beyond
                // the conservative mixed-pair price bound in solve_peaks.
                if n >= 22 && (count != n || high != smallest) { return result; }
                return project_overlap_targets(spec, area, available, total - available, true);
            }
        }
    }
    var pool = budget;
    if smallest * count <= budget {
        // sum(min(target, low)) <= budget < sum(min(target, high)).
        low = smallest;
        while high - low > 1 {
            let mid = (low + high) / 2;
            var used = 0;
            for c in spec.constraints {
                match c {
                    Min m => { used += if m.value < mid { m.value } else { mid }; },
                    _ => {},
                }
            }
            if used > budget { high = mid; } else { low = mid; }
        }
        for c in spec.constraints {
            match c {
                Min m => {
                    if m.value > 0 && m.value <= low { pool -= m.value; count--; }
                },
                _ => {},
            }
        }
    }
    // SpaceAround uses half a gap on either edge under Min pressure.
    // Add the exact half before projecting each cumulative boundary.
    let edge = if gap <= 0 { 0 } else if spec.flex == Flex.SpaceAround { 50 * gap }
        else if spec.flex == Flex.SpaceEvenly { 100 * gap } else { 0 };
    let extent = budget + (n - 1) * gap;
    var fixed = 0;
    var shared = 0;
    var start = (edge + 50) / 100;
    for c in spec.constraints {
        match c {
            Min m => {
                if m.value <= low { fixed += m.value; }
                else { shared += pool; }
            },
            _ => {},
        }
        if gap < 0 {
            let exact = fixed * count + shared;
            if exact > extent * count || (exact < -gap * count && result.len + 1 < n) {
                var empty: Rect[>..] = [];
                return empty;
            }
        }
        let end = fixed + ((100 * shared + count / 2) / count + edge + 50) / 100;
        result.push(layout_rect(area, spec.direction == Direction.Horizontal, start, end));
        fixed += gap;
        start = end + gap;
    }
    result
}

fn solve_conflict(spec: Layout, area: Rect, extent: i64, spacing: i64) -> Rect[>..] {
    var empty: Rect[>..] = [];
    let fits_full = fits_layout_tableau(spec, false);
    if !fits_full && !(spec.flex == Flex.SpaceAround && spacing > 0) {
        let peaks = solve_peaks(spec, area, extent, spacing);
        if peaks.len != 0 { return peaks; }
    }
    if spec.constraints.len >= 16 {
        if !fits_full && !fits_layout_tableau(spec) { return empty; }
        let compact = solve_program(spec, area, extent, spacing, true);
        if compact.len > 0 { return compact; }
    }
    if !fits_full { return empty; }
    return solve_program(spec, area, extent, spacing, false);
}

// A contiguous run of underfilled Legacy minima pays the same total
// penalty for every distribution of its width. Preserve each gap and
// both outer endpoints while satisfying earlier requests first.
fn order_legacy_minima(spec: Layout, coords: f64[:], extent: i64) {
    var i = 0;
    while i < spec.constraints.len {
        var end = i;
        var total = 0.0;
        while end < spec.constraints.len {
            let edge = 2 * end + 1;
            let target = match spec.constraints[end] { Min m => m.value as i64, _ => -1, };
            let width = coords[edge + 1] - coords[edge];
            if target < 0 || target > 32767 || width > target + 0.000001 { break; }
            if end > i && coords[edge] > coords[edge - 1] { break; }
            total += width;
            end++;
        }
        if end <= i + 1 { i++; continue; }
        for j in i..(end - 1) {
            let edge = 2 * j + 1;
            let target = match spec.constraints[j] { Min m => m.value as i64, _ => 0, };
            let gap = coords[edge + 2] - coords[edge + 1];
            let take = if total < target { total } else { 1.0 * target };
            let next = coords[edge] + take;
            coords[edge + 1] = if next < extent { next } else { 1.0 * extent };
            coords[edge + 2] = coords[edge + 1] + gap;
            total -= coords[edge + 1] - coords[edge];
        }
        i = end;
    }
}

fn solve_program(spec: Layout, area: Rect, extent: i64, spacing: i64, compact: bool) -> Rect[>..] {
    let n = spec.constraints.len;
    var p = LayoutProgram { extent: extent, last: 2 * n + 1, compact: compact, .. };
    for col in 1..p.last {
        let first = p.terms.len;
        p.endpoint(col, 1.0);
        p.rule(first, extent, 0.0, false);
    }
    for i in n { p.minimum(2 * i + 1, 0.0, 0.0); }
    p.flex_rules(n, spec.flex, spacing);
    p.segment_rules(spec, spacing);
    var t = LayoutTableau { stride: p.last, height: p.rules.len + 1, .. };
    assert(t.height * t.stride <= LAYOUT_TABLEAU_CELLS);
    t.initialize(p);
    var result: Rect[>..] = [];
    let reverse_limit = if spacing < 0 && n >= 4 && spec.flex != Flex.Legacy { t.stride } else { 0 };
    if !t.minimize(reverse_limit) { return result; }
    var coords: f64[>..] = [];
    coords.resize(p.last + 1, 0.0);
    coords[p.last] = extent;
    for col, i in t.basic {
        if col > 0 && col < p.last {
            let v = t.data[i * t.stride];
            if !is_finite(v) { return result; }
            coords[col] = v;
        }
    }
    if p.omitted && !omitted_pairs_satisfied(spec, coords) { return result; }
    if spacing < 0 && spec.flex == Flex.Legacy { order_legacy_minima(spec, coords, extent); }
    for i in n {
        result.push(layout_rect(area, spec.direction == Direction.Horizontal,
            layout_boundary(coords[2 * i + 1], extent), layout_boundary(coords[2 * i + 2], extent)));
    }
    result
}

// The fast allocator solves a single resource budget. When the sum of
// individual targets does not fit, neighboring panes and overlap can also
// constrain that budget. Do not run the dense solver for a simple split.
// Fill(0) has a scale of 1e-6. Two such panes pay 0.0001 per
// cell of imbalance, less than a single adjacent-width penalty.
// With x assigned to the first and pool-x to the second, each fixed
// neighbour contributes |x-k|. Their shared edge contributes twice
// |x-pool/2|. Project the equal split onto the median interval.
fn balance_zero_pair(items: LayoutShare[>..<]&, first: i64, last: i64, pool: f64) {
    var points = [0.0, 0.0, 0.0, 0.0];
    var n = 0;
    if first > 0 { points[n] = items[first - 1].size; n++; }
    if last == first + 1 {
        points[n] = pool / 2.0; n++;
        points[n] = pool / 2.0; n++;
    } else {
        points[n] = items[first + 1].size; n++;
        points[n] = pool - items[last - 1].size; n++;
    }
    if last + 1 < items.len { points[n] = pool - items[last + 1].size; n++; }
    for i in 1..n {
        let value = points[i];
        var j = i;
        while j > 0 && points[j - 1] > value {
            points[j] = points[j - 1];
            j--;
        }
        points[j] = value;
    }
    var x = pool / 2.0;
    if x < points[(n - 1) / 2] { x = points[(n - 1) / 2]; }
    if x > points[n / 2] { x = points[n / 2]; }
    if x < 0.0 { x = 0.0; }
    if x > pool { x = pool; }
    items[first].size = x;
    items[last].size = pool - x;
}

// Average each contiguous Fill(0) run: this preserves its sum, cannot
// increase its boundary variation (the mean lies between its extremes),
// and cannot increase the sum of pairwise absolute differences.
//
// Slice widths at every fixed neighbour height. In a slice, raising
// a run costs -2,-1,0,1 or 2 at its edges. If m of N panes reach
// this height, their pair penalty is m*(N-m) in units of 0.0001.
// At a fixed price per cell a minimum is therefore a prefix in order
// of edge cost/span: the pair term is concave in m. Pool decreasing
// marginal prices to retain only vertices of the lower convex hull.
struct FillStep { first: i64, last: i64, count: i64, cost: i64 }
struct FillBand { low: i64, high: i64, head: i64, end: i64 }

fn fill_key(sizes: const i64[:], first: i64, end: i64, low: i64, middle: i64) -> i64, i64 {
    var cost = 0;
    if first > 0 { cost += if sizes[first - 1] > low { -1 } else { 1 }; }
    if end < sizes.len { cost += if sizes[end] > low { -1 } else { 1 }; }
    let span = end - first;
    let key = if cost == 1 || cost == -1 { 2 * span } else { span };
    if cost < 0 { return key, cost; }
    if cost > 0 { return 2 * middle - key, cost; }
    return middle, 0;
}

fn fill_hull(steps: FillStep[>..]&, counts: i64[:], costs: i64[:], fills: i64) {
    let head = steps.len;
    var m = 0;
    for count, key in counts {
        if count == 0 { continue; }
        var step = FillStep { key, key, count, 10000 * costs[key] + count * (fills - 2 * m - count) };
        while steps.len > head {
            let prev = steps[steps.len - 1];
            if prev.cost * step.count < step.cost * prev.count { break; }
            step.first = prev.first;
            step.count += prev.count;
            step.cost += prev.cost;
            steps.pop();
        }
        steps.push(step);
        counts[key] = 0;
        costs[key] = 0;
        m += count;
    }
}

fn solve_zero_runs(spec: Layout, area: Rect, basis: i64, budget: i64,
    spacing: i64) -> Rect[>..] {
    var empty: Rect[>..] = [];
    let n = spec.constraints.len;
    if spec.flex == Flex.Legacy || n > 65535 || budget <= 0 || basis < budget { return empty; }
    // Overlap increases the proportional basis. With a surplus the
    // outer gaps of Evenly and Around keep their internal gaps at zero.
    let around = spec.flex == Flex.SpaceAround;
    let even = spec.flex == Flex.SpaceEvenly;
    let pinned = spacing < 0 && (around || even);
    let gap = if pinned { 0 } else if around { 2 * spacing } else { spacing };
    let edge = if even { gap } else { 0 };
    var fills = 0;
    var unit = 1;
    for c in spec.constraints {
        match c {
            Fill f => { if f.weight != 0 { return empty; } fills++; },
            Min => { return empty; },
            // Ratatui casts the spacer count to i16 for these targets.
            Percentage, Ratio => { if spacing != 0 && n > 32768 { return empty; } },
            _ => {},
        }
        let _, den = target_fraction(c, basis);
        let factor = den / layout_gcd(unit, den);
        if factor > 1000000 / unit { return empty; }
        unit *= factor;
    }
    if fills < 2 || basis > 1000000000000 / unit { return empty; }
    var pool = budget * unit;
    var sizes: i64[>..] = [];
    for c in spec.constraints {
        match c {
            Fill => { sizes.push(-1); },
            _ => {
                let num, den = target_fraction(c, basis);
                let size = num * (unit / den);
                pool -= size;
                if pool <= 0 { return empty; }
                sizes.push(size);
            },
        }
    }
    let middle = 2 * fills + 1;
    var counts: i64[>..] = [];
    var costs:  i64[>..] = [];
    counts.resize(2 * middle, 0);
    costs.resize(2 * middle, 0);
    var steps: FillStep[>..] = [];
    var bands: FillBand[>..] = [];
    var low = 0;
    while low < pool {
        // At most 361 distinct positive integral heights fit in a u16
        // budget. Bound work for fractional and overlapping panes too.
        if bands.len >= 512 { return empty; }
        var high = pool;
        var i = 0;
        while i < n {
            if sizes[i] >= 0 {
                if sizes[i] > low && sizes[i] < high { high = sizes[i]; }
                i++;
                continue;
            }
            let first = i;
            while i < n && sizes[i] < 0 { i++; }
            let key, cost = fill_key(sizes, first, i, low, middle);
            counts[key] += i - first;
            costs[key] += cost;
        }
        let head = steps.len;
        fill_hull(steps, counts[..], costs[..], fills);
        bands.push(FillBand { low, high, head, steps.len });
        low = high;
    }
    // Higher slices have no cheaper edges. At equal prices consume
    // lower slices first so that each pane occupies a nested prefix.
    var left = pool;
    var partial = -1;
    var scale = 1;
    while left > 0 {
        var best = -1;
        for band, j in bands {
            if band.head == band.end { continue; }
            if best < 0 { best = j; continue; }
            let a = steps[band.head];
            let b = steps[bands[best].head];
            if a.cost * b.count < b.cost * a.count { best = j; }
        }
        if best < 0 { return empty; }
        let band = bands[best];
        let step = steps[band.head];
        let room = (band.high - band.low) * step.count;
        if left < room { partial = best; scale = step.count; break; }
        left -= room;
        bands[best].head++;
    }
    var i = 0;
    while i < n {
        if sizes[i] >= 0 { i++; continue; }
        let start = i;
        while i < n && sizes[i] < 0 { i++; }
        var height = 0;
        for band, j in bands {
            if band.head == band.end { height = band.high * scale; continue; }
            let step = steps[band.head];
            let key, _ = fill_key(sizes, start, i, band.low, middle);
            if key < step.first { height = band.high * scale; continue; }
            if j == partial && key <= step.last { height += left; }
            break;
        }
        for j in start..i { sizes[j] = height; }
    }
    var total = 0;
    for c, j in spec.constraints {
        match c { Fill => {}, _ => { sizes[j] *= scale; }, }
        total += sizes[j];
    }
    if total != budget * unit * scale { return empty; }
    // The relaxed solution is usable only if every unrounded endpoint
    // is feasible. project_scaled rejects it before constructing Rects.
    return project_scaled(spec, area, sizes, unit * scale, gap, edge, around);
}

fn conflicts(spec: Layout, items: const LayoutShare[:], extent: i64, spacing: i64) -> bool {
    var minimum_count = 0;
    var minimum_total = 0;
    var shortened = 0;
    var overlap_limit = false;
    var end = 0.0;
    for item, i in items {
        match spec.constraints[i] {
            Min m => { if m.value <= 32767 { minimum_count++; minimum_total += m.value; } },
            _ => {},
        }
        if item.target > item.size + 0.000001 { shortened++; }
        end += item.size;
        if end > extent + 0.000001 { overlap_limit = true; }
        if i + 1 < items.len {
            end += spacing;
            if end < -0.000001 { overlap_limit = true; }
        }
    }
    if minimum_count == 0 {
        // SpaceAround and SpaceEvenly clamp negative reserved space to zero.
        if spacing < 0 && overlap_limit && spec.flex != Flex.SpaceAround && spec.flex != Flex.SpaceEvenly { return true; }
        // A lower priority segment between runs of competing targets changes
        // the cost of shrinking each run. Equal division ignores adjacency.
        if shortened > 1 && items.len >= 4 {
            var rank = 6;
            for item in items {
                if item.size + 0.000001 < item.target && item.priority < rank { rank = item.priority; }
            }
            var count = 0;
            var last = -1;
            var separated = false;
            for item, i in items {
                if item.priority != rank { continue; }
                if last >= 0 && last + 1 != i { separated = true; }
                last = i;
                count++;
            }
            return separated && count >= 3;
        }
        return false;
    }
    if spacing < 0 && (overlap_limit || (spec.flex == Flex.SpaceAround && minimum_total > extent)) {
        return true;
    }
    return shortened > 1 && minimum_count < items.len;
}
