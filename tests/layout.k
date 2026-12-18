import ktui from "..";

fn check_default_cache() {
    assert(ktui::layout_capacity == 500 && ktui::layout_hits == 0);
    let cs = [ktui::length(3), ktui::fill()];
    let layout = ktui::horizontal(cs);
    for i in 500 {
        let area = ktui::rect(0, 0, 10 + i, 1);
        assert(layout.split(area) == layout.solve_layout(area));
    }
    let oldest = ktui::rect(0, 0, 10, 1);
    assert(layout.split(oldest)[1].width == 7 && ktui::layout_hits == 1);
    assert(layout.split(ktui::rect(0, 0, 510, 1))[1].width == 507);
    assert(ktui::find_layout(layout, oldest) >= 0);
    assert(ktui::find_layout(layout, ktui::rect(0, 0, 11, 1)) < 0);
    assert(ktui::layout_entries.len == 500 && ktui::layout_parts.len == 1000);

    // All four ratios have the same hash input, but different actual widths.
    // Reuse one constraint slice and force eviction inside a collision chain.
    ktui::init_layout_cache(3);
    let area = ktui::rect(0, 0, 200, 2);
    var key = [ktui::ratio(1, 94), ktui::fill()];
    let bucket = ktui::target_bucket(ktui::horizontal(key), area);
    for i in [1, 2, 3, 1, 4, 3, 4, 2, 1] {
        key[0] = ktui::ratio(i, 125 - 31 * i);
        let spec = ktui::horizontal(key);
        assert(ktui::target_bucket(spec, area) == bucket);
        assert(spec.split(area) == spec.solve_layout(area));
    }
    assert(ktui::layout_hits == 3);
    ktui::init_layout_cache(0);
    assert(layout.split(oldest) == layout.solve_layout(oldest));
    assert(ktui::layout_entries.len == 0 && ktui::layout_hits == 0);
}

fn check_layout_ties() {
    ktui::init_layout_cache(2);
    let cs = [ktui::ratio(10, 200), ktui::ratio(57, 200), ktui::ratio(133, 200)];
    let base = ktui::horizontal(cs);
    let exact = base.with_ties(ktui::LayoutTies.Rational);
    let area = ktui::rect(4, 7, 97, 1);
    assert(base.ties == ktui::LayoutTies.Ratatui);
    assert(base.split(area)[2] == ktui::rect(36, 7, 65, 1));
    assert(exact.split(area)[2] == ktui::rect(37, 7, 64, 1));
    assert(base.split(area) == base.solve_layout(area));
    assert(exact.split(area) == exact.solve_layout(area));
    assert(ktui::layout_hits == 2);
    ktui::init_layout_cache(0);

    let wide = [ktui::ratio(524289, 4194304), ktui::ratio(1572863, 4194304), ktui::fill(139), ktui::fill(61)];
    let spec = ktui::vertical(wide).with_flex(ktui::Flex.SpaceBetween).with_margin(1);
    let target = ktui::rect(2, 4, 5, 84);
    let panes, gaps = spec.split_with_spacers(target);
    let parts, spaces = spec.with_ties(ktui::LayoutTies.Rational).split_with_spacers(target);
    assert(panes[2] == ktui::rect(3, 46, 3, 28) && gaps[3].height == 1);
    assert(parts[2] == ktui::rect(3, 46, 3, 29) && spaces[3].height == 0);
    assert(panes[3] == parts[3]);

    // The start and end of a one-cell spacer can round to the same row.
    let ratios = [ktui::ratio(108, 200), ktui::ratio(49, 200), ktui::ratio(43, 200)];
    let spaced = ktui::vertical(ratios).with_spacing(1).with_margin(1);
    let frame = ktui::rect(4, 7, 5, 11);
    let rows, between = spaced.split_with_spacers(frame);
    let rational = spaced.with_ties(ktui::LayoutTies.Rational);
    assert(rows[1] == ktui::rect(5, 13, 3, 2) && between[2].height == 0);
    assert(rows[2] == ktui::rect(5, 15, 3, 2));
    assert(rational.split(frame)[2] == ktui::rect(5, 16, 3, 1));

    // A two-row overlap can round to three rows even when the
    // preceding end rounds exactly as in the rational layout.
    let shared = [ktui::ratio(32, 200), ktui::ratio(115, 200), ktui::ratio(53, 200)];
    let overlap = ktui::vertical(shared).with_spacing(-2);
    let view = ktui::rect(5, 6, 3, 13);
    let layers, empty = overlap.split_with_spacers(view);
    assert(layers[1] == ktui::rect(5, 7, 3, 10) && empty[2] == ktui::rect(5, 17, 3, 0));
    assert(layers[2] == ktui::rect(5, 14, 3, 5));
    assert(overlap.with_ties(ktui::LayoutTies.Rational).split(view)[2] == ktui::rect(5, 15, 3, 4));

    // The End leading spacer rounds down at 10.495 even though
    // the end of the first pane agrees with the exact projection.
    let right = [ktui::ratio(14, 200), ktui::ratio(137, 200), ktui::constraint_max(2)];
    let aligned = ktui::horizontal(right).with_flex(ktui::Flex.End).with_spacing(-1);
    let window = ktui::rect(9, 3, 49, 2);
    let cells, outer = aligned.split_with_spacers(window);
    assert(cells[0] == ktui::rect(19, 3, 4, 2) && outer[0].width == 10);
    assert(aligned.with_ties(ktui::LayoutTies.Rational).split(window)[0] == ktui::rect(20, 3, 3, 2));

    // Halving the surplus creates a tie with a denominator of just 100.
    let centered = [ktui::ratio(118, 200), ktui::ratio(56, 200), ktui::constraint_max(2)];
    let middle = ktui::vertical(centered).with_flex(ktui::Flex.Center).with_spacing(1);
    let screen = ktui::rect(2, 4, 5, 25);
    assert(middle.split(screen)[0] == ktui::rect(2, 4, 5, 14));
    assert(middle.with_ties(ktui::LayoutTies.Rational).split(screen)[0] == ktui::rect(2, 5, 5, 13));

    // Distribution moves only the start of the second pane across
    // the rounding threshold. The viewport and far edge stay fixed.
    let shares = [ktui::ratio(27, 200), ktui::ratio(161, 200), ktui::constraint_max(0)];
    for mode in [ktui::Flex.SpaceBetween, ktui::Flex.SpaceEvenly, ktui::Flex.SpaceAround] {
        let layout = ktui::vertical(shares).with_margin(1).with_flex(mode);
        let bounds = ktui::rect(4, 8, 7, 5);
        let items, gaps = layout.split_with_spacers(bounds);
        assert(items[1] == ktui::rect(5, 9, 5, 3) && gaps[1].height == 0);
        assert(layout.with_ties(ktui::LayoutTies.Rational).split(bounds)[1] == ktui::rect(5, 10, 5, 2));
    }

    // Both boundaries of a zero target are the same exact anchor at
    // 150.495, even with a translated viewport and cached vertical split.
    for zero in [ktui::constraint_max(0), ktui::length(0), ktui::ratio(0, 7), ktui::percentage(0)] {
        let cs = [ktui::ratio(40, 200), ktui::ratio(103, 200), zero];
        let spec = ktui::vertical(cs).with_flex(ktui::Flex.SpaceAround).with_margin(1);
        let viewport = ktui::rect(2, 7, 6, 160);
        let parts, spaces = spec.split_with_spacers(viewport);
        assert(parts[2] == ktui::rect(3, 159, 4, 0));
        assert(spaces[2].height == 16 && spaces[3].height == 7);
        assert(spec.split(viewport) == parts && spec.solve_layout(viewport) == parts);
    }

    // Moving the near edge alone would widen Max(2) to three cells.
    let capped = [ktui::ratio(1, 200), ktui::ratio(113, 200), ktui::constraint_max(2)];
    let around = ktui::horizontal(capped).with_flex(ktui::Flex.SpaceAround).with_spacing(1);
    let bounded = around.split(ktui::rect(65512, 2, 23, 3));
    assert(bounded[2] == ktui::rect(65532, 2, 2, 3));

    // A common shift is still valid for a positive fixed span.
    let moved = [ktui::ratio(1, 200), ktui::ratio(85, 200), ktui::constraint_max(2)];
    let translated = around.with_constraints(moved);
    let bounds = ktui::rect(0, 0, 81, 1);
    assert(translated.split(bounds)[2] == ktui::rect(71, 0, 2, 1));
    assert(translated.with_ties(ktui::LayoutTies.Rational).split(bounds)[2] == ktui::rect(72, 0, 2, 1));

    // Adjust both endpoints of the last zero-width pane at the tie.
    let tail = [ktui::ratio(113, 200), ktui::ratio(4, 200), ktui::ratio(4, 200), ktui::constraint_max(0)];
    let fixed = ktui::horizontal(tail).with_spacing(1);
    let columns, spaces2 = fixed.split_with_spacers(ktui::rect(7, 4, 22, 2));
    assert(columns[3] == ktui::rect(21, 4, 0, 2) && spaces2[4] == ktui::rect(21, 4, 8, 2));
}

fn check_cache() {
    let target = ktui::rect(2, 3, 23, 12);
    let ca = [ktui::length(3), ktui::fill()];
    let cb = [ktui::fill()];
    let a = ktui::horizontal(ca);
    let b = ktui::vertical(cb);
    let c = a.with_spacing(1);
    ktui::init_layout_cache(2);
    var first = a.split(target);
    first[0].width = 99;
    assert(b.split(target)[0] == target);
    assert(a.split(target)[0].width == 3);
    assert(c.split(target)[1].x == 6);
    assert(ktui::find_layout(b, target) < 0);
    assert(a.split(target)[0].width == 3);
    assert(ktui::layout_hits == 2);
    ktui::init_layout_cache(1);
    for i in 100 {
        assert(a.split(target) == a.solve_layout(target));
        assert(b.split(target) == b.solve_layout(target));
        assert(b.split(target)[0] == target);
    }
    assert(ktui::layout_hits == 100);
    ktui::init_layout_cache(0);
}

fn check_layout(l: ktui::Layout, target: ktui::Rect) {
    let segments, gaps = l.split_with_spacers(target);
    assert(segments.len == l.constraints.len && gaps.len == segments.len + 1);
    assert(gaps == l.spacers(target));
    let inner = target.inner(l.margin);
    let h = l.direction == ktui::Direction.Horizontal;
    var cursor = if h { inner.x } else { inner.y };
    for item, i in segments {
        let gap = gaps[i];
        if h {
            assert(item.x >= inner.x && item.x as i64 + item.width <= inner.right());
            assert(item.y == inner.y && item.height == inner.height && gap.x == cursor);
            if l.spacing >= 0 { assert(gap.right() == item.x); }
            cursor = item.right();
        } else {
            assert(item.y >= inner.y && item.y as i64 + item.height <= inner.bottom());
            assert(item.x == inner.x && item.width == inner.width && gap.y == cursor);
            if l.spacing >= 0 { assert(gap.bottom() == item.y); }
            cursor = item.bottom();
        }
    }
    let end = gaps[segments.len];
    if h { assert(end.x == cursor && end.right() == inner.right()); }
    else { assert(end.y == cursor && end.bottom() == inner.bottom()); }
}

fn check_isolated_lengths() {
    let z = ktui::length(0);
    let columns = [ktui::length(2), z, ktui::length(3), ktui::constraint_min(0),
        ktui::length(1), z, ktui::length(4)];
    let row = ktui::horizontal(columns).with_spacing(2).split(ktui::rect(7, 3, 20, 2));
    for width, i in [2, 0, 1, 0, 1, 0, 4] { assert(row[i].width == width); }
    assert(row[6].right() == 27);
    let bands = [z, ktui::length(3), z, ktui::constraint_min(0), z, ktui::length(5), z];
    for h in 12 {
        let parts = ktui::vertical(bands).split(ktui::rect(2, 1, 6, h));
        let bottom = if h < 5 { h } else { 5 };
        let top = if h - bottom < 3 { h - bottom } else { 3 };
        assert(parts[1].height == top && parts[5].height == bottom);
        assert(parts[3].height == h - bottom - top && parts[5].y == 1 + h - bottom);
    }
    // A dense tableau would exceed the solver's memory ceiling. Both ends
    // fit, leaving one full interior pane and one partially filled pane.
    var many: ktui::Constraint[>..] = [];
    for i in 65535 {
        many.push(if i % 2 == 0 { ktui::length(20000) } else { z });
    }
    let wide = ktui::horizontal(many).solve_layout(ktui::rect(0, 0, 65535, 1));
    assert(wide.len == 65535 && wide[0].width == 20000);
    assert(wide[65530].x == 20000 && wide[65530].width == 5535);
    assert(wide[65532].width == 20000 && wide[65534].width == 20000);
    assert(wide[65534].right() == 65535);
}

fn check_zero_fills() {
    let z = ktui::fill(0);
    let one = ktui::length(1);
    for n in [4, 512, 65535] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::length(0));
        cs[0] = z;
        cs[1] = one;
        cs[2] = z;
        cs[3] = one;
        let panes = ktui::horizontal(cs).with_flex(ktui::Flex.Start).split(ktui::rect(0, 0, 17, 1));
        assert(panes[0].width == 14 && panes[1].width == 1);
        assert(panes[2].width == 1 && panes[3].right() == 17);
    }
    let reversed = [one, z, one, z]; let mirrored = ktui::vertical(reversed).with_flex(ktui::Flex.End).with_spacing(1);
    let rows = mirrored.split(ktui::rect(0, 1, 2, 20));
    assert(rows[1].height == 1 && rows[3].height == 14 && rows[3].bottom() == 21);
    let adjacent = [one, z, z, ktui::length(5)]; let shared = ktui::horizontal(adjacent).with_flex(ktui::Flex.Start);
    let pair = shared.split(ktui::rect(0, 0, 16, 1));
    assert(pair[1].width == 5 && pair[2].width == 5);
}

fn check_zero_runs() {
    for n in [6, 512, 65535] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::length(0));
        for j in 3 {
            cs[2 * j] = ktui::fill(0);
            cs[2 * j + 1] = ktui::length(1);
        }
        let panes = ktui::horizontal(cs).split(ktui::rect(0, 0, 20, 1));
        assert(panes[0].width == 15 && panes[2].width == 1 && panes[4].width == 1);
        assert(panes[n - 1].right() == 20);
    }
    // Beyond 10000 fills the aggregate proportional penalty exceeds
    // the single edge saved by giving all surplus to the first pane.
    for count in [9999, 10001, 32760] {
        var cs: ktui::Constraint[>..] = [];
        for i in count { cs.push(ktui::fill(0)); cs.push(ktui::length(1)); }
        let panes = ktui::horizontal(cs).split(ktui::rect(0, 0, 2 * count + 10, 1));
        assert(panes[0].width == (if count < 10000 { 11 } else { 1 }));
        assert(panes[2 * count - 1].right() == 2 * count + 10);
        if count > 10000 {
            for i in count { assert(panes[2 * i].width == 1 || panes[2 * i].width == 2); }
        }
    }
}

fn check_legacy_overlap() {
    let m = ktui::constraint_min(4);
    let l = ktui::length(6);
    let f = ktui::fill();
    let area = ktui::rect(3, 2, 15, 1);
    let fixed = [m, m, l];
    let spec = ktui::horizontal(fixed).with_flex(ktui::Flex.Legacy).with_overlap(5);
    let panes, gaps = spec.split_with_spacers(area);
    assert(panes == [ktui::rect(3, 2, 5, 1), ktui::rect(3, 2, 14, 1), ktui::rect(12, 2, 6, 1)]);
    assert(gaps.len == 4 && gaps[1].width == 0 && gaps[2].width == 0);
    let weighted = [m, f, f];
    let rows = ktui::vertical(weighted).with_flex(ktui::Flex.Legacy).with_overlap(5)
        .split(ktui::rect(2, 3, 1, 15));
    assert(rows == [ktui::rect(2, 3, 1, 5), ktui::rect(2, 3, 1, 10), ktui::rect(2, 8, 1, 10)]);
    // Equal shortage costs still preserve Legacy input order.
    let uniform = [m, m, m, m];
    let mixed = [m, m, f, ktui::fill(2)];
    for row in [uniform, mixed] {
        let narrow = ktui::horizontal(row).with_flex(ktui::Flex.Legacy).with_overlap(1)
            .split(ktui::rect(0, 0, 5, 1));
        assert(narrow == [ktui::rect(0, 0, 4, 1), ktui::rect(3, 0, 2, 1),
                          ktui::rect(4, 0, 1, 1), ktui::rect(4, 0, 1, 1)]);
    }
    let four = [m, m, l, l];
    let parts = ktui::horizontal(four).with_flex(ktui::Flex.Legacy).with_overlap(5).split(area);
    assert(parts == [ktui::rect(3, 2, 5, 1), ktui::rect(3, 2, 13, 1),
                     ktui::rect(11, 2, 6, 1), ktui::rect(12, 2, 6, 1)]);
}

fn check_overlapping_pairs() {
    let area = ktui::rect(3, 2, 9, 1);
    let fixed = [ktui::length(6), ktui::length(0)];
    let grow = [ktui::fill(), ktui::length(0)];
    let end = ktui::horizontal(fixed).with_overlap(5).with_flex(ktui::Flex.End).split(area);
    assert(end[0] == ktui::rect(6, 2, 6, 1) && end[1] == ktui::rect(7, 2, 5, 1));
    let center = ktui::vertical(fixed).with_overlap(5).with_flex(ktui::Flex.Center)
        .split(ktui::rect(2, 3, 1, 9));
    assert(center[0] == ktui::rect(2, 8, 1, 4) && center[1] == ktui::rect(2, 7, 1, 0));
    let start = ktui::horizontal(grow).with_overlap(5).with_flex(ktui::Flex.Start).split(area);
    assert(start[0] == area && start[1] == ktui::rect(7, 2, 0, 1));
    let between = ktui::horizontal(grow).with_overlap(5).with_flex(ktui::Flex.SpaceBetween).split(area);
    assert(between[0] == area && between[1] == ktui::rect(12, 2, 0, 1));
    for depth in [1, 5, 32767, 65535] {
        let cs = [ktui::length(depth), ktui::length(depth)];
        let target = ktui::rect(65534, 0, 1, 1);
        let parts = ktui::horizontal(cs).with_overlap(depth).with_flex(ktui::Flex.End).split(target);
        assert(parts[0] == target && parts[1] == target);
    }
}

fn check_zero_overlaps() {
    let z = ktui::fill(0);
    for n in [6, 512, 65535] {
        for depth in [1, 2, 32767] {
            var cs: ktui::Constraint[>..] = [];
            cs.resize(n, ktui::length(depth));
            for j in 3 { cs[2 * j] = z; }
            let area = ktui::rect(1, 0, 65534, 1);
            let spec = ktui::horizontal(cs).with_spacing(-depth);
            let panes = spec.split(area);
            assert(panes[0].width == 65534 && panes[0].x == 1);
            for j in 1..n {
                assert(panes[j].right() == 65535 && panes[j].width == depth);
            }
        }
    }
    // Relaxed runs cannot be projected when the last fixed pane is
    // narrower than the overlap. The simplex must move the gaps.
    let two = ktui::length(2);
    let clipped = [z, two, z, ktui::constraint_max(5), z, ktui::length(1)];
    let spec = ktui::horizontal(clipped).with_flex(ktui::Flex.SpaceBetween).with_spacing(-2);
    let area = ktui::rect(0, 0, 10, 1);
    assert(ktui::solve_zero_runs(spec, area, 20, 20, -2).len == 0);
    let parts = spec.split(area);
    assert(parts[0].width == 2 && parts[1].x == 1 && parts[2].x == 2);
    assert(parts[3].x == 4 && parts[3].width == 5 && parts[4].width == 2);
    let narrow = [z, two, z, z, ktui::length(3), z, two];
    let rows = ktui::vertical(narrow).with_flex(ktui::Flex.End).with_spacing(-1).split(ktui::rect(0, 1, 1, 2));
    assert(rows[2].height == 1 && rows[3].height == 0 && rows[3].y == 2);
}

fn check_signed_minima() {
    // When both lengths cannot fit, the outside pane is cheaper to
    // grow than the isolated middle pane. A wrapped minimum costs zero.
    ktui::init_layout_cache(8);
    let area = ktui::rect(3, 5, 4, 4);
    for value in [32768, 40000, 65535] {
        let cs = [ktui::length(7), ktui::ratio(5, 4), ktui::length(2), ktui::constraint_min(value)];
        let layout = ktui::horizontal(cs).with_overlap(1).with_flex(ktui::Flex.SpaceEvenly);
        let panes = layout.split(area);
        assert(panes[0] == area && panes[1].width == 0 && panes[2].width == 0 && panes[3].width == 0);
        assert(layout.split(area) == panes && ktui::find_layout(layout, area) >= 0);
        assert(cs[3] == ktui::constraint_min(value));
        let vertical = layout.with_direction(ktui::Direction.Vertical).solve_layout(area);
        assert(vertical[0] == area && vertical[2].height == 0);
        // Legacy keeps a separate preference for the unsigned target.
        let pair = [ktui::constraint_min(value), ktui::fill()];
        assert(ktui::horizontal(pair).solve_layout(area)[0].width == 2);
        assert(ktui::horizontal(pair).with_flex(ktui::Flex.Legacy).solve_layout(area)[0] == area);
    }
    assert(ktui::layout_entries.len == 3);
    ktui::init_layout_cache(0);
}

fn check_collapsed_axis() {
    var cs: ktui::Constraint[>..] = [];
    for i in 65535 {
        if i % 3 == 0 { cs.push(ktui::constraint_min(1)); }
        else if i % 3 == 1 { cs.push(ktui::length(7)); }
        else { cs.push(ktui::fill(2)); }
    }
    let area = ktui::rect(65535, 4, 0, 3);
    let wide = ktui::horizontal(cs).with_spacing(1).solve_layout(area);
    assert(wide.len == cs.len);
    for pane in wide { assert(pane == area); }
    let modes = [ktui::Flex.Start, ktui::Flex.End, ktui::Flex.Center, ktui::Flex.Legacy,
                 ktui::Flex.SpaceEvenly, ktui::Flex.SpaceBetween, ktui::Flex.SpaceAround];
    for mode in modes {
        for space in [-32767, 0, 32767] {
            for axis in [ktui::Direction.Horizontal, ktui::Direction.Vertical] {
                let h = axis == ktui::Direction.Horizontal;
                let target = if h { ktui::rect(5, 9, 4, 11) } else { ktui::rect(5, 9, 11, 4) };
                let spec = ktui::new_layout(axis, cs[0..6]).with_margin(2).with_spacing(space).with_flex(mode);
                let panes, gaps = spec.split_with_spacers(target);
                let expected = if h { ktui::rect(7, 11, 0, 7) } else { ktui::rect(7, 11, 7, 0) };
                assert(panes.len == 6 && gaps.len == 7);
                for pane in panes { assert(pane == expected); }
                for gap in gaps { assert(gap == expected); }
            }
        }
    }
    // Zero cross-axis length alone must not bypass the solver.
    let flat = ktui::horizontal([ktui::length(2), ktui::fill()]).solve_layout(ktui::rect(3, 7, 9, 0));
    assert(flat == [ktui::rect(3, 7, 2, 0), ktui::rect(5, 7, 7, 0)]);
}

fn check_fixed_ratios() {
    // Eleven 0.045-column panes end at 0.495, which rounds up.
    var cs: ktui::Constraint[>..] = [];
    cs.resize(200, ktui::ratio(1, 200));
    let area = ktui::rect(65526, 7, 9, 9);
    for n in [11, 25, 200] {
        let parts = ktui::horizontal(cs[..n]).solve_layout(area);
        assert(parts[9].right() == 65526 && parts[10].right() == 65527);
        for p, i in parts { assert(p.right() == 65526 + (9 * (i + 1) + 101) / 200); }
    }
    let exact = [ktui::ratio(11, 200), ktui::ratio(128, 200), ktui::ratio(61, 200)];
    let target = ktui::rect(7, 65535 - 41, 41, 41);
    for mode in [ktui::Flex.Start, ktui::Flex.End, ktui::Flex.Center, ktui::Flex.SpaceAround,
                 ktui::Flex.SpaceEvenly, ktui::Flex.SpaceBetween, ktui::Flex.Legacy] {
        let spec = ktui::vertical(exact).with_flex(mode);
        let actual, spaces = spec.split_with_spacers(target);
        let panes, gaps = spec.with_ties(ktui::LayoutTies.Rational).split_with_spacers(target);
        if mode == ktui::Flex.SpaceAround {
            assert(actual[1].bottom() == 65535 - 13 && actual[2] == panes[2]);
            assert(spaces[2].height == 1);
        } else {
            assert(actual == panes && spaces == gaps);
        }
        assert(panes[1].bottom() == 65535 - 12 && panes[2].bottom() == 65535);
        for g in gaps { assert(g.height == 0); }
    }
    // Left-anchored fixed ratios evaluate the second coefficient as
    // binary64. Its sum is one representable step below 3249.5.
    let left = [ktui::ratio(10, 200), ktui::ratio(57, 200), ktui::constraint_max(5)];
    for gap in [-1, 0, 1] {
        let spec = ktui::horizontal(left).with_spacing(gap);
        let boxes, spaces = spec.split_with_spacers(ktui::rect(0, 0, 97 + 2 * gap, 1));
        assert(boxes[1].right() == 32 + gap && boxes[2].x == 32 + 2 * gap);
        assert(spaces[2].x == 32 + gap && spaces[2].width == (if gap > 0 { gap } else { 0 }));
        for delta in [-1, 1] {
            let nearby = spec.solve_layout(ktui::rect(0, 0, 97 + delta + 2 * gap, 1));
            assert(nearby[1].right() == (67 * (97 + delta) + 101) / 200 + gap);
        }
    }
    // With no trailing space, a tiny binary64 deficit is absorbed
    // by the earliest peak rather than always by the last ratio.
    for a in [31, 32] {
        let full = [ktui::ratio(a, 200), ktui::ratio(63 - a, 200), ktui::ratio(137, 200)];
        let row = ktui::horizontal(full).solve_layout(ktui::rect(0, 0, 173, 1));
        assert(row[1].right() == (if a == 31 { 55 } else { 54 }));
        assert(row[2].x == row[1].right() && row[2].right() == 173);
    }
    // A rounded origin of zero cannot make a negative start feasible.
    let narrow = [ktui::ratio(1, 20), ktui::length(2)];
    let clipped = ktui::horizontal(narrow).with_overlap(1);
    assert(clipped.solve_fitting_fills(area, 9, -1).len == 0);
    let reverse = [narrow[1], narrow[0]];
    let aligned = ktui::horizontal(reverse).with_flex(ktui::Flex.End).with_overlap(1);
    assert(aligned.solve_fitting_fills(area, 9, -1).len == 0);
    let anchors = [ktui::length(1), ktui::ratio(1, 3), ktui::constraint_max(2)];
    let legacy = ktui::horizontal(anchors)
        .with_flex(ktui::Flex.Legacy);
    let grown = legacy.solve_layout(area);
    assert(grown[0].width == 1 && grown[1].width == 6 && grown[2].width == 2);
}

fn check_weighted_boundaries() {
    let widths = [41, 47, 57, 69, 71, 77, 87, 89, 97];
    let first = [139, 117, 107, 71, 69, 87, 77, 91, 67];
    for w, i in widths {
        let a = first[i];
        let pair = [ktui::fill(a), ktui::fill(200 - a)];
        let area = ktui::rect(65535 - w, 7, w, w);
        let expected = (w * a + 101) / 200;
        let horizontal = ktui::horizontal(pair).solve_layout(area);
        let vertical = ktui::vertical(pair).solve_layout(area);
        assert(horizontal[0].width == expected && horizontal[1].right() == 65535);
        assert(vertical[0].height == expected && vertical[1].bottom() == w + 7);
    }
    // The exact prefix is 28.495 at width 41. One tiny weight on
    // either side moves it to opposite sides of the rounding threshold.
    let area = ktui::rect(0, 0, 41, 1);
    let a = ktui::fill(139);
    let b = ktui::fill(61);
    let z = ktui::fill(0);
    let below = ktui::horizontal([a, b, z]).solve_layout(area);
    let above = ktui::horizontal([z, a, b]).solve_layout(area);
    assert(below[0].right() == 28 && above[1].right() == 29);
    // The ratio pair totals half the viewport. Its large common unit
    // must not force the weighted 28.495 boundary back to floating point.
    for d in [2000006, 4194304, 1000000000, 2147483648, 4294967294] {
        let cs = [a, b, ktui::ratio(1, d), ktui::ratio(d / 2 - 1, d)];
        let target = ktui::rect(8, 7, 82, 82);
        let wide = ktui::horizontal(cs);
        let parts = wide.solve_layout(target);
        assert(parts == wide.solve_fitting_fills(target, 82, 0));
        assert(parts[0].width == 29 && parts[1].right() == 49 && parts[3].right() == 90);
        let down = ktui::vertical(cs).solve_layout(target);
        assert(down[0].height == 29 && down[3].bottom() == 89);
    }
    let tiny = ktui::rect(0, 0, 1, 1);
    let coprime = [ktui::ratio(1, 50000017), ktui::ratio(1, 50000047), a, b];
    let narrow = ktui::horizontal(coprime).solve_fitting_fills(tiny, 1, 0);
    assert(narrow.len == 4 && narrow[2].width == 1);
    let pressure = [coprime[0], coprime[1], ktui::constraint_min(32767), b];
    assert(ktui::horizontal(pressure).solve_fitting_fills(tiny, 1, 0).len == 0);
    let large = [ktui::ratio(1, 1000000007), ktui::ratio(1, 1000000009), a, b];
    assert(ktui::horizontal(large).solve_fitting_fills(tiny, 1, 0).len == 0);
    let mixed = [a, ktui::percentage(25), b, ktui::ratio(1, 4)];
    let panes = ktui::horizontal(mixed).solve_layout(ktui::rect(0, 0, 82, 1));
    assert(panes[0].width == 29 && panes[1].width == 20 && panes[3].right() == 82);
    // The relaxed solution fits only after rounding. The first pane
    // is strictly too short for one column of requested overlap.
    let clipped_pair = [ktui::fill(1), ktui::fill(42)];
    let clipped = ktui::horizontal(clipped_pair).with_overlap(1);
    assert(clipped.solve_fitting_fills(area, 41, -1).len == 0);
    assert(clipped.solve_layout(area)[1].x == 0);
    var many: ktui::Constraint[>..] = [];
    for n in [200, 2000, 65400, 65535] {
        many.resize(n, ktui::fill());
        for width in [41, 65535] {
            let all = ktui::horizontal(many).solve_layout(ktui::rect(0, 0, width, 1));
            assert(all.len == n);
            for pane, i in all {
                assert(pane.x == (200 * width * i + 101 * n) / (200 * n));
                assert(pane.right() == (200 * width * (i + 1) + 101 * n) / (200 * n));
            }
        }
    }
}

// Every bound and error symbol belongs to exactly one side of the
// basis after pivoting. Include the smallest and largest tableaux.
fn check_tableau_symbols() {
    for n in 2..13 {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::constraint_max(0));
        for weighted in [false, true] {
            if weighted {
                for i in n { cs[i] = ktui::fill(1 + i % 5); }
            }
            for mode in [ktui::Flex.Start, ktui::Flex.End, ktui::Flex.Center,
                         ktui::Flex.SpaceBetween, ktui::Flex.SpaceEvenly, ktui::Flex.SpaceAround] {
                if weighted && mode != ktui::Flex.SpaceBetween { continue; }
                var t = ktui::BetweenTableau { .. };
                t.init_between(n, 99, mode, weighted);
                let spec = ktui::horizontal(cs).with_flex(mode);
                assert(t.between_constraints(spec, 0));
                assert(t.rows - t.cols == 3 * n + 2 && t.cols <= t.stride);
                assert(t.data.len == t.basic.len * t.stride && t.data.len <= 49815);
                assert(t.basic.len + t.stride - 1 == 7 * n + 3 + 2 * ktui::between_rules(n, mode, weighted));
                var seen: bool[>..] = [];
                seen.resize(t.rows + t.cols - 1, false);
                for i in (t.points + 1)..t.rows {
                    let id = t.basic[i];
                    assert(id > t.points && !seen[id]);
                    seen[id] = true;
                }
                for j in 1..t.cols {
                    let id = t.nonbasic[j];
                    assert(id > t.points && !seen[id] && t.data[j] >= 0.0);
                    seen[id] = true;
                }
                for i in (t.points + 1)..seen.len { assert(seen[i]); }
            }
        }
    }
}

fn check_between_projection() {
    let cs = [ktui::fill(139), ktui::percentage(25), ktui::fill(61), ktui::ratio(1, 4)];
    let spec = ktui::horizontal(cs).with_flex(ktui::Flex.SpaceBetween);
    let panes = spec.solve_layout(ktui::rect(7, 3, 82, 2));
    assert(panes[0].right() == 35 && panes[1].x == 35 && panes[3].right() == 89);
    let area = ktui::rect(7, 3, 85, 2);
    let gaps = spec.with_spacing(1).spacers(area);
    assert(gaps[1].x == 35 && gaps[1].width == 2 && gaps[2].width == 1);
    let rows = ktui::vertical(cs).with_flex(ktui::Flex.SpaceBetween).with_overlap(1)
        .solve_layout(ktui::rect(7, 3, 2, 79));
    assert(rows[0].bottom() == 32 && rows[1].y == 30 && rows[3].bottom() == 82);
    var many: ktui::Constraint[>..] = [];
    many.resize(13, ktui::length(0));
    many[0] = ktui::fill(139);
    many[1] = ktui::fill(61);
    for n in 12..14 {
        let split = ktui::horizontal(many[..n]).with_flex(ktui::Flex.SpaceBetween)
            .solve_layout(ktui::rect(0, 0, 41, 1));
        assert(split.len == n && split[1].right() == 41 && split[n - 1].x == 41);
        if n == 13 { assert(split[0].width == 29 && split[1].x == 29); }
    }
}

fn main() {
    check_heavy_fills();
    check_mixed_fills();
    check_default_cache();
    check_layout_ties();
    check_tableau_symbols();
    check_between_projection();
    check_fixed_ratios();
    check_weighted_boundaries();
    check_signed_minima();
    check_collapsed_axis();
    check_overlapping_pairs();
    check_legacy_overlap();
    check_zero_overlaps();
    check_zero_runs();
    check_zero_fills();
    check_isolated_lengths();
    check_dense_minimums();
    check_conflicts();
    check_long_layouts();
    check_peak_layouts();
    check_overlapping_lengths();
    check_plateaus();
    check_length_runs();
    check_secondary_constraints();
    check_proportional_shortages();
    check_anchored_lengths();
    check_run_order();
    check_around_spacing();
    check_around_minimum_overlap();
    check_around_fixed_neighbors();
    check_upstream_edges();
    check_builders();
    check_cache();
    let choices = [ktui::length(3), ktui::fill(0), ktui::fill(2), ktui::ratio(1, 3),
        ktui::percentage(50), ktui::constraint_max(4), ktui::constraint_min(2)];
    let modes = [ktui::Flex.Start, ktui::Flex.End, ktui::Flex.Center, ktui::Flex.Legacy,
        ktui::Flex.SpaceEvenly, ktui::Flex.SpaceBetween, ktui::Flex.SpaceAround];
    let spaces = [-65535, -1, 0, 1, 65535];
    let widths = [0, 1, 2, 7, 32, 65535];
    for a in choices {
        for b in choices {
            for c in choices {
                let cs = [a, b, c];
                for mode in modes {
                    for s in spaces {
                        for w in widths {
                            check_layout(ktui::horizontal(cs).with_flex(mode).with_spacing(s),
                                ktui::rect(65535 - w, 4, w, 2));
                            check_layout(ktui::vertical(cs).with_flex(mode).with_spacing(s),
                                ktui::rect(4, 65535 - w, 2, w));
                        }
                    }
                }
            }
        }
    }
    print("layout invariant tests passed");
}

fn check_builders() {
    let lengths = ktui::from_lengths([3, 7]);
    let ratios = ktui::from_ratios([[1, 3], [2, 3]]);
    let original = ktui::new_layout(ktui::Direction.Vertical, ratios).with_margin(1);
    let layout = original.with_direction(ktui::Direction.Horizontal).with_constraints(lengths)
        .with_horizontal_margin(2).with_vertical_margin(3);
    let area = ktui::rect(10, 20, 14, 8);
    let expected = [ktui::rect(12, 23, 3, 2), ktui::rect(15, 23, 7, 2)];
    assert(area.layout_vec(layout) == expected);
    var output = [area, area];
    assert(!layout.try_areas(area, output[..1]) && output[0] == area);
    layout.areas(area, output);
    assert(output == expected);
    assert(area.try_layout(original, output));
    assert(output[0] == ktui::rect(11, 21, 12, 2) && output[1] == ktui::rect(11, 23, 12, 4));
    area.layout(layout, output);
    assert(output == expected);
    assert(ktui::from_mins([2, 4])[1] == ktui::constraint_min(4));
    assert(ktui::from_maxes([0, 6])[0] == ktui::constraint_max(0));
    assert(ktui::from_percentages([50, 75])[1] == ktui::percentage(75));
    assert(ktui::from_fills([0, 1])[0] == ktui::fill(0));
}

// Unparameterized tests in ratatui-core/src/layout/layout.rs at f711172.
fn check_upstream_edges() {
    let target = ktui::rect(2, 2, 10, 10);
    let parts = ktui::vertical([ktui::percentage(10), ktui::constraint_max(5), ktui::constraint_min(1)]).split(target);
    assert(parts[0].height + parts[1].height + parts[2].height == target.height);
    assert(parts[0].y <= parts[1].y && parts[1].y <= parts[2].y);
    let one = ktui::rect(0, 0, 1, 1);
    let y_end = ktui::rect(0, 1, 1, 0);
    let x_end = ktui::rect(1, 0, 0, 1);
    let m = ktui::constraint_min(0);
    let pct = ktui::percentage(50);
    assert(ktui::vertical([pct, pct, m]).split(one) == [one, y_end, y_end]);
    assert(ktui::vertical([ktui::constraint_max(1), ktui::percentage(99), m]).split(one) ==
        [ktui::rect(0, 0, 1, 0), one, y_end]);
    let min1 = ktui::constraint_min(1);
    assert(ktui::horizontal([min1, ktui::length(0), min1]).split(one) == [one, x_end, x_end]);
    let min4 = ktui::constraint_min(4);
    let four = ktui::horizontal([ktui::length(3), min4, ktui::length(1), min4]).split(ktui::rect(0, 0, 7, 1));
    assert(four == [ktui::rect(0, 0, 0, 1), ktui::rect(0, 0, 4, 1), ktui::rect(4, 0, 0, 1), ktui::rect(4, 0, 3, 1)]);
    var cs: ktui::Constraint[>..] = [];
    for i in 10 { cs.push(ktui::percentage(10)); }
    let small = ktui::horizontal(cs).with_spacing(1).split(ktui::rect(0, 0, 5, 1));
    assert(small.len == 10);
    for r in small { assert(r.width == 0); }
}

fn check_conflicts() {
    let mixed = [ktui::ratio(1, 3), ktui::percentage(20), ktui::ratio(2, 3)];
    let parts = ktui::horizontal(mixed).with_flex(ktui::Flex.Start).split(ktui::rect(0, 0, 100, 1));
    assert(parts == [ktui::rect(0, 0, 20, 1), ktui::rect(20, 0, 20, 1), ktui::rect(40, 0, 60, 1)]);
    let dashboard = [ktui::length(9), ktui::constraint_min(8), ktui::length(7)];
    let rows = ktui::split_vertical(ktui::rect(0, 3, 80, 21), dashboard);
    assert(rows == [ktui::rect(0, 3, 80, 8), ktui::rect(0, 11, 80, 8), ktui::rect(0, 19, 80, 5)]);
    let compact = ktui::vertical(dashboard).with_overlap(1).split(ktui::rect(0, 0, 10, 9));
    assert(compact == [ktui::rect(0, 0, 10, 2), ktui::rect(0, 1, 10, 8), ktui::rect(0, 8, 10, 1)]);
    let fixed = ktui::length(20);
    let separated = [fixed, ktui::ratio(1, 4), fixed, fixed];
    let covered = [ktui::fill(20), fixed, fixed];
    let w40 = ktui::rect(0, 0, 40, 1);
    let w23 = ktui::rect(0, 0, 23, 1);
    for mode in [ktui::Flex.Start, ktui::Flex.Center, ktui::Flex.End, ktui::Flex.SpaceBetween] {
        let split = ktui::horizontal(separated).with_flex(mode).split(w40);
        assert(split == [ktui::rect(0, 0, 0, 1), ktui::rect(0, 0, 0, 1), ktui::rect(0, 0, 20, 1), ktui::rect(20, 0, 20, 1)]);
        let covered_split = ktui::horizontal(covered).with_flex(mode).with_overlap(1).split(w23);
        assert(covered_split == [ktui::rect(0, 0, 1, 1), ktui::rect(0, 0, 12, 1), ktui::rect(11, 0, 12, 1)]);
    }
    let l = ktui::length(6);
    let m = ktui::constraint_min(4);
    let alternating = [l, m, l, m];
    let spec = ktui::horizontal(alternating);
    let area = ktui::rect(3, 2, 10, 4);
    let expected = [ktui::rect(3, 2, 0, 4), ktui::rect(3, 2, 4, 4), ktui::rect(7, 2, 2, 4), ktui::rect(9, 2, 4, 4)];
    assert(ktui::solve_conflict(spec, area, 10, 0) == expected);
    assert(spec.split(area) == expected);
    let weighted = [m, m, ktui::fill(), ktui::fill(2)];
    let overlap = ktui::horizontal(weighted).with_overlap(1);
    let panes = overlap.split(ktui::rect(0, 0, 5, 1));
    assert(panes == [ktui::rect(0, 0, 3, 1), ktui::rect(2, 0, 3, 1), ktui::rect(4, 0, 1, 1), ktui::rect(4, 0, 1, 1)]);
    let min1 = ktui::constraint_min(1);
    let empty_middle = [min1, ktui::length(0), min1];
    let zero = ktui::horizontal(empty_middle).with_overlap(1).with_flex(ktui::Flex.Legacy);
    assert(zero.split(area) == [ktui::rect(3, 2, 2, 4), ktui::rect(4, 2, 0, 4), area]);
}

fn check_dense_minimums() {
    for n in [3, 4, 21, 22, 64, 512, 4096, 65535] {
        var minima: ktui::Constraint[>..] = [];
        minima.resize(n, ktui::constraint_min(2));
        let layout = ktui::vertical(minima).with_flex(ktui::Flex.SpaceAround);
        if n >= 4 {
            let narrow = ktui::rect(1, 65534, 1, 1);
            for mode in [ktui::Flex.SpaceAround, ktui::Flex.Start, ktui::Flex.End,
                         ktui::Flex.Center, ktui::Flex.SpaceBetween] {
                let clipped = layout.with_flex(mode).with_overlap(2).solve_layout(narrow);
                assert(clipped.len == n);
                for pane in clipped { assert(pane == narrow); }
            }
        }
        for depth in [1, 2] {
            let spec = layout.with_overlap(depth);
            let h = if n < 16 { n } else { 16 };
            let area = ktui::rect(1, 65535 - h, 1, h);
            let panes = spec.solve_layout(area);
            assert(panes.len == n);
            var sum = 0;
            for pane in panes { sum += pane.height; }
            let budget = h + (n - 1) * depth;
            let expected = if n == 3 { h } else if budget < n * 2 { budget } else { n * 2 };
            assert(sum == expected && panes[n - 1].bottom() == 65535);
            if n <= 22 { assert(panes == ktui::solve_program(spec, area, h, -depth, false)); }
        }
    }
    // Negative gaps may not shift any exact start before the origin.
    let invalid = [ktui::length(5), ktui::constraint_min(6), ktui::constraint_min(6), ktui::constraint_min(6)];
    let shifted = ktui::horizontal(invalid).with_overlap(2);
    assert(ktui::solve_minimums(shifted, ktui::rect(0, 0, 5, 1), 11, -2).len == 0);

    // Exact double rounding allocates the only cell at 0.495 of the row.
    for n in [600, 800, 1000, 1200, 2000] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::constraint_min(2));
        cs.push(ktui::length(8));
        let row = ktui::horizontal(cs).solve_layout(ktui::rect(0, 0, 1, 1));
        for p, i in row {
            assert(p.width == (if i + 1 == n * 99 / 200 { 1 } else { 0 }));
        }
    }
    let cs = [ktui::constraint_min(0), ktui::constraint_min(1), ktui::constraint_min(2),
        ktui::length(8), ktui::constraint_min(7), ktui::constraint_min(32767)];
    for mode in [ktui::Flex.Start, ktui::Flex.End, ktui::Flex.Center, ktui::Flex.SpaceBetween,
                 ktui::Flex.SpaceEvenly, ktui::Flex.SpaceAround] {
        for gap in [0, 1, 2] {
            let spec = ktui::vertical(cs).with_flex(mode).with_spacing(gap);
            let gaps = if mode == ktui::Flex.SpaceEvenly { 7 } else if mode == ktui::Flex.SpaceAround { 6 } else { 5 };
            for budget in 1..26 {
                let h = budget + gaps * gap;
                let area = ktui::rect(1, 65535 - h, 3, h);
                let exact = ktui::solve_minimums(spec, area, budget, gap);
                assert(exact.len == cs.len && spec.solve_layout(area) == exact);
                assert(exact == ktui::solve_program(spec, area, h, gap, false));
            }
        }
    }
}

fn check_long_layouts() {
    for n in [17, 24, 32, 48, 64, 128] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::length(1));
        cs[0] = ktui::constraint_min(6);
        cs[1] = ktui::length(9);
        cs[n - 1] = ktui::length(9);
        let layout = ktui::horizontal(cs);
        assert(ktui::fits_layout_tableau(layout));
        let area = ktui::rect(3, 4, n + 12, 1);
        let panes = layout.split(area);
        assert(panes.len == n && panes[0].width == 6 && panes[1].width == 6);
        assert(panes[n - 1].width == 3 && panes[n - 1].right() == area.right());
        for i in 2..(n - 1) { assert(panes[i].width == 1); }
        let down = ktui::vertical(cs).split(ktui::rect(3, 4, 1, n + 12));
        for item, i in down { assert(item.height == panes[i].width && item.y == panes[i].x + 1); }
    }
    var many: ktui::Constraint[>..] = [];
    many.resize(513, ktui::constraint_min(2));
    many[1] = ktui::length(8);
    let huge = ktui::horizontal(many);
    assert(!ktui::fits_layout_tableau(huge));
    check_layout(huge, ktui::rect(0, 0, 20, 1));
    for n in [40, 48, 64, 96] {
        let dense = ktui::horizontal(many[..n]).with_flex(ktui::Flex.SpaceEvenly);
        assert(ktui::fits_layout_tableau(dense));
        if n == 96 { assert(!ktui::fits_layout_tableau(dense, false)); }
        let area = ktui::rect(0, 0, 20, 1);
        let exact = ktui::solve_conflict(dense, area, 20, 0);
        assert(exact.len == n && exact[1].width == 0 && exact[n - 1].right() == 20);
        assert(dense.split(area) == exact);
        check_layout(dense, area);
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::length(1));
        cs[0] = ktui::constraint_min(6);
        cs[1] = ktui::length(9);
        cs[n - 1] = ktui::length(9);
        let split = ktui::horizontal(cs).with_flex(ktui::Flex.SpaceEvenly);
        let panes = split.split(ktui::rect(0, 0, n + 12, 1));
        // The simple allocator would divide the last nine cells equally.
        assert(panes[0].width == 6 && panes[1].width == 6 && panes[n - 1].width == 3);
    }
    // Minimums above the proportional share make some omitted penalties
    // nonzero. The compact solution must be discarded before rounding.
    var cs: ktui::Constraint[>..] = [];
    cs.resize(16, ktui::length(1));
    cs[0] = ktui::constraint_min(1);
    cs[1] = ktui::constraint_min(6);
    cs[2] = ktui::constraint_min(2);
    cs[3] = ktui::length(14);
    cs[4] = ktui::length(8);
    let spec = ktui::horizontal(cs);
    let area = ktui::rect(0, 0, 24, 1);
    assert(ktui::solve_program(spec, area, 24, 0, true).len == 0);
    let full = ktui::solve_program(spec, area, 24, 0, false);
    assert(full.len == 16 && full[1].width == 6 && full[2].width == 2);
    assert(spec.split(area) == full);
}

fn check_peak_layouts() {
    let modes = [ktui::Flex.Start, ktui::Flex.Center, ktui::Flex.End, ktui::Flex.SpaceEvenly,
        ktui::Flex.SpaceBetween, ktui::Flex.SpaceAround];
    for n in [128, 256, 512, 1024] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::length(1));
        cs[0] = ktui::constraint_min(6);
        cs[1] = ktui::length(9);
        cs[2] = ktui::constraint_min(2);
        cs[3] = ktui::constraint_min(1);
        cs[n - 1] = ktui::length(9);
        for mode in modes {
            let gap = if mode == ktui::Flex.SpaceAround { 0 } else { 1 };
            let layout = ktui::horizontal(cs).with_flex(mode).with_spacing(gap);
            if ktui::fits_layout_tableau(layout, false) { continue; }
            let edge = if mode == ktui::Flex.SpaceEvenly { gap } else { 0 };
            for v in [[10, 5, 1], [13, 6, 3], [20, 7, 9]] {
                let width = n + v[0] + gap * (n - 1) + 2 * edge;
                let area = ktui::rect(3, 7, width, 1);
                let panes = layout.split(area);
                assert(panes == ktui::solve_peaks(layout, area, width, gap));
                assert(panes[1].width == v[1] && panes[n - 1].width == v[2]);
                assert(panes[0].x == area.x + edge && panes[n - 1].right() + edge == area.right());
                let down = ktui::vertical(cs).with_flex(mode).with_spacing(gap).split(ktui::rect(7, 3, 1, width));
                for pane, i in panes { assert(pane.width == down[i].height && pane.x == down[i].y); }
            }
        }
    }
    let cs = [ktui::constraint_min(6), ktui::length(9), ktui::constraint_min(2),
        ktui::constraint_min(1), ktui::length(1), ktui::length(9)];
    let spec = ktui::horizontal(cs);
    assert(ktui::peak_certificate(spec, [6, 6, 2, 1, 1, 3], 1));
    assert(!ktui::peak_certificate(spec, [6, 5, 2, 1, 1, 4], 1));
    assert(!ktui::peak_certificate(spec, [6, 6, 2, 1, 1, 3], 2));
    assert(!ktui::peak_certificate(spec, [5, 6, 2, 1, 1, 4], 1));
    let area = ktui::rect(0, 0, 19, 1);
    let covered = spec.with_overlap(1);
    assert(ktui::solve_peaks(covered, area, 19, -1) == covered.split(area));
    assert(ktui::solve_peaks(spec.with_flex(ktui::Flex.Legacy), area, 19, 0).len == 0);
    assert(ktui::solve_peaks(spec.with_flex(ktui::Flex.SpaceAround).with_spacing(1), area, 19, 1).len == 0);
}

// A single 9 shrinks to 1 before equally tall neighbors share the
// remaining three columns. Compare absolute boundaries in both directions.
fn check_plateaus() {
    for n in [11, 128, 512, 1024] {
        for count in [2, 3, 4] {
            for edge in [false, true] {
                for reverse in [false, true] {
                    var cs: ktui::Constraint[>..] = [];
                    cs.resize(n, ktui::length(1));
                    let first = if edge { 0 } else { 1 };
                    let last = first + count;
                    let anchor = if edge { last } else { 0 };
                    cs[if reverse { n - 1 - anchor } else { anchor }] = ktui::constraint_min(1);
                    for j in first..last { cs[if reverse { n - 1 - j } else { j }] = ktui::length(9); }
                    cs[if reverse { n - 2 - last } else { last + 1 }] = ktui::length(9);
                    let layout = ktui::horizontal(cs).with_flex(ktui::Flex.Start);
                    let width = n + 8 * count - 3;
                    let area = ktui::rect(2, 3, width, 1);
                    let panes = layout.split(area);
                    assert(panes == ktui::solve_peaks(layout, area, width, 0));
                    var used = 0;
                    for pane, i in panes {
                        let j = if reverse { n - 1 - i } else { i };
                        used += if j >= first && j < last { 9 * count - 3 } else { count };
                        assert(pane.right() == 2 + (used + count / 2) / count);
                    }
                }
            }
        }
    }
}

fn check_overlapping_lengths() {
    for n in [4, 21, 22, 512, 4096] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::length(1));
        cs[0] = ktui::length(9);
        cs[2] = ktui::length(9);
        for mode in [ktui::Flex.Start, ktui::Flex.End, ktui::Flex.Center, ktui::Flex.SpaceBetween,
                     ktui::Flex.SpaceAround, ktui::Flex.SpaceEvenly] {
            let pinned = mode == ktui::Flex.SpaceAround || mode == ktui::Flex.SpaceEvenly;
            let width = if pinned { n + 13 } else { 14 };
            let spec = ktui::vertical(cs).with_flex(mode).with_overlap(1);
            let area = ktui::rect(2, 65535 - width, 1, width);
            let exact = ktui::solve_peaks(spec, area, width, -1);
            let panes, gaps = spec.split_with_spacers(area);
            assert(panes == exact && panes.len == n);
            let distributed = mode == ktui::Flex.SpaceAround && n >= 22;
            assert(panes[0].height == 9 && panes[2].height == (if distributed { 9 } else { 6 }));
            if distributed {
                let narrow = ktui::rect(2, 1, 1, 14);
                let full = spec.split(narrow);
                assert(full == ktui::solve_peaks(spec, narrow, 14, -1));
                assert(full[0].height == 9 && full[2].height == 6);
            }
            assert(panes[n - 1].bottom() == 65535);
            for g in gaps { assert(g.height == 0); }
        }
    }
    let thin = [ktui::length(9), ktui::length(1), ktui::length(9), ktui::length(1)];
    let aligned = ktui::horizontal(thin).with_flex(ktui::Flex.End).with_overlap(2);
    let area = ktui::rect(1, 0, 16, 1);
    let panes = aligned.split(area);
    assert(panes[0].x == 2 && panes[2].width == 9 && panes[3].width == 2);
    // The third pane would extend beyond the viewport before the final overlap.
    assert(ktui::solve_peaks(aligned, ktui::rect(1, 0, 12, 1), 12, -2).len == 0);
}

fn check_proportional_shortages() {
    for n in [4, 512, 65535] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::length(0));
        cs[1] = ktui::length(1);
        cs[3] = ktui::length(1);
        for cap, i in [ktui::percentage(75), ktui::ratio(2, 3), ktui::constraint_max(9)] {
            cs[0] = cap;
            cs[2] = cap;
            let first = [13, 11, 9];
            let spec = ktui::horizontal(cs);
            let area = ktui::rect(65518, 2, 17, 1);
            let panes = spec.solve_layout(area);
            assert(panes.len == n && panes[0].width == first[i] && panes[2].width == 15 - first[i]);
            assert(panes[3].right() == 65535);
            if n == 4 { assert(panes == ktui::solve_program(spec, area, 17, 0, false)); }
        }
    }
    let q = ktui::ratio(4294967295, 4294967295);
    let a, b = ktui::target_fraction(q, 65535);
    assert(a == 65535 && b == 1);
    let c, d = ktui::target_fraction(ktui::ratio(123456789, 370370367), 17);
    assert(c == 17 && d == 3);
    let e, f = ktui::target_fraction(ktui::ratio(1, 0), 17);
    assert(e == 17 && f == 1);
    // Large coprime denominators exceed the bounded exact path.
    let awkward = [ktui::ratio(99990, 99991), ktui::length(1), ktui::ratio(99988, 99989), ktui::length(1)];
    let spec = ktui::horizontal(awkward);
    let area = ktui::rect(0, 0, 17, 1);
    var items: ktui::LayoutShare[>..] = [];
    for item in awkward { items.push(ktui::layout_share(item, 17.0, false)); }
    assert(ktui::solve_secondary(spec, area, items, 3, 17, 17, 0).len == 0);
    assert(spec.solve_layout(area) == ktui::solve_program(spec, area, 17, 0, false));
    let overlap = [ktui::constraint_min(3), ktui::percentage(50), ktui::length(2),
                   ktui::percentage(50), ktui::ratio(1, 3)];
    let row = ktui::horizontal(overlap).with_overlap(1).solve_layout(ktui::rect(0, 0, 6, 1));
    let widths = [3, 2, 2, 2, 1];
    for pane, i in row { assert(pane.width == widths[i]); }
    for n in [15, 16, 17, 32] {
        var queue = ktui::LengthQueue { .. };
        for i in n { queue.record_run(i, i + 1, 0, 1, 1, 0); }
        var current = queue.take_bucket(0, true);
        for i in n {
            assert(current == i);
            current = queue.runs[current].next;
        }
        assert(current == -1);
    }
}

fn check_secondary_constraints() {
    for n in [5, 512, 65535] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::length(0));
        cs[0] = ktui::length(9);
        cs[1] = ktui::length(1);
        cs[2] = ktui::length(9);
        cs[3] = ktui::length(1);
        let area = ktui::rect(2, 1, 17, 1);
        for weak in [ktui::fill(0), ktui::fill(65535), ktui::ratio(1, 3),
                     ktui::percentage(50), ktui::constraint_max(5)] {
            cs[4] = weak;
            let spec = ktui::horizontal(cs);
            let panes = spec.solve_layout(area);
            assert(panes == ktui::solve_peaks(spec, area, 17, 0));
            assert(panes[0].width == 9 && panes[1].width == 1);
            assert(panes[2].width == 6 && panes[3].width == 1 && panes[4].width == 0);
            if n == 5 { assert(panes == ktui::solve_program(spec, area, 17, 0, false)); }
        }
    }
    let weak = [ktui::length(3), ktui::fill(2), ktui::length(3), ktui::fill()];
    let spec = ktui::horizontal(weak);
    let area = ktui::rect(0, 0, 12, 1);
    assert(ktui::solve_peaks(spec, area, 12, 0).len == 0);
    let panes = spec.solve_layout(area);
    assert(panes[1].width == 4 && panes[3].width == 2);
    assert(!ktui::peak_certificate(spec, [3, 1, 3, 0], 0));
    // A very large cumulative Fill weight can reverse Min priority.
    let fill = ktui::fill(65535);
    let heavy = [ktui::constraint_min(6), ktui::length(9), fill, fill, fill, fill];
    let guarded = ktui::horizontal(heavy);
    assert(ktui::solve_peaks(guarded, area, 12, 0).len == 0);
    assert(ktui::solve_minimums(guarded, ktui::rect(0, 0, 4, 1), 4, 0).len == 0);
}

fn check_length_runs() {
    // One unit removed from the interior saves twice as much variation.
    for n in [4, 10, 11, 512, 1024, 4096] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::length(1));
        cs[0] = ktui::length(9);
        cs[2] = ktui::length(9);
        for mode in [ktui::Flex.Start, ktui::Flex.SpaceEvenly, ktui::Flex.SpaceAround] {
            let around = mode == ktui::Flex.SpaceAround;
            let gap = if around && n < 11 { 4 } else { 2 };
            let edge = if around { gap / 2 } else if mode == ktui::Flex.SpaceEvenly { 2 } else { 0 };
            let width = n + 13 + (n - 1) * gap + 2 * edge;
            let spec = ktui::horizontal(cs).with_flex(mode).with_spacing(2);
            let area = ktui::rect(1, 2, width, 1);
            let panes, gaps = spec.split_with_spacers(area);
            assert(panes == ktui::solve_peaks(spec, area, width, 2));
            assert(panes[0].width == 9 && panes[2].width == 6);
            for spacer, i in gaps {
                assert(spacer.width == (if i == 0 || i == n { edge } else { gap }));
            }
        }
    }
    // A staircase closes all pending runs at once. The stack must not
    // recurse or allocate a rectangular matrix at the segment limit.
    var staircase: ktui::Constraint[>..] = [];
    for i in 65535 { staircase.push(ktui::length(i + 1)); }
    let spec = ktui::vertical(staircase).with_flex(ktui::Flex.Start);
    let panes = spec.solve_layout(ktui::rect(0, 0, 1, 65535));
    for p, i in panes { assert(p.y == i && p.height == 1); }
}

// Between fixed minima, raising a single pane saves two jumps per
// column. A pair saves one per column until it reaches the same level.
fn check_anchored_lengths() {
    for n in [6, 32, 512, 1024, 4096] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::length(0));
        for i in [0, 3, 5] { cs[i] = ktui::constraint_min(6); }
        for i in [1, 2, 4] { cs[i] = ktui::length(9); }
        let spec = ktui::horizontal(cs).with_flex(ktui::Flex.Start);
        for extra in 0..19 {
            let width = 18 + extra;
            let area = ktui::rect(3, 2, width, 1);
            let panes = spec.split(area);
            assert(ktui::solve_peaks(spec, area, width, 0) == panes);
            let single = if extra < 6 { extra } else { 6 };
            let pair = extra - single;
            assert(panes[1].width == (pair + 1) / 2 && panes[2].width == pair / 2);
            assert(panes[4].width == single);
            for i in [0, 3, 5] { assert(panes[i].width == 6); }
            for i in 6..n { assert(panes[i].width == 0 && panes[i].x == area.right()); }
        }
    }
    let m = ktui::constraint_min(6);
    let l = ktui::length(9);
    let elements = [m, l, l, m, l, m];
    let spec = ktui::horizontal(elements);
    assert(ktui::peak_certificate(spec, [6, 0, 0, 6, 3, 6], -2));
    assert(!ktui::peak_certificate(spec, [6, 1, 1, 6, 1, 6], -2));
}

// Exercise the insertion/bucket crossover and all five marginal costs.
// Equal positive rates retain insertion order, other ties reverse it.
fn check_run_order() {
    for n in [0, 1, 15, 16, 17, 18, 63, 257] {
        var queue = ktui::LengthQueue { .. };
        for i in 0..n {
            let cost = (i * 3) % 5 - 2;
            let before = if cost < 0 { 1 } else if cost == 0 { -1 } else { 0 };
            let after = if cost == -2 { 1 } else if cost == 2 { 0 } else { -1 };
            let span = if i == 16 { 65535 } else { 1 + (i * 13) % 9 };
            queue.record_run(0, span, 0, 1, before, after);
            assert(queue.runs[i].cost == cost);
        }
        var previous = -1;
        var seen: bool[>..] = [];
        seen.resize(n, false);
        for step in 0..(queue.negative.len + 1 + queue.positive.len) {
            var index = queue.take_bucket(step);
            while index >= 0 {
                assert(!seen[index]);
                seen[index] = true;
                let item = queue.runs[index];
                if previous >= 0 {
                    let prior = queue.runs[previous];
                    let difference = item.cost * prior.end - prior.cost * item.end;
                    assert(difference >= 0);
                    if difference == 0 {
                        assert(if item.cost > 0 { previous < index } else { previous > index });
                    }
                }
                previous = index;
                index = item.next;
            }
        }
        for visited in seen { assert(visited); }
    }
}

fn check_around_fixed_neighbors() {
    // The gap price lies within one unit of the pair saving. Changing
    // the fixed neighbor reverses the slope of the adjacent distance.
    for n in [1031, 1425] {
        let overlap = n == 1425;
        let fixed = if overlap { 28 } else { 69 };
        let gap = if overlap { -1 } else { 1 };
        for neighbor in [1, 3] {
            var cs: ktui::Constraint[>..] = [];
            cs.resize(n, ktui::constraint_min(2));
            cs[0] = ktui::constraint_min(1);
            for i in 1..(fixed + 1) { cs[i] = ktui::length(2); }
            cs[1] = ktui::length(neighbor);
            let width = (if overlap { n + 1 } else { 3 * n }) + neighbor - 2;
            let spec = ktui::horizontal(cs).with_flex(ktui::Flex.SpaceAround).with_spacing(gap);
            let area = ktui::rect(5, 7, width, 1);
            let panes = spec.split(area);
            assert(panes[0].width == (if neighbor == 3 { 2 } else { 1 }));
            assert(panes[1].width == neighbor);
            for i in 2..n { assert(panes[i].width == 2); }
            assert(panes == ktui::solve_peaks(spec, area, width, gap));
        }
    }
    // Exact fractional growth must leave Length(0) and Length(1) alone.
    var mix: ktui::Constraint[>..] = [];
    mix.resize(1536, ktui::constraint_min(2));
    mix[0] = ktui::constraint_min(1);
    mix[1] = ktui::constraint_min(1);
    mix[2] = ktui::length(1);
    mix[3] = ktui::length(0);
    let vertical = ktui::vertical(mix).with_flex(ktui::Flex.SpaceAround);
    for spacing in [1, -1] {
        let h = if spacing == 1 { 4604 } else { 1533 };
        let rows = vertical.with_spacing(spacing).split(ktui::rect(2, 3, 1, h));
        assert(rows[0].height + rows[1].height == 3 && rows[2].height == 1 && rows[3].height == 0);
        assert(rows[1535].bottom() == 3 + h);
    }
}

fn check_around_minimum_overlap() {
    var cs: ktui::Constraint[>..] = [];
    cs.resize(1536, ktui::constraint_min(2));
    cs[0] = ktui::constraint_min(1);
    for n in [1410, 1411, 1536] {
        let spec = ktui::horizontal(cs[..n]).with_flex(ktui::Flex.SpaceAround).with_overlap(1);
        for w in [n + 1, 2 * n - 2, 2 * n - 1, 2 * n] {
            let area = ktui::rect(7, 4, w, 1);
            let panes, gaps = spec.split_with_spacers(area);
            let short = n == 1410 && w < 2 * n;
            let excess = 2 * n - w - (if short { 1 } else { 0 });
            for pane, i in panes {
                let used = 2 * i - (if short && i > 0 { 1 } else { 0 });
                let start = (100 * (used * (n - 1) - i * excess) + (n - 1) / 2) / (n - 1);
                assert(pane.x == 7 + (start + 50) / 100);
                assert(pane.width == (if short && i == 0 { 1 } else { 2 }));
            }
            assert(panes[n - 1].right() == area.right());
            for gap in gaps { assert(gap.width == 0); }
        }
    }
    // At maximum overlap two short panes split one extra row.
    cs[1] = ktui::constraint_min(1);
    let layout = ktui::vertical(cs).with_flex(ktui::Flex.SpaceAround).with_overlap(1);
    let rows = layout.split(ktui::rect(2, 3, 1, 1536));
    assert(rows[0].height == 2 && rows[1].height == 1);
    assert(rows[0].y == 3 && rows[1].y == 4 && rows[1535].bottom() == 1539);
    // Maximum viewport and pane count. The short trailing pane can
    // grow when two columns of overlap are allowed, but not with one.
    var maximum: ktui::Constraint[>..] = [];
    maximum.resize(65535, ktui::constraint_min(2));
    maximum[65534] = ktui::constraint_min(1);
    let large = ktui::horizontal(maximum).with_flex(ktui::Flex.SpaceAround);
    let full = ktui::rect(0, 0, 65535, 1);
    for depth in [1, 2, 32767] {
        let panes = large.with_overlap(depth).solve_layout(full);
        assert(panes.len == 65535 && panes[65534].right() == 65535);
        for pane, i in panes {
            assert(pane.width == (if depth == 1 && i == 65534 { 1 } else { 2 }));
        }
    }
}

fn check_around_spacing() {
    // With many Min panes the pairwise penalty can outweigh a gap.
    var many: ktui::Constraint[>..] = [];
    many.resize(1024, ktui::constraint_min(2));
    many[0] = ktui::constraint_min(1);
    let guarded = ktui::horizontal(many).with_flex(ktui::Flex.SpaceAround).with_spacing(1);
    let full = ktui::rect(0, 0, 3072, 1);
    let equal = guarded.split(full);
    for pane, i in equal {
        assert(pane.x == 3 * i + 1 && pane.width == 2);
    }
    // At 996 panes the cost of reducing the gaps still wins. At 997
    // panes the pair penalty pays for the first pane to grow.
    for n in [996, 997, 1024] {
        let layout = ktui::horizontal(many[..n]).with_flex(ktui::Flex.SpaceAround).with_spacing(1);
        let panes = layout.split(ktui::rect(0, 0, 3 * n, 1));
        assert(panes[0].width == (if n == 996 { 1 } else { 2 }));
    }
    // Two Min(0) panes share one column at the single-gap bound.
    many[0] = ktui::constraint_min(0);
    many[1] = ktui::constraint_min(0);
    let vertical = ktui::vertical(many).with_flex(ktui::Flex.SpaceAround).with_spacing(1);
    let rows = vertical.split(ktui::rect(3, 7, 1, 3069));
    assert(rows[0].y == 8 && rows[0].height == 0 && rows[1].y == 9 && rows[1].height == 1);
    assert(rows[1023].bottom() == 3076);
    // The marginal saving drops below the price as 56 panes join the
    // first. Stop at width one with a gap of 1.5, including at the tail.
    for i in 1..57 { many[i] = ktui::constraint_min(1); }
    let interior = guarded.split(ktui::rect(0, 0, 3527, 1));
    for pane, i in interior {
        let used = if i <= 57 { i } else { 2 * i - 57 };
        assert(pane.x == used + ((2 * i + 1) * 3 + 2) / 4 && pane.width == (if i < 57 { 1 } else { 2 }));
    }
    // At the double-gap bound share 30 columns among 60 small panes.
    for i in 60 { many[i] = ktui::constraint_min(0); }
    let wide = guarded.split(ktui::rect(0, 0, 4006, 1));
    for i in 60 { assert(wide[i].width == 1 - i % 2); }
    assert(wide[60].x == 151 && wide[1023].right() == 4005);
    for n in [10, 11, 12, 64, 128, 256, 512, 1024] {
        var cs: ktui::Constraint[>..] = [];
        cs.resize(n, ktui::length(1));
        cs[0] = ktui::constraint_min(6);
        cs[1] = ktui::length(9);
        cs[2] = ktui::constraint_min(2);
        cs[3] = ktui::constraint_min(1);
        cs[n - 1] = ktui::length(9);
        for gap in [1, 2, 3] {
            let spec = ktui::horizontal(cs).with_flex(ktui::Flex.SpaceAround).with_spacing(gap);
            for extra in [10, 13, 20, 22, 23, 22 + n * gap] {
                let w = n + extra + n * gap;
                let area = ktui::rect(3, 7, w, 1);
                let exact = ktui::solve_peaks(spec, area, w, gap);
                if n == 10 {
                    let budget = w - 2 * n * gap;
                    if budget < 9 || budget >= n + 22 { assert(exact.len == 0); }
                    else {
                        assert(exact.len == n && exact == spec.split(area));
                        assert(exact[0].x == area.x + gap && exact[n - 1].right() + gap == area.right());
                        for i in 1..n { assert(exact[i].x == exact[i - 1].right() + 2 * gap); }
                    }
                    continue;
                }
                let panes, gaps = spec.split_with_spacers(area);
                assert(exact == panes);
                let first = if extra == 10 { 5 } else if extra == 13 { 6 } else if extra == 20 { 7 } else { 9 };
                let last = if extra == 10 { 1 } else if extra == 13 { 3 } else { 9 };
                assert(panes[1].width == first && panes[n - 1].width == last);
                let space = n * gap + (if extra > 22 { extra - 22 } else { 0 });
                var used = 0;
                for pane, i in panes {
                    let offset = ktui::layout_boundary((2.0 * i + 1) * space / (2 * n), w);
                    assert(pane.x == 3 + used + offset);
                    used += pane.width;
                }
                assert(used + space == w && gaps[n].right() == area.right());
            }
        }
    }
}

fn check_heavy_fills() {
    var cs: ktui::Constraint[>..] = [];
    cs.resize(17, ktui::fill(65535));
    cs[0] = ktui::constraint_min(4);
    let area = ktui::rect(3, 5, 120, 120);
    let below = ktui::horizontal(cs[..16]).solve_layout(area);
    assert(below[0].width == 4 && below[15].right() == 123);
    let around = ktui::horizontal(cs[..16]).with_flex(ktui::Flex.SpaceAround).with_spacing(1);
    let tight = around.solve_layout(ktui::rect(0, 0, 32, 1));
    assert(tight[0].x == 1 && tight[0].width == 0 && tight[15].x == 31);
    let full = ktui::horizontal(cs).solve_layout(area);
    assert(full[0].width == 0 && full[1].width == 8 && full[16].right() == 123);
    let legacy = ktui::horizontal(cs).with_flex(ktui::Flex.Legacy).solve_layout(area);
    assert(legacy[0].width == 4);
    cs[16] = ktui::fill(16975);
    let vertical = ktui::vertical(cs).solve_layout(area);
    assert(vertical[0].height == 0 && vertical[16].bottom() == 125);
    cs[16] = ktui::fill(16974);
    let tied = ktui::horizontal(cs).solve_layout(ktui::rect(0, 0, 16, 1));
    assert(tied[0].width == 1 && tied[16].right() == 16);
    // Largest supported pane count and a sum of weights beyond signed 32 bits.
    cs.resize(65535, ktui::fill(65535));
    let many = ktui::horizontal(cs).solve_layout(ktui::rect(0, 0, 65535, 1));
    assert(many.len == 65535 && many[0].width == 0 && many[65534].right() == 65535);
    // With many positive minima the two edge penalties become cheaper
    // than keeping the full double spacing between panes.
    for i in 1200 { cs[i] = ktui::constraint_min(4); }
    let dense = ktui::horizontal(cs[..1216]).with_flex(ktui::Flex.SpaceAround).with_spacing(1);
    let reduced = dense.solve_layout(ktui::rect(0, 0, 2432, 1));
    assert(reduced[0].x == 1 && reduced[1200].width == 76 && reduced[1215].right() == 2432);
}

fn check_mixed_fills() {
    assert(ktui::weighted_prefix(9223372036854775807, 3037000498, 3037000499) == 9223372033817775306);
    assert(ktui::weighted_prefix(9223372036854775807, 3037000499, 3037000500) == 9223372033817775307);
    assert(ktui::weighted_prefix(9223372036854775807, 65533, 65534) == 9223231295071322106);
    assert(ktui::weighted_prefix(4611686018427387600, 3037000498, 3037000499) == 4611686016908887349);
    assert(ktui::weighted_prefix(4611686018427387600, 3037000499, 3037000500) == 4611686016908887350);
    assert(ktui::weighted_prefix(4611686018427387600, 65533, 65534) == 4611615647535660750);
    let max_weight = 4294836225000000;
    let scale = 13107000000000;
    assert(ktui::weighted_prefix(scale, 0, max_weight) == 0);
    assert(ktui::weighted_prefix(scale, max_weight, max_weight) == scale);
    assert(ktui::weighted_prefix(scale, max_weight - 1, max_weight) == scale - 1);
    assert(ktui::weighted_prefix(scale, 3276765535000001, max_weight) == 10000047409781);
    var cs: ktui::Constraint[>..] = [];
    cs.resize(18, ktui::fill(65535));
    cs[0] = ktui::constraint_min(4);
    cs[17] = ktui::length(6);
    let fixed = ktui::horizontal(cs).solve_layout(ktui::rect(2, 3, 24, 1));
    assert(fixed[0].width == 0 && fixed[4].width == 2);
    assert(fixed[17].x == 20 && fixed[17].width == 6);
    let partial = ktui::vertical(cs).with_spacing(1).with_flex(ktui::Flex.SpaceAround)
        .solve_layout(ktui::rect(2, 3, 1, 24));
    assert(partial[0].height == 0 && partial[17].height == 6 && partial[17].bottom() == 27);
    cs[16] = ktui::length(6);
    let below = ktui::horizontal(cs[..17]).solve_layout(ktui::rect(0, 0, 6, 1));
    assert(below[0].width == 0 && below[16].width == 6);
    cs[16] = ktui::fill(65535);
    cs[17] = ktui::fill(0);
    cs.push(ktui::percentage(25));
    cs.push(ktui::ratio(1, 4));
    cs.push(ktui::constraint_max(5));
    let wide = ktui::horizontal(cs).solve_layout(ktui::rect(0, 0, 65535, 1));
    assert(wide[0].width == 0 && wide[17].width == 0 && wide[18].x == 32763);
    assert(wide[20].width == 5 && wide[20].right() == 65535);
}
