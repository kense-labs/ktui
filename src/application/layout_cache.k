// Single-threaded LRU. Store values, never borrowed caller slices.
namespace ktui;

struct CachedPart {
    constraint: Constraint,
    segment:    Rect,
    next:       i64,
}
struct CachedSplit {
    area:      Rect,
    direction: Direction,
    margin:    Margin,
    flex:      Flex,
    ties:      LayoutTies,
    spacing:   i64,
    count:     i64,
    first:     i64,
    bucket:    i64,
    collision: i64 = -1,
    newer:     i64 = -1,
    older:     i64 = -1,
}
var layout_entries: CachedSplit[>..<] = [];
var layout_parts:   CachedPart[>..<]  = [];
var layout_free = -1;
var layout_newest = -1;
var layout_oldest = -1;
let DEFAULT_CACHE_SIZE = 500;
var layout_capacity = DEFAULT_CACHE_SIZE;
var layout_buckets: i64[1021] = [-1; 1021];
var layout_hits = 0;

fn init_layout_cache(capacity: i64 = DEFAULT_CACHE_SIZE) {
    assert(capacity >= 0);
    for i in layout_buckets.len { layout_buckets[i] = -1; }
    layout_entries.clear();
    layout_parts.clear();
    layout_newest = -1;
    layout_oldest = -1;
    layout_free = -1;
    layout_capacity = capacity;
    layout_hits = 0;
}

fn touch_layout(index: i64) {
    if index == layout_newest { return; }
    let older = layout_entries[index].older;
    let newer = layout_entries[index].newer;
    if newer >= 0 { layout_entries[newer].older = older; }
    if older >= 0 { layout_entries[older].newer = newer; }
    if index == layout_oldest { layout_oldest = newer; }
    if layout_newest >= 0 { layout_entries[layout_newest].newer = index; }
    layout_entries[index].newer = -1;
    layout_entries[index].older = layout_newest;
    layout_newest = index;
    if layout_oldest < 0 { layout_oldest = index; }
}

fn find_layout(layout: Layout, area: Rect) -> i64 {
    return find_in_bucket(layout, target_bucket(layout, area), area);
}

// Hashes only select a bucket. Check all fields and caller-owned constraints
// before returning a cached split. Bounded arithmetic avoids signed overflow.
fn target_bucket(layout: Layout, area: Rect) -> i64 {
    var h = (area.x as i64) * 31 + area.y;
    h = (h * 31 + area.width) * 31 + area.height;
    h = ((h * 31 + layout.margin.horizontal) * 31 + layout.margin.vertical);
    h = (h * 31 + (layout.spacing & 131071)) & 2147483647;
    h = h * 2 + (if layout.direction == Direction.Horizontal { 1 } else { 0 });
    let mode = match layout.flex {
        Start => 0, End => 1, Center => 2, SpaceBetween => 3,
        SpaceAround => 4, SpaceEvenly => 5, Legacy => 6,
    };
    h = (h * 7 + mode) * 2 + (if layout.ties == LayoutTies.Rational { 1 } else { 0 });
    for c in layout.constraints {
        let code = match c {
            Length v => (v.value as i64) * 7,
            Percentage v => (v.value as i64) * 7 + 1,
            Min v => (v.value as i64) * 7 + 2,
            Max v => (v.value as i64) * 7 + 3,
            Fill v => (v.weight as i64) * 7 + 4,
            Ratio v => ((v.numerator as i64) * 31 + v.denominator) * 7 + 5,
        };
        h = (h * 31 + code) & 2147483647;
    }
    return h % layout_buckets.len;
}

fn find_in_bucket(layout: Layout, bucket: i64, area: Rect) -> i64 {
    var at = layout_buckets[bucket];
    while at >= 0 {
        if matches_layout(layout, area, at) { return at; }
        at = layout_entries[at].collision;
    }
    return -1;
}

fn matches_layout(layout: Layout, area: Rect, at: i64) -> bool {
    let entry = layout_entries[at];
    if entry.area == area && entry.direction == layout.direction && entry.margin == layout.margin &&
       entry.flex == layout.flex && entry.ties == layout.ties &&
       entry.spacing == layout.spacing && entry.count == layout.constraints.len {
        var part = entry.first;
        for c in layout.constraints {
            if layout_parts[part].constraint != c { break; }
            part = layout_parts[part].next;
        }
        return part < 0;
    }
    return false;
}

fn unlink_cached_split(index: i64) {
    let entry = layout_entries[index];
    var at = layout_buckets[entry.bucket];
    if at == index {
        layout_buckets[entry.bucket] = entry.collision;
        return;
    }
    while layout_entries[at].collision != index { at = layout_entries[at].collision; }
    layout_entries[at].collision = entry.collision;
}

fn remember_layout(layout: Layout, area: Rect, segments: const Rect[:], bucket: i64) {
    var index = layout_entries.len;
    var entry = CachedSplit { area: area, direction: layout.direction, margin: layout.margin,
        flex: layout.flex, ties: layout.ties, spacing: layout.spacing, count: segments.len, first: -1, bucket: bucket, .. };
    if index == layout_capacity {
        index = layout_oldest;
        unlink_cached_split(index);
        entry.newer = layout_entries[index].newer;
        var part = layout_entries[index].first;
        while part >= 0 {
            let next = layout_parts[part].next;
            layout_parts[part].next = layout_free;
            layout_free = part;
            part = next;
        }
    }
    for i in segments.len {
        let j = segments.len - i - 1;
        let value = CachedPart { constraint: layout.constraints[j], segment: segments[j], next: entry.first };
        if layout_free < 0 {
            entry.first = layout_parts.len;
            layout_parts.push(value);
        } else {
            entry.first = layout_free;
            layout_free = layout_parts[entry.first].next;
            layout_parts[entry.first] = value;
        }
    }
    entry.collision = layout_buckets[bucket];
    layout_buckets[bucket] = index;
    if index == layout_entries.len { layout_entries.push(entry); }
    else { layout_entries[index] = entry; }
    touch_layout(index);
}

fn split(layout: Layout, target: Rect) -> Rect[>..] {
    if layout_capacity == 0 { return layout.solve_layout(target); }
    if layout_newest >= 0 && matches_layout(layout, target, layout_newest) {
        return cached_segments(layout_newest);
    }
    let bucket = target_bucket(layout, target);
    let index = find_in_bucket(layout, bucket, target);
    if index < 0 {
        let result = layout.solve_layout(target);
        remember_layout(layout, target, result, bucket);
        return result;
    }
    touch_layout(index);
    return cached_segments(index);
}

fn cached_segments(index: i64) -> Rect[>..] {
    layout_hits++;
    var segments: Rect[>..] = [];
    var part = layout_entries[index].first;
    while part >= 0 {
        segments.push(layout_parts[part].segment);
        part = layout_parts[part].next;
    }
    return segments;
}
