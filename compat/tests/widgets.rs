use ratatui::{
    border,
    buffer::CellDiffOption,
    layout::Offset,
    prelude::*,
    widgets::{Block, Borders, Clear, Fill, Padding, Shadow, dimmed},
};
use std::{borrow::Cow, rc::Rc, sync::Arc};

#[test]
fn reusable_wrappers_and_strings() {
    let mut b = Buffer::empty(Rect::new(2, 1, 4, 3));
    let first: Rc<str> = "hello".into();
    let second: Arc<Box<str>> = Arc::new("rust".into());
    let third: Cow<'_, str> = Cow::Borrowed("abc");
    (&first).render(Rect::new(0, 0, 5, 2), &mut b);
    (&second).render(Rect::new(2, 2, 4, 1), &mut b);
    Some(&third).render(Rect::new(2, 3, 4, 1), &mut b);
    None::<String>.render(b.area, &mut b);
    assert_eq!(
        b.content(),
        Buffer::with_lines(["hel ", "rust", "abc "]).content()
    );
}
#[test]
fn text_alignment_clips_between_graphemes() {
    let mut b = Buffer::empty(Rect::new(1, 2, 3, 3));
    let text = Text::from(vec![Line::from("界ab"), Line::from("z").left_aligned()])
        .on_blue()
        .right_aligned();
    (&text).render(b.area, &mut b);
    assert_eq!(b[(1, 2)].symbol(), " ");
    assert_eq!(b[(2, 2)].symbol(), "a");
    assert_eq!(b[(3, 2)].symbol(), "b");
    assert_eq!(b[(1, 3)].symbol(), "z");
    assert!(b.content().iter().all(|c| c.bg == Color::Blue));
    Span::raw("\u{301}x\u{200b}").render(b.area, &mut b);
    assert_eq!(b[(1, 2)].symbol(), "\u{301}x\u{200b}");
}
#[test]
fn clear_preserves_style_on_intersected_lead() {
    let mut b = Buffer::with_lines(["abc"]);
    b[(0, 0)]
        .set_fg(Color::Red)
        .set_diff_option(CellDiffOption::ForcedWidth(2.try_into().unwrap()));
    Clear.render(Rect::new(1, 0, 1, 1), &mut b);
    assert_eq!(b[(0, 0)].symbol(), " ");
    assert_eq!(b[(0, 0)].fg, Color::Red);
    assert_eq!(b[(0, 0)].diff_option, CellDiffOption::None);
    assert_eq!(b[(2, 0)].symbol(), "c");
}
#[test]
fn nested_block_overlay() {
    const EDGES: Borders = border!(LEFT, RIGHT);
    let mut b = Buffer::empty(Rect::new(0, 0, 8, 5));
    let r = Rect::new(1, 1, 5, 3);
    b[(6, 3)].set_bg(Color::Rgb(13, 24, 255));
    let block = Block::new()
        .borders(EDGES)
        .title_top("a")
        .title_bottom("b")
        .padding(Padding::horizontal(1))
        .shadow(Shadow::custom(dimmed()).offset(Offset::new(1, 1)));
    (&block).render(r, &mut b);
    let inner = Some(block).inner_if_some(r);
    assert_eq!(inner, Rect::new(3, 2, 1, 1));
    Fill::new("*").render(inner, &mut b);
    assert_eq!(b[(3, 2)].symbol(), "*");
    assert_eq!(b[(2, 1)].symbol(), "a");
    assert_eq!(b[(2, 3)].symbol(), "b");
    assert_eq!(b[(6, 3)].modifier, Modifier::DIM);
    assert_eq!(b[(6, 3)].bg, Color::Rgb(6, 12, 127));
    assert_eq!(b[(6, 2)].bg, Color::Black);
    assert!(b[(5, 3)].modifier.is_empty());
}
#[cfg(feature = "unstable-widget-ref")]
#[test]
fn unsized_state_and_dynamic_dispatch() {
    use ratatui::widgets::{StatefulWidgetRef, WidgetRef};
    struct Counter;
    impl StatefulWidget for &Counter {
        type State = [u16];
        fn render(self, r: Rect, b: &mut Buffer, counts: &mut [u16]) {
            counts[0] += 1;
            counts[0].to_string().render(r, b);
        }
    }
    let mut b = Buffer::empty(Rect::new(0, 0, 3, 1));
    let counter: &dyn StatefulWidgetRef<State = [u16]> = &&Counter;
    let mut counts = [0];
    let fill = Fill::new("-");
    let widget = Some(&fill);
    let item: &dyn WidgetRef = &widget;
    item.render_ref(b.area, &mut b);
    for _ in 0..2 {
        counter.render_ref(b.area, &mut b, &mut counts);
    }
    assert_eq!(b, Buffer::with_lines(["2--"]));
}

#[test]
fn fractional_gauge_and_right_edge() {
    use ratatui::widgets::{Gauge, LineGauge};
    let mut b = Buffer::empty(Rect::new(0, 0, 4, 1));
    Gauge::default()
        .ratio(0.375)
        .use_unicode(true)
        .label("")
        .render(b.area, &mut b);
    assert_eq!(b, Buffer::with_lines(["█▌  "]));
    let mut edge = Buffer::empty(Rect::new(u16::MAX - 2, 0, 2, 1));
    LineGauge::default()
        .label("ok")
        .render(edge.area, &mut edge);
    assert_eq!(edge.content(), Buffer::with_lines(["ok"]).content());
}

#[test]
fn packed_samples_keep_right_style_and_absent_columns() {
    use ratatui::{
        symbols::Marker,
        widgets::{RenderDirection, Sparkline, SparklineBar},
    };
    let mut b = Buffer::empty(Rect::new(0, 0, 3, 1));
    Sparkline::default()
        .marker(Marker::Quadrant)
        .direction(RenderDirection::RightToLeft)
        .data([
            SparklineBar::from(u64::MAX).style(Style::new().green()),
            SparklineBar::from(0).style(Style::new().red()),
            SparklineBar::from(None),
        ])
        .absent_value_symbol("?")
        .render(b.area, &mut b);
    assert_eq!(b[(2, 0)].symbol(), "▐");
    assert_eq!(b[(2, 0)].fg, Color::Green);
    assert_eq!(b[(1, 0)].symbol(), "?");
    assert_eq!(b[(0, 0)].symbol(), " ");
}
