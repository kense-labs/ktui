"""Local invariants for collection_bounds and move_list_selection.

Heights and margins are nonnegative. The model uses mathematical integers,
normalized selections and a representable sum of the measured row heights.
"""
from z3 import And, If, Ints
from common import prove

n, s, step = Ints("count selected reduced_step")
valid = [n > 0, s >= 0, s < n, step >= 0, step < n]
remaining = n-s
down = If(step >= remaining, step-remaining, s+step)
up = If(step > s, n-(step-s), s-step)
prove("wrapped next is in range and congruent to addition", valid,
      And(down >= 0, down < n, down == s+step-If(s+step >= n, n, 0)))
prove("wrapped previous is in range and congruent to subtraction", valid,
      And(up >= 0, up < n, up == s-step+If(s < step, n, 0)))
prove("equal wrapped steps cancel", valid,
      If(step > down, n-(step-down), down-step) == s)

r, cap, used, left, right, extra = Ints("radius cap used left right extra")
ring = [n > 0, s >= 0, s < n, r >= 0, r < n]
lo, hi = If(s-r < 0, 0, s-r), If(s+r >= n, n-1, s+r)
prove("next ring clips both edges without counting a row twice", ring,
      And(If(lo > 0, lo-1, lo) == If(s-r-1 < 0, 0, s-r-1),
          If(hi+1 < n, hi+1, hi) == If(s+r+1 >= n, n-1, s+r+1),
          lo-1 < s, hi+1 > s))
costs = [used >= 0, cap >= 0, left >= 0, right >= 0, extra >= 0]
prove("a rejected padding ring excludes all larger radii",
      costs+[used+left+right > cap], used+left+right+extra > cap)

first, end, target = Ints("first end target")
window = [n > 0, first >= 0, first <= end, end <= n]
prove("a forward jump initializes an in-bounds suffix",
      window+[target >= end, target < n], And(first < target+1, target+1 <= n))
prove("a backward jump initializes an in-bounds prefix",
      window+[target >= 0, target < first], And(target < end, end <= n))
prove("a rejected prepend excludes every longer suffix",
      costs+[used <= cap, used+left > cap], used+left+extra > cap)
prove("a single trailing fragment stays within the collection",
      window+[end < n], And(first <= end+1, end+1 <= n))

width, marker, height = Ints("width marker height")
prefix = If(marker < width, marker, width)
prove("marker and content partition even a narrow row",
      [width >= 0, marker >= 0], And(prefix >= 0, width-prefix >= 0, prefix+width-prefix == width))
visible = If(height < cap-used, height, cap-used)
prove("reverse placement leaves a bounded visible fragment",
      [height >= 0, used >= 0, cap >= used],
      And(cap-used-visible >= 0, cap-used-visible+visible <= cap,
          visible >= 0, height-visible >= 0))

# Compare jumping directly to the target with the reference's advancing
# window. Use a nondecreasing prefix-height function P. At each end index
# the reference keeps the earliest fitting start, or the empty suffix.
# For any earlier candidate j eliminated in a previous step, appending
# nonnegative rows can never restore feasibility.
pj, pk, pa, pb, pc = Ints("prefix_j prefix_k prefix_start prefix_old_end prefix_new_end")
mono = [cap >= 0, pj >= 0, pj <= pa, pa <= pb, pb <= pc]
prove("previously evicted starts stay infeasible after advancing the end",
      mono+[pb-pj > cap], pc-pj > cap)
prove("oversized target makes every nonempty suffix infeasible",
      mono+[pc-pb > cap], pc-pj > cap)
# Both searches produce a fitting suffix whose immediate predecessor, if
# present, does not fit. If their starts differ, consider the earlier one
# (j) and the predecessor (k) of the later one. Monotonicity gives Pj<=Pk.
prove("any fitting start rules out a later minimal start",
      [cap >= 0, pj >= 0, pj <= pk, pk <= pc, pc-pj <= cap],
      pc-pk <= cap)
prove("any fitting end rules out an earlier maximal end",
      [cap >= 0, pa >= 0, pa <= pk, pk <= pc, pc-pa <= cap],
      pk-pa <= cap)

# The margin-free path in table_sections and Table::sections reserves the
# footer and clamps the header before computing the body. Coordinates are
# absolute, even when the body is empty.
y, height, header, footer = Ints("table_y table_height header footer")
bands = [0 <= y, 0 <= height, y+height <= 65535, header >= 0, footer >= 0]
foot = If(footer > height, height, footer)
space = height-foot
head = If(header > space, space, header)
body = space-head
prove("three table bands partition the clipped height", bands,
      And(head >= 0, body >= 0, foot >= 0, head+body+foot == height))
prove("all absolute table band boundaries fit u16", bands,
      And(y <= y+head, y+head <= y+space, y+space <= y+height, y+height <= 65535))
prove("an overfull margin-free table keeps its footer and has no body",
      bands+[header+footer > height], And(body == 0, foot == If(footer <= height, footer, height)))

# List and table windows jump to a selected item and seek a fitting suffix.
# If that one item alone exceeds the capacity the cursor is reset to it.
# prefix_before is the cumulative height before a candidate start and
# prefix_target is the cumulative height just before the target.
prefix_before, prefix_target = Ints("prefix_before prefix_target")
prove("no suffix containing an oversized target can fit",
      [0 <= s, s < n, 0 <= cap, extra > cap, 0 <= prefix_before,
       prefix_before <= prefix_target],
      And(prefix_target + extra - prefix_before > cap, s+1 <= n))

# A scrolled table reserves a cell for each visible column plus the
# intervening gaps. Automatic tracking has a valid selected index.
offset, gap, limit = Ints("column_offset column_gap column_limit")
space = [width > 0, width <= 65535, gap >= 0, gap <= 65535]
quotient = (width + gap) / (gap + 1)
prove("a nonempty column viewport can hold at least one slot",
      space, And(quotient >= 1, quotient <= width))
prove("a column window fits and one more slot exceeds the viewport",
      space + [limit >= 1, limit*(gap+1) <= width+gap, (limit+1)*(gap+1) > width+gap],
      And(limit + (limit-1)*gap <= width, limit+1 + limit*gap > width))
bounds = [n > 0, offset >= 0, offset < n, limit >= 1]
origin = If(s < offset, s, If(s-offset >= limit, s-limit+1, offset))
stop = If(n-origin > limit, origin+limit, n)
tracking = bounds + [s >= 0, s < n]
prove("automatic scrolling encloses selection in a bounded slice", tracking,
      And(origin >= 0, origin <= s, s < stop, stop <= n, stop-origin <= limit))
prove("an in-window selection preserves the column offset",
      tracking + [offset <= s, s-offset < limit], origin == offset)
manual_end = If(n-offset > limit, offset+limit, n)
prove("manual scrolling keeps a nonempty in-bounds slice", bounds,
      And(offset < manual_end, manual_end <= n, manual_end-offset <= limit))
advance = offset + (s-offset+1)/2
prove("each leading trim halves the distance without skipping the selection",
      tracking + [offset < s, s-offset < limit],
      And(offset < advance, advance <= s, s-advance == (s-offset)/2, s-advance < limit))
prove("trimming the right side terminates with a nonempty selection slice",
      [s >= 0, limit > 1, s+limit <= n],
      And(1 <= limit/2, limit/2 < limit, s+limit/2 <= n))
