// Geometry primitives. Coordinates and dimensions match ratatui's u16 grid.
namespace ktui;

struct Position { x: u16 = 0, y: u16 = 0 }
struct Size { width: u16 = 0, height: u16 = 0 }
struct Margin { horizontal: u16 = 0, vertical: u16 = 0 }
struct Padding { left: u16 = 0, right: u16 = 0, top: u16 = 0, bottom: u16 = 0 }

struct Rect {
    x:      u16 = 0,
    y:      u16 = 0,
    width:  u16 = 0,
    height: u16 = 0,
}

enum Alignment { Left, Center, Right }
enum VerticalAlignment { Top, Center, Bottom }

fn grid_coordinate(value: i64) -> u16 {
    return (if value < 0 { 0 } else if value > 65535 { 65535 } else { value }) as u16;
}

fn rect(x: i64, y: i64, width: i64, height: i64) -> Rect {
    assert(x >= 0 && y >= 0 && width >= 0 && height >= 0);
    assert(x <= 65535 && y <= 65535);
    return Rect { x: x as u16, y: y as u16,
        width: (if width > 65535 - x { 65535 - x } else { width }) as u16,
        height: (if height > 65535 - y { 65535 - y } else { height }) as u16 };
}

fn left(r: Rect) -> u16 { r.x }
fn top(r: Rect) -> u16 { r.y }
fn area(s: Size) -> i64 { s.width as i64 * s.height }
fn as_position(r: Rect) -> Position { r.position() }
fn as_size(r: Rect) -> Size { r.size() }
fn resize(r: Rect, s: Size) -> Rect { rect(r.x, r.y, s.width, s.height) }
fn right(r: Rect) -> u16 {
    let value = r.x as i64 + r.width;
    return (if value > 65535 { 65535 } else { value }) as u16;
}
fn bottom(r: Rect) -> u16 {
    let value = r.y as i64 + r.height;
    return (if value > 65535 { 65535 } else { value }) as u16;
}
fn area(r: Rect) -> i64 { r.width as i64 * r.height }
fn is_empty(r: Rect) -> bool { r.width == 0 || r.height == 0 }
fn position(r: Rect) -> Position { Position { r.x, r.y } }
fn size(r: Rect) -> Size { Size { r.width, r.height } }
fn as_position(s: Size) -> Position { Position { s.width, s.height } }
fn as_size(p: Position) -> Size { Size { p.x, p.y } }

fn contains(r: Rect, p: Position) -> bool {
    p.x >= r.x && p.y >= r.y && p.x < r.right() && p.y < r.bottom()
}

fn intersection(a: Rect, b: Rect) -> Rect {
    let x1 = if a.x > b.x { a.x as i64 } else { b.x as i64 };
    let y1 = if a.y > b.y { a.y as i64 } else { b.y as i64 };
    let x2 = if a.right() < b.right() { a.right() as i64 } else { b.right() as i64 };
    let y2 = if a.bottom() < b.bottom() { a.bottom() as i64 } else { b.bottom() as i64 };
    return rect(x1, y1, grid_coordinate(x2 - x1), grid_coordinate(y2 - y1));
}

fn intersects(a: Rect, b: Rect) -> bool {
    !a.is_empty() && !b.is_empty() && a.x < b.right() && a.right() > b.x &&
        a.y < b.bottom() && a.bottom() > b.y
}

fn union(a: Rect, b: Rect) -> Rect {
    let x1 = if a.x < b.x { a.x as i64 } else { b.x as i64 };
    let y1 = if a.y < b.y { a.y as i64 } else { b.y as i64 };
    let x2 = if a.right() > b.right() { a.right() as i64 } else { b.right() as i64 };
    let y2 = if a.bottom() > b.bottom() { a.bottom() as i64 } else { b.bottom() as i64 };
    return Rect { x: x1 as u16, y: y1 as u16, width: (x2 - x1) as u16, height: (y2 - y1) as u16 };
}

fn inner(r: Rect, m: Margin) -> Rect {
    let horizontal = grid_coordinate(m.horizontal as i64 * 2);
    let vertical = grid_coordinate(m.vertical as i64 * 2);
    if r.width < horizontal || r.height < vertical { return Rect { .. }; }
    return Rect { grid_coordinate(r.x as i64 + m.horizontal), grid_coordinate(r.y as i64 + m.vertical),
                  r.width - horizontal, r.height - vertical };
}

fn outer(r: Rect, m: Margin) -> Rect {
    let x = grid_coordinate(r.x as i64 - m.horizontal);
    let y = grid_coordinate(r.y as i64 - m.vertical);
    let right = grid_coordinate(r.right() as i64 + m.horizontal);
    let bottom = grid_coordinate(r.bottom() as i64 + m.vertical);
    return Rect { x, y, right - x, bottom - y };
}

fn padded(r: Rect, p: Padding) -> Rect {
    let horizontal = p.left as i64 + p.right;
    let vertical = p.top as i64 + p.bottom;
    let width = if r.width > horizontal { r.width - horizontal } else { 0 };
    let height = if r.height > vertical { r.height - vertical } else { 0 };
    if width == 0 || height == 0 { return Rect { .. }; }
    let nx = r.x as i64 + p.left;
    let ny = r.y as i64 + p.top;
    return Rect {
        x:      (if nx > 65535 { 65535 } else { nx }) as u16,
        y:      (if ny > 65535 { 65535 } else { ny }) as u16,
        width:  width as u16,
        height: height as u16,
    };
}

fn offset(r: Rect, by: Position) -> Rect {
    let nx = r.x as i64 + by.x;
    let ny = r.y as i64 + by.y;
    Rect { x: (if nx > 65535 { 65535 } else { nx }) as u16,
           y: (if ny > 65535 { 65535 } else { ny }) as u16,
           width: r.width, height: r.height }
}

fn clamp_rect(r: Rect, bounds: Rect) -> Rect {
    let available_x = bounds.right() - bounds.x;
    let available_y = bounds.bottom() - bounds.y;
    let w = if r.width < available_x { r.width } else { available_x };
    let h = if r.height < available_y { r.height } else { available_y };
    let xmax = bounds.right() - w;
    let ymax = bounds.bottom() - h;
    let x = if r.x < bounds.x { bounds.x } else if r.x > xmax { xmax } else { r.x };
    let y = if r.y < bounds.y { bounds.y } else if r.y > ymax { ymax } else { r.y };
    return Rect { x, y, w, h };
}

fn clamp_position(r: Rect, p: Position) -> Position {
    let max_x = if r.width > 0 { r.right() - 1 } else { r.x as i64 };
    let max_y = if r.height > 0 { r.bottom() - 1 } else { r.y as i64 };
    var x = p.x as i64;
    var y = p.y as i64;
    if x < r.x { x = r.x; }
    if x > max_x { x = max_x; }
    if y < r.y { y = r.y; }
    if y > max_y { y = max_y; }
    return Position { x: x as u16, y: y as u16 };
}

fn rect_rows(r: Rect) -> Rect[>..] {
    var out: Rect[>..] = [];
    for y in (r.y as i64)..(r.bottom() as i64) {
        out.push(Rect { x: r.x, y: y as u16, width: r.width, height: 1 });
    }
    return out;
}

fn rect_columns(r: Rect) -> Rect[>..] {
    var out: Rect[>..] = [];
    for x in (r.x as i64)..(r.right() as i64) {
        out.push(Rect { x: x as u16, y: r.y, width: 1, height: r.height });
    }
    return out;
}

fn aligned_offset(alignment: Alignment, outer: i64, inner_width: i64) -> i64 {
    let remaining = if outer > inner_width { outer - inner_width } else { 0 };
    match alignment {
        Left => 0,
        Center => remaining / 2,
        Right => remaining,
    }
}

struct Offset { x: i32 = 0, y: i32 = 0 }

fn offset(p: Position, by: Offset) -> Position {
    Position { grid_coordinate(p.x as i64 + by.x), grid_coordinate(p.y as i64 + by.y) }
}

fn aligned_offset(alignment: VerticalAlignment, outer: i64, inner_height: i64) -> i64 {
    let remaining = if outer > inner_height { outer - inner_height } else { 0 };
    match alignment { Top => 0, Center => remaining / 2, Bottom => remaining, }
}

fn offset(r: Rect, by: Offset) -> Rect {
    let x = r.x as i64 + by.x;
    let y = r.y as i64 + by.y;
    let max_x = 65535 - r.width as i64;
    let max_y = 65535 - r.height as i64;
    return rect((if x < 0 { 0 } else if x > max_x { max_x } else { x }),
                (if y < 0 { 0 } else if y > max_y { max_y } else { y }), r.width, r.height);
}

// Row-major traversal without allocating one Position per cell.
fn each_position<F>(r: Rect) {
    for y in (r.y as i64)..(r.bottom() as i64) {
        for x in (r.x as i64)..(r.right() as i64) { F(Position { x as u16, y as u16 }); }
    }
}

fn zero_padding() -> Padding { Padding { .. } }
fn symmetric_padding(x: u16, y: u16) -> Padding { Padding { x, x, y, y } }
fn horizontal_padding(n: u16) -> Padding { symmetric_padding(n, 0) }
fn vertical_padding(n: u16) -> Padding { symmetric_padding(0, n) }
fn uniform_padding(n: u16) -> Padding { symmetric_padding(n, n) }
fn proportional_padding(n: u16) -> Padding { symmetric_padding(grid_coordinate(2 * (n as i64)), n) }
