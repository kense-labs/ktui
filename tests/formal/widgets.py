"""Local invariants for an acyclic widget tree and independent child states.

Each layout supplies one rectangle per child. Widget callbacks return normally
and only write to their supplied state. The proof does not model arbitrary
application code, the K lifetime checker, or a particular layout solution.
"""
from z3 import And, Array, Bool, If, Not, IntSort, Ints, Select, Store
from common import prove

count, i, j, depth = Ints("child_count i j pending_depth")
child = [count > 0, depth >= 0, i >= 0, i < count]
position = depth + count-1-i
prove("reverse push selects an existing child above pending siblings", child,
      And(position >= depth, position < depth+count))
prove("earlier siblings occupy higher work list positions",
      child + [j > i, j < count], position > depth+count-1-j)
# While visiting child i, any extra descendant work lives above all later
# siblings. Once that work is drained, the immediately following sibling wins.
extra, = Ints("descendants")
prove("a subtree finishes before the following layer is drawn",
      child + [i+1 < count, extra >= 0],
      And(position-1 == depth+count-1-(i+1),
          (position+extra-1 == position-1) == (extra == 0)))
# Weight a pending entry by the size of its unfolded subtree. Shared children
# are counted once per incoming edge. Each pop consumes one root occurrence.
others, children = Ints("other_weights sum_child_weights")
before = others+1+children
after = others+children
prove("a finite widget tree loses one unvisited node per iteration",
      [others >= 0, children >= 0], And(after >= 0, after == before-1))

state = Array("states", IntSort(), IntSort())
result, = Ints("callback_result")
updated = Store(state,i,result)
prove("a stateful stack updates the corresponding state without changing siblings",
      child + [j >= 0, j < count, j != i],
      And(Select(updated,i) == result, Select(updated,j) == Select(state,j)))

old, paint_a, paint_b = Ints("old paint_a paint_b")
a, b = Bool("lower_writes"), Bool("upper_writes")
layered = If(b,paint_b,If(a,paint_a,old))
prove("an absent upper layer preserves a painted lower cell",
      [a, Not(b)], layered == paint_a)
prove("the latest covering layer takes precedence", [a,b], layered == paint_b)

# A plain string starts at the intersection origin and occupies just one row.
bx, by, bw, bh, x, y, w, h, offset = Ints("bx by bw bh x y w h offset")
left = If(bx > x,bx,x)
right = If(bx+bw < x+w,bx+bw,x+w)
top = If(by > y,by,y)
bottom = If(by+bh < y+h,by+bh,y+h)
fits = [left < right, top < bottom, offset >= 0, offset < right-left]
prove("string widget columns stay inside both target and buffer", fits,
      And(left+offset >= bx, left+offset < bx+bw, left+offset >= x, left+offset < x+w,
          top >= by, top < by+bh, top >= y, top < y+h))

# The Rust text renderer advances by the width of the visible span. A zero
# width cluster can still modify a cell after the cursor reaches the edge.
cursor, glyph = Ints("span_cursor glyph_width")
span_bounds = [0 <= left, left < right, right <= 65535, left <= cursor,
               cursor <= right, glyph >= 0, glyph <= right-cursor]
target = If(And(glyph == 0, cursor > left), cursor-1, cursor)
prove("span update including a trailing zero-width cluster stays in the row",
      span_bounds, And(left <= target, target < right))
prove("hidden cells of a wide span stay inside the clipped area",
      span_bounds + [1 <= offset, offset < glyph],
      And(cursor < cursor+offset, cursor+offset < right))

# Right titles are placed from the end of the remaining title area. The
# centered case consumes the clipped portion before advancing past the gap.
remaining, length, skip = Ints("title_remaining title_length title_skip")
title_bounds = [left >= 0, remaining > 0, left+remaining <= 65535,
                length >= 0, skip >= 0]
take = If(length < remaining, length, remaining)
visible = If(take > skip, take-skip, 0)
prove("right title fits between the border columns", title_bounds,
      And(left <= left+remaining-take, left+remaining-take <= 65535))
prove("center title clipping reserves space only within the remaining row",
      title_bounds, And(visible >= 0, visible <= remaining, left+visible <= 65535))

# Packed sparklines index one character by two columns of 2, 3 or 4 bits.
levels, side, k, ticks = Ints("levels side k ticks")
packed = [2 <= levels, levels <= 4, 0 <= side, side <= 1, 0 <= ticks,
          ticks <= levels, levels-ticks <= k, k < levels]
prove("packed sparkline shifts fit the marker mask", packed,
      And(0 <= 2*k+side, 2*k+side < 2*levels, 2*k+side < 8))
value, capacity = Ints("spark_sample spark_capacity")
prove("Rust sparkline scaling fits a u128 product",
      [0 <= value, value < 2**64, 0 <= capacity, capacity <= 65535*8],
      And(0 <= value*capacity, value*capacity < 2**128))
label_width, gauge_width = Ints("gauge_label_width gauge_width")
label_start = (gauge_width-label_width)/2
prove("centered gauge label stays in the inner area",
      [0 <= label_width, label_width <= gauge_width, gauge_width <= 65535],
      And(0 <= label_start, label_start+label_width <= gauge_width))

# Rust passes a 16-bit width and a separator flag to the K reflow bridge.
flag, width, written, output_len = Ints("wrap_flag wrap_width wrap_written wrap_output_len")
token = 65536*flag + width
prove("wrap token preserves width and whitespace", [flag >= 0, flag <= 1, 0 <= width, width < 65536],
      And(0 <= token, token <= 131071, token % 65536 == width, token / 65536 == flag))
prove("wrap output pairs fit the checked slice",
      [0 <= i, i < written, written <= output_len/2, output_len < 2**63],
      And(0 <= 2*i, 2*i+1 < output_len, 2*i+1 < 2**63))

# Horizontal and vertical sides use the same saturating arithmetic.
origin, extent, before, after = Ints("block_origin extent before after")
leading, trailing, present = Bool("leading"), Bool("trailing"), Bool("present")
def sat16(v):
    return If(v > 65535, 65535, v)
def nonnegative(v):
    return If(v < 0, 0, v)

bounds = [origin >= 0, origin <= 65535, extent >= 0, extent <= 65535-origin,
          before >= 0, before <= 65535, after >= 0, after <= 65535]
l, r = If(leading, 1, 0), If(trailing, 1, 0)
start = If(present, sat16(origin + If(extent == 0, before, sat16(before+l))), origin)
length = If(present, nonnegative(extent-sat16(before+l)-sat16(after+r)), extent)
prove("an absent block is the identity", bounds+[Not(present)], And(start == origin, length == extent))
prove("leading border clips before padding, including empty axes", bounds+[present],
      start == sat16(origin+If(leading, If(extent > 0, 1, 0), 0)+before))
prove("combined insets equal sequential border and padding subtraction", bounds+[present],
      length == nonnegative(nonnegative(nonnegative(extent-l)-r)-sat16(before+after)))
prove("nonempty block contents stay inside their parent", bounds+[length > 0],
      And(start >= origin, start+length <= origin+extent))
fixed, default_bottom, explicit_bottom = Bool("fixed"), Bool("default_bottom"), Bool("explicit_bottom")
at_bottom = If(fixed, explicit_bottom, default_bottom)
prove("a pinned title never follows a changed default", [fixed],
      at_bottom == If(fixed, explicit_bottom, Not(default_bottom)))
prove("a floating title follows each change of the default", [Not(fixed)],
      at_bottom != If(fixed, explicit_bottom, Not(default_bottom)))
column, row, stride = Ints("title_column title_row title_stride")
idx = row*stride+column
prove("title continuation has an addressable predecessor in its own row",
      [row >= 0, column > 0, column < stride, stride <= 65535],
      And(idx-1 >= row*stride, idx < (row+1)*stride))

# Reflow retains only the active prefix of the break table for each source row.
slot, capacity, read, glyph, lo, hi, total = Ints("slot capacity read glyph lo hi total")
plan_bounds = [slot >= 0, slot <= capacity, capacity < 2**63-1]
new_capacity = If(slot == capacity, capacity+1, capacity)
prove("storing a line break overwrites or appends an addressable slot", plan_bounds,
      And(slot+1 <= new_capacity, new_capacity < 2**63))
# Mark every written slot with its source row. Assuming the previous
# prefix was refreshed, the extended prefix contains only the current row.
generation = Array("break_generation", IntSort(), IntSort())
refreshed = Store(generation, slot, row)
prove("reusing the break table cannot emit a stale entry",
      plan_bounds+[read >= 0, read < slot+1, If(read < slot, Select(generation, read) == row, True)],
      Select(refreshed, read) == row)
cursor_bounds = [0 <= glyph, glyph <= lo, lo <= hi, hi <= total, total < 2**63]
prove("scanning to the next break consumes at most the remaining input",
      cursor_bounds, And(hi-glyph >= 0, hi-glyph <= total-glyph))
prove("the emitted suffix has exactly the selected glyph count",
      cursor_bounds, hi-glyph-(lo-glyph) == hi-lo)
used, limit, skip, cells = Ints("reflow_used reflow_limit reflow_skip reflow_cells")
fits = [0 <= used, used <= limit, 0 < limit, limit <= 65535, skip >= 0,
        cells >= 0, cells <= limit, used+cells <= limit]
hidden = And(skip > 0, skip >= cells)
remaining = If(hidden, skip-cells, 0)
drawn = If(hidden, 0, cells)
prove("a partial offset keeps the entire wide grapheme",
      fits+[skip > 0, cells > skip], And(remaining == 0, drawn == cells))
prove("clipping never underflows the offset or exceeds the row width",
      fits, And(remaining >= 0, remaining <= skip, used+drawn <= limit))
prove("skipped columns are conserved across a grapheme",
      fits, skip-remaining == If(skip >= cells, cells, skip))
prefix_cells, suffix_cells = Ints("reflow_prefix_cells reflow_suffix_cells")
fast = [limit > 0, prefix_cells >= 0, suffix_cells >= 0, prefix_cells+suffix_cells <= limit]
prove("a strictly fitting row has no full prefix", fast+[prefix_cells+suffix_cells < limit],
      prefix_cells < limit)
prove("a positive final cell rules out an earlier full prefix", fast+[suffix_cells > 0],
      prefix_cells < limit)
