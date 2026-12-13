"""Integer and 16-bit mask obligations for buffer addressing and style composition."""
from z3 import And, Array, BitVecs, Bool, If, Ints, IntSort, Select, Store
from common import prove

w, h, x, y, n = Ints("w h x y n")
in_bounds = [w > 0, h > 0, w <= 65535, h <= 65535, x >= 0, x < w, y >= 0, y < h]
index = y * w + x
prove("row-major cell index lies inside the grid", in_bounds,
      And(index >= 0, index < w * h, w * h < 2**63))
prove("continuation cells stay in their row", in_bounds + [n > 0, n <= w-x],
      And(index+n <= (y+1)*w, index+n <= w*h))
advance = If(n > 0, n, 1)
prove("diff traversal progresses", in_bounds + [n >= 0, n <= 65535],
      And(x + advance > x, x + advance < 2**63))

add, remove, mask = BitVecs("add remove mask", 16)
underlines = 8 | 512 | 1024 | 2048 | 4096
selected = mask & underlines
# Isolate the lowest set bit, equivalent to the ordered list in add_modifier.
chosen = selected & -selected
normalized = (mask & ~underlines) | chosen
new_add = If(selected != 0, add & ~underlines, add) | normalized
new_remove = If(selected != 0, remove | underlines, remove) & ~normalized
prove("adding modifiers preserves disjoint masks", [add & remove == 0], new_add & new_remove == 0)
prove("removing modifiers preserves disjoint masks", [add & remove == 0],
      ((add & ~mask) & (remove | mask)) == 0)
prove("an underline replaces all previous underline modes", [selected != 0],
      And((new_add & underlines) == chosen, chosen != 0, (chosen & (chosen-1)) == 0))

# The scrollbar compares 2*value*scale with (2*mid-1)*(a+b). Each
# side is represented by a pair of limbs, including the low limb's carry.
base = 2**32
lo, hi, factor = Ints("lo hi factor")
bounds = [lo >= 0, lo <= 2*(base-1), hi >= 0, hi <= 2*(base-1),
          factor >= 0, factor <= 2*65535]
low_product = lo * factor
high_product = hi * factor + low_product / base
prove("scrollbar limb arithmetic fits u64", bounds,
      And(low_product < 2**64, high_product < 2**64, high_product >= 0))
prove("scrollbar limbs reconstruct the exact scaled sum", bounds,
      high_product*base + low_product % base == (hi*base + lo)*factor)
left, right, scale, answer = Ints("left right scale answer")
mid = (left+right+1)/2
step = [0 <= left, left <= answer, answer <= right, right <= scale,
        scale <= 65535, left < right]
new_left = If(answer >= mid, mid, left)
new_right = If(answer >= mid, right, mid-1)
prove("scrollbar bisection retains the answer and terminates", step,
      And(new_left <= answer, answer <= new_right, new_right-new_left < right-left))
thumb, start = Ints("thumb start")
prove("scrollbar leaves both arrow cells intact",
      [scale > 0, thumb >= 1, thumb <= scale, start >= 0, start <= scale-thumb],
      And(start+1 > 0, start+thumb < scale+1))

# Each 2-column pattern uses a row-major mask indexed by the local pixel.
for rows in (2, 3, 4):
    px, py = Ints("px py")
    prove(f"2x{rows} pixel fits the pattern table and cell grid",
          [w > 0, h > 0, px >= 0, px < 2*w, py >= 0, py < rows*h],
          And(px/2 < w, py/rows < h, (py/rows)*w + px/2 < w*h,
              (py % rows)*2 + px % 2 < rows*2))

days, first, weekday = Ints("days first weekday")
leading = (weekday-first) % 7
weeks = (leading+days+6)/7
prove("calendar covers the month in the minimum four to six rows",
      [days >= 28, days <= 31, first >= 0, first < 7, weekday >= 0, weekday < 7],
      And(weeks >= 4, weeks <= 6, weeks*7 >= leading+days, (weeks-1)*7 < leading+days,
          (weekday-leading) % 7 == first))

# A row crossing toggles the inside flag. The half-open rule counts a tangent
# twice or zero times. Closing the polygon restores the initial parity.
a, b, c = Ints("vertex_a vertex_b vertex_c")
ab = (a <= y) != (b <= y)
bc = (b <= y) != (c <= y)
prove("scanline parity telescopes across adjacent edges", [],
      (ab != bc) == ((a <= y) != (c <= y)))
prove("polygon intersection numerator fits signed 64 bits",
      [0 <= x, x < 2*65535, 0 <= w, w < 2*65535,
       0 <= a, a < 4*65535, 0 <= y, y < 4*65535],
      And((y-a)*(x-w) > -(2**63), (y-a)*(x-w) < 2**63))
r, g, blue = Ints("red green blue")
prove("dimmed RGB halves channels without byte overflow",
      [0 <= r, r <= 255, 0 <= g, g <= 255, 0 <= blue, blue <= 255],
      And(*[And(0 <= v/2, v/2 <= 127, 2*(v/2) <= v, v <= 2*(v/2)+1) for v in (r,g,blue)]))

# Per-channel patching has three states. -1 inherits, 0 resets, positive
# values represent explicit colors. Composition is right biased.
base_color, parent, child = Ints("base_color parent_color child_color")


def overlay_color(below, above):
    return If(above == -1, below, above)


prove("nested color patches retain explicit resets",
      [base_color >= -1, parent >= -1, child >= -1],
      And(overlay_color(overlay_color(base_color,parent),child) ==
          overlay_color(base_color,overlay_color(parent,child)),
          overlay_color(base_color,overlay_color(parent,0)) == 0,
          overlay_color(base_color,-1) == base_color))
origin, cursor, limit = Ints("line_origin line_cursor line_limit")
column = If(cursor == origin, origin, cursor-1)
prove("zero-width append stays in bounds even at the right edge",
      [0 <= origin, origin < limit, origin <= cursor, cursor <= limit],
      And(origin <= column, column < limit))
skip, removed, span = Ints("skip removed span")
prove("clipping a split wide glyph preserves the following span start",
      [origin >= 0, 0 <= skip, skip <= removed, removed <= span],
      And(origin+removed-skip >= origin, origin+removed-skip+(span-removed) == origin+span-skip))

# The sparkline's divide-and-compare path uses a single u64 operand
# on each side and a factor of at most 65535*65535.
spark_bounds = [lo >= 0, lo < base, hi >= 0, hi < base,
                factor >= 0, factor <= 65535*65535]
prove("sparkline products and carry fit u64", spark_bounds,
      And(low_product < 2**64, high_product < 2**64, high_product >= 0))
prove("sparkline limbs reconstruct the exact product", spark_bounds,
      high_product*base + low_product % base == (hi*base + lo)*factor)
prove("sparkline bisection retains the answer and terminates",
      [0 <= left, left <= answer, answer <= right, right <= scale,
       scale <= 65535*65535, left < right],
      And(new_left <= answer, answer <= new_right, new_right-new_left < right-left))
column, span, count = Ints("column span count")
first = If(column < 0, 0, column)
last = If(column + span > count, count, column + span)
prove("visible table spans only index existing columns",
      [span >= 0, count >= 0, first < last],
      And(span > 0, first >= 0, first < count, last <= count, last-first <= span))

# BarChart only accepts whole bars. After a clipped group, label_y refers to
# the first row after the last visible bar, with no trailing gap included.
start, pos, limit, width, gap, extra = Ints("bar_start bar_pos limit bar_width gap group_gap")
fits = [start >= 0, pos >= start, width >= 1, gap >= 0, extra >= 0,
        pos+width <= limit, limit <= 65535, gap <= 65535, extra <= 65535]
following = pos + width + gap
prove("whole bars stay inside the axis and always advance", fits + [n >= 0, n < width],
      And(start <= pos+n, pos+n < limit, following > pos, following+extra < 2**63))
prove("group label excludes the trailing gap", fits,
      And(following-gap > start, following-gap <= limit, following-gap+gap+extra >= pos+width))
height, labels, groups = Ints("chart_height bar_labels group_labels")
bar_rows = If(And(height > 1, labels == 1), 1, 0)
group_rows = If(And(height > 1+bar_rows, groups == 1), 1, 0)
plot = height - bar_rows - group_rows
prove("chart keeps one plotting row before reserving labels",
      [height > 0, height <= 65535, labels >= 0, labels <= 1, groups >= 0, groups <= 1],
      And(plot >= 1, plot <= height, If(bar_rows == 1, height-group_rows-1 == plot,
                                         height-group_rows-1 < plot)))

# track_write scans old footprints in row order, including a ForcedWidth
# larger than the space remaining in its row.
base, stride, column, total, span = Ints("old_base stride column total span")
at = base + column
row_end = base + stride
step = If(span > 0, span, 1)
next_old = If(at+step > row_end, row_end, at+step)
grid = [base >= 0, stride > 0, stride <= 65535, column >= 0, column < stride,
        row_end <= total, total <= 65535**2, span >= 0, span <= 65535]
prove("old footprint cannot mask a cell in a later row", grid,
      And(at < next_old, next_old <= row_end, total-next_old < total-at))

# An overlapping wide glyph can extend the pending clear. Even then, the
# number of unvisited grid positions strictly decreases at every iteration.
j, stop = Ints("trail_index pending_end")
following = j+step
extended = If(following > stop, following, stop)
trail = grid + [j > at, j < stop, j < total, stop <= total+65534]
prove("deferred trail includes the entire next glyph without index overflow", trail,
      And(extended >= stop, extended >= following, extended <= total+65534, extended < 2**63))
prove("bounded deferred scan terminates even when the pending end grows", trail,
      And(total-j > 0, If(following >= total, 0, total-following) < total-j))

# flush_updates invalidates the cached column for VS16 in a wide glyph.
# A terminal may have advanced either one or two columns after that write.
actual, target, vs = Ints("actual_advance next_column has_vs16")
cached = vs == 0
move = If(cached, target != column+2, True)
prove("next ANSI write lands at its requested column after a wide glyph",
      grid + [column+2 < stride, target >= 0, target < stride, vs >= 0, vs <= 1,
              actual >= 1, actual <= 2, If(cached, actual == 2, True)],
      If(move, target, column+actual) == target)

# install_glyph can reclaim a final tail, reuse an interior slot, or append.
used, old_start, old_len, length, other_end = Ints("used old_start old_len length other_end")
last = old_start+old_len == used
reusable = And(old_len >= length, old_start+old_len <= If(last, old_start, used))
start_at = If(reusable, old_start, If(last, old_start, used))
new_used = If(reusable, used, start_at+length)
tail_bounds = [total > 0, total <= old_start, old_len > 0, old_start+old_len <= used, length > 0]
prove("copied tail is outside the grid and inside the new allocation", tail_bounds,
      And(start_at >= total, start_at+length <= new_used, new_used <= used+length))
other_start, = Ints("other_start")
prove("a glyph copy leaves disjoint live tails intact",
      tail_bounds + [other_start >= total, other_end > other_start, other_end <= used,
                     (other_end <= old_start) | (other_start >= old_start+old_len)],
      And(other_end <= new_used, (other_end <= start_at) | (start_at+length <= other_start)))

# DiffTracker invariant. A forced refresh is always within the region
# whose previous glyphs were scanned. Ordinary skips leave both limits alone.
covered, force_until, write_end = Ints("covered force_until write_end")
scan = grid + [0 <= force_until, force_until <= covered, covered <= at, write_end >= 0]
updated_covered = If(next_old > write_end, next_old, covered)
updated_force = If(next_old > write_end, next_old, force_until)
prove("extending a forced refresh preserves ordered scan limits", scan,
      And(updated_force <= updated_covered, updated_covered <= next_old,
          force_until <= updated_covered))
# The aligned fast path only accepts identical, one-byte, non-forced cells.
# For zero-width controls the generic loop still advances by one.
probe_width, = Ints("probe_width")
probe_step = If(probe_width > 0, probe_width, 1)
prove("aligned unchanged byte cannot be awaiting a forced update",
      scan + [probe_width >= 0, probe_width <= 1],
      And(at >= force_until, at+probe_step == at+1, at+1 <= row_end))
prove("single-column overwrite matches the old footprint scanner",
      scan + [span <= 1, write_end == at+1],
      And(next_old == at+1, updated_covered == covered, updated_force == force_until))

# Paragraph uses the difference of truncated midpoints. Check its bounds
# independently of the choice of the prefix that fits in a row.
columns, visible, consumed, symbol, offset = Ints(
    "paragraph_columns visible_columns consumed_columns glyph_columns horizontal_offset")
center = columns/2 - visible/2
fits = [columns >= 1, columns <= 65535, visible >= 0, visible <= columns]
prove("centered paragraph content fits inside the row", fits,
      And(center >= 0, center+visible <= columns))
prove("centered paragraph margins differ by at most one column", fits,
      And(2*center+visible-columns <= 1, 2*center+visible-columns >= -1))
prove("a scroll offset inside a two-column glyph preserves its leading cell",
      [consumed >= 0, symbol == 2, consumed < offset, offset < consumed+symbol],
      And(offset-consumed == 1, offset-consumed < symbol))
prove("dropping a complete glyph preserves a nonnegative scroll offset",
      [offset >= symbol, symbol >= 0, offset <= 65535],
      And(offset-symbol >= 0, offset-symbol <= offset))

# The wrap scan carries pending whitespace and the pending word across a
# line break, dropping only separators that still fit on the earlier row.
start, end, word, current, length = Ints("row_start row_end word_start current length")
pending = [0 <= start, start <= end, end <= word, word <= current, current < length]
prove("the committed prefix and pending suffix partition the scanned glyphs",
      pending, And(end-start >= 0, word-end >= 0, current-word >= 0,
                   (end-start)+(word-end)+(current-word) == current-start))
prove("consuming a pending separator decreases the wrap loop variant",
      pending+[end < word], And(end+1 <= word, word-(end+1) < word-end))
spaces, used = Ints("pending_spaces committed_width")
prove("moving a separator into the line budget preserves total width",
      [0 <= used, 0 <= symbol, symbol <= spaces, used+symbol <= columns],
      And(spaces-symbol >= 0, used+symbol <= columns,
          used+symbol+(spaces-symbol) == used+spaces))

# A drip copies the current source pixel or clears the destination. Resolve
# both operations indirectly against an arbitrary initial image. A clear has
# origin -1, whose image value is the blank cell.
src, dst, probe, blank = Ints("drop_src drop_dst drop_probe drop_blank")
clear = Bool("drop_clear")
image = Array("initial_image", IntSort(), IntSort())
origin = Array("origin_indices", IntSort(), IntSort())
current = Array("current_image", IntSort(), IntSort())
updated = Store(origin, dst, If(clear, -1, Select(origin, src)))
direct = Store(current, dst, If(clear, blank, Select(current, src)))
prove("one cached drip equals the direct buffer operation",
      [Select(image, -1) == blank,
       Select(current, src) == Select(image, Select(origin, src)),
       Select(current, probe) == Select(image, Select(origin, probe))],
      Select(direct, probe) == Select(image, Select(updated, probe)))
prove("a completely blank interior is stable under any drip",
      [Select(origin, src) == -1, Select(origin, probe) == -1],
      Select(updated, probe) == -1)
prove("the normal drip remains between the title and key bar",
      in_bounds+[h >= 4, 1 <= y, y < h-2],
      And(w <= index, index+w < w*(h-1)))
recycled = If(n < w, n, w-1)
prove("a recycled drip lands inside the first interior row",
      in_bounds+[h >= 4, 0 <= n, n < 65535],
      And(w <= w+recycled, w+recycled < 2*w, 2*w <= w*(h-1)))

# style_record.k and interop/src/lib.rs. 0 and 1 both decode to Color.Reset;
# only 1 sets the per-channel reset bit. Indexed and RGB payloads are bytes.
tag, a, b, c = Ints("channel_tag payload_a payload_b payload_c")
channel = [0 <= tag, tag <= 19, 0 <= a, a <= 255, 0 <= b, b <= 255, 0 <= c, c <= 255,
           If(tag < 18, a == 0, True), If(tag < 19, And(b == 0, c == 0), True)]
named_index = tag-2
prove("named channel tags select one of sixteen ANSI colors",
      channel+[2 <= tag, tag < 18], And(named_index >= 0, named_index < 16))
# Pack a decoded color kind and its payload separately, as K does.
kind = If(tag <= 1, 0, If(tag < 18, 1, If(tag == 18, 2, 3)))
payload = If(kind == 1, named_index, If(kind == 2, a, If(kind == 3, 65536*a+256*b+c, 0)))
restored_tag = If(kind == 0, If(tag == 1, 1, 0), If(kind == 1, payload+2, If(kind == 2, 18, 19)))
prove("every canonical four-byte color record survives decoding and encoding", channel,
      And(restored_tag == tag, If(kind == 2, payload, If(kind == 3, payload/65536, 0)) == a,
          If(kind == 3, (payload/256)%256, 0) == b, If(kind == 3, payload%256, 0) == c))
prove("the two mask fields reject an unknown bit in either modifier set", [],
      (((add | remove) & ~8191) == 0) == And((add & ~8191) == 0, (remove & ~8191) == 0))

# Direct Style literals need not contain canonical underline masks.
def canonical(a, r):
    lines = a & underlines
    kept = lines & -lines & ~r
    return ((a & ~underlines) | kept, If(lines == 0, r, r | (underlines & ~kept)))


ca, cr = canonical(add, remove)
again_a, again_r = canonical(ca, cr)
prove("normalizing explicit underline masks is idempotent", [],
      And(ca == again_a, cr == again_r))
prove("removals override the selected underline without affecting other bits", [],
      And((ca & cr & underlines) == 0, (ca & ~underlines) == (add & ~underlines),
          (cr & ~underlines) == (remove & ~underlines)))
other_add, other_remove = BitVecs("other_add other_remove", 16)
oa, ore = canonical(other_add, other_remove)
patched_a, patched_r = (ca & ~ore) | oa, (cr & ~oa) | ore
active = patched_a & underlines
prove("a style patch never enables multiple underline types", [],
      And((active & (active-1)) == 0, (active & patched_r) == 0))
prove("a style patch preserves disjoint masks",
      [add & remove == 0, other_add & other_remove == 0], patched_a & patched_r == 0)
prove("a modifier query on disjoint masks needs a nonempty mask", [add & remove == 0],
      And((add & mask) == mask, (remove & mask) != mask)
      == And(mask != 0, ((add & ~remove) & mask) == mask))

# Model the grapheme-index exchange in compat/bridge.k. Every call to the
# UTF-8 scanner advances at least one byte and never beyond the input.
length, cursor, end, clusters = Ints("ffi_bytes ffi_cursor ffi_end ffi_clusters")
step = [length >= 1, length <= (2**63-1)//8,
        clusters >= 0, clusters <= cursor, cursor < end, end <= length]
prove("the next grapheme endpoint fits the Rust i64 slice", step,
      And(clusters < length, (clusters+1)*8 < 2**63))
prove("recording an endpoint preserves the byte-count bound", step,
      And(clusters+1 <= end, end <= length))
prove("the grapheme scan decreases remaining bytes", step,
      And(length-end >= 0, length-end < length-cursor))

# The Rust bridge reads a fixed header and then a length-prefixed UTF-8 payload.
at, size, length = Ints("frame_at payload_size frame_length")
header = [0 <= at, length < 2**63, length-at >= 24]
prove("frame header lies inside the input", header, And(at+23 < length, at+24 < 2**63))
prove("decoded payload advances without overflow",
      header + [size >= 0, size <= length-at-24],
      And(at+24+size > at, at+24+size <= length, at+24+size < 2**63))
mode, a, b = Ints("merge_mode merge_a merge_b")
slot = 128+(128*mode+a)*128+b
prove("box merge lookup follows the validity flags and fits the table",
      [0 <= mode, mode <= 1, 0 <= a, a < 128, 0 <= b, b < 128],
      And(slot >= 128, slot < 128+2*128*128))

# The unwrapped scan skips whole graphemes until the first visible cell.
remaining = If(offset >= symbol, offset-symbol, 0)
used = If(offset >= symbol, visible, visible+symbol)
scan = fits + [symbol > 0, symbol <= columns, offset >= 0,
               If(offset > 0, visible == 0, True), visible+symbol <= columns]
prove("clipped paragraph scan stays within its column budget", scan,
      And(used >= visible, used <= columns, remaining >= 0))
prove("clipped paragraph cannot emit cells with scroll left to consume", scan,
      If(used > 0, remaining == 0, True))
prove("each accepted grapheme advances the scan", scan,
      remaining-used < offset-visible)
top, row, scroll, height = Ints("paragraph_top visual_row scroll_y paragraph_height")
window = [0 <= scroll, scroll <= 65535, height > 0, top >= 0, top+height <= 65535,
          scroll <= row, row < scroll+height]
prove("paragraph scroll maps a visible row into the target", window,
      And(top <= top+row-scroll, top+row-scroll < top+height, row < 2**31))
prove("the final clipped line lands on the last target row",
      window + [row+1 == scroll+height], top+row-scroll == top+height-1)

# OwnedText uses half-open ranges into one packed byte array. A successful
# edit keeps the original prefix and translates the whole suffix.
start, end, size, replacement, a, b = Ints("text_start text_end text_size replacement suffix_a suffix_b")
delta = replacement-(end-start)
limit = 2**63-1
edit = [0 <= start, start <= end, end <= size, size <= limit,
        replacement >= 0, replacement <= limit, size+delta <= limit]
prove("the owned span size change fits signed arithmetic", edit,
      And(delta >= -limit, delta <= limit, size+delta >= 0))
prove("the replacement joins the prefix and translated suffix", edit,
      And(start <= end+delta, end+delta == start+replacement,
          end+delta <= size+delta, size+delta-(end+delta) == size-end))
prove("later owned spans stay ordered, in bounds and retain their lengths",
      edit+[end <= a, a <= b, b <= size],
      And(start+replacement <= a+delta, a+delta <= b+delta,
          b+delta <= size+delta, (b+delta)-(a+delta) == b-a))
prove("a translated suffix byte addresses the same payload",
      edit+[end <= a, a < size],
      And(a+delta >= start+replacement, a+delta < size+delta,
          a+delta-(start+replacement) == a-end))
first, stop, count, column = Ints("text_first text_stop text_count text_column")
prove("an owned span edit cannot cross a line boundary",
      [first >= 0, first <= stop, stop <= count, count <= limit,
       column >= 0, column < stop-first],
      And(first <= first+column, first+column < stop, first+column < limit))

# Document windows clamp both operands before adding. An oversized request
# cannot wrap around to a smaller line or produce a negative span index.
rows, requested, amount = Ints("doc_rows doc_requested doc_amount")
window = [rows >= 0, rows <= limit, requested >= -2**63, requested <= limit,
          amount >= -2**63, amount <= limit]
begin = If(requested < 0, 0, If(requested > rows, rows, requested))
remaining = rows-begin
take = If(amount < 0, 0, If(amount > remaining, remaining, amount))
end_row = begin+take
prove("text window endpoints fit the document and signed counters", window,
      And(begin >= 0, begin <= end_row, end_row <= rows, end_row <= limit))
prove("a text window outside the document is empty",
      window+[requested >= rows], end_row == begin)
prove("clipping before addition retains exactly the requested visible rows",
      window+[amount >= 0], end_row == If(begin+amount > rows, rows, begin+amount))
origin, row_first, row_last, end_span = Ints("window_origin row_first row_last window_end_span")
prove("rebasing spans retains empty rows, lengths and valid slice indices",
      [0 <= origin, origin <= row_first, row_first <= row_last, row_last <= end_span, end_span <= limit],
      And(row_first-origin >= 0, row_last-origin <= end_span-origin,
          row_last-origin-(row_first-origin) == row_last-row_first))
lf, trailing, length = Ints("line_feeds trailing_line text_length")
prove("the full raw text scan limit preserves empty input and every line",
      [length >= 0, lf >= 0, lf <= length, trailing >= 0, trailing <= 1,
       If(length == 0, trailing == 1, If(trailing == 1, lf < length, True))],
      lf+trailing <= If(length == 0, 1, length))

# Plain display joins logical rows, never spans. Bound the prefix at each
# iteration by the full input payload plus exactly the required separators.
rows, done, payload, consumed, size = Ints("rows done payload consumed size")
prefix = consumed + If(done == 0, 0, done-1)
after = prefix + If(done == 0, 0, 1) + size
step = [rows > 0, done >= 0, done < rows, consumed >= 0, size >= 0,
        consumed+size <= payload, payload+rows <= 2**63]
prove("display emits exactly one separator for every subsequent row", step,
      after == consumed+size+done)
prove("display prefix stays within the joined byte count", step,
      And(after >= prefix, after <= payload+rows-1, after < 2**63))
prove("the last displayed row has no trailing separator",
      step+[done == rows-1, consumed+size == payload], after == payload+rows-1)
crlf, lf, total = Ints("crlf lf total")
prove("flattening a span cannot grow or underflow its byte count",
      [lf >= 0, crlf >= 0, crlf <= lf, 2*crlf <= total, lf-crlf <= total-2*crlf],
      And(total-lf-crlf >= 0, total-lf-crlf <= total))

# The old-glyph scanner only extends force_until when it also covers
# the remainder of a wide glyph. Thus a run past covered cannot hide
# a forced repaint, even if the next cells have identical bytes.
covered, forced, pos, old_end, write_end, total = Ints(
    "covered forced pos old_end write_end grid_size")
extends = old_end > write_end
painted = Bool("visible_blank")
next_covered = If(And(extends, old_end > covered), old_end, covered)
next_forced = If(And(extends, painted, old_end > forced), old_end, forced)
prove("tracking an overwritten glyph keeps forced repaint inside coverage",
      [forced >= 0, covered >= forced, old_end >= 0, write_end >= 0],
      next_forced <= next_covered)
aligned = [0 <= forced, forced <= covered, covered <= pos, pos < total, total <= 65535**2]
prove("an aligned single-byte comparison is past the forced repaint interval",
      aligned, And(pos >= forced, pos+1 <= total))
# A printable ASCII cell has width one. With the scans aligned, the
# general track_write clips no tail and the next index stays aligned.
old_width, new_width, cursor = Ints("old_width new_width old_cursor")
prove("one-column replacement advances both scans without extending coverage",
      aligned+[old_width == 1, new_width == 1, cursor == pos,
               old_end == cursor+old_width, write_end == pos+new_width],
      And(old_end == pos+1, old_end == write_end, next_covered == covered,
          next_forced == forced, old_end >= next_covered))
# The byte shortcut checks what a terminal sees. Style descriptions
# may differ in reset flags and in modifiers cancelled by removal.
old_add, old_remove = BitVecs("old_add old_remove",16)
a, b = Ints("old_symbol new_symbol")
channels = Bool("same_color_channels")
raw = And(channels, add == old_add, remove == old_remove, Bool("same_reset_flags"))
effective = And(channels, add & ~remove == old_add & ~old_remove)
general_write = And(pos >= covered, If(pos < forced, True, ~And(a == b, effective)))
fast_write = If(And(a == b, raw), False, ~And(a == b, effective))
prove("ASCII early equality cannot suppress a visible style change",
      aligned+[a >= 32, a < 127, b >= 32, b < 127], fast_write == general_write)
# With an invalid baseline the previous grid may be empty. Only the
# current index is used, including at the first column of the next row.
prove("ASCII full repaint positions invert row-major addressing",
      in_bounds, And(index % w == x, index / w == y))

# A commit records at most 128 changed cell indices. The grid is u16
# on both axes. Glyph tails are not indexed by the sparse path.
prove("every grid slot fits the sparse commit u32 index", in_bounds,
      And(index >= 0, index < 2**32))
entries, limit = Ints("edit_count edit_capacity")
edits_allowed = [limit == 128, entries >= 0, entries <= limit]
changed = Bool("physical_change")
next_entries = If(And(changed, entries < limit), entries+1, entries)
prove("recording a physical edit never overruns the index list", edits_allowed,
      And(next_entries >= 0, next_entries <= limit))
prove("an edit that cannot be appended exhausts the sparse budget",
      edits_allowed+[changed, next_entries == entries], entries == limit)

# For a symbolic grid slot, maintain coverage of physical edits in
# every scanned prefix. If the slot differs, it must be recorded or
# the completed scan must require a full copy.
slot, prefix, old_cell, new_cell = Ints("slot scanned_prefix old_cell new_cell")
recorded, fallback, general = Bool("recorded"), Bool("fallback"), Bool("general")
covered_before = (slot >= prefix) | (old_cell == new_cell) | recorded | fallback
recorded_after = recorded | And(slot == prefix, changed, entries < limit)
fallback_after = fallback | general | And(changed, entries == limit)
scan_step = edits_allowed+[slot >= 0, prefix >= 0, covered_before,
                           (slot != prefix) | general | (old_cell == new_cell) | changed]
prove("every changed cell in the extended prefix is recorded or copied in full",
      scan_step, (slot >= prefix+1) | (old_cell == new_cell) | recorded_after | fallback_after)
accepted = Bool("commit_accepted")
saved = If(And(accepted, fallback | recorded), new_cell, old_cell)
prove("a successful sparse snapshot preserves the complete physical cell",
      [covered_before, accepted, slot >= 0, slot < prefix], saved == new_cell)
prove("a failed submission preserves the old snapshot even on overflow",
      [~accepted, fallback], saved == old_cell)

# At an aligned ASCII boundary each emitted cell consumes exactly one column.
origin, i, saved = Ints("origin i saved")
run = in_bounds + [origin >= 0, origin+w <= 65535, n > 0, n <= w-x]
end = index + (w-x)
prove("ASCII scan ends at the next row boundary", run,
      And(index+n > index, index+n <= end, end == (y+1)*w, end <= h*w))
prove("ASCII run addresses match individual updates", run + [i >= 0, i < n],
      And(index+i == y*w+(x+i), x+i < w, origin+x+i < 65535))
prove("last run cell and ANSI cursor agree after one-column writes", run,
      And(origin+x+n-1 == origin+(x+n-1), origin+x+n <= 65535,
          origin+x+n-1 >= origin))
prove("a run exhausts the edit log exactly on the first excess cell",
      run + [saved >= 0, saved <= 128, i >= 0, i < n, saved+i == 128],
      And(saved+n > 128, i == 128-saved, index+i < end))

# Bounded row slicing in set_stringn_checked keeps all ASCII writes and
# wide-character lookahead probes inside the current row without wrapping.
text_len, max_w, k, at = Ints("text_len max_w k at")
avail = w - x
lim1 = If(max_w < text_len, max_w, text_len)
lim = If(avail < lim1, avail, lim1)
ascii_slice = in_bounds + [text_len >= 0, max_w > 0, k >= 0, k < lim]
prove("ASCII row slice and right-neighbor lookahead stay inside the row",
      ascii_slice,
      And(avail >= 1, index + avail <= (y + 1) * w, index + avail <= w * h,
          index + k < index + avail,
          If(k + 1 < avail, index + k + 1 < (y + 1) * w, True),
          max_w - (k + 1) >= 0))

# Suffix slicing in skip_identical indexes strictly inside [pos, total).
prove("skip_identical suffix indexing stays inside the grid and advances",
      [0 <= pos, pos <= total, total <= 65535**2, i >= 0, i < total - pos],
      And(pos + i >= pos, pos + i < total, pos + (total - pos) == total))

# Staging 256-byte chunks in encode_ansi_stream preserves total emitted length.
stage, emitted = Ints("stage emitted")
flush = stage == 256
next_stage = If(flush, 1, stage + 1)
next_emitted = If(flush, emitted + 256, emitted)
prove("256-byte ANSI run staging never overflows and preserves byte count",
      [stage >= 0, stage <= 256, emitted >= 0],
      And(next_stage >= 1, next_stage <= 256,
          next_emitted + next_stage == emitted + stage + 1))
