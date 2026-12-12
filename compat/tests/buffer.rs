use ratatui::{
    buffer::{Buffer, Cell, CellDiffOption::*, CellWidth},
    prelude::{Color, Line, Rect, Span, Style, Stylize},
    symbols::merge::MergeStrategy,
};
use std::collections::HashSet;
#[test]
fn coordinates_and_wide_clipping() {
    let area = Rect::new(4, 7, 4, 2);
    let mut b = Buffer::filled(area, Cell::new("x"));
    assert_eq!(b.set_stringn(3, 7, "no", 2, Color::Red), (3, 7));
    assert!(b.cell((4, 6)).is_none());
    for i in 0..8 {
        let (x, y) = b.pos_of(i);
        assert_eq!(b.index_of(x, y), i);
    }
    let line = Line::from(vec![Span::raw("界界"), Span::raw("z").red()]).on_blue();
    assert_eq!(b.set_line(4, 7, &line, 3), (7, 7));
    assert_eq!(b[(5, 7)], Cell::EMPTY);
    assert_eq!(b[(6, 7)].symbol(), "z");
    assert_eq!(
        b[(6, 7)].style(),
        Cell::default()
            .set_style(Style::new().red().on_blue())
            .style()
    );
    b.set_style(Rect::new(7, 6, 3, 2), Color::Red);
    assert_eq!(b[(7, 7)].fg, Color::Red);
    assert_eq!(b[(7, 8)].fg, Color::Reset);
}
#[test]
fn overlap_and_flat_resize() {
    let mut b = Buffer::with_lines(["abc", "def"]);
    b.merge(&Buffer::filled(Rect::new(2, 1, 2, 1), Cell::from('Z')));
    assert_eq!(b, Buffer::with_lines(["abc ", "deZZ"]));
    b.resize(Rect::new(5, 7, 2, 2));
    assert_eq!(b.content(), Buffer::with_lines(["ab", "c "]).content());
    b.reset();
    assert_eq!(b, Buffer::empty(b.area));
}
#[test]
fn policies_and_shared_rows() {
    let mut b = Buffer::empty(Rect::new(4, 7, 5, 2));
    let a = Buffer::empty(Rect::new(4, 7, 5, 1));
    b[(4, 7)].set_symbol("").set_skip(true);
    b[(5, 7)]
        .set_symbol("")
        .set_skip(true)
        .set_diff_option(AlwaysUpdate);
    b[(6, 7)]
        .set_symbol("xy")
        .set_diff_option(ForcedWidth(2.try_into().unwrap()));
    b[(7, 7)].set_char('!');
    b[(8, 7)].set_char('s').set_diff_option(Skip);
    b[(4, 8)].set_char('p');
    assert_eq!(a.diff(&b).iter().map(|v| v.0).collect::<Vec<_>>(), [5, 6]);
    assert_eq!(b.diff(&b).len(), 1);
    let mut changed = a.clone();
    assert!(a.diff(&changed).is_empty());
    changed[(4, 7)].modifier = ratatui::style::Modifier::from_bits_retain(0x8000);
    assert_eq!(a.diff(&changed).len(), 1);
    assert_eq!(Buffer::default().diff(&Buffer::default()).len(), 0);
}
#[test]
fn variation_selector_and_long_symbols() {
    let a = Buffer::with_lines(["ab"]);
    let b = Buffer::with_lines(["❤️"]);
    assert_eq!(a.diff(&b).iter().map(|v| v.0).collect::<Vec<_>>(), [1, 0]);
    let mut c = b.clone();
    let long = "a".to_owned() + &"\u{301}".repeat(50);
    c[(0, 0)].set_symbol(&long);
    let mut d = c.clone();
    d[(0, 0)].set_symbol(&(long + "\u{300}"));
    assert_eq!(c.diff(&d).len(), 1);
    assert_eq!(c[(0, 0)].cell_width(), 1);
    assert_eq!(Cell::new("abc").cell_width(), 1);
}
#[test]
fn blank_hash_and_box_merges() {
    assert_eq!(HashSet::from([Cell::EMPTY, Cell::new(" ")]).len(), 1);
    let mut c = Cell::EMPTY;
    c.merge_symbol("─", MergeStrategy::Exact)
        .merge_symbol("│", MergeStrategy::Fuzzy);
    assert_eq!(c.symbol(), "┼");
    assert_eq!(MergeStrategy::Exact.merge("a", "│"), "a");
}
