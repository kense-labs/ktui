// Synchronous frame submission. The encoder and writer are supplied by the caller.
namespace ktui;

// A synchronous backend borrows a complete frame for the duration of
// present(). A false return requests a full repaint on the next submission.
struct BackendFrame {
    count: u64,
    area: Rect,
    clear_previous: Rect,
    clear_current: Rect,
    cursor: Position,
    visible: bool,
    change_visibility: bool,
    updates: const CellUpdate[:],
    ansi: const u8[:],
}

// A value snapshot lets an encoder inspect the frame without holding
// a mutable Terminal. Both byte and cell backends get the same clear regions.
struct FramePlan {
    count: u64,
    area: Rect,
    viewport: Viewport,
    clear_requested: bool,
    clear_previous: Rect,
    clear_current: Rect,
    cursor: Position,
    visible: bool,
    change_visibility: bool,
}

fn frame_plan(t: const Terminal&) -> FramePlan {
    let area = t.current.area;
    var old = Rect { .. };
    var clear = Rect { .. };
    if t.clear_requested {
        let bounds = rect(0,0,t.last_known_size.width,t.last_known_size.height);
        if t.is_fullscreen() { clear = bounds; }
        else if t.is_inline() {
            let top = if area.y < t.old_viewport_area.y { area.y } else { t.old_viewport_area.y };
            if top < bounds.height { clear = rect(0,top,bounds.width,bounds.height-top); }
        } else {
            old = t.old_viewport_area.intersection(bounds);
            clear = area.intersection(bounds);
        }
    }
    return FramePlan { t.frame_count,area,t.viewport(),t.clear_requested,old,clear,
        t.cursor_position,t.cursor_visible,!t.cursor_known || t.last_visible != t.cursor_visible };
}

// The baseline advances only after the writer accepts the complete frame.
fn flush_encoded<Encode,F>(t: Terminal&) -> bool {
    if !t.active { return false; }
    let updates = t.previous.diff(t.current);
    let plan = t.frame_plan();
    t.output.clear();
    Encode(t.output,plan,updates);
    if !F(plan,updates,t.output[..]) {
        // A writer can fail after partial output. Retry with a full repaint.
        t.previous.valid = false;
        t.cursor_known = false;
        return false;
    }
    if !t.cursor_visible && updates.len > 0 {
        let last = updates[updates.len-1];
        t.cursor_position = Position { last.x,last.y };
    }
    t.cursor_known = true;
    t.last_visible = t.cursor_visible;
    t.clear_requested = false;
    return true;
}

// Present a manually prepared frame with a caller-supplied synchronous backend.
fn apply_encoded<Encode,F>(t: Terminal&) -> bool {
    if !t.flush_encoded(Encode,F) { return false; }
    t.swap_buffers();
    return true;
}

// Commit a proposed cursor and the buffer together. A failed write
// invalidates the diff baseline but preserves the last committed cursor.
fn commit_frame<Encode,Write>(t: Terminal&, position: Position, visible: bool) -> bool {
    if !t.active { return false; }
    let previous_position = t.cursor_position;
    let previous_visible = t.cursor_visible;
    t.cursor_position = position;
    t.cursor_visible = visible;
    if t.apply_encoded(Encode,Write) { return true; }
    t.cursor_position = previous_position;
    t.cursor_visible = previous_visible;
    return false;
}

fn submit_frame<B,Encode,Present>(t: Terminal&, b: B&) -> bool {
    return t.commit_frame(t.pending_position,t.pending_visible,Encode) { plan, updates, bytes =>
        Present(b,BackendFrame { plan.count,plan.area,plan.clear_previous,plan.clear_current,
            plan.cursor,plan.visible,plan.change_visibility,updates,bytes })
    };
}

fn terminal_for<B,Measure>(t: Terminal&, b: B&, options: TerminalOptions = TerminalOptions { .. }) {
    let screen = Measure(b);
    t.terminal_with_options(screen.width,screen.height,options);
}

fn try_submit<B,Measure,Encode,Present,F>(t: Terminal&, b: B&) -> bool {
    if !t.active { return false; }
    if !t.is_fixed() { t.resize_for_screen(Measure(b)); }
    var frame = t.get_frame();
    frame.cursor_visible = false;
    if !F(frame) { return false; }
    return t.submit_frame(b,Encode,Present);
}
