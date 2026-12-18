// Frame views, viewport policy and screen geometry.
namespace ktui;

struct CompletedFrame {
    buffer: const Buffer&,
    area:   Rect,
    count:  u64,
}

struct Frame {
    count:           u64 = 0,
    buffer:          Buffer&,
    cursor_position: Position&,
    cursor_visible:  bool&,
}

enum Viewport {
    Fullscreen,
    Inline { height: u16 },
    Fixed { area: Rect },
}
struct TerminalOptions { viewport: Viewport = Viewport.Fullscreen }

fn fullscreen_options() -> TerminalOptions { TerminalOptions { .. } }
fn inline_options(height: i64) -> TerminalOptions {
    assert(height >= 0 && height <= 65535);
    return TerminalOptions { viewport: Viewport.Inline { height: height as u16 } };
}
fn fixed_options(area: Rect) -> TerminalOptions {
    return TerminalOptions { viewport: Viewport.Fixed { area: area } };
}
fn fullscreen() -> Viewport { Viewport.Fullscreen }
fn inline_viewport(height: i64) -> Viewport { Viewport.Inline { height: height as u16 } }
fn fixed_viewport(area: Rect) -> Viewport { Viewport.Fixed { area: area } }

fn area(frame: Frame&) -> Rect { frame.buffer.area }
fn size(frame: Frame&) -> Size { frame.buffer.area.size() }
fn set_cursor_position(frame: Frame&, position: Position) {
    frame.cursor_position = position;
    frame.cursor_visible = true;
}
fn hide_frame_cursor(frame: Frame&) { frame.cursor_visible = false; }

struct WindowSize { columns_rows: Size, pixels: Size }

enum ClearType { All, AfterCursor, BeforeCursor, CurrentLine, UntilNewLine }

// Reserve the lines below the cursor before locating an inline viewport.
// The requested height can exceed the screen. Excess lines enter history.
fn inline_reservation(screen: Size, position: Position, requested: i64, offset: i64) -> Rect, i64, i64 {
    let lines = if requested > offset { requested - offset - 1 } else { 0 };
    let free = if position.y < screen.height { screen.height - position.y - 1 } else { 0 };
    let missing = if lines > free { lines - free } else { 0 };
    let row = if position.y > missing + offset { position.y - missing - offset } else { 0 };
    let height = if requested < screen.height { requested } else { screen.height as i64 };
    // Some devices retain a stale absolute cursor after a shrink.
    let y = if row + height > screen.height { screen.height - height } else { row };
    return rect(0, y, screen.width, height), lines, missing;
}
