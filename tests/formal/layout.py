"""SMT obligations for the arithmetic model of ktui/src/domain/layout.k and geometry.k.

Coordinates are mathematical integers. Boundary inputs are finite real numbers,
so these lemmas concern exact arithmetic, not compiler or floating point error.
"""
from z3 import And, If, Ints, RealVal, Reals, ToInt


from common import prove


def clamp(value, maximum):
    return If(value < 0, 0, If(value > maximum, maximum, value))


base, extent, delta = Ints("base extent delta")
valid = [base >= 0, extent >= 0, base + extent <= 65535]
position = clamp(base + delta, 65535 - extent)
prove("signed Offset preserves size and stays in u16",
      valid + [delta >= -(2**31), delta < 2**31],
      And(position >= 0, position + extent <= 65535,
          base + delta >= -(2**63), base + delta < 2**63))


def boundary(value):
    hundredths = ToInt(value * 100 + RealVal("0.5"))
    return If(value <= 0, 0, If(value >= extent, extent, (hundredths + 50) / 100))


a, b, c = Reals("a b c")
x, y, z = map(boundary, (a, b, c))
bounds = valid
prove("projection is bounded and monotone", bounds + [a <= b],
      And(x >= 0, x <= y, y <= extent))
prove("rounding error at most 0.505 cells", bounds + [a >= 0, a <= extent],
      And((x - a) * 1000 <= 505, (a - x) * 1000 <= 505))
span = If(y > x, y - x, 0)
prove("overlap never produces negative or overflowing rectangles", bounds,
      And(span >= 0, base + x >= base, base + x + span <= base + extent))
prove("adjacent segments and gaps telescope", bounds + [a <= b, b <= c],
      And(span + (z - y) == z - x, z - y >= 0))

pool, weight, frozen, scale = Reals("pool weight frozen scale")
prove("freezing a binding Min decreases the remaining unit share",
      [pool >= frozen, frozen >= 0, weight > scale, scale > 0,
       frozen * weight > pool * scale],
      And(pool - frozen >= 0, (pool - frozen) * weight < pool * (weight - scale)))
prove("weighted Fill conserves its pool", [pool >= 0, weight > 0, scale > 0],
      pool / (weight + scale) * weight + pool / (weight + scale) * scale == pool)

# The x and y dimensions are independent in Rect. Prove one axis for all
# canonical rectangles including the exclusive coordinate limit and zero runs.
origin, length, margin = Ints("origin length margin")
pair = valid + [origin >= 0, length >= 0, origin+length <= 65535]
size = If(length < extent, length, extent)
start = base + clamp(origin-base, extent-size)
prove("clamped rectangle fits, retains the maximum size and is idempotent", pair,
      And(start >= base, start+size <= base+extent, size >= 0,
          size <= length, size <= extent, (size == length) | (size == extent),
          base+clamp(start-base, extent-size) == start))
first = If(origin > base, origin, base)
end = If(origin+length < base+extent, origin+length, base+extent)
overlap = If(end > first, end-first, 0)
prove("intersection length detects overlap even for empty rectangles", pair,
      And(overlap >= 0, overlap <= length, overlap <= extent,
          (overlap > 0) == And(extent > 0, length > 0,
                               base < origin+length, base+extent > origin)))
expanded_start = clamp(base-margin,65535)
expanded_end = clamp(base+extent+margin,65535)
prove("outer margin is bounded and contains its original rectangle",
      valid+[0 <= margin, margin <= 65535],
      And(0 <= expanded_start, expanded_start <= base, base+extent <= expanded_end,
          expanded_end <= 65535, expanded_end-expanded_start >= extent))
prove("unsaturated outer and inner are inverses",
      valid+[0 <= margin, margin <= base, base+extent+margin <= 65535],
      And(expanded_start+margin == base, expanded_end-expanded_start-2*margin == extent))

# Exact arithmetic obligations for the weighted layout dictionary.
residual, error, cost = Reals("residual error cost")
hinge = If(residual > 0, residual, 0)
absolute = If(residual < 0, -residual, residual)
prove("positive hinge encodes equality and reversed inequality penalties",
      [cost > 0, error >= residual, error >= 0],
      And(2*hinge-residual == absolute, hinge-residual == If(residual < 0, -residual, 0),
          cost*(2*error-residual) >= cost*absolute))
pivot, rhs, other, slope, step = Reals("pivot rhs other slope step")
prove("minimum ratio pivot leaves every basic variable feasible",
      [pivot > 0, rhs >= 0, other >= 0, step*pivot == rhs,
       (slope <= 0) | (rhs*slope <= other*pivot)],
      And(step >= 0, other-step*slope >= 0))
rest, entering, leaving, original = Reals("rest entering leaving original")
prove("pivot substitution preserves a second dictionary equation",
      [pivot > 0, leaving == rhs-pivot*entering-rest,
       original == other-slope*entering],
      original*pivot == other*pivot-slope*(rhs-leaving-rest))
reduced, = Reals("reduced")
prove("a negative reduced cost cannot increase the objective",
      [reduced < 0, step >= 0], other+step*reduced <= other)

# Pivot row compression and dense dictionary addressing in layout_solver.k.
coefficient, weight, entry = Reals("coefficient weight entry")
prove("skipping zero pivot coefficients preserves substitution",
      [pivot > 0, coefficient == 0],
      entry - weight*(coefficient/pivot) == entry)
panes, soft, row, column = Ints("panes soft row column")
stride = 2*panes + 1
height = 3*panes + 1 + soft
prove("oversized layouts cannot fit the dictionary budget",
      [panes > 512, soft >= 0], stride*height > 1048576)
prove("layout dictionary indexing fits the allocated cell budget",
      [panes >= 3, soft >= 0, stride*height <= 1048576,
       row >= 0, row < height, column >= 0, column < stride],
      And(row*stride+column >= 0, row*stride+column < stride*height,
          (row*stride+column)*8 < 8388608))

# In a dictionary, slack and penalty have opposite columns. Only their
# difference affects feasibility. Reduced costs are stored separately.
forward, reverse, price, plus, minus, change = Reals("forward reverse price plus minus change")
pair = [forward + reverse == price, price > 0]
common_part = If(plus < minus, plus, minus)
prove("opposite columns require at most one entering direction", pair,
      (forward >= 0) | (reverse >= 0))
prove("removing a common pair contribution preserves rows and reduces cost",
      pair + [plus >= 0, minus >= 0],
      And(plus-common_part >= 0, minus-common_part >= 0,
          coefficient*(plus-common_part) - coefficient*(minus-common_part) ==
          coefficient*plus - coefficient*minus,
          forward*(plus-common_part)+reverse*(minus-common_part) <= forward*plus+reverse*minus))
prove("reverse reduced cost update preserves the penalty sum", pair,
      (forward-change)+(reverse+change) == price)
prove("omitted opposite column of a basic variable has positive reduced cost",
      pair + [forward == 0], reverse > 0)
# The compact program retains every hard constraint. Each dropped absolute
# penalty is nonnegative. Verify the optimality certificate in exact reals.
opt, alternative, dropped, other_dropped = Reals("opt alternative dropped other_dropped")
prove("zero omitted penalties certify a full minimum",
      [opt <= alternative, dropped == 0, other_dropped >= 0],
      opt+dropped <= alternative+other_dropped)
prove("star constraints and omitted pairs partition the full set",
      [panes >= 2],
      2*(panes-1)+(panes-1)*(panes-2) == panes*(panes-1))

# Hash arithmetic in layout_cache.k. The mask is a remainder on the
# nonnegative values below. Check the largest coordinate and ratio inputs.
u16max = 65535
u32max = 2**32-1
mask = 2**31-1
fields = Ints("cache_x cache_y cache_width cache_height cache_hmargin cache_vmargin")
geometry_hash = fields[0]
for field in fields[1:]:
    geometry_hash = geometry_hash*31 + field
spacing_bits, mode, axis = Ints("spacing_bits mode axis")
unmasked = geometry_hash*31+spacing_bits
seed = (unmasked % (mask+1)*2 + axis)*7 + mode
prove("cache geometry and mode seed fit signed arithmetic",
      [And(f >= 0, f <= u16max) for f in fields] +
      [0 <= mode, mode < 7, 0 <= axis, axis <= 1, 0 <= spacing_bits, spacing_bits < 2**17],
      And(unmasked >= 0, unmasked < 2**63, seed >= 0, seed < 2**35))
previous, code = Ints("previous_hash constraint_code")
mixed = previous*31+code
bucket = (mixed % (mask+1)) % 1021
prove("constraint hash step stays in range and selects a valid bucket",
      [0 <= previous, previous < 2**35, code >= 0, code <= (u32max*32)*7+5],
      And(mixed >= 0, mixed < 2**63, mixed % (mask+1) < 2**35, bucket >= 0, bucket < 1021))
capacity, used, victim = Ints("cache_capacity cache_used cache_victim")
slot = If(used == capacity, victim, used)
after = If(used == capacity, used, used+1)
prove("insertion and LRU slot reuse preserve capacity",
      [capacity > 0, used >= 0, used <= capacity,
       (used < capacity) | And(victim >= 0, victim < used)],
      And(after <= capacity, slot >= 0, slot < after))

# Supporting hyperplanes used in formal/dense.py. Normalize inequalities
# to residual <= 0. At a kink the dual witness supplies a bounded slope.
r, alt, slope, strength = Reals("dense_r dense_alt dense_slope dense_strength")
abs_r, abs_alt = If(r >= 0,r,-r), If(alt >= 0,alt,-alt)
hinge_r, hinge_alt = If(r >= 0,r,0), If(alt >= 0,alt,0)
prove("absolute penalty dominates the certificate supporting line",
      [strength > 0, If(r > 0, slope == strength,
                         If(r < 0, slope == -strength, And(slope >= -strength, slope <= strength)))],
      strength*abs_alt >= strength*abs_r + slope*(alt-r))
prove("hinge penalty dominates the certificate supporting line",
      [strength > 0, If(r > 0, slope == strength,
                         If(r < 0, slope == 0, And(slope >= 0, slope <= strength)))],
      strength*hinge_alt >= strength*hinge_r + slope*(alt-r))
prove("active hard inequality cannot improve the supporting bound",
      [r <= 0, alt <= 0, slope >= 0, slope*r == 0], slope*(alt-r) <= 0)
prove("strict interior absolute slope pins an optimal equality",
      [strength > 0, slope > -strength, slope < strength, alt != 0],
      strength*abs_alt > slope*alt)
prove("strict interior hinge slope pins an optimal inequality",
      [strength > 0, slope > 0, slope < strength, alt != 0],
      strength*hinge_alt > slope*alt)
prove("positive hard normal pins a tight inequality at equal cost",
      [slope > 0, alt < 0], slope*alt < 0)

# Once a weaker target has shrunk to zero, the adjacent-size objective
# for [a, 0, b, c] is a+b+abs(b-c). For a budget <= twice the common
# upper bound, allocating half to each of the last two panes is optimal.
a, b, c, budget, cap = Reals("run_a run_b run_c run_budget run_cap")
runs = [a >= 0, b >= 0, c >= 0, a <= cap, b <= cap, c <= cap,
        a+b+c == budget, budget > 0, budget <= 2*cap]
cost = a+b+If(b >= c, b-c, c-b)
prove("separated run attains its adjacent-size minimum", runs,
      And(budget/2 <= cap, cost >= budget/2))
prove("separated run minimum is unique", runs+[cost == budget/2],
      And(a == 0, b == budget/2, c == budget/2))

# When a fixed minimum separates two lengths and the budget is too
# small, both end panes must cover the overlap at the outer boundaries.
a, b, c, free, overlap, other = Reals("flank_a flank_b flank_c flank_free flank_overlap flank_other")
flanks = [overlap >= 0, a >= overlap, b >= overlap, c >= overlap,
          free >= 2*overlap, free < a+c]
low = If(free-c > overlap, free-c, overlap)
high = If(free-overlap < a, free-overlap, a)
first = If(b > high, high, If(b < low, low, b))
prove("flanking lengths have a nonempty feasible interval", flanks, low <= high)
prove("projected end panes respect lengths and overlap", flanks,
      And(first >= overlap, first <= a, free-first >= overlap, free-first <= c))
prove("legacy assigns the greatest feasible length to the first pane",
      flanks+[other >= overlap, other <= a, free-other >= overlap, free-other <= c],
      And(high >= other, free-high <= c, free-high >= overlap))
def adjacent_cost(left):
    return abs_real(left-b) + abs_real(free-left-b)


def abs_real(v):
    return If(v >= 0, v, -v)


prove("projection minimizes adjacent differences with the middle size fixed",
      flanks+[other >= low, other <= high], adjacent_cost(first) <= adjacent_cost(other))

# The adjacent absolute differences have slopes in [-1,1]. At a Length
# below target we need an exact slope difference, at target an upper bound.
lo, hi, right, marginal, pair = Reals("peak_lo peak_hi peak_right peak_marginal peak_pair")
interval = [lo >= -1, lo <= hi, hi <= 1, right >= -1, right <= 1,
            marginal >= -2, marginal <= 2, right <= hi+marginal]
prove("a shortened Length has a predecessor in the propagated interval",
      interval+[right >= lo+marginal], And(lo <= right-marginal, right-marginal <= hi))
price = 10000000-marginal
prove("a Length at target admits the upper predecessor",
      interval, And(-price-(right-hi) >= -10000000, -price-(right-hi) <= 10000000))
prove("a shortened Length has the required penalty slope",
      interval+[right >= lo+marginal], -price-(right-(right-marginal)) == -10000000)
# A zero-length solution can only move toward positive widths. The
# nonnegative reduced cost supplies the multiplier of the lower bound.
zero_lane = [lo >= -1, lo <= 1, right >= -1, right <= 1,
             marginal >= -2, marginal <= 2, right >= lo+marginal]
prove("a zero Length can balance the surplus slope at its lower bound", zero_lane,
      And(right-lo+price-10000000 >= 0, right-lo+price-10000000 <= 4))

# For a fixed Length run, the price per column is perimeter / pane
# count. A full-width run has perimeter zero and precedes every other
# run. Compare the two nonzero perimeters by cross multiplication.
run_a,run_b,per_a,per_b = Ints("run_a run_b per_a per_b")
runs = [run_a >= 1,run_b >= 1, run_a <= 65535,run_b <= 65535,
        per_a >= 1,per_a <= 2,per_b >= 1,per_b <= 2]
key_a = If(per_a == 1, 2*run_a, run_a)
key_b = If(per_b == 1, 2*run_b, run_b)
prove("descending run keys order unit costs", runs+[key_a >= key_b],
      per_a*run_b <= per_b*run_a)
prove("an enclosing run precedes a strictly narrower child",
      runs+[run_a > run_b, per_a <= per_b], key_a > key_b)
# Negative buckets are consumed by increasing key, followed by a
# single neutral list and then positive buckets in decreasing key order.
prove("ascending negative keys fill the cheapest anchored run first",
      runs+[key_a <= key_b], -per_a*run_b <= -per_b*run_a)
prove("each bucket key fits twice the maximum pane count", runs,
      And(key_a > 0,key_a <= 2*65535))
neg,pos,step = Ints("negative_count positive_count bucket_step")
bounds = [neg >= 0, pos >= 0, step >= 0, step <= neg+pos]
prove("positive step maps into its bucket array",
      bounds+[step > neg], And(neg+pos-step >= 0, neg+pos-step < pos))
prove("the only step with no array lookup is the neutral list",
      bounds+[neg == 0,pos == 0], step == 0)
cost_a,cost_b = Ints("cost_a cost_b")
diff = cost_a*run_b-cost_b*run_a
prove("signed rate comparison cannot overflow an i64",
      runs+[cost_a >= -2,cost_a <= 2,cost_b >= -2,cost_b <= 2],
      And(diff >= -262140, diff <= 262140))

# In the right-to-left pass, fixed panes seed the difference buffer.
# Only the original height of the most recent minimum must survive.
prior,fixed,extra = Ints("previous_fixed current_fixed open_run_height")
prove("the fixed difference restores its pane under a prefix sum",
      [prior >= 0, fixed >= 0, extra >= 0],
      prior+extra+(fixed-prior) == fixed+extra)
left,right_cap,cap,remaining = Ints("left_anchor right_anchor length_cap remaining")
smaller = If(left < right_cap,left,right_cap)
room = If(cap < smaller,cap,smaller)
take = If(room < remaining,room,remaining)
anchors = [left >= 0, right_cap >= 0, cap >= 0, remaining >= 0]
prove("a one-pane interval under both minima saves two jumps per column",
      anchors, And(take >= 0,take <= cap,take <= left,take <= right_cap,
                   left-take+right_cap-take == left+right_cap-2*take))
future = Ints("future_capacity")[0]
prove("a sufficient capacity bound survives the next anchored allocation",
      anchors+[future >= 0,remaining <= room+future],
      And(remaining-take >= 0,remaining-take <= future))
base,top,neighbor = Ints("slice_base slice_top neighbor")
delta = If(neighbor > base, -1, 1)
prove("an anchored slice accounts for its change in adjacent variation",
      [base >= 0, top > base, neighbor >= 0, If(neighbor > base,neighbor >= top,True)],
      If(top>=neighbor,top-neighbor,neighbor-top)-If(base>=neighbor,base-neighbor,neighbor-base) == delta*(top-base))
part,level = Ints("run_part run_level")
prove("a partial run stays below its original cap in scaled units",
      runs+[level >= 0, level <= 65535, part > 0, part <= (65535-level)*run_a],
      And(level*run_a+part <= 65535*run_a, (level*run_a+part)*100 < 2**63))
minimum = 1000-price-(right-hi)-pair
prove("Min absorbs all pair contributions within the segment limit",
      [hi >= -1, hi <= 1, right >= -1, right <= 1, marginal >= -2, marginal <= 2,
       pair >= -65534*100, pair <= 65534*100], And(minimum >= -100000000, minimum <= 0))
prove("fixed spacing can absorb the peak allocation price",
      [marginal >= -2, marginal <= 2], And(10-price >= -100100100, 10-price <= 0))

# In overlap mode the requested negative gap is a lower bound for
# distributed Flex modes. A zero middle gap needs a supporting slope
# from the equalities to nonnegative edge gaps.
middle_count = Ints("overlap_middle_count")[0]
prove("two SpaceAround edge ties cover up to twenty overlapping gaps",
      [middle_count >= 2, middle_count <= 20, marginal >= -2, marginal <= 2],
      And((price-10)*middle_count <= 2*100100100, price > 10))
prove("twenty-one overlapping gaps exceed both SpaceAround edge ties",
      [middle_count >= 21, marginal >= -2, marginal <= 2],
      (price-10)*middle_count > 2*100100100)
pos, size, limit, gap = Ints("peak_start peak_size peak_limit peak_gap")
prove("checked signed projection keeps both rounded endpoints in bounds",
      [pos >= 0, size >= 0, pos+size <= limit, limit >= 0, limit%100 == 0],
      And((pos+50)/100 >= 0, (pos+50)/100 <= (pos+size+50)/100,
          (pos+size+50)/100 <= limit/100))
prove("integer overlap commutes with rounding absolute boundaries",
      [gap >= -32767, gap < 0, pos+100*gap >= 0],
      (pos+100*gap+50)/100 == (pos+50)/100+gap)
ident, other_id, cutoff = Ints("pivot_id pivot_other pivot_limit")
rank = lambda i: If(i < cutoff, cutoff-i, i)
prove("reversing endpoint order preserves a strict order on all pivot ids",
      [cutoff >= 0, ident > 0, other_id > 0, ident != other_id],
      And(rank(ident) != rank(other_id), rank(ident) > 0, rank(other_id) > 0))

# SpaceAround has n-1 middle gaps plus two half-gaps. In a shortage the
# edge minimum penalties are active. The first middle gap is tied to both
# edges and to the other middle gaps. Give all remaining pair ties slope 0.
n, q, minimum_count = Reals("around_count around_price around_minimum_count")
strength = 100100100
unit = q-10
edge_tie = (unit-strength)/2
middle_min = (strength-n*unit)/(n-1)
middle_tie = unit+middle_min
around = [n >= 11, n <= 65535, n*unit >= strength, q <= 10000002]
prove("SpaceAround edge penalties balance at an admissible tie slope", around,
      And(edge_tie >= -strength, edge_tie <= strength, unit-strength-2*edge_tie == 0))
prove("SpaceAround middle penalties admit valid slopes", around,
      And(middle_min >= -strength, middle_min <= 0, middle_tie >= -strength,
          middle_tie <= strength))
prove("SpaceAround middle gap gradients vanish", around,
      And(unit+middle_min-middle_tie == 0,
          unit+middle_min+2*edge_tie+(n-2)*middle_tie == 0))
prove("eleven panes can exchange edge spacing for Length", [n >= 11],
      n*(10000000-2-10) >= strength)
prove("ten panes cannot use that exchange", [n >= 1, n <= 10],
      n*(10000002-10) < strength)
prove("intermediate SpaceAround gaps preserve Min targets under the guard",
      [n >= 11, n <= 65535, minimum_count >= 1, minimum_count <= n,
       (992+100*(minimum_count-1))*n <= strength, n*unit == strength,
       pair >= -100*(minimum_count-1), pair <= 100*(minimum_count-1),
       right >= -1, right <= 1, hi >= -1, hi <= 1],
      And(1000-q-(right-hi)-pair >= -100000000, 1000-q-(right-hi)-pair <= 0))

# Rust allocates the buffers and K consumes slices of 64-bit input words
# and 16-bit output words. Bound their byte sizes by isize::MAX on the host.
count, index, host_max = Ints("abi_count abi_index abi_host_max")
inputs = 9+3*count
outputs = 4*(2*count+1)
abi = [count >= 0, host_max >= 2**31-1, host_max <= 2**63-1,
       inputs*8 <= host_max, outputs*2 <= host_max]
prove("layout bridge decodes exactly the encoded constraint count", abi,
      And(inputs % 3 == 0, (inputs-9)/3 == count, outputs < 2**63))
prove("each layout constraint triple stays inside the request",
      abi+[index >= 0, index < count],
      And(9+3*index >= 9, 9+3*index+2 < inputs))
prove("pane fields precede spacer fields without overlap",
      abi+[index >= 0, index < count],
      And(4*index >= 0, 4*index+3 < 4*count, 4*count < outputs))
prove("every spacer including the last fits the response",
      abi+[index >= 0, index <= count],
      And(4*(count+index) >= 4*count, 4*(count+index)+3 < outputs,
          4*(count+count)+4 == outputs))

# Summing the first identity over all edges counts interior panes twice.
# The endpoint allocation minimizes that sum for a fixed total budget.
u, v, remaining, cap, rest = Reals("iso_u iso_v iso_remaining iso_cap iso_rest")
prove("isolated neighbors contribute their combined width",
      [u >= 0, v >= 0, (u == 0) | (v == 0)],
      If(u > v, u-v, v-u) == u+v)
take = If(cap < remaining, cap, remaining)
prove("isolated allocation preserves sufficient capacity in the remaining panes",
      [remaining >= 0, cap >= 0, rest >= 0, remaining <= cap+rest],
      And(take >= 0, take <= cap, remaining-take >= 0, remaining-take <= rest))
end_a, end_b = Reals("iso_end_a iso_end_b")
trailing = If(end_b < remaining, end_b, remaining)
leading = If(end_a < remaining-trailing, end_a, remaining-trailing)
prove("isolated endpoint priority minimizes total adjacent variation",
      [remaining >= 0, u >= 0, v >= 0, u <= end_a, v <= end_b, u+v <= remaining],
      And(2*remaining-leading-trailing <= 2*remaining-u-v, trailing >= v))
n, step = Ints("iso_count iso_step")
prove("reverse interior allocation visits only non-endpoint indices",
      [n >= 4, step >= 2, step < n], And(n-step >= 1, n-step <= n-2))

# Min shortage. Moving d cells between unequal unsaturated Min panes
# reduces their pair cost by 200*d. Their distances to each other pane
# cannot grow in aggregate, and at most four adjacent edges change.
large, small, third, move = Reals("large_min small_min other_min transfer")
transfer = [small >= 0, move > 0, large-small >= 2*move]
prove("balancing two minima cannot increase distances to a third",
      transfer, abs_real(large-move-third)+abs_real(small+move-third)
      <= abs_real(large-third)+abs_real(small-third))
prove("balancing two minima dominates all adjacent penalties",
      transfer, 100*(large-small-2*move)+4*move < 100*(large-small))
# Growing a shortened Min need not increase any pair distance when
# growing the smallest unsaturated group except to already capped panes.
prove("one extra unit of minimum cannot justify shrinking a fixed gap",
      [move > 0], (100000000+1000+2)*move < 100100100*move)
others = Ints("other_min_count")[0]
prove("shifting a Length to a shortened minimum beats all pair penalties",
      [others >= 0, others <= 65534],
      100000000+1000 > 10000000+100*others+4)
lo, hi, limit = Ints("level_lo level_hi level_limit")
mid = (lo+hi)/2
prove("minimum search shrinks its level interval", [lo >= 0, hi <= 32767, hi-lo > 1],
      And(lo < mid, mid < hi))
prove("raising the common level adds one only to uncapped panes",
      [lo >= 0, limit >= 0],
      If(limit <= lo+1, limit, lo+1)-If(limit <= lo, limit, lo)
      == If(limit > lo, 1, 0))
used, remaining, live = Ints("capped_used capped_remaining capped_live")
prove("bracketing the budget leaves a positive divisor and a subcell remainder",
      [used >= 0, live >= 0, used <= remaining, remaining < used+live],
      And(live > 0, remaining-used >= 0, remaining-used < live))
# Exact nearest-hundredth projection with a half-up tie, expressed via
# quotient and remainder to avoid division by a symbolic denominator.
den, rem = Ints("projection_den projection_rem")
prove("integer carry implements half-up rounding for odd and even counts",
      [den > 0, rem >= 0, rem < den], (rem+den/2 >= den) == (2*rem >= den))
prefix, pool = Ints("min_prefix min_pool")
prove("minimum projection intermediates fit signed 64-bit integers",
      [den >= 1, den <= 65535, pool >= 0, pool <= 65535, prefix >= 0, prefix <= den],
      And(prefix*pool >= 0, 100*prefix*pool+den/2 < 2**63))

# Under Min pressure the interior SpaceAround gaps are at their lower
# bound. The two outside gaps are each half as wide. Check dual slopes
# over the entire marginal price range for a group of uncapped minima.
panes, price = Reals("min_around_panes min_around_price")
pressure = [panes >= 3, panes <= 65535, price >= 100001000-100*(panes-1)-2,
            price <= 100001000+2]
rate = price-10
edge_slope = (rate-100100100)/2
lower_slope = (100100100-panes*rate)/(panes-1)
tie_slope = rate+lower_slope
prove("minimum shortage allows half-size SpaceAround edges", pressure,
      And(edge_slope >= -100100100, edge_slope <= 100100100,
          lower_slope >= -100100100, lower_slope <= 0,
          tie_slope >= -100100100, tie_slope <= 100100100))
prove("minimum shortage balances SpaceAround gap gradients", pressure,
      And(rate-100100100-2*edge_slope == 0, rate+lower_slope-tie_slope == 0,
          rate+lower_slope+2*edge_slope+(panes-2)*tie_slope == 0))

# Overlapping SpaceAround minima have nonnegative outer spaces.
# Each of the two edge equalities pays for the first middle gap;
# the n-2 pair ties redistribute this cost across all middle gaps.
edge_cost = 2*100100100
prove("three panes cannot buy overlap by shortening a minimum",
      pressure+[panes == 3], rate*(panes-1) < edge_cost)
prove("minimum shortage consumes available overlap from four panes",
      pressure+[panes >= 4], rate*(panes-1) > edge_cost)
unit = edge_cost/(panes-1)
prove("overlap price supports all middle gap ties and lower bounds",
      pressure+[panes >= 4],
      And(unit > 0, unit <= 100100100, unit-rate >= -100100100, unit-rate <= 0,
          unit-edge_cost+(panes-2)*unit == 0))
prove("uniform minima cannot profit from overlap beyond their targets",
      pressure+[panes >= 4], unit+10 > 1000+2)
extent, depth, segments = Ints("extent depth segments")
signed = [extent >= 1, extent <= 65535, depth >= 1, depth <= 32767,
          segments >= 3, segments <= 65535]
budget = extent+(segments-1)*depth
prove("signed cumulative minimum projection fits 64 bits", signed,
      And(100*budget*segments+segments/2 < 2**63, (segments-1)*depth*segments < 2**63))
slot = Ints("overlap_slot")[0]
prove("uniform minimum overlap keeps all exact starts and ends in bounds",
      signed+[extent >= depth, slot >= 0, slot < segments],
      And(slot*(extent-depth) >= 0, slot*(extent-depth)+budget <= segments*extent))

# At full overlap all pane widths are extent. If the first internal
# gap grows by a, the two outer ties can save at most 2*strength*a.
# Pair penalties against each other gap absorb the part of a above
# their mean. Growth of the two outer gaps only adds to pane loss.
gaps, first_growth, growth, variation = Reals("full_gaps first_growth gap_growth pair_variation")
full = [gaps >= 3, first_growth >= 0, growth >= first_growth,
        variation >= 0, variation >= gaps*first_growth-growth]
saving = 2*100100100*first_growth-100100100*variation+10*growth
prove("full overlap of four or more minimum panes dominates gap savings",
      full, saving <= 100001000*growth)
prove("full overlap of twenty-two or more fixed panes dominates gap savings",
      full+[gaps >= 21], saving <= 10000000*growth)

# A zero Fill contributes 100*weight to each positive Min slope. A
# newly growing Fill can save at most 100 per Min. Zero Fill pairs
# may use zero slope. Max, Percentage and Ratio have no pair cost.
min_count, fill_sum = Reals("mixed_min_count mixed_fill_weight")
mixed = [min_count >= 0, min_count <= 65534, fill_sum >= 0, fill_sum <= 196605]
min_price = 100001000-100*(min_count+fill_sum)-2
prove("bounded Fill weights preserve Min priority over Length",
      mixed, min_price > 10000000+2)
prove("weighted Min shortage still pays for maximum SpaceAround overlap",
      mixed+[gaps >= 3], (min_price-10)*gaps > 200200200)
prove("a zero Fill cannot consume contested Length capacity",
      mixed, 1000+100*min_count+2 < 10000000-2)
weak_price = Ints("secondary_target_price")[0]
prove("weaker scalar targets cannot displace a shortened Length",
      [weak_price >= 0, weak_price <= 1000000], weak_price+2 < 10000000-2)
prove("even maximum Fill weights accumulate in signed 64 bits",
      [segments >= 1, segments <= 65535], 100*segments*65535 < 2**63)

# When Percentages, Ratios or Max caps are contested, use an integer
# unit divisible by every participating denominator. Bound the product
# of the basis and the unit before building any scaled prefix sum.
basis, scale, span, parts, raw = Ints("prop_basis prop_unit prop_span prop_parts prop_raw")
bounded = [basis > 0, basis <= 65535+32767*32767, scale > 0, scale <= 1000000,
           basis*scale <= 10**12, span >= 1, span <= 65535, parts >= 1, parts <= 65535]
prove("the raw proportional numerator fits before fraction reduction",
      bounded+[raw >= 0, raw <= 2**32-1], basis*raw < 2**63)
prove("scaled targets and run heights fit signed arithmetic",
      bounded, And(basis*scale*parts < 2**63, 65535*scale*parts < 2**63))
prove("a checked endpoint is safe for hundredth rounding",
      bounded, 100*basis*scale*span+scale*span/2 < 2**63)
factor = Ints("prop_factor")[0]
prove("the common unit grows only within its integer cap",
      [scale >= 1, factor >= 1, factor <= 1000000/scale], scale*factor <= 1000000)
price, lower = Ints("prop_price prop_lower")
priorities = [(1000000,100000),(100000,10000),(10000,1000)]
for target, weaker in priorities:
    prove(f"a shortened target priced at {target} dominates weaker targets and adjacent variation",
          [price == target, lower == weaker], price-2 > lower+2)
prove("the Min count guard blocks profitable growth of a zero Fill",
      [price >= 10000, min_count >= 0, 1004+100*min_count < price],
      price-2 > 1000+100*min_count+2)
prove("a single outer Fill can replace spacer growth under eight Min links",
      [min_count >= 0, min_count <= 8], 1000-2-100*min_count > 100)
outer, pane, overlap = Reals("prop_outer prop_pane prop_overlap")
prove("an aligned outer pane covers its internal overlap",
      [outer == 0, overlap >= 0, outer+pane-overlap >= 0], pane >= overlap)


# For two Fill(0) panes all other sizes are fixed. A shared boundary
# counts twice at pool/2. The 100 * 1e-6 proportional term breaks ties.
pool, other = Reals("zero_pool zero_other")
knots = Reals("zero_a zero_b zero_c zero_d")
for count in (2, 3, 4):
    low, high = knots[(count-1)//2], knots[count//2]
    half = pool/2
    split = clamp(If(half < low, low, If(half > high, high, half)), pool)

    def penalty(value):
        def magnitude(x):
            return If(x < 0, -x, x)
        return (sum(magnitude(value-k) for k in knots[:count])
                + magnitude(2*value-pool)/10000)

    prove(f"zero Fill pair minimizes cost with {count} adjacent terms",
          [pool >= 0, other >= 0, other <= pool,
           *[knots[i] <= knots[i+1] for i in range(count-1)]],
          And(split >= 0, split <= pool,
              If(split == other, penalty(split) == penalty(other),
                 penalty(split) < penalty(other))))


# Slice costs are measured in ten-thousandths. Each pair contributes
# exactly on levels reached by one of its members but not the other.
m, n, k, h = Ints("fill_m fill_n fill_k fill_h")
def pairs(x):
    return x*(n-x)


valid_slice = [m >= 0, k > 0, m+k <= n, n <= 65535]
prove("a zero run adds the exact cut cost", valid_slice,
      pairs(m+k)-pairs(m) == k*(n-2*m-k))
prove("a partial equal-price group cannot beat its endpoint chord",
      valid_slice + [h >= 0, h <= k],
      k*pairs(m+h) - (k-h)*pairs(m) - h*pairs(m+k) == k*h*(k-h))
prove("joining ordered runs lowers the second marginal cut cost",
      valid_slice + [h > 0, m+k+h <= n],
      pairs(m+k+h)-pairs(m+k) == pairs(m+h)-pairs(m)-2*k*h)
prove("zero-fill hull cross products fit i64",
      valid_slice + [h > 0, h <= 65535],
      (20000+65535)*k*h < 2**63)
prove("zero-fill scaled cursor fits through double rounding",
      [k >= 1, k <= 65535, m >= 1, m <= 1000000],
      (100*65535+1)*m*k < 2**63)
# With alternating zero fills and unit separators, the outer pane
# saves one edge. Compare a whole slice with just the outer pane.
prove("zero-fill pooling threshold includes the pair term",
      [n >= 2, n <= 65535],
      (n*(10000+n-1) - 10000*(2*n-1)) == (n-1)*(n-10000))


# Fill(0) pairs use the same L1 penalty after normalizing the row.
u, v = Reals("zero_overlap_left zero_overlap_right")
difference = u-v
tiny = RealVal("0.000001")*difference
prove("normalized zero-weight row preserves the objective",
      [u >= 0, v >= 0],
      100*If(tiny < 0, -tiny, tiny) ==
      RealVal("0.0001")*If(difference < 0, -difference, difference))

depth, count, axis, factor, divisor = Ints("depth count axis factor divisor")
basis = axis+(count-1)*depth
overlap_limits = [depth >= 1, depth <= 32767, count >= 2, count <= 65535,
                  axis >= depth, axis <= 65535, factor >= 1, factor <= 1000000,
                  divisor >= 1, divisor <= count, basis*factor <= 10**12]
prove("scaled overlap budget fits through the final fractional run",
      overlap_limits, And(basis <= 2**31-1, basis*factor*divisor < 2**63))
prove("overlap projection checks bound the cumulative rounding product",
      overlap_limits+[m >= 0, m <= axis*factor*divisor],
      100*m+factor*divisor < 2**63)
# A full first pane followed by depth-wide panes exactly consumes
# the larger overlap budget without leaving the viewport.
prove("overlap tail stays flush with the full leading pane",
      overlap_limits+[m >= 1, m < count],
      And(axis+(m-1)*depth-m*depth == axis-depth,
          axis-depth >= 0, basis-(count-1)*depth == axis))

# Increasing the common floor of k Min panes changes exactly k*(n-k)
# pair distances. At most two adjacent edges per active pane contribute.
n, k, edges, joined = Ints("around_n around_k around_changes around_joined")
active = [n >= 2, n <= 65535, k >= 1, k <= n, edges >= 0, edges <= 2*k]
saving = (990+100*(n-k))*k+edges
prove("the scaled Min floor saving fits signed 64-bit arithmetic",
      active, And(saving*n > 0, saving*n < 2**63, 100100100*k < 2**63))
prove("additional active minima strictly lower the per-column saving",
      active+[joined > k, joined <= n],
      992+100*(n-joined) < 990+100*(n-k))
prove("one short end pane crosses the SpaceAround price at 997 panes",
      active+[k == 1, edges == 1], (saving*n > 100100100*k) == (n >= 997))
floor, fixed, limit = Ints("around_floor around_fixed around_limit")
used = fixed+k*floor
extra = limit-used
prove("fractional floor projection uses exactly the remaining columns",
      active+[floor >= 0, fixed >= 0, used < limit, limit < used+k],
      And(extra > 0, extra < k, fixed*k+k*(floor*k+extra) == k*limit))

# An internal overlap moves n-1 gaps. Both outer gaps stay at zero,
# so the two edge penalties together cost twice the spacing strength.
overlap_price = 200200200
prove("one short end pane can buy overlap starting at 1411 panes",
      active+[k == 1, edges == 1], (saving*(n-1) > overlap_price*k) == (n >= 1411))
prove("the overlap guard excludes only nonprofitable floor increases",
      active+[(992+100*(n-1))*(n-1) <= overlap_price],
      saving*(n-1) <= overlap_price*k)
prove("the overlap price comparison fits signed 64-bit arithmetic",
      active, And(saving*(n-1) > 0, saving*(n-1) < 2**63, overlap_price*k < 2**63))
total, width, last = Ints("around_total around_extent around_last")
surplus = total-width
last_start = (total-last)*(n-1)-surplus*(n-1)
prove("the last raised Min ends exactly at the viewport edge",
      active+[width > 0, width <= 65535, total > width, last >= 0, last <= width],
      And(last_start >= 0, last_start+last*(n-1) == width*(n-1)))

# Only Min participates in the complete pair graph. Each boundary with
# a fixed Length contributes either -1 or +1 as the Min floor advances.
m, adjacent = Ints("around_minima around_signed_edges")
mixed = [n >= 3, n <= 65535, m >= 1, m < n, k >= 1, k <= m,
         adjacent >= -2*k, adjacent <= 2*k]
benefit = (990+100*(m-k))*k+adjacent
prove("fixed neighbors cannot reverse the saving drop when more minima join",
      mixed+[joined > k, joined <= m],
      992+100*(m-joined) < 988+100*(m-k))
prove("the mixed overlap guard rules out profitable growth",
      mixed+[(992+100*(m-1))*(n-1) <= overlap_price],
      benefit*(n-1) <= overlap_price*k)
prove("the mixed spacing guard rules out profitable growth",
      mixed+[(992+100*(m-1))*n <= 100100100],
      benefit*n <= 100100100*k)
neighbor, height = Ints("around_neighbor around_height")
def edge_gain(level):
    return If(neighbor > level, 1, -1)

prove("raising a minimum past a fixed neighbor cannot increase edge savings",
      [height >= 0, neighbor >= 0], edge_gain(height+1) <= edge_gain(height))
prove("one fixed neighbor decides growth at 1031 panes with spacing",
      mixed+[n == 1031, m == 962, k == 1, adjacent == edge_gain(1)],
      (benefit*n > 100100100) == (neighbor > 1))
prove("one fixed neighbor decides growth at 1425 panes with overlap",
      mixed+[n == 1425, m == 1397, k == 1, adjacent == edge_gain(1)],
      (benefit*(n-1) > overlap_price) == (neighbor > 1))

# With no slack, a pair consumes extent + depth. Both panes must cover
# the overlap to fit. A budget-only check cannot detect this condition.
left_size, right_size, depth = Reals("pair_left pair_right pair_depth")
pair = valid + [extent > 0, depth > 0, left_size >= 0, right_size >= 0,
                left_size + right_size == extent + depth]
second_start = left_size - depth
prove("a full overlapping pair fits exactly when both widths cover the overlap", pair,
      And(left_size <= extent, second_start >= 0, second_start + right_size <= extent)
      == And(left_size >= depth, right_size >= depth))
prove("overlap beyond the viewport forces a boundary conflict", pair + [depth > extent],
      (left_size > extent) | (second_start < 0))
# When aligned to the end, the first pane must end at extent + depth
# minus the last width. Changing its own width cannot fix the overrun.
origin = extent + depth - left_size - right_size
prove("end alignment overflows when the last pane is narrower than the overlap",
      valid + [extent > 0, depth > 0, left_size >= 0, right_size >= 0],
      (origin + left_size > extent) == (right_size < depth))

# Before filling Legacy targets, reserve the two endpoint minima. The
# exact gap is feasible only if no pane endpoint leaves the viewport.
count_legacy, legacy_depth, legacy_extent = Ints("legacy_count legacy_depth legacy_extent")
legacy_bounds = [count_legacy >= 3, count_legacy <= 65535, legacy_depth > 0,
                 legacy_depth <= 32767, legacy_depth <= legacy_extent, legacy_extent <= 65535]
free_legacy = legacy_extent + legacy_depth*(count_legacy-3)
prove("Legacy endpoint reservations leave a nonnegative representable budget",
      legacy_bounds, And(free_legacy >= 0, free_legacy < 2**53,
                         free_legacy + 2*legacy_depth ==
                         legacy_extent + legacy_depth*(count_legacy-1)))
first_width, last_width, used = Reals("legacy_first legacy_last legacy_used")
prove("fixed overlap bounds both exterior Legacy widths", legacy_bounds +
      [first_width - legacy_depth >= 0, legacy_extent - last_width + legacy_depth <= legacy_extent],
      And(first_width >= legacy_depth, last_width >= legacy_depth))
remaining, allocated, cap = Reals("legacy_remaining legacy_allocated legacy_cap")
increment = If(remaining < cap - allocated, remaining, cap - allocated)
prove("Legacy target and growth steps conserve width and respect the cap",
      [remaining >= 0, cap >= allocated, allocated >= 0],
      And(remaining - increment >= 0, allocated + increment <= cap, increment >= 0,
          remaining - increment + (allocated + increment) == remaining + allocated,
          (allocated + increment == cap) | (remaining - increment == 0)))
prove("a bounded Legacy prefix and final pane reach the far edge",
      legacy_bounds + [used + last_width == free_legacy + 2*legacy_depth,
                       last_width >= legacy_depth, last_width <= legacy_extent],
      And(used - legacy_depth*(count_legacy-1) >= 0,
          used - legacy_depth*(count_legacy-1) + last_width == legacy_extent))

# Shift a prefix of an underfilled Min run to its earliest eligible pane.
# Carry is width already taken from this pane or its successors.
old_start, old_width, target, carry, future, gap_min = Reals(
    "legacy_start legacy_width legacy_target legacy_carry legacy_future legacy_gap")
old_end = old_start + old_width
shifted = old_start + carry
pool = old_width + future - carry
request = shifted + If(pool < target, pool, target)
new_end = If(request < extent, request, extent)
outgoing = new_end - old_end
run = valid + [old_start >= 0, old_width >= 0, old_end <= extent, old_width <= target,
               future >= 0, carry >= 0, carry <= old_width + future, shifted <= extent,
               gap_min <= 0, old_end + gap_min >= 0]
prove("Legacy Min redistribution preserves bounded gaps and remaining width", run,
      And(outgoing >= 0, outgoing <= future, new_end + gap_min >= 0,
          new_end + gap_min <= extent, new_end >= shifted, new_end - shifted <= target,
          new_end - shifted + future - outgoing == pool))
prove("the final Legacy Min absorbs the carry without moving its end",
      run + [future == 0], And(new_end == old_end, new_end - shifted == old_width - carry))
other_target, other_width = Reals("legacy_other_target legacy_other_width")
prove("moving a shortage between Legacy minima has equal penalty",
      run + [other_width == future, other_width <= other_target, carry == 0],
      (target - old_width) + (other_target - other_width) ==
      (target - (new_end - shifted)) + (other_target - (other_width - outgoing)))

# Split deviations from the weighted mean into a positive group and its
# complement. The cross-group terms alone bound the pairwise penalty.
pos_weight, rest_weight, moved = Reals("positive_weight rest_weight moved")
cross = pos_weight*moved + rest_weight*moved
transfer = [pos_weight > 0, rest_weight > 0, moved > 0]
prove("cross-group Fill residuals cover the weight times transferred width",
      transfer, cross == (pos_weight+rest_weight)*moved)
prove("above a million total weight no Min or adjacent discount pays for a transfer",
      transfer+[pos_weight+rest_weight >= 1000001],
      100*cross > (100000000+4)*moved)
total_weight, budget, nheavy = Ints("total_fill_weight fill_budget heavy_count")
heavy = [16 <= nheavy, nheavy <= 65535, total_weight > 1000000,
         total_weight <= 65535*nheavy, budget >= 0, budget <= 65535]
prove("every proportional Min stays below one cell", heavy, budget < total_weight)
prove("weighted boundary projection fits signed 64-bit arithmetic", heavy,
      100*budget*total_weight + total_weight/2 < 2**63)
prove("heavy SpaceAround marginal comparison fits signed 64-bit arithmetic", heavy,
      And((990*total_weight+100000000*nheavy)*nheavy < 2**63,
          100100100*total_weight < 2**63))

# Reconstruct the quotient of scale*prefix/total one binary digit at a
# time. A step doubles the previous product and optionally adds prefix.
denom, prefix, rem, quot, digit, carry, residual = Ints(
    "mix_den mix_prefix mix_rem mix_quot mix_digit mix_carry mix_residual")
state = [0 < denom, denom <= 65535*65535*1000000, 0 <= prefix, prefix <= denom,
         0 <= rem, rem < denom, 0 <= digit, digit <= 1, quot >= 0]
expanded = 2*rem+digit*prefix
prove("mixed Fill quotient step fits a signed word", state,
      And(expanded >= 0, expanded < 3*denom, expanded < 2**63))
divide = state+[expanded == carry*denom+residual, residual >= 0, residual < denom]
prove("mixed Fill quotient step needs only a carry of zero, one or two", divide,
      And(carry >= 0, carry <= 2))
prove("mixed Fill step preserves quotient and remainder", divide,
      (2*quot+carry)*denom+residual == 2*(quot*denom+rem)+digit*prefix)
# After multiplying by 200, discarding the fraction leaves the same
# rounded hundredth for every integral fixed prefix and half-cell gap.
whole, divisor, rounded, tail = Ints("mix_whole mix_divisor mix_rounded mix_tail")
prove("discarding the fractional remainder preserves mixed Fill rounding",
      [divisor > 0, rounded*divisor <= whole, whole < (rounded+1)*divisor,
       denom > 0, tail >= 0, tail < denom],
      And(rounded*divisor*denom <= whole*denom+tail,
          whole*denom+tail < (rounded+1)*divisor*denom))
panes, target_unit, scaled_width, gap_width = Ints("mix_panes mix_unit mix_scaled mix_gap")
prove("mixed target and gap projection fits signed 64-bit arithmetic",
      [1 <= panes, panes <= 65535, 1 <= target_unit, target_unit <= 1000000,
       0 <= scaled_width, scaled_width <= 200*65535*target_unit,
       0 <= gap_width, gap_width <= 200*65535*target_unit*panes],
      scaled_width*panes+gap_width+target_unit*panes < 2**63)

# Required bounds apply independently to each pane endpoint, even when
# adjacent panes can overlap. A gap joins two of these same endpoints.
lo, hi, prev_end = Reals("collapsed_lo collapsed_hi collapsed_prev_end")
bounded = [lo >= 0, lo <= extent, hi >= 0, hi <= extent,
           prev_end >= 0, prev_end <= extent]
prove("collapsed split axis forces every pane to the origin",
      valid + bounded + [extent == 0], And(base+lo == base, hi-lo == 0))
prove("collapsed split axis leaves every spacer at zero length",
      valid + bounded + [extent == 0], And(base+prev_end == base, lo-prev_end == 0))

# Ratatui sends the signed lower bound to the solver and separately
# keeps the original unsigned size preference in Legacy mode.
unsigned_min, = Ints("unsigned_min")
pane, = Reals("signed_min_pane")
signed_min = If(unsigned_min > 32767, unsigned_min-65536, unsigned_min)
effective = If(unsigned_min > 32767, 0, unsigned_min)
min_domain = [0 <= unsigned_min, unsigned_min <= 65535, 0 <= pane, pane <= 65535]
prove("normalized Min preserves the entire one-sided penalty", min_domain,
      If(pane < signed_min, signed_min-pane, 0) == If(pane < effective, effective-pane, 0))
prove("wrapped lower bounds cannot constrain any nonnegative pane",
      min_domain+[unsigned_min >= 32768], And(signed_min < 0, effective == 0, pane >= signed_min))
prove("Legacy retains a distinct unsigned preference for a wrapped Min",
      min_domain+[unsigned_min >= 32768, pane == 0], unsigned_min-pane > effective-pane)

# q is the exact endpoint in cells. The fractional part of the prefix
# can be dropped after multiplying by 200, but not before that scaling.
q, = Reals("weight_endpoint")
rounded = ToInt(q+RealVal("101/200"))
prove("weighted projection implements both upstream rounding steps",
      [extent >= 1, q >= 0, q <= extent], rounded == boundary(q))
prove("weighted projection rounds exact half-hundredths upward",
      [base >= 0, q == base+RealVal("99/200")], rounded == base+1)
shift, scale, result = Ints("weighted_offset scaled_unit weighted_cell")
prefix, = Reals("weighted_prefix")
prove("flooring a scaled prefix preserves the integer threshold test",
      [scale >= 1],
      (shift*200+ToInt(prefix)+101*scale >= result*200*scale) ==
      (shift*200+prefix+101*scale >= result*200*scale))
pool, = Ints("weighted_pool")
prove("complementary prefix gives the exact ceiling at overlap edges",
      [pool >= 0, prefix >= 0, prefix <= pool],
      And(pool-ToInt(pool-prefix) >= prefix, pool-ToInt(pool-prefix) < prefix+1))
limit = 65535+65534*32767
prove("largest overlap prefix and offset fit signed 64-bit projection",
      [scale >= 1, scale <= 1000000, pool >= 0, pool <= limit*scale,
       shift >= -limit*scale, shift <= limit*scale],
      And(shift*200 > -(2**63), shift*200+pool*200+101*scale < 2**63))

# The fixed target accumulator and projected offset share a dynamic
# denominator. Multiplication is guarded before extending the common unit.
ratio_basis, lcm_factor, ratio_cap, fixed_target = Ints("ratio_basis lcm_factor ratio_cap fixed_target")
max64 = 2**63-1
prove("wide ratio scaling keeps all previous units admissible",
      [ratio_basis >= 1, ratio_basis <= limit], (400*ratio_basis+101)*1000000 <= max64)
prove("wide ratio lcm guard prevents multiplication overflow",
      [scale >= 1, lcm_factor >= 1, ratio_cap >= 1, ratio_cap <= max64,
       lcm_factor <= ratio_cap/scale], scale*lcm_factor <= ratio_cap)
prove("wide ratio projection reserves space for offset, pool and rounding",
      [ratio_basis >= 1, scale >= 1, (400*ratio_basis+101)*scale <= max64,
       shift >= -ratio_basis*scale, shift <= ratio_basis*scale,
       pool >= 0, pool <= ratio_basis*scale],
      And(shift*200 >= -max64, shift*200+pool*200+101*scale <= max64))
prove("wide ratio fixed target addition and minimum test stay representable",
      [ratio_basis >= 1, scale >= 1, (400*ratio_basis+101)*scale <= max64,
       fixed_target >= 0, fixed_target <= ratio_basis*scale, pool >= 0, pool <= ratio_basis],
      fixed_target + pool*scale <= max64)

# With scale = q*t+r and prefix p <= t, decompose (scale*p)/t.
# Model the second division by its integer quotient and remainder.
whole, t, r, p, extra, tail = Ints("whole_pools total_weights pool_rem prefix_weights extra_cells final_rem")
split = [whole >= 0, t > 0, t <= 3037000499, r >= 0, r < t, p >= 0, p <= t,
         whole*t+r <= max64]
prove("split weighted products fit signed 64 bits", split,
      And(whole*p <= max64, r*p <= max64))
division = split + [extra >= 0, tail >= 0, tail < t, r*p == extra*t+tail]
prove("split weighted quotient has the same product and remainder", division,
      (whole*p+extra)*t+tail == (whole*t+r)*p)
prove("split weighted quotient is bounded by the input scale", division,
      whole*p+extra <= whole*t+r)

# Fixed pane targets leave an exact surplus for the gaps. A single
# cumulative fraction translates both ends of each pane.
count, pane_index = Ints("fixed_count fixed_pane_index")
fixed_domain = [count >= 2, count <= 65535, pane_index >= 0, pane_index < count]
for flex, first, stride, slots in [
        ("SpaceBetween", 0, 1, count-1),
        ("SpaceEvenly", 1, 1, count+1),
        ("SpaceAround", 1, 2, 2*count)]:
    part = first + stride*pane_index
    prove(f"{flex} cumulative gap shares partition the fixed layout surplus", fixed_domain,
          And(slots > 0, part >= 0, part <= slots, 2*first+(count-1)*stride == slots))
origin, pane_size, move = Reals("fixed_origin fixed_pane_size fixed_translation")
prove("cumulative gap projection preserves exact pane sizes",
      [pane_size >= 0, move >= 0], (origin+pane_size+move)-(origin+move) == pane_size)
prove("negative fixed starts are rejected before rounding",
      [shift <= 0, move >= 0], (shift+ToInt(200*move)/200 < 0) == (shift+move < 0))
prove("fixed overlap end test detects subcell overruns",
      [shift >= 0, pool >= 0, move >= 0, move <= pool, scale > 0],
      (shift+pool-ToInt(pool-move) > scale) == (shift+move > scale))

# In Start mode, only the 99/200 transition can select the preceding
# cell. Divisibility by 200 follows because 99 and 200 are coprime.
exact_offset, qcell = Ints("exact_fixed_offset reference_cell")
tie = [scale > 0, exact_offset >= 0, qcell >= 0,
       200*exact_offset == 200*qcell*scale+99*scale]
prove("a fixed half-hundredth requires a denominator divisible by 200",
      tie, scale%200 == 0)
prove("the fixed tie remainder identifies the preceding cell",
      tie+[scale%200 == 0],
      And(exact_offset-qcell*scale == 99*(scale/200),
          qcell*scale <= exact_offset, exact_offset < (qcell+1)*scale))
integer_gap, last_cell = Ints("anchored_gap selected_end")
prove("either tie choice preserves an integral following gap in bounds",
      [qcell >= 0, qcell+1 <= extent, qcell+integer_gap >= 0,
       qcell+1+integer_gap <= extent, last_cell >= qcell, last_cell <= qcell+1],
      And(last_cell+integer_gap >= 0,last_cell+integer_gap <= extent,
          last_cell+integer_gap-last_cell == integer_gap))

# The first-order cost of absorbing a small deficit in an equal-priority
# ratio depends on the change in absolute differences with its neighbors.
here, neighbor, loss = Reals("ratio_here ratio_neighbor ratio_loss")
distance = lambda x: If(x < 0, -x, x)
prove("ratio deficit saves one unit per strictly lower neighbor before a crossing",
      [loss > 0, neighbor >= 0, here >= neighbor+loss],
      distance(here-neighbor)-distance(here-loss-neighbor) == loss)
prove("ratio deficit costs one unit per equal or higher neighbor",
      [loss > 0, here >= loss, neighbor >= here],
      distance(here-neighbor)-distance(here-loss-neighbor) == -loss)

# The original square stride remains the logical symbol budget. A basic
# symbol occupies one row, a nonbasic symbol occupies one column.
panes, fills, row, col = Ints("between_n between_f between_row between_col")
stride = 2*panes*panes+13*panes+3
count = ((panes-1)*(panes-2)/2 + 2*panes + panes
         + fills*(fills-1)/2 + panes-1)
bounds = [panes >= 2, panes <= 12, fills >= 2, fills <= panes]
prove("all soft error pairs fit the tableau", bounds,
      And(7*panes+2+2*count < stride, panes*panes+3*panes <= 180))
prove("the original symbol budget fits in two MiB", bounds, 8*stride*stride <= 2**21)
prove("logical symbol pairs fit the original square matrix",
      bounds+[row >= 0, col >= 0, row < stride, col < stride],
      And(row*stride+col >= 0, row*stride+col < stride*stride))
rules, inserted = Ints("tableau_rules tableau_inserted")
width = 2*panes+rules+1
height = width+3*panes+2
rows = 5*panes+3+inserted
cols = 2*panes+1+inserted
compact = [panes >= 2, panes <= 12, rules >= 0, rules <= 180,
           inserted >= 0, inserted <= rules]
prove("packed row and column counts preserve the pivot budget", compact,
      height+width-1 == 7*panes+3+2*rules)
prove("packed coefficient storage fits 49815 doubles", compact,
      And(height <= 243, width <= 205, height*width <= 49815))
prove("every live coefficient fits the packed rectangle",
      compact+[row >= 0, row < rows, col >= 0, col < cols],
      And(row*width+col >= 0, row*width+col < height*width))
prove("the next rule has room for one basic row and one nonbasic column",
      compact+[cols < width], And(rows < height, rows*width+cols < height*width))
prove("the next symbol pair follows every previous bound and error", compact,
      rows+cols-1 == 7*panes+3+2*inserted)
i = Ints("tableau_pane")[0]
prove("bound rows and independent columns fit the initial rectangle",
      compact+[i >= 0, i < panes, inserted == 0],
      And(2*i+3 <= 2*panes+2, 2*panes+3+3*i+2 < rows, panes+i+1 < cols))
# If x = a + b*y + c*z, solve for y. The old column of y
# becomes x, with coefficient 1/b. Apply the substitution to d+e*y.
a,b,c,x,y,z,d,e = Reals("pivot_a pivot_b pivot_c pivot_x pivot_y pivot_z pivot_d pivot_e")
pivot = [b < 0, x == a+b*y+c*z]
prove("the in-place column exchange solves the leaving equation", pivot,
      (x-a-c*z)/b == y)
prove("the exchanged column preserves the substituted affine row", pivot,
      d+e*(x-a-c*z)/b == d+e*y)
# Start fixes each interior gap, pins the leading edge and grows the tail.
# Each Max adds two soft constraints. There are no Fill pair equations.
caps, tie = Ints("start_caps start_tie")
start_rules = (panes-1)+2+panes+caps+(panes-1)
start_stride = 7*panes+2+2*(4*panes)+1
fixed_bounds = [panes >= 2, panes <= 12, caps >= 0, caps <= panes]
prove("fixed Start error pairs fit the compact tableau", fixed_bounds,
      And(7*panes+2+2*start_rules < start_stride, start_stride <= 183))
prove("fixed Start final tie reads only the pane end", fixed_bounds+[tie == panes-1],
      And(2*tie+3 < 2*panes+2, 2*tie+4 == 2*panes+2))
prove("interior Start ties have a successor pane", fixed_bounds+[tie >= 0, tie+1 < panes],
      And(2*tie+4 < 2*panes+2, tie+1 >= 1, tie+1 <= panes-1))
# End swaps the two outer rules. Center adds equality of both margins.
prove("centered target and spacer rows fit the extra error pair", fixed_bounds,
      And(7*panes+2+2*(start_rules+1) < start_stride+2, start_stride+2 <= 185, 4*panes+1 <= 180))
denom, numer, whole = Ints("align_unit align_numerator align_whole")
for label, divisor in [("End",1), ("Center",2)]:
    # A threshold of 99/200 is already reduced. Only a multiple of
    # 200 in the effective denominator can represent it exactly.
    prove(f"{label} denominator filter preserves all half-hundredth ties",
          [denom > 0, numer >= 0, whole >= 0,
           200*numer == (200*whole+99)*denom*divisor],
          denom % (200//divisor) == 0)
# For distributed gaps the widest system equates all n+1 gaps.
middle_pairs = (panes-1)*(panes-2)/2
even_pairs = panes*(panes+1)/2
capacity = even_pairs+2*(panes+1)+2*panes+panes-1
distributed_stride = 7*panes+3+2*capacity
for name, gaps in [("Between",middle_pairs+2*(panes-1)+2),
                   ("Around",middle_pairs+2+2*(panes+1)),
                   ("Evenly",even_pairs+2*(panes+1))]:
    prove(f"Space{name} fixed projections fit the allocated matrix", fixed_bounds,
          And(gaps+panes+caps+panes-1 <= capacity, capacity <= 180,
              8*distributed_stride**2 <= 2**21))
prove("flat endpoints address a pane and a coordinate", fixed_bounds+[tie >= 0, tie < 2*panes],
      And(tie/2 >= 0, tie/2 < panes, tie+2 >= 2, tie+2 <= 2*panes+1))
share, prefix = Ints("distributed_surplus distributed_prefix")
for divisor in range(1,25):
    # Removing whole periods of 200 from the common unit, or of
    # divisor from the scaled pool, leaves the same divisibility tests.
    prove(f"distributed tie residues for denominator {divisor}",
          [share >= 0, prefix >= 0, prefix <= divisor, denom > 0],
          And((denom%200)*divisor%200 == denom*divisor%200,
              (share%divisor)*prefix%divisor == share*prefix%divisor))
# Both endpoints of a fixed target see the same distributed share.
# Express them in 1/200 cells with a common positive denominator.
lo, hi, unit, length = Ints("pair_lo pair_hi pair_unit pair_length")
near, far = Ints("pair_near pair_far")
paired = [lo >= 0, hi >= lo, unit >= 1, near >= 0, far >= near,
          lo == (200*near+99)*unit, hi == (200*far+99)*unit]
prove("two simultaneous ties span an integral fixed target", paired,
      hi-lo == 200*unit*(far-near))
prove("an integral target propagates a tie to its opposite endpoint",
      paired[:-1]+[length >= 0, hi-lo == 200*length*unit],
      hi == (200*(near+length)+99)*unit)
prove("paired rounded endpoints retain the target length", paired,
      (hi+101*unit)/(200*unit)-(lo+101*unit)/(200*unit) == far-near)
a_shift,b_shift = Ints("pair_a_shift pair_b_shift")
moves = [near >= 1, far >= near, far <= 65535,
         a_shift >= 0, a_shift <= 1, b_shift >= 0, b_shift <= 1]
trailing,base_cell = Ints("pair_trailing pair_base")
delta = If(near == far,If(trailing == 1,0,a_shift),If(a_shift == b_shift,a_shift,0))
prove("a nonterminal zero anchor follows its leading edge",
      moves+[near == far,trailing == 0], And(near-delta == near-a_shift,far-delta == near-a_shift))
prove("absolute hundredths preserve the translated span within u16 bounds",
      moves+[base_cell >= 0,base_cell+far <= 65535],
      And(100*(base_cell+far) <= 6553500,100*(base_cell+near) >= 0,
          100*(base_cell+far)-100*(base_cell+near) == 100*(far-near)))
prove("a trailing zero distributed anchor remains at its exact rounded cell",
      moves+[near == far,trailing == 1], And(near-delta == near, far-delta == near))
prove("a joint binary64 translation respects the fixed span and viewport",
      moves, And(near-delta >= 0, far-delta <= 65535, (far-delta)-(near-delta) == far-near))
prove("independent translations preserve size exactly when they agree", moves,
      ((far-b_shift)-(near-a_shift) == far-near) == (a_shift == b_shift))
lead_cell, lead_end = Ints("lead_cell lead_end")
prove("a shifted leading edge preserves the opposite boundary",
      [lead_cell > 0, lead_cell <= lead_end, lead_end <= 65535],
      And(lead_cell-1 >= 0, lead_end-(lead_cell-1) <= 65535,
          lead_cell-1+(lead_end-lead_cell+1) == lead_end))
# At a shared fractional boundary each endpoint can move left by
# one cell. A negative gap therefore never creates a visible spacer.
end_cell, depth, end_shift, start_shift, extent = Ints(
    "overlap_end overlap_depth overlap_end_shift overlap_start_shift overlap_extent")
overlap_bounds = [depth >= 1, end_cell >= depth, end_cell <= extent,
                  end_shift >= 0, end_shift <= 1, start_shift >= 0, start_shift <= 1,
                  end_cell-depth >= start_shift]
prior_end = end_cell-end_shift
next_start = end_cell-depth-start_shift
prove("independent overlap rounding preserves viewport bounds", overlap_bounds,
      And(next_start >= 0, next_start <= prior_end, prior_end <= extent))
prove("overlap depth changes by at most one cell", overlap_bounds,
      And(prior_end-next_start >= depth-1, prior_end-next_start <= depth+1))
prove("clipping a negative spacer preserves its previous end anchor", overlap_bounds,
      And(If(next_start > prior_end, next_start-prior_end, 0) == 0, prior_end >= 0))
part, raw_coord = Reals("between_part between_raw")
whole, selected = Ints("between_whole between_cell")
prove("complementary floors detect an integral weighted prefix", [],
      (ToInt(part)+ToInt(whole-part) == whole) == (part == ToInt(part)))
prove("a one-hundredth displacement selects the prior cell",
      [selected > 0, raw_coord >= 100*selected-RealVal("51.5"),
       raw_coord < 100*selected-RealVal("50.5")],
      (ToInt(raw_coord+RealVal("0.5"))+50)/100 == selected-1)
base, slope, step = Reals("between_base between_slope between_step")
prove("a minimum ratio step preserves each basic lower bound",
      [base >= 0, step >= 0, If(slope < 0, base >= -slope*step, True)],
      base+slope*step >= 0)
