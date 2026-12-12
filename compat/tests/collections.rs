use ratatui::{
    prelude::*,
    widgets::{
        Block, Cell, List, ListState, Paragraph, Row, ScrollDirection, Scrollbar,
        ScrollbarOrientation, ScrollbarState, SelectionMode, Table, TableState, Tabs, Wrap,
    },
};

#[test]
fn oversized_selection_survives_resize() {
    let list = List::new(["a", "b\nc", "z"]);
    let mut state = ListState::default().with_selected(Some(1));
    let mut b = Buffer::empty(Rect::new(0, 0, 2, 1));
    StatefulWidget::render(&list, b.area, &mut b, &mut state);
    assert_eq!(state.offset(), 1);
    assert_eq!(state.selected(), Some(1));
    assert_eq!(b, Buffer::with_lines(["  "]));
    b.resize(Rect::new(0, 0, 2, 2));
    StatefulWidget::render(&list, b.area, &mut b, &mut state);
    assert_eq!(b, Buffer::with_lines(["b ", "c "]));
}
#[test]
fn follow_growing_list_and_wrap() {
    let mut s = ListState::default()
        .with_follow_last()
        .with_selection_mode(SelectionMode::Wrap);
    let mut b = Buffer::empty(Rect::new(0, 0, 1, 1));
    for n in [0, 1, 6, 2] {
        let list = List::new(std::iter::repeat_n("x", n)).scroll_padding(usize::MAX);
        StatefulWidget::render(list, b.area, &mut b, &mut s);
        assert_eq!(s.selected(), n.checked_sub(1));
        assert_eq!(s.item_count(), Some(n));
        assert!(s.is_following_last());
    }
    s.select_next();
    assert_eq!(s.selected(), Some(0));
    assert!(!s.is_following_last());
    s.scroll_up_by(u16::MAX);
    assert_eq!(s.selected(), Some(1));
    s.select(None);
    assert_eq!(s.offset(), 0);
}
#[test]
fn wrap_then_scroll() {
    let p = Paragraph::new("abc def ghi")
        .wrap(Wrap { trim: true })
        .scroll((1, 8));
    let mut b = Buffer::empty(Rect::new(0, 0, 3, 2));
    (&p).render(b.area, &mut b);
    assert_eq!(b, Buffer::with_lines(["def", "ghi"]));
    #[cfg(feature = "unstable-rendered-line-info")]
    {
        assert_eq!(p.line_width(), 11);
        assert_eq!(p.line_count(3), 3);
        assert_eq!(p.line_count(0), 0);
    }
}
#[test]
fn shared_layout_and_wrap_runtime() {
    let handles: Vec<_> = (0..4)
        .map(|_| {
            std::thread::spawn(|| {
                let p = Paragraph::new("界a 界b")
                    .block(Block::bordered())
                    .wrap(Wrap { trim: true });
                for _ in 0..6 {
                    let mut b = Buffer::empty(Rect::new(0, 0, 5, 4));
                    let [area] = Layout::vertical([Constraint::Fill(1)]).areas(b.area);
                    (&p).render(area, &mut b);
                    assert_eq!(b[(3, 2)].symbol(), "b");
                }
            })
        })
        .collect();
    for h in handles {
        h.join().unwrap()
    }
}
#[test]
fn table_spans_and_selection_layers() {
    let table = Table::new(
        [
            Row::new([Cell::new("abcd").column_span(2), Cell::new("z")]),
            Row::new(["1", "2", "3"]),
        ],
        [2, 2, 2],
    )
    .row_highlight_style(Style::new().on_red())
    .column_highlight_style(Style::new().blue())
    .cell_highlight_style(Style::new().bold());
    let mut b = Buffer::empty(Rect::new(2, 1, 8, 2));
    let mut state = TableState::new().with_selected_cell((0, 1));
    StatefulWidget::render(table, b.area, &mut b, &mut state);
    assert_eq!(b[(5, 1)].symbol(), "d");
    assert_eq!(b[(8, 1)].symbol(), "z");
    assert_eq!(b[(5, 1)].modifier, Modifier::BOLD);
    assert_eq!(b[(5, 1)].bg, Color::Red);
    assert_eq!(b[(5, 2)].fg, Color::Blue);
    state.select_cell(None);
    state.select_previous();
    state.select_previous_column();
    assert_eq!(state.selected_cell(), Some((usize::MAX, usize::MAX)));
}
#[test]
fn tabs_only_highlight_title() {
    let mut b = Buffer::empty(Rect::new(0, 0, 7, 1));
    Tabs::new(["a", "b"]).select(1).render(b.area, &mut b);
    assert_eq!(b[(5, 0)].modifier, Modifier::REVERSED);
    assert_eq!(b[(4, 0)].modifier, Modifier::empty());
    assert_eq!(b[(3, 0)].symbol(), "│");
}
#[test]
fn scrollbar_saturates_and_keeps_disabled_track() {
    let mut s = ScrollbarState::new(usize::MAX).viewport_content_length(2);
    s.last();
    s.scroll(ScrollDirection::Forward);
    assert_eq!(s.get_position(), usize::MAX - 2);
    let mut b = Buffer::with_lines(["abcdef"]);
    let bar = Scrollbar::default()
        .track_symbol(None)
        .orientation(ScrollbarOrientation::HorizontalTop);
    bar.render(b.area, &mut b, &mut s);
    assert_eq!(b[(1, 0)].symbol(), "b");
    assert_eq!(b[(4, 0)].symbol(), "█");
}

#[test]
fn footer_first_when_bands_exceed_height() {
    for header in 1..=3 {
        for footer in 1..=3 {
            for h in 1..=header + footer + 1 {
                let mut b = Buffer::empty(Rect::new(2, 1, 5, h));
                let t = Table::new([Row::new(["x"])], [5])
                    .header(Row::new(["h"]).height(header).red())
                    .footer(Row::new(["f"]).height(footer).green());
                Widget::render(t, b.area, &mut b);
                for j in 0..h {
                    let expected = if j >= h.saturating_sub(footer) {
                        Color::Green
                    } else if j < header {
                        Color::Red
                    } else {
                        Color::Reset
                    };
                    assert_eq!(b[(2, 1 + j)].fg, expected);
                }
            }
        }
    }
}
