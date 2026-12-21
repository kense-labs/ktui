// Incremental simplex for rounding ambiguous fixed and weighted layout coordinates.
// The rational allocator determines sizes and identifies exact cell ties.
// Replay the spacer and target constraints in hundredths to distinguish the two
// ends of a spacer, which can round independently even at zero spacing.
namespace ktui;

// Coordinates stay in fixed rows. Each other symbol occupies either
// a basic row or a nonbasic column. Symbol IDs retain creation order
// across pivots, independent of the physical location of a coefficient.
root struct BetweenTableau {
    stride:   i64      = 0,
    points:   i64      = 0,
    rows:     i64      = 0,
    cols:     i64      = 0,
    data:     f64[>..] = [],
    basic:    i64[>..] = [],
    nonbasic: i64[>..] = [],
    pivots:   i64      = 0,
}

// Row zero is the objective and column zero holds constants. Each
// pane starts with two independent columns and three bound rows.
// Each additional soft rule adds exactly one row and one column.
fn init_between(t: BetweenTableau&, n: i64, extent: i64, flex: Flex, weighted: bool, origin: i64 = 0) {
    let m = 2 * n + between_rules(n, flex, weighted) + 1;
    t.stride = m;
    t.points = 2 * n + 2;
    t.rows = t.points + 3 * n + 1;
    t.cols = 2 * n + 1;
    t.data.resize(m * (m + t.points + n), 0.0);
    t.basic.resize(m + t.points + n, 0);
    t.nonbasic.resize(m, 0);
    let span = 100.0 * extent;
    t.data[m] = 100.0 * origin;
    t.data[t.points * m] = span + 100.0 * origin;
    for i in n {
        let start = 2 * i + 2;
        let x = i + 1;
        let width = n + i + 1;
        let r = t.points + 3 * i + 1;
        let id = t.points + 4 * i + 1;
        t.nonbasic[x] = id;
        t.nonbasic[width] = t.points + 4 * n + i + 1;
        t.basic[r] = id + 1;
        t.basic[r + 1] = id + 2;
        t.basic[r + 2] = id + 3;
        t.data[start * m] = 100.0 * origin;
        t.data[(start + 1) * m] = 100.0 * origin;
        t.data[start * m + x] = 1.0;
        t.data[(start + 1) * m + x] = 1.0;
        t.data[(start + 1) * m + width] = 1.0;
        t.data[r * m] = span;
        t.data[r * m + x] = -1.0;
        t.data[(r + 1) * m + x] = 1.0;
        t.data[(r + 1) * m + width] = 1.0;
        t.data[(r + 2) * m] = span;
        t.data[(r + 2) * m + x] = -1.0;
        t.data[(r + 2) * m + width] = -1.0;
    }
}

fn between_add(t: BetweenTableau&, dst: i64, src: i64, scale: f64) {
    t.data[dst] += t.data[src] * scale;
    for j in 1..t.cols {
        let v = t.data[dst + j] + t.data[src + j] * scale;
        t.data[dst + j] = if v > -0.00000001 && v < 0.00000001 { 0.0 } else { v };
    }
}

fn between_optimize(t: BetweenTableau&) -> bool {
    let m = t.stride;
    // Keep the original budget of four pivots per symbol slot.
    while t.pivots < 4 * (t.basic.len + m - 1) {
        var enter = 0;
        for j in 1..t.cols {
            if t.data[j] < 0.0 && (enter == 0 || t.nonbasic[j] < t.nonbasic[enter]) {
                enter = j;
            }
        }
        if enter == 0 { return true; }
        var leave = 0;
        var best = 0.0;
        for i in (t.points + 1)..t.rows {
            if t.data[i * m + enter] >= 0.0 { continue; }
            let ratio = -t.data[i * m] / t.data[i * m + enter];
            if leave == 0 || ratio < best || (ratio == best && t.basic[i] < t.basic[leave]) {
                leave = i;
                best = ratio;
            }
        }
        if leave == 0 { return false; }
        // Exchange the two symbols in place. After solving the pivot
        // row, its old entering column now represents the leaving symbol.
        let row = leave * m;
        let factor = -1.0 / t.data[row + enter];
        t.data[row + enter] = -1.0;
        for j in t.cols { t.data[row + j] *= factor; }
        let id = t.basic[leave];
        t.basic[leave] = t.nonbasic[enter];
        t.nonbasic[enter] = id;
        for i in t.rows {
            if i == leave { continue; }
            let scale = t.data[i * m + enter];
            if scale == 0.0 { continue; }
            t.data[i * m + enter] = 0.0;
            t.between_add(i * m, row, scale);
        }
        t.pivots++;
    }
    false
}

fn between_rule(t: BetweenTableau&, first: i64, cost: f64, constant: f64 = 0.0,
    second: i64 = 0, left: f64 = 1.0, right: f64 = 1.0, minimum: bool = false) -> bool {
    let m = t.stride;
    if t.cols >= m { return false; }
    let row = t.rows * m;
    t.data[row] = constant;
    t.between_add(row, (first + 1) * m, left);
    t.between_add(row, first * m, -left);
    if second == -1 {
        t.data[row] -= t.data[t.points * m] * right;
        t.data[row] += t.data[m] * right;
    } else if second > 0 {
        t.between_add(row, (second + 1) * m, -right);
        t.between_add(row, second * m, right);
    }
    // The pair is slack/error for a minimum and error/error otherwise.
    // Only the error symbols contribute to the objective.
    let marker = t.rows + t.cols - 1;
    let negative = t.data[row] < 0.0;
    if negative {
        for j in t.cols { t.data[row + j] = -t.data[row + j]; }
    }
    t.basic[t.rows] = if negative { marker + 1 } else { marker };
    t.nonbasic[t.cols] = if negative { marker } else { marker + 1 };
    t.data[row + t.cols] = 1.0;
    if !minimum || !negative { t.data[t.cols] = cost; }
    t.rows++;
    t.cols++;
    if !minimum || negative { t.between_add(0, row, cost); }
    return t.between_optimize();
}

fn distributed_gaps(flex: Flex) -> bool {
    flex == Flex.SpaceBetween || flex == Flex.SpaceAround || flex == Flex.SpaceEvenly
}

fn between_constraints(t: BetweenTableau&, spec: Layout, spacing: i64) -> bool {
    let n = spec.constraints.len;
    let gap = 100.0 * spacing;
    let cost = 100100100.0;
    if !distributed_gaps(spec.flex) {
        for i in 1..n {
            if !t.between_rule(2 * i + 1, cost, -gap) { return false; }
        }
        let tail = 2 * n + 1;
        let pin = 1001000999.0;
        let ok = match spec.flex {
            Start => t.between_rule(1, pin) && t.between_rule(tail, 100.0, 0.0, -1),
            End => t.between_rule(tail, pin) && t.between_rule(1, 100.0, 0.0, -1),
            Center => t.between_rule(1, 100.0, 0.0, -1) && t.between_rule(tail, 100.0, 0.0, -1) &&
                t.between_rule(1, cost, 0.0, tail),
            _ => false,
        };
        if !ok { return false; }
    } else {
        let outer = if spec.flex == Flex.SpaceEvenly { 0 } else { 1 };
        let limit = n + 1 - outer;
        for i in outer..limit {
            for j in (i + 1)..limit {
                if !t.between_rule(2 * i + 1, cost, 0.0, 2 * j + 1) { return false; }
            }
        }
        if spec.flex == Flex.SpaceAround {
            if !t.between_rule(3, cost, 0.0, 1, 1.0, 2.0) ||
               !t.between_rule(3, cost, 0.0, 2 * n + 1, 1.0, 2.0) { return false; }
        }
        let skip = if spec.flex == Flex.SpaceBetween { 1 } else { 0 };
        for i in skip..(n + 1 - skip) {
            if !t.between_rule(2 * i + 1, cost, -gap, 0, 1.0, 1.0, true) ||
               !t.between_rule(2 * i + 1, 10.0, 0.0, -1) { return false; }
        }
        if skip == 1 && (!t.between_rule(1, 1001000999.0) ||
            !t.between_rule(2 * n + 1, 1001000999.0)) { return false; }
    }
    var weighted = false;
    for c, i in spec.constraints {
        let edge = 2 * i + 2;
        let ok = match c {
            // Express width <= cap as -width >= -cap before adding
            // the weaker preference for attaining the cap.
            Max l => t.between_rule(edge, 100000000.0, 100.0 * l.value, 0, -1.0, 1.0, true) &&
                t.between_rule(edge, 10000.0, -100.0 * l.value),
            Length l => t.between_rule(edge, 10000000.0, -100.0 * l.value),
            Percentage p => t.between_rule(edge, 1000000.0, gap * (n - 1) * p.value / 100.0, -1, 1.0, p.value / 100.0),
            Ratio r => {
                let den = if r.denominator == 0 { 1.0 } else { 1.0 * r.denominator };
                t.between_rule(edge, 100000.0, gap * (n - 1) * r.numerator / den, -1, 1.0, r.numerator / den)
            },
            Fill => { weighted = true; t.between_rule(edge, 1000.0, 0.0, -1) },
            _ => false,
        };
        if !ok { return false; }
    }
    if weighted {
        for c, i in spec.constraints {
            let a = constraint_weight(c);
            if a == 0 { continue; }
            for j in (i + 1)..n {
                let b = constraint_weight(spec.constraints[j]);
                if b > 0 && !t.between_rule(2 * i + 2, 100.0, 0.0, 2 * j + 2, b, a) { return false; }
            }
        }
    }
    for i in 1..n {
        if !t.between_rule(2 * i, 1.0, 0.0, 2 * i + 2) { return false; }
    }
    true
}

// Bound soft rows by pairwise gap equalities, gap minima and growth,
// up to two rules per target, and n-1 adjacent comparisons.
fn between_rules(n: i64, flex: Flex, weighted: bool) -> i64 {
    if weighted { return n * n + 3 * n; }
    if distributed_gaps(flex) { return n * (n + 1) / 2 + 2 * (n + 1) + 2 * n + n - 1; }
    if flex == Flex.Center { 4 * n + 1 } else { 4 * n }
}

fn between_ties(spec: Layout, area: Rect, extent: i64, spacing: i64,
    ties: const i64[:], panes: Rect[:]) {
    let n = spec.constraints.len;
    if n < 2 || n > 12 || panes.len != n { return; }
    var fills = 0;
    var capped = false;
    for c in spec.constraints {
        match c {
            Fill f => { if f.weight == 0 { return; } fills++; },
            Min => { return; },
            Max => { capped = true; },
            _ => {},
        }
    }
    if fills > 0 && (capped || spec.flex != Flex.SpaceBetween || fills < 2) { return; }
    let axis = spec.direction == Direction.Horizontal;
    let origin = if axis { area.x as i64 } else { area.y as i64 };
    let distributed_fixed = fills == 0 && distributed_gaps(spec.flex);
    // Keep absolute endpoints when reproducing distributed fixed-size ties.
    // Subtracting the origin before solving can change binary64 rounding.
    var base = 0;
    if distributed_fixed && origin > 0 {
        for j in 1..ties.len {
            if ties[j] % 2 == 1 && ties[j - 1] + 1 == ties[j] {
                base = origin;
                break;
            }
        }
    }
    var t = BetweenTableau { .. };
    t.init_between(n, extent, spec.flex, fills > 0, base);
    let m = t.stride;
    if !t.between_constraints(spec, spacing) { return; }
    var at = 0;
    while at < ties.len {
        let endpoint = ties[at];
        at++;
        let i = endpoint / 2;
        let a = panes[i];
        var first = (if axis { a.x as i64 } else { a.y as i64 }) - origin;
        var end = (if axis { a.right() as i64 } else { a.bottom() as i64 }) - origin;
        let start_tied = endpoint % 2 == 0;
        let paired = start_tied && at < ties.len && ties[at] == endpoint + 1;
        if paired { at++; }
        let move_start = start_tied && first > 0 && rounds_down(t.data[(2 * i + 2) * m], first + base);
        let move_end = (!start_tied || paired) && end > 0 && rounds_down(t.data[(2 * i + 3) * m], end + base);
        // With distributed gaps, two tied edges of a fixed pane imply
        // an integral target. Only a common translation preserves it.
        if distributed_fixed && paired && first == end {
            if move_start { panes[i] = layout_rect(area, axis, first - 1, first - 1); }
            continue;
        }
        if distributed_fixed && paired && move_start != move_end { continue; }
        if move_start { first--; }
        if move_end && end > first { end--; }
        panes[i] = layout_rect(area, axis, first, end);
    }
}

fn rounds_down(value: f64, cell: i64) -> bool {
    cell > 0 && value >= 100.0 * cell - 51.5 && value < 100.0 * cell - 50.5
}
