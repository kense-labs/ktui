// Synchronous frame submission. The encoder and writer are supplied by the caller.
namespace ktui;

// A synchronous backend borrows a complete frame for the duration of
// present(). A false return requests a full repaint on the next submission.
struct BackendFrame {
    count:             u64,
    area:              Rect,
    clear_previous:    Rect,
    clear_current:     Rect,
    cursor:            Position,
    visible:           bool,
    change_visibility: bool,
    updates:           const CellUpdate[:],
    ansi:              const u8[:],
}

// A value snapshot lets an encoder inspect the frame without holding
// a mutable Terminal. Both byte and cell backends get the same clear regions.
struct FramePlan {
    count:             u64,
    area:              Rect,
    viewport:          Viewport,
    clear_requested:   bool,
    clear_previous:    Rect,
    clear_current:     Rect,
    cursor:            Position,
    visible:           bool,
    change_visibility: bool,
}

fn frame_plan(t: const Terminal&) -> FramePlan {
    let area = t.current.area;
    var old = Rect { .. };
    var clear = Rect { .. };
    if t.clear_requested {
        let bounds = rect(0, 0, t.last_known_size.width, t.last_known_size.height);
        if t.is_fullscreen() { clear = bounds; }
        else if t.is_inline() {
            let top = if area.y < t.old_viewport_area.y { area.y } else { t.old_viewport_area.y };
            if top < bounds.height { clear = rect(0, top, bounds.width, bounds.height - top); }
        } else {
            old = t.old_viewport_area.intersection(bounds);
            clear = area.intersection(bounds);
        }
    }
    return FramePlan { t.frame_count, area, t.viewport(), t.clear_requested, old, clear,
        t.cursor_position, t.cursor_visible, !t.cursor_known || t.last_visible != t.cursor_visible };
}

// The baseline advances only after the writer accepts the complete frame.
fn flush_encoded<Encode, F>(t: Terminal&) -> bool {
    if !t.active { return false; }
    let updates = t.previous.diff(t.current);
    let plan = t.frame_plan();
    t.output.clear();
    Encode(t.output, plan, updates);
    var last = t.cursor_position;
    if updates.len > 0 {
        let update = updates[updates.len - 1];
        last = Position { update.x, update.y };
    }
    let accepted = F(plan, updates, t.output[..]);
    return t.finish_submission(accepted, last);
}

fn finish_submission(t: Terminal&, accepted: bool, last: Position) -> bool {
    if !accepted {
        // A writer can fail after partial output. Retry with a full repaint.
        t.previous.valid = false;
        t.cursor_known = false;
        return false;
    }
    if !t.cursor_visible { t.cursor_position = last; }
    t.cursor_known = true;
    t.last_visible = t.cursor_visible;
    t.clear_requested = false;
    return true;
}

// Present a manually prepared frame with a caller-supplied synchronous backend.
fn apply_encoded<Encode, F>(t: Terminal&) -> bool {
    if !t.flush_encoded(Encode, F) { return false; }
    t.swap_buffers();
    return true;
}

// Commit a proposed cursor and the buffer together. A failed write
// invalidates the diff baseline but preserves the last committed cursor.
fn commit_frame<Encode, Write>(t: Terminal&, position: Position, visible: bool) -> bool {
    return t.commit_with(position, visible) { session => session.flush_encoded(Encode, Write) };
}

fn commit_with<Flush>(t: Terminal&, position: Position, visible: bool) -> bool {
    return t.apply_with_cursor(position, visible) { session =>
        let ok = Flush(session);
        if ok { session.swap_buffers(); }
        ok
    };
}

fn apply_with_cursor<Apply>(t: Terminal&, position: Position, visible: bool) -> bool {
    if !t.active { return false; }
    let previous_position = t.cursor_position;
    let previous_visible = t.cursor_visible;
    t.cursor_position = position;
    t.cursor_visible = visible;
    if Apply(t) { return true; }
    t.cursor_position = previous_position;
    t.cursor_visible = previous_visible;
    return false;
}

fn submit_frame<B, Encode, Present>(t: Terminal&, b: B&) -> bool {
    return t.commit_frame(t.pending_position, t.pending_visible, Encode) { plan, updates, bytes =>
        Present(b, BackendFrame { plan.count, plan.area, plan.clear_previous, plan.clear_current,
             plan.cursor, plan.visible, plan.change_visibility, updates, bytes })
    };
}

fn terminal_for<B, Measure>(t: Terminal&, b: B&, options: TerminalOptions = TerminalOptions { .. }) {
    let screen = Measure(b);
    t.terminal_with_options(screen.width, screen.height, options);
}

fn try_submit<B, Measure, Encode, Present, F>(t: Terminal&, b: B&) -> bool {
    if !t.prepare_submission(b, Measure, F) { return false; }
    return t.submit_frame(b, Encode, Present);
}

fn prepare_submission<B, Measure, F>(t: Terminal&, b: B&) -> bool {
    if !t.active { return false; }
    if !t.is_fixed() { t.resize_for_screen(Measure(b)); }
    var frame = t.get_frame();
    frame.cursor_visible = false;
    return F(frame);
}

// A cell backend consumes a single ordered diff directly from the two buffers.
// The stream and each update (including long grapheme tails) are borrowed.
enum StreamState { Fresh, Reading, Complete, Failed }
struct CellStream {
    previous: const Buffer&,
    current:  const Buffer&,
    last:     Position&,
    state:    StreamState&,
    tracking: EditTracking = EditTracking.Off,
}

fn try_each_update<Write>(stream: CellStream&) -> bool {
    return stream.consume_changes(false, reject_unexpected_run, Write);
}

// Run receives a nonempty, single-row slice of printable ASCII cells
// with identical styles. All other changes are delivered to Write.
fn try_each_run<Run, Write>(stream: CellStream&) -> bool {
    return stream.consume_changes(true, Run, Write);
}

fn consume_changes<Run, Write>(stream: CellStream&, combine: bool) -> bool {
    if stream.state != StreamState.Fresh {
        stream.state = StreamState.Failed;
        return false;
    }
    stream.state = StreamState.Reading;
    var last = stream.last;
    fn write_run(start: Position, cells: const Cell[:]) -> bool {
        last = Position { (start.x + cells.len - 1) as u16, start.y };
        return Run(start, cells);
    }
    let ok = stream.previous.scan_changes(stream.current, stream.tracking, combine, write_run) { update =>
        last = Position { update.x, update.y };
        Write(update)
    };
    if !ok || stream.state != StreamState.Reading {
        stream.state = StreamState.Failed;
        return false;
    }
    stream.last = last;
    stream.state = StreamState.Complete;
    return true;
}

fn flush_stream<Present>(t: Terminal&) -> bool {
    return t.submit_stream(false, Present);
}

fn submit_stream<Present>(t: Terminal&, commit: bool) -> bool {
    if !t.active { return false; }
    t.output.clear();
    let plan = t.frame_plan();
    var last = plan.cursor;
    var state = StreamState.Fresh;
    var edits = BufferEdits { .. };
    let tracking: EditTracking = if commit { EditTracking.Record { edits: edits } } else { EditTracking.Off };
    var stream = CellStream { t.previous, t.current, last, state, tracking };
    let accepted = Present(t.output, plan, stream) && stream.state == StreamState.Complete;
    if !t.finish_submission(accepted, last) { return false; }
    if commit {
        t.previous.copy_buffer(t.current, edits);
        t.complete_frame();
    }
    return true;
}

fn apply_cells_to<B, Present>(t: Terminal&, b: B&) -> bool {
    return t.apply_with_cursor(t.pending_position, t.pending_visible) { session =>
        session.submit_stream(true) { out, plan, stream => Present(b, plan, stream) }
    };
}

fn try_draw_cells_to<B, Measure, Present, F>(t: Terminal&, b: B&) -> bool {
    if !t.prepare_submission(b, Measure, F) { return false; }
    return t.apply_cells_to(b, Present);
}

fn draw_cells_to<B, Measure, Present, F>(t: Terminal&, b: B&) -> bool {
    return t.try_draw_cells_to(b, Measure, Present) { frame => F(frame); true };
}
