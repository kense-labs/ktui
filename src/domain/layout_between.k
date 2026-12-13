// Incremental simplex for rounding ambiguous fixed and weighted layout coordinates.
// The rational allocator determines sizes and identifies exact cell ties.
// Replay the spacer and target constraints in hundredths to distinguish the two
// ends of a spacer, which can round independently even at zero spacing.
namespace ktui;

root struct BetweenTableau {
    stride: i64,
    points: i64,
    used: i64,
    data: f64[>..] = [],
    basic: bool[>..] = [],
    pivots: i64 = 0,
}

// Row zero is the objective. Column zero holds constants. Each pane
// has a nonnegative start and width, and three basic slacks for the
// upper start bound, nonnegative end and upper end bound respectively.
fn init_between(t: BetweenTableau&, n: i64, extent: i64) {
    let m = t.stride;
    t.data.resize(m*m,0.0);
    t.basic.resize(m,false);
    let span = 100.0*extent;
    t.data[t.points*m] = span;
    for i in n {
        let start = 2*i+2;
        let x = t.points+4*i+1;
        let width = t.points+4*n+i+1;
        t.data[start*m+x] = 1.0;
        t.data[(start+1)*m+x] = 1.0;
        t.data[(start+1)*m+width] = 1.0;
        t.basic[x+1] = true;
        t.basic[x+2] = true;
        t.basic[x+3] = true;
        t.data[(x+1)*m] = span;
        t.data[(x+1)*m+x] = -1.0;
        t.data[(x+2)*m+x] = 1.0;
        t.data[(x+2)*m+width] = 1.0;
        t.data[(x+3)*m] = span;
        t.data[(x+3)*m+x] = -1.0;
        t.data[(x+3)*m+width] = -1.0;
    }
}

fn between_add(t: BetweenTableau&, dst: i64, src: i64, scale: f64) {
    t.data[dst] += t.data[src]*scale;
    for j in (t.points+1)..(t.used+1) {
        let v = t.data[dst+j]+t.data[src+j]*scale;
        t.data[dst+j] = if v > -0.00000001 && v < 0.00000001 { 0.0 } else { v };
    }
}

// Choose the first improving symbol, breaking minimum ratio ties by
// creation order. A failed or cycling tableau leaves the exact split intact.
fn between_optimize(t: BetweenTableau&) -> bool {
    let m = t.stride;
    while t.pivots < 4*m {
        var enter = 0;
        for j in (t.points+1)..(t.used+1) {
            if t.data[j] < 0.0 { enter = j; break; }
        }
        if enter == 0 { return true; }
        var leave = 0;
        var best = 0.0;
        for i in (t.points+1)..(t.used+1) {
            if !t.basic[i] || t.data[i*m+enter] >= 0.0 { continue; }
            let ratio = -t.data[i*m]/t.data[i*m+enter];
            if leave == 0 || ratio < best { leave = i; best = ratio; }
        }
        if leave == 0 { return false; }
        let target = enter*m;
        let source = leave*m;
        let factor = -1.0/t.data[source+enter];
        t.data[source+enter] = 0.0;
        t.data[source+leave] = -1.0;
        for j in (t.used+1) { t.data[target+j] = t.data[source+j]*factor; }
        t.basic[leave] = false;
        for i in (t.used+1) {
            if i > t.points && !t.basic[i] { continue; }
            let scale = t.data[i*m+enter];
            if scale == 0.0 { continue; }
            t.data[i*m+enter] = 0.0;
            t.between_add(i*m,target,scale);
        }
        t.basic[enter] = true;
        t.pivots++;
    }
    false
}

// Append a soft interval relation. The two new symbols represent
// positive and negative errors, or slack and error for a minimum.
// Endpoints are substituted in source order before optimizing each row.
fn between_rule(t: BetweenTableau&, first: i64, cost: f64, constant: f64 = 0.0,
    second: i64 = 0, left: f64 = 1.0, right: f64 = 1.0, minimum: bool = false) -> bool {
    let m = t.stride;
    let marker = t.used+1;
    if marker+1 >= m { return false; }
    let row = marker*m;
    t.data[row] = constant;
    t.between_add(row,(first+1)*m,left);
    t.between_add(row,first*m,-left);
    if second == -1 {
        t.data[row] -= t.data[t.points*m]*right;
    } else if second > 0 {
        t.between_add(row,(second+1)*m,-right);
        t.between_add(row,second*m,right);
    }
    if !minimum { t.data[marker] = cost; }
    t.data[marker+1] = cost;
    t.used += 2;
    // The negative error is basic for negative residuals. Swap signs
    // when inserting an already feasible row, without an artificial pivot.
    let negative = t.data[row] < 0.0;
    let subject = if negative { marker+1 } else { marker };
    let other = if negative { marker } else { marker+1 };
    if negative {
        for j in (t.used+1) { t.data[row+m+j] = -t.data[row+j]; }
    }
    t.data[subject*m+other] = 1.0;
    t.basic[subject] = true;
    let weight = t.data[subject];
    t.data[subject] = 0.0;
    if weight > 0.0 { t.between_add(0,subject*m,weight); }
    return t.between_optimize();
}

fn between_constraints(t: BetweenTableau&, spec: Layout, spacing: i64) -> bool {
    let n = spec.constraints.len;
    let gap = 100.0*spacing;
    let cost = 100100100.0;
    if spec.flex != Flex.SpaceBetween {
        for i in 1..n {
            if !t.between_rule(2*i+1,cost,-gap) { return false; }
        }
        let tail = 2*n+1;
        let pin = 1001000999.0;
        let ok = match spec.flex {
            Start => t.between_rule(1,pin) && t.between_rule(tail,100.0,0.0,-1),
            End => t.between_rule(tail,pin) && t.between_rule(1,100.0,0.0,-1),
            Center => t.between_rule(1,100.0,0.0,-1) && t.between_rule(tail,100.0,0.0,-1) &&
                t.between_rule(1,cost,0.0,tail),
            _ => false,
        };
        if !ok { return false; }
    } else {
        for i in 1..n {
            for j in (i+1)..n {
                if !t.between_rule(2*i+1,cost,0.0,2*j+1) { return false; }
            }
        }
        for i in 1..n {
            if !t.between_rule(2*i+1,cost,-gap,0,1.0,1.0,true) ||
               !t.between_rule(2*i+1,10.0,0.0,-1) { return false; }
        }
        if !t.between_rule(1,1001000999.0) || !t.between_rule(2*n+1,1001000999.0) { return false; }
    }
    for c,i in spec.constraints {
        let edge = 2*i+2;
        let ok = match c {
            // Express width <= cap as -width >= -cap before adding
            // the weaker preference for attaining the cap.
            Max l => t.between_rule(edge,100000000.0,100.0*l.value,0,-1.0,1.0,true) &&
                t.between_rule(edge,10000.0,-100.0*l.value),
            Length l => t.between_rule(edge,10000000.0,-100.0*l.value),
            Percentage p => t.between_rule(edge,1000000.0,gap*(n-1)*p.value/100.0,-1,1.0,p.value/100.0),
            Ratio r => {
                let den = if r.denominator == 0 { 1.0 } else { 1.0*r.denominator };
                t.between_rule(edge,100000.0,gap*(n-1)*r.numerator/den,-1,1.0,r.numerator/den)
            },
            Fill => t.between_rule(edge,1000.0,0.0,-1),
            _ => false,
        };
        if !ok { return false; }
    }
    if spec.flex == Flex.SpaceBetween {
        for c,i in spec.constraints {
            let a = constraint_weight(c);
            if a == 0 { continue; }
            for j in (i+1)..n {
                let b = constraint_weight(spec.constraints[j]);
                if b > 0 && !t.between_rule(2*i+2,100.0,0.0,2*j+2,b,a) { return false; }
            }
        }
    }
    for i in 1..n {
        if !t.between_rule(2*i,1.0,0.0,2*i+2) { return false; }
    }
    true
}

fn between_ties(spec: Layout, area: Rect, extent: i64, spacing: i64,
    ties: const i64[:], panes: Rect[:], leading: bool = false) {
    let n = spec.constraints.len;
    if n < 2 || n > 12 || panes.len != n { return; }
    var fills = 0;
    for c in spec.constraints {
        match c {
            Fill f => { if f.weight == 0 { return; } fills++; },
            Min => { return; },
            Max => { if spec.flex == Flex.SpaceBetween { return; } },
            _ => {},
        }
    }
    let fixed = spec.flex != Flex.SpaceBetween;
    if (fixed && fills > 0) || (!fixed && fills < 2) { return; }
    // 2n+2 coordinates, 5n bound slacks and two symbols per soft
    // constraint. At most n*n+3*n soft constraints for these targets.
    let points = 2*n+2;
    // Fixed layouts need n+1 spacers, at most 2n target rules and
    // n-1 adjacent comparisons. Center also equates the outer spacers.
    let rules = if spec.flex == Flex.Center { 4*n+1 } else if fixed { 4*n } else { n*n+3*n };
    let m = points+5*n+2*rules+1;
    var t = BetweenTableau { stride: m, points: points, used: points+5*n, .. };
    t.init_between(n,extent);
    if !t.between_constraints(spec,spacing) { return; }
    let axis = spec.direction == Direction.Horizontal;
    let origin = if axis { area.x as i64 } else { area.y as i64 };
    if leading { adjust_pane_start(panes[0],area,axis,origin,t.data[2*m]); }
    for i in ties {
        let a = panes[i];
        let end = (if axis { a.right() as i64 } else { a.bottom() as i64 })-origin;
        let x = t.data[(2*i+3)*m];
        let first = (if axis { a.x as i64 } else { a.y as i64 })-origin;
        if end > first && x >= 100.0*end-51.5 && x < 100.0*end-50.5 {
            panes[i] = layout_rect(area,axis,first,end-1);
        }
        // The final fixed target may itself end on a tie (e.g. Max(0)).
        if i+1 == n { continue; }
        adjust_pane_start(panes[i+1],area,axis,origin,t.data[(2*i+4)*m]);
    }
}

fn adjust_pane_start(pane: Rect&, area: Rect, axis: bool, origin: i64, value: f64) {
    let start = (if axis { pane.x as i64 } else { pane.y as i64 })-origin;
    if start > 0 && value >= 100.0*start-51.5 && value < 100.0*start-50.5 {
        let last = (if axis { pane.right() as i64 } else { pane.bottom() as i64 })-origin;
        pane = layout_rect(area,axis,start-1,last);
    }
}
