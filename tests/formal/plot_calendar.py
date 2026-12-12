"""Exact-real clipping lemmas and bounded integer drawing invariants.

The segment model covers one cut against an axis-aligned boundary. Reflecting
the normal coordinate gives the opposite boundary. It makes no IEEE-754
rounding claim. The calendar assumes valid proleptic Gregorian dates.
"""
from z3 import And, Array, If, IntSort, Ints, Reals, Select, Store
from common import prove

a, b, edge, t, other, upper = Reals("a b edge t other upper")
cut = [a < edge, edge <= b]
prove("a non-rejected cut has a positive divisor", cut, b-a > 0)
prove("a boundary intersection belongs to the segment", cut+[t*(b-a) == edge-a],
      And(t > 0, t <= 1))
prove("a shared outside region rejects every point",
      [a < edge, b < edge, t >= 0, t <= 1], a+t*(b-a) < edge)
prove("cutting one axis preserves a satisfied bound on the other",
      [other <= upper, b <= upper, t >= 0, t <= 1],
      other+t*(b-other) <= upper)
prove("a cut removes the exterior half-plane for both endpoints", cut+[t >= 0, t <= 1],
      edge+t*(b-edge) >= edge)

major, minor, error = Ints("major minor error")
line = [major > 0, minor >= 0, minor <= major, major <= 4*65535-1]
def error_bound(e):
    return And(e > 2*minor-2*major, e <= 2*minor)
prove("Bresenham initialization is bounded", line, error_bound(2*minor-major))
after = error+2*minor-If(error > 0,2*major,0)
prove("Bresenham update preserves the error bound", line+[error_bound(error)],
      And(error_bound(after), after > -(2**31), after < 2**31))
steps, rises = Ints("steps rises")
# The error tracks the difference between ideal and actual minor steps.
invariant = error == 2*minor-major+2*steps*minor-2*rises*major
prove("Bresenham step maintains the minor coordinate relation",
      line+[invariant, steps >= 0, steps < major, rises >= 0, rises <= steps],
      after == 2*minor-major+2*(steps+1)*minor-2*(rises+If(error > 0,1,0))*major)
prove("last plotted pixel has the requested minor coordinate",
      line+[invariant, steps == major, error > 2*minor-2*major, error <= 2*minor],
      rises == minor)

height, legend, top, bottom = Ints("height legend top bottom")
visible = [height >= legend, legend > 0, top >= 0, top <= 1,
           bottom >= 0, bottom <= 1, height-legend >= top+bottom]
dy = (height-legend)/2+top-bottom
y = If(dy < 0, 0, dy)
prove("side legends stay inside the graph after title adjustment", visible,
      And(y >= 0, y+legend <= height))

leading, length, week, col = Ints("leading length week col")
weeks = (leading+length+6)/7
month = [leading >= 0, leading < 7, length >= 28, length <= 31]
slot = week*7+col
prove("every date passed to the event index fits the six-week array",
      month+[week >= 0, week < weeks, col >= 0, col < 7], And(slot >= 0, slot < 42))
day, i, j = Ints("day i j")
prove("every current-month day maps to its original week and column",
      month+[day >= 1, day <= length, leading+day-1 == slot, col >= 0, col < 7],
      And(week >= 0, week < weeks, week == (leading+day-1)/7, col == (leading+day-1)%7))
index = Array("event_slots",IntSort(),IntSort())
prove("the most recent duplicate event wins",
      [day >= 0, day < 42, i >= 0, j > i],
      Select(Store(Store(index,day,i),day,j),day) == j)
prove("event updates preserve unrelated days",
      [day >= 0, day < 42, slot >= 0, slot < 42, day != slot, i >= 0],
      Select(Store(index,day,i),slot) == Select(index,slot))

# Half-dot circle rasterization. Squared radii and coordinates have already
# been scaled and rounded; these lemmas only reason about integer arithmetic.
base = 2**32
ll, lh, hl, hh = Ints("low_product left_cross right_cross high_product")
partials = [And(v >= 0, v <= (base-1)**2) for v in (ll,lh,hl,hh)]
middle = ll/base + lh%base + hl%base
low_word = (middle%base)*base + ll%base
high_word = hh + lh/base + hl/base + middle/base
prove("partial products reconstruct both words without dropping a carry", partials,
      high_word*base**2+low_word == ll+(lh+hl)*base+hh*base**2)
prove("32-bit limb accumulation stays within the unsigned word", partials,
      And(middle < 3*base, low_word < base**2, high_word < base**2))
x2,y2,a2,b2 = Ints("corner_x2 corner_y2 radius_x2 radius_y2")
ellipse = [x2 >= 0, y2 >= 0, a2 > 0, b2 > 0]
prove("a corner outside the horizontal radius is exterior", ellipse+[x2>a2],
      b2*x2+a2*y2 > a2*b2)
prove("the two-product comparison has the ellipse equation's sign", ellipse+[x2<=a2],
      (y2*a2 > (a2-x2)*b2) == (b2*x2+a2*y2 > a2*b2))
next_y2, = Ints("next_y2")
prove("an exterior near corner remains exterior on subsequent rows",
      ellipse+[next_y2>=y2,b2*x2+a2*y2>a2*b2], b2*x2+a2*next_y2>a2*b2)
next_x2, = Ints("next_x2")
prove("an interior far corner stays interior when scanning inward",
      ellipse+[next_x2>=0,next_x2<=x2,b2*x2+a2*y2<a2*b2], b2*next_x2+a2*y2<a2*b2)
center, delta, bound = Ints("center_half offset_half grid_limit")
mirrored = [delta>=0, (delta-center)%2==0, bound>=0]
prove("mirroring preserves the integer dot lattice", mirrored,
      And((center-delta)%2==0,(center+delta)%2==0))
prove("clipped half dots map to valid visible indices",
      mirrored+[center+delta>=0,center+delta<=bound],
      And((center+delta)/2>=0,(center+delta)/2<=bound/2))
step, length, distance = Ints("pen_step pen_length pen_distance")
drag = [length>=1,length<=65535,step>=0,step<length,distance>=0,distance<=length]
prove("mouse interpolation products fit signed 64-bit arithmetic", drag,
      And(step*distance>=0,(step+1)*distance<2**63))
# Integer division by the major length advances by at most one because
# the accumulated minor displacement increases by at most that length.
q, rem, inc = Ints("pixel_index pixel_remainder minor_advance")
prove("adjacent interpolated points cannot skip a pixel",
      [length>0,q>=0,rem>=0,rem<length,inc>=0,inc<=length],
      And(q*length+rem+inc>=q*length,q*length+rem+inc<(q+2)*length))

# Two consecutive vertical samples form one cell. The shifted column is
# reduced modulo width before addressing a column-major array.
width, height, col, row, pos = Ints("rgb_width rgb_height rgb_col rgb_row rgb_pos")
pixel = [width > 0, width <= 65535, height > 0, height <= 65535,
         col >= 0, col < width, row >= 0, row < height, pos >= 0]
shift = (col + pos) % width
prove("an animated column stays within the cached width", pixel, And(shift >= 0, shift < width))
prove("one complete color sweep restores the column", pixel, (col+pos+width) % width == shift)
base = col*2*height + 2*row
prove("both half block samples lie inside the color cache", pixel,
      And(base >= 0, base+1 < width*2*height, width*2*height < 2**63))

low, high = Ints("color_low color_high")
mid = (low+high)/2
prove("sRGB byte threshold search stays in range and shrinks",
      [0 <= low, low < high, high <= 255],
      And(0 <= mid, mid < 255, low <= mid, mid < high,
          high-(mid+1) < high-low, mid-low < high-low))

# Wireframe projection in examples/plot.k. Exact real arithmetic, assuming
# unit sine/cosine pairs and a nonconstant, finite surface.
v, lo, hi, z = Reals("iv iv_min iv_max height")
prove("normalization keeps surface height between minus and plus one",
      [lo < hi, lo <= v, v <= hi, (z+1)*(hi-lo) == 2*(v-lo)],
      And(-1 <= z, z <= 1))
x, y, sn, cs = Reals("mesh_x mesh_y rotation_sin rotation_cos")
rotated_x = x*cs-y*sn
rotated_y = x*sn+y*cs
prove("both camera rotations preserve squared radius", [sn*sn+cs*cs == 1],
      rotated_x*rotated_x+rotated_y*rotated_y == x*x+y*y)
depth = Reals("camera_depth")[0]
prove("normalized mesh radius bounds the perspective divisor away from zero",
      [-1.5 <= x, x <= 1.5, -1.5 <= y, y <= 1.5, -1 <= z, z <= 1,
       depth*depth <= x*x+y*y+z*z], 4+depth > 1.5)
row, col = Ints("expiry strike_pair")
prove("column segments and swatches stay within the mesh",
      [row >= 0, row < 19, col >= 0, col < 13],
      And(25*row+2*col >= 0, 25*(row+1)+2*col < 500, 20+col < 33))
prove("subsampled peaks stay inside the mesh", [row >= 0, row < 10, col >= 0, col < 13],
      And(50*row+2*col >= 0, 50*row+2*col < 500))

# A steep filled segment visits every y in [first,last] at one x. Every
# original vertical stroke touches the baseline, so their union is one run.
first, last, base, sample, row, height = Ints(
    "fill_first fill_last fill_base fill_sample fill_row fill_height")
column = [0 <= first, first <= last, last < height, 0 <= base, base < height]
def stroke(y):
    return And(If(base < y, base, y) <= row, row <= If(base > y, base, y))
start_row = If(base < first, base, first)
end_row = If(base > last, base, last)
in_run = And(start_row <= row, row <= end_row)
prove("merged column covers every source stroke",
      column + [first <= sample, sample <= last, stroke(sample)], in_run)
prove("merged column adds no new pixels",
      column + [in_run], stroke(If(row < base, first, last)))
prove("merged column stays in the projected viewport",
      column, And(0 <= start_row, start_row <= end_row, end_row < height))
# Each flush occurs at a change of x or the final sample. For each
# nonfinal step, x changes exactly when the error is strictly positive.
flushes = Ints("fill_completed_columns")[0]
next_flushes = flushes + If(error > 0, 1, 0)
prove("nonfinal steep steps complete one run per minor-axis step",
      line + [steps >= 0, steps < major, rises >= 0, rises <= steps,
              flushes == rises, invariant, error_bound(error)],
      And(next_flushes == rises+If(error > 0, 1, 0), next_flushes <= minor))
