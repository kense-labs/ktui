"""Frame transaction model for flush_with, apply_buffer_to and try_draw_to.

A successful synchronous backend applies every supplied update. A rejected
write may have changed any cell. The transaction model tracks one drawable
column. The retry model below also covers complete multi-column glyphs.
Skip and style semantics are tested separately. Frame count excludes u64
wraparound. Resize happens before rendering, as in try_draw_to.
"""
from z3 import And, Bools, If, Implies, Ints, Not, Or
from common import prove

active, rendered, accepted, valid, known, visible, pending = Bools(
    "active rendered accepted valid known visible pending")
count, old, target, partial, next_target, screen = Ints(
    "count old target partial next_target screen")
attempt = And(active, rendered)
commit = And(attempt, accepted)
failure = And(attempt, Not(accepted))
new_count = If(commit, count+1, count)
new_visible = If(commit, pending, visible)
new_base = If(commit, target, old)
new_valid = If(attempt, accepted, valid)
new_known = If(attempt, accepted, known)
prove("an aborted render preserves the pre-render baseline and visibility",
      [Not(attempt)], And(new_count == count, new_base == old, new_valid == valid,
                          new_known == known, new_visible == visible))
prove("a rejected submission invalidates both diff and cursor caches",
      [failure], And(Not(new_valid), Not(new_known), new_visible == visible,
                     new_count == count, new_base == old))
prove("a successful submission commits exactly one frame",
      [commit, count >= 0, count < 2**64-1],
      And(new_count == count+1, new_count < 2**64, new_visible == pending,
          new_valid, new_known, new_base == target))

# If the old baseline is known, the device matches it at this cell.
write = Or(Not(valid), old != target)
after = If(commit, If(write,target,screen), If(failure,partial,screen))
prove("a committed cell matches the new baseline after a delta or full write",
      [commit, Implies(valid,screen == old)], after == new_base)
retry_write = Or(Not(new_valid), new_base != next_target)
retry = If(retry_write,next_target,after)
prove("a successful retry overwrites any partial single-cell result",
      [failure], And(retry_write, retry == next_target))

# Inline repaint clears the union of both visible suffixes on resize.
top, previous, height, y = Ints("top previous height y")
start = If(top < previous,top,previous)
prove("inline clear covers both visible suffixes without touching earlier rows",
      [0 <= top, 0 <= previous, 0 <= y, y < height, height <= 65535],
      And(start < height, start <= y, y < height) == Or(y >= top,y >= previous))

# Windows: a cut at a UTF-8 continuation byte must be moved back to the
# preceding lead byte. In a well-formed sequence there are at most three.
offset, remaining = Ints("offset remaining")
chunk = 4096
for i in range(4):
    # At iteration i the examined byte is (4096-i), a continuation iff
    # the cut was more than i bytes after the current scalar started.
    chunk = If(And(chunk == 4096-i, offset > i),chunk-1,chunk)
taken = If(chunk > 4092,chunk,4096)
prove("Windows UTF-8 conversion ends at a scalar boundary and advances",
      [remaining > 4096, offset >= 0, offset <= 3],
      And(taken == 4096-offset, taken >= 4093, taken <= 4096, taken < remaining))
origin, last, local = Ints("origin last local")
win = [0 <= origin, origin <= last, last <= 32767, 0 <= local, local <= last-origin]
absolute = origin+local
prove("Win32 cursor placement round-trips within a scrolled window",
      win, And(absolute >= origin, absolute <= last, absolute <= 32767,
               absolute-origin == local))
raw, = Ints("raw")
normalized = If(raw < origin,0,raw-origin)
prove("Win32 mouse coordinates cannot underflow the visible origin",
      [0 <= origin, origin <= 32767, -32768 <= raw, raw <= 32767],
      And(normalized >= 0, normalized <= 32767,
          Implies(raw >= origin, normalized+origin == raw)))

# Induction step for a full retry on a row tiled by complete glyphs. The
# prefix [0,frontier) is correct, and no old glyph crosses the frontier.
# A write retires intersecting old glyphs and assigns its entire footprint.
# This models TestBackend, not byte-level terminal emulation or Skip cells.
frontier, width, columns, chosen, left, right = Ints(
    "frontier glyph_width columns chosen old_left old_right")
end = frontier+width
row = [columns > 0, columns <= 65535, frontier >= 0, width > 0, end <= columns,
       left >= 0, left < right, right <= columns, Or(right <= frontier, left >= frontier)]
overlap = And(left < end, right > frontier)
prove("retiring an overlapping old glyph cannot damage the committed prefix",
      row + [overlap], left >= frontier)
prove("no surviving old glyph straddles the next retry frontier",
      row + [Not(overlap)], Or(right <= frontier, left >= end))

# A deferred VS16 lead is installed last, after clearing the tail. The
# old partial value, blank and target are arbitrary symbolic cell values.
blank, = Ints("blank")
defer_lead, = Bools("defer_lead")
cleared = If(And(defer_lead, chosen > frontier, chosen < end), blank, partial)
retired = If(And(overlap, chosen >= left, chosen < right), blank, cleared)
painted = If(And(chosen >= frontier, chosen < end), target, retired)
prove("full retry extends the correct prefix by one complete glyph",
      row + [failure, chosen >= 0, chosen < end, Implies(chosen < frontier, partial == target)],
      And(Not(new_valid), painted == target, columns-end >= 0, columns-end < columns-frontier))

# Inline reservation. The logical height may exceed the physical screen.
# A supplied cursor can be stale after the screen shrinks.
rows, requested, cursor, delta = Ints("screen_rows requested cursor_row previous_offset")
u16 = [v >= 0 for v in (rows,requested,cursor,delta)] + [
    v <= 65535 for v in (rows,requested,cursor,delta)]
lines = If(requested > delta, requested-delta-1, 0)
free = If(cursor < rows, rows-cursor-1, 0)
missing = If(lines > free, lines-free, 0)
raw_top = If(cursor > missing+delta, cursor-missing-delta, 0)
actual = If(requested < rows, requested, rows)
origin = If(raw_top+actual > rows, rows-actual, raw_top)
prove("inline reservation clips stale cursor and oversized height to the screen", u16,
      And(lines >= 0, lines <= 65535, origin >= 0, origin+actual <= rows))
prove("valid cursor never needs additional clipping after reserving lines",
      u16 + [cursor < rows], raw_top == origin)

# insert_before_to. The sequence above the new viewport is the retained
# suffix of (old prefix ++ inserted lines). For each position in that
# concatenation prove both its destination and its order.
first, size, amount, index = Ints("inline_origin inline_rows inserted_rows stream_index")
fit = [rows > 0, rows <= 65535, first >= 0, size >= 0, first+size <= rows,
       amount > 0, amount <= 65535]
room = rows-first-size
shift = If(amount < room, amount, room)
new_top = first+shift
excess = amount-shift
discard = If(excess < first, excess, first)
skipped = excess-discard
remaining = first-discard
prove("insertion pushes the viewport down only as far as its bottom fits", fit,
      And(first <= new_top, new_top+size <= rows, excess >= 0,
          new_top+excess == first+amount, skipped >= 0, skipped <= amount))
stream = fit + [index >= 0, index < first+amount]
is_old = index < first
in_history = If(is_old, index < discard, index-first < skipped)
history_index = If(is_old, index, discard+index-first)
screen_index = If(is_old, index-discard, remaining+index-first-skipped)
prove("overflow enters history exactly once in stream order", stream,
      And(in_history == (index < excess), Implies(in_history, history_index == index)))
prove("kept prefix and inserted lines fill the visible interval in order", stream,
      Implies(Not(in_history), And(screen_index == index-excess, screen_index >= 0,
                                   screen_index < new_top)))
prove("full-height insertion preserves every visible row", fit + [size == rows],
      And(new_top == 0, skipped == amount, discard == 0))

# append_history bounds its allocation, keeps the most recent old rows
# and excludes the oldest incoming rows when a scroll exceeds the limit.
prior, incoming, available, line = Ints("history_height incoming available line")
history = [prior >= 0, prior <= 65535, incoming > 0, available >= 0, available <= incoming]
added = If(incoming > 65535, 65535, incoming)
keep = If(prior+added > 65535, 65535-added, prior)
skip = incoming-added
lost = prior-keep+skip
prove("scrollback retains exactly the latest 65535 rows or all available rows",
      history, And(keep >= 0, keep <= prior, keep+added <= 65535,
                   lost == If(prior+incoming > 65535, prior+incoming-65535, 0)))
dest = keep+line-skip
prove("retained history source maps to an in-bounds destination",
      history + [line >= skip, line < available],
      And(dest >= keep, dest < keep+added, dest == prior+line-lost))

# Resize and clear only invalidate the diff baseline. A reallocation of
# current cannot publish an unaccepted frame or change the completed extent.
old_extent, next_extent = Ints("old_extent next_extent")
invalidated, = Bools("invalidated")
baseline_valid = And(valid, Not(invalidated))
publish = If(commit, next_extent, old_extent)
prove("resize followed by cancellation or rejection keeps the completed frame",
      [invalidated, Not(commit), old_extent != next_extent],
      And(Not(baseline_valid), new_base == old, publish == old_extent, new_count == count))

# append_inserted_lines restarts x at the next row. prepare_inserted_rows
# clips its flattened cursor to that row's end. For each in-row column,
# both loops agree whether the column is obscured, including ForcedWidth.
base, extent, lead, wide, col = Ints("insert_base extent lead wide col")
inside = [base >= 0, base <= 65535**2, extent > 0, extent <= 65535,
          lead >= 0, lead < extent, wide >= 0, wide <= 65535, col >= 0, col < extent]
advance = If(wide > 0, wide, 1)
after_lead = lead+advance
stop = If(base+after_lead > base+extent, base+extent, base+after_lead)
prove("inserted glyph never suppresses the first cell of the following row", inside,
      And(stop > base+lead, stop <= base+extent, after_lead < 2**63))
prove("ANSI and memory insertion hide the same columns in each row", inside,
      And(col > lead, col < after_lead) == And(base+col > base+lead, base+col < stop))

# Mouse tracking is independent of drawing. DECSET 1003 requests motion
# even with no button held. A successful transition back to drag mode
# keeps mouse capture, whereas disabling capture drops both capabilities.
capture, motion, change_motion, enable, written = Bools(
    "capture motion change_motion enable written")
tracking = [Implies(motion,capture)]
requested_capture = If(change_motion,Or(enable,capture),enable)
requested_motion = If(change_motion,enable,And(enable,motion))
capture_after = If(written,requested_capture,capture)
motion_after = If(written,requested_motion,motion)
prove("all-motion tracking always requires capture", tracking,
      Implies(motion_after,capture_after))
prove("disabling mouse capture stops movement events",
      tracking+[written,Not(change_motion),Not(enable)],
      And(Not(capture_after),Not(motion_after)))
prove("return to drag tracking retains the capture mode",
      tracking+[written,motion,change_motion,Not(enable)],
      And(capture_after,Not(motion_after)))
prove("failed mouse control writes preserve both cached flags",
      tracking+[Not(written)], And(capture_after==capture,motion_after==motion))

# Inline download example. Each completed slot is refilled immediately when
# the queue is nonempty. These are discrete transitions, not wall-clock bounds.
sent, finished, running = Ints("sent finished running")
pool = [finished >= 0, finished < sent, sent <= 10, running == sent-finished,
        running <= 4, Or(sent == 10, running == 4)]
reassign = If(sent < 10, 1, 0)
new_sent = sent + reassign
new_running = running - 1 + reassign
prove("a completed download preserves pool size and queue accounting", pool,
      And(new_running >= 0, new_running <= 4, new_sent <= 10,
          new_running == new_sent-(finished+1), Or(new_sent == 10, new_running == 4)))
prove("the last active download leaves all ten finished", pool,
      (new_running == 0) == (finished+1 == 10))
elapsed, size = Ints("elapsed_ms download_size")
done = elapsed / 100 * 10
clock = [elapsed >= 0, size >= 0, size < 1000]
prove("incomplete slots always have a nonzero progress denominator",
      clock+[done < size], And(size > 0, done >= 0))
prove("ten elapsed seconds suffice for any simulated download",
      clock+[elapsed >= 10000], done >= size)

# Win32 KEY_EVENT_RECORD batches are decoded once. Each later poll of
# the batch emits one saved scalar before it may read another record.
repeats, emitted, left = Ints("win_repeats win_emitted win_left")
batch = [repeats >= 2, repeats <= 65535, emitted >= 1, left >= 0,
         emitted+left == repeats]
prove("initial Windows repeat remainder fits a WORD",
      [repeats >= 2, repeats <= 65535],
      And(repeats-1 >= 1, repeats-1 <= 65534))
prove("one poll consumes exactly one pending Windows repeat",
      batch+[left > 0],
      And(left-1 >= 0, left-1 < left, emitted+1 <= 65535,
          emitted+1+(left-1) == repeats))
prove("the following record is eligible exactly after the last repeat",
      batch, (left == 0) == (emitted == repeats))
depth, = Ints("win_raw_depth")
after_restore = If(depth == 1,0,left)
prove("only the outermost Windows restore clears pending repeats",
      batch+[left > 0, depth >= 1],
      And((after_restore == 0) == (depth == 1), Implies(depth > 1, after_restore == left)))
high, low = Ints("win_high_surrogate win_low_surrogate")
scalar = 65536+(high-0xD800)*1024+low-0xDC00
prove("a decoded Windows surrogate pair is a supplementary Unicode scalar",
      [high >= 0xD800, high <= 0xDBFF, low >= 0xDC00, low <= 0xDFFF],
      And(scalar >= 65536, scalar <= 0x10FFFF,
          (scalar-65536)/1024+0xD800 == high, (scalar-65536)%1024+0xDC00 == low))

# POSIX incremental input. The pending ring also holds bytes read in
# the same block as the paste terminator, including the following event.
head, queued, index = Ints("pending_head pending_len pending_index")
capacity, chunk, offset = Ints("pending_capacity query_chunk query_offset")
ring = [capacity >= 1024, capacity <= 2**63, head >= 0, head < capacity,
        queued >= 0, queued <= capacity]


def physical(pos):
    # head and pos are at most one capacity each. At most one wrap.
    return If(head+pos >= capacity,head+pos-capacity,head+pos)


tail = physical(queued)
prove("pending append cannot overwrite unread input",
      ring+[queued < capacity, index >= 0, index < queued],
      And(tail >= 0, tail < capacity, tail != physical(index)))
prove("pending ring offsets and increments fit size_t",
      ring, And(head+queued < 2**64, head+1 < 2**64))
prove("growing a full input ring leaves space for another block",
      ring+[queued == capacity, capacity <= (2**64-1)//2],
      And(2*capacity < 2**64, queued+1024 <= 2*capacity))
first = capacity-head
copied = If(index < first,head+index,index-first)
prove("the two growth copies preserve every unread byte in order",
      ring+[queued == capacity, index >= 0, index < queued],
      And(first > 0, first+head == queued, copied == physical(index),
          copied >= 0, copied < capacity))
block = ring+[chunk > 0, chunk <= 1024, queued+chunk <= capacity,
              offset >= 0, offset < chunk]
first_copy = If(chunk < capacity-tail,chunk,capacity-tail)
destination = If(offset < first_copy,tail+offset,offset-first_copy)
prove("block append maps both copy spans to their logical ring positions",
      block, And(destination == physical(queued+offset),
                 destination >= 0, destination < capacity))
prove("a query block cannot overwrite any prior input",
      block+[index >= 0, index < queued], destination != physical(index))
prefix, report, suffix = Ints("query_prefix cursor_report query_suffix")
during_query = ring + [prefix >= 0, report >= 6, report <= 67, suffix >= 0,
                       queued+prefix+report+suffix <= capacity]
retained = queued + prefix + report - report
prove("retiring a cursor report preserves the buffered and interleaved prefix",
      during_query + [index >= 0, index < queued+prefix],
      And(retained >= queued, retained < capacity, index < retained,
          physical(retained) != physical(index)))
prove("bytes after a report remain after the prefix without exceeding capacity",
      during_query + [index >= 0, index < suffix],
      And(retained+suffix <= capacity, retained+index == queued+prefix+index,
          physical(retained+index) >= 0, physical(retained+index) < capacity))
# A candidate can start in an earlier block, but never before the query.
read_count, candidate = Ints("query_read candidate_len")
restart, extend = Bools("query_escape query_extend")
next_candidate = If(restart, 1, If(extend, candidate+1, 0))
prove("a cursor candidate cannot retire bytes queued before the query",
      ring + [read_count >= 0, queued+read_count < capacity,
              candidate >= 0, candidate <= read_count],
      And(next_candidate >= 0, next_candidate <= read_count+1,
          queued+read_count+1 <= capacity,
          queued+read_count+1-(candidate+1) >= queued))
prove("a report crossing blocks leaves room for all following bytes",
      block+[candidate >= 0, candidate <= queued+offset],
      And(queued+offset+1 >= candidate+1,
          queued+offset-candidate+chunk-offset-1 <= capacity))
new_head = physical(1)
prove("consuming one byte leaves subsequent pending bytes in order",
      ring+[index >= 1, index < queued],
      If(new_head+index-1 >= capacity,new_head+index-1-capacity,
         new_head+index-1) == physical(index))
prove("a rejected continuation can be returned to the same ring slot",
      ring+[queued > 0],
      And(queued-1 < capacity, If(new_head == 0,capacity-1,new_head-1) == head))
coord, digit = Ints("cursor_coordinate cursor_digit")
prove("testing the next report digit cannot overflow a signed int",
      [coord >= 0, coord <= 65536, digit >= 0, digit <= 9], coord*10+digit < 2**31)
prove("accepted one-based coordinates convert to u16 without truncation",
      [coord >= 1, coord <= 65536], And(coord-1 >= 0, coord-1 <= 65535))
size, allocated = Ints("paste_size paste_capacity")
grow = If(allocated == 0,256,2*allocated)
prove("paste growth leaves space for the next byte without size_t wrap",
      [allocated >= 0, size == allocated, allocated <= (2**64-1)//2],
      And(size < grow, grow <= 2**64-1))
prove("the six-byte paste terminator lies wholly in initialized storage",
      [size >= 6, size <= allocated], And(size-6 >= 0, size-6+5 < allocated))
now, deadline, ambiguity = Ints("input_now input_deadline ambiguity_deadline")
poll_slice = If(deadline-now < 50,deadline-now,50)
delay = If(ambiguity-now < poll_slice,If(ambiguity > now,ambiguity-now,0),poll_slice)
prove("escape disambiguation never extends a finite poll wait",
      [now >= 0, deadline > now, ambiguity > 0],
      And(delay >= 0, delay <= 50, now+delay <= deadline,
          If(ambiguity > now, now+delay <= ambiguity, delay == 0)))
a,b,c,d = Ints("utf_first utf_second utf_third utf_fourth")
continuations = [b >= 128,b < 192,c >= 128,c < 192,d >= 128,d < 192]
two = (a-192)*64+b-128
three = ((a-224)*64+b-128)*64+c-128
four = (((a-240)*64+b-128)*64+c-128)*64+d-128
prove("two-byte input cannot encode an ASCII character",
      continuations+[a >= 194,a <= 223], And(two >= 128,two <= 2047))
prove("three-byte input excludes overlong forms and surrogate scalars",
      continuations+[a >= 224,a <= 239,Implies(a == 224,b >= 160),Implies(a == 237,b <= 159)],
      And(three >= 2048,three <= 65535,Or(three < 0xD800,three > 0xDFFF)))
prove("four-byte input produces only supplementary Unicode scalars",
      continuations+[a >= 240,a <= 244,Implies(a == 240,b >= 144),Implies(a == 244,b <= 143)],
      And(four >= 65536,four <= 0x10FFFF))


# A native run starts with one raw-mode acquisition. Model the release
# request, not the OS's ability to restore a detached terminal. Session
# panic is a nonlocal return to session_body. A foreign exception instead
# unwinds through run_with_options, reaching only the deferred restore.
early, foreign, fatal, output_ok, mode_ok = Bools(
    "manual_restore foreign_throw session_panic reset_output_ok reset_mode_ok")
session = [depth >= 1, depth < 2**31, Not(And(foreign, fatal))]
explicit = And(Not(early), Not(foreign))
deferred = And(Not(early), Not(explicit), Not(fatal))
released = If(early,1,0)+If(explicit,1,0)+If(deferred,1,0)
prove("each initialized session requests one raw release across all exits",
      session, And(released == 1, depth-released >= 0,
                   (depth-released == 0) == (depth == 1)))
before_abort = If(early,1,0)+If(explicit,1,0)
prove("the fatal branch never relies on deferred cleanup after abort",
      session+[fatal], And(before_abort == 1, Not(deferred)))
# try_restore deactivates the session even on error. Raw restoration
# must still be attempted after a failed ANSI reset.
raw_call = Or(early, explicit, deferred)
restored = And(output_ok, raw_call, mode_ok)
prove("a failed reset cannot skip raw release or report full restoration",
      session+[Not(output_ok)], And(raw_call, Not(restored)))

# Key detail is shared with mouse detail only across distinct event kinds.
# Its two low bits retain the action and the three high flags retain state.
action, state, action_mask = Ints("key_action key_state modifier_mask")
packed = action+4*state
key_fields = [action >= 0, action <= 2, state >= 0, state <= 7]
prove("key state does not change the decoded press repeat or release",
      key_fields, And(packed < 256, packed%4 == action, packed/4 == state))
prove("repeat detection ignores keypad and lock flags",
      key_fields, (packed%4 == 1) == (action == 1))
prove("kitty lock bits leave the six modifier bits intact",
      [action_mask >= 0, action_mask <= 255],
      And(action_mask/64 <= 3, action_mask%64+64*(action_mask/64) == action_mask))
# Each session owns at most one keyboard mode push. Only a successful
# control write changes ownership. Restore pops any outstanding mode.
owned, requested, sent = Bools("keyboard_owned keyboard_request keyboard_write")
push = If(And(sent,requested,Not(owned)),1,0)
pop = If(And(sent,Not(requested),owned),1,0)
after = If(sent,requested,owned)
prove("mode switches preserve a single owned keyboard stack entry", [],
      If(owned,1,0)+push-pop == If(after,1,0))
prove("a failed keyboard write cannot lose the outstanding pop", [Not(sent)],
      And(after == owned, push == 0, pop == 0))

# Mouse capture, motion and focus subscriptions are published together
# only for a successful transition of an active native terminal.
mouse, motion, focus, enable, memory = Bools("mouse motion focus enable memory")
change, event_kind, detail = Ints("capture_change input_kind mouse_detail")
publish = And(active, accepted, Not(memory))
old_valid = Implies(motion, mouse)
new_mouse = If(publish, If(change == 0, enable, Or(mouse, And(change == 1, enable))), mouse)
new_motion = If(publish, If(change == 1, enable, And(motion, Or(change != 0, enable))), motion)
new_focus = If(And(publish, change == 2), enable, focus)
prove("every motion subscription includes mouse capture", [old_valid],
      Implies(new_motion,new_mouse))
prove("disabling mouse capture also disables hover tracking", [publish, change == 0, Not(enable)],
      And(Not(new_motion),Not(new_mouse),new_focus == focus))
prove("unpublished controls preserve all native input subscriptions", [Not(publish)],
      And(new_mouse == mouse,new_motion == motion,new_focus == focus))
is_focus = Or(event_kind == 3,event_kind == 4)
deliver = If(event_kind == 1, And(mouse,Or(detail != 3,motion)), If(is_focus,focus,True))
prove("drag and wheel reports survive disabling hover alone",
      [mouse, Not(motion), event_kind == 1, Or(detail == 2,And(detail >= 4,detail <= 7))], deliver)
prove("mouse and focus filters preserve key, resize and paste events",
      [Or(event_kind == 0,event_kind == 2,event_kind == 5)],deliver)
prove("disabled reports cannot reach the next consumer",
      [Or(And(is_focus,Not(focus)),And(event_kind == 1,Or(Not(mouse),And(detail == 3,Not(motion)))))],
      Not(deliver))

# DECSET 1049 selects a buffer without stacking it. Only the session
# that switches buffers can issue DECRST 1049. Fixed/inline sessions
# carry the inherited screen through arbitrary nesting.
outer_alt, full, grand_full = Bools("outer_alt full grand_full")
enter = And(full, Not(outer_alt))
in_child = Or(outer_alt, full)
grand_enter = And(grand_full, Not(in_child))
in_grandchild = Or(in_child, grand_full)
back_child = And(in_grandchild, Not(grand_enter))
back_outer = And(back_child, Not(enter))
prove("nested sessions never switch to the alternate screen twice", [],
      Not(And(enter,grand_enter)))
prove("closing descendants restores the inherited screen at each level", [],
      And(back_child == in_child,back_outer == outer_alt))

# Model a drawable column on a shared screen. Memory writes and a
# cancelled callback do not consume the pending native repaint.
cached, desired, physical = Ints("cached desired physical")
attempt = And(active,Not(memory),accepted)
baseline_valid, cursor_known, write_ok = Bools("resume_valid resume_cursor resume_write")
can_diff = And(baseline_valid, Not(attempt))
dirty = Or(Not(can_diff), cached != desired)
after_resume = If(And(attempt,dirty,write_ok),desired,physical)
pending = Not(attempt)
valid_after = If(attempt, write_ok, baseline_valid)
known_after = If(attempt, write_ok, cursor_known)
prove("unchanged parent content replaces child output on resume",
      [attempt, write_ok, cached == desired, physical != desired], after_resume == desired)
prove("cancelled and memory frames leave the native repaint pending",
      [Or(memory,Not(accepted))], And(pending,after_resume == physical))
prove("failed resumed output requires a complete native retry",
      [attempt,Not(write_ok)], And(Not(valid_after), Not(known_after)))

# A backend gets exactly one synchronous traversal. Model the first
# rejection by its zero-based index, using length for an accepting sink.
length, stop, traversals, prior_cursor, tail_cursor, requested = Ints(
    "length stop traversals prior_cursor tail_cursor requested")
sink_accepts, show = Bools("sink_accepts show")
bounds = [length >= 0, stop >= 0, stop <= length, traversals >= 0]
visits = If(traversals == 0, 0, If(stop == length, length, stop+1))
complete = And(traversals == 1, stop == length)
published = And(sink_accepts, complete)
stream_count = If(published, count+1, count)
stream_cursor = If(published, If(Or(show, length == 0), requested, tail_cursor), prior_cursor)
prove("a rejected update ends traversal before the next callback",
      bounds+[traversals > 0, stop < length], And(visits == stop+1, visits <= length))
prove("an accepting backend cannot commit a skipped or repeated traversal",
      bounds+[traversals != 1, sink_accepts], Not(published))
prove("a rejected prefix or final flush preserves the committed cursor and count",
      bounds+[Or(stop < length, Not(sink_accepts))],
      And(stream_count == count, stream_cursor == prior_cursor))
prove("an accepted empty traversal preserves the requested position",
      bounds+[length == 0, traversals == 1, sink_accepts],
      And(visits == 0, stream_cursor == requested, stream_count == count+1))
prove("a committed stream uses the requested visible cursor or the last hidden write",
      bounds+[published, length > 0],
      And(visits == length, stream_cursor == If(show, requested, tail_cursor)))

# Bounded bracketed paste: a payload of P bytes plus the 6-byte closing marker
# needs P + 6 buffered bytes. Rejecting once buffered >= limit + 6 accepts every
# payload <= limit and rejects every payload > limit before allocating past limit + 6.
paste_limit, payload_len, buffered = Ints("paste_limit payload_len paste_buffered")
prove("bounded paste accepts exact limit and rejects any excess before overflow",
      [paste_limit >= 1, payload_len >= 0, buffered == payload_len + 6],
      And((payload_len <= paste_limit) == (buffered - 1 < paste_limit + 6),
          Implies(payload_len <= paste_limit, buffered <= paste_limit + 6)))

# Emergency terminal restore is idempotent and leaves alternate screen only if entered.
in_raw, in_alt = Bools("emg_in_raw emg_in_alt")
emits_reset = in_raw
emits_alt_leave = And(in_raw, in_alt)
in_raw_after = False
in_alt_after = If(in_raw, False, in_alt)
prove("emergency terminal restore runs at most once and respects alternate screen state",
      [],
      And(Not(in_raw_after),
          Implies(Not(in_raw), And(Not(emits_reset), Not(emits_alt_leave))),
          Implies(And(in_raw, Not(in_alt)), And(emits_reset, Not(emits_alt_leave))),
          Implies(emits_alt_leave, And(in_raw, in_alt, Not(in_alt_after)))))

# Pure-K Windows Console UTF-16 surrogate pair decoding is a bijection onto 0x10000..0x10FFFF.
hi, lo, hi2, lo2 = Ints("win_hi win_lo win_hi2 win_lo2")
cp = 0x10000 + (hi - 0xD800) * 1024 + (lo - 0xDC00)
cp2 = 0x10000 + (hi2 - 0xD800) * 1024 + (lo2 - 0xDC00)
prove("Win32 UTF-16 surrogate pair decoding maps bijectively onto 0x10000..0x10FFFF",
      [0xD800 <= hi, hi <= 0xDBFF, 0xDC00 <= lo, lo <= 0xDFFF,
       0xD800 <= hi2, hi2 <= 0xDBFF, 0xDC00 <= lo2, lo2 <= 0xDFFF],
      And(cp >= 0x10000, cp <= 0x10FFFF,
          Implies(cp == cp2, And(hi == hi2, lo == lo2))))

# Pure-K Windows raw-session generation sync: nested enable/disable preserves pending repeats,
# while outermost disable increments raw_gen and clears leftover decoded state.
depth, raw_gen, last_gen, rem = Ints("win_depth win_raw_gen win_last_gen win_repeat_rem")
next_depth_dis = If(depth > 0, depth - 1, 0)
next_gen_dis = If(depth == 1, raw_gen + 1, raw_gen)
rem_after_sync = If(next_gen_dis != last_gen, 0, rem)
prove("Win32 raw_gen sync preserves nested repeats and clears leftovers on outermost restore",
      [depth >= 1, rem >= 0, raw_gen == last_gen],
      And(Implies(depth > 1, And(next_depth_dis >= 1, next_gen_dis == raw_gen, rem_after_sync == rem)),
          Implies(depth == 1, And(next_depth_dis == 0, next_gen_dis == raw_gen + 1, rem_after_sync == 0))))
