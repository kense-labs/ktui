use ratatui::{
    backend::{Backend, ClearType, ScrollByRegion, TestBackend},
    prelude::*,
    symbols::Marker,
    widgets::{
        Axis, Bar, BarChart, BarGroup, Block, Chart, Dataset, GraphType, LegendPosition,
        MascotEyeColor, RatatuiLogo, RatatuiLogoSize, RatatuiMascot,
        canvas::{Area, Canvas, Circle, FilledLine, Line as CanvasLine, Map, MapResolution, Points, Rectangle},
    },
    TerminalOptions, Viewport,
};

#[test]
fn barchart_and_branding_render() {
    let mut b = Buffer::empty(Rect::new(0, 0, 20, 6));
    let chart = BarChart::grouped([
        BarGroup::with_label(
            "G1",
            [
                Bar::with_label("A", 3).text_value("3!").green(),
                Bar::with_label("B", 6).red(),
            ],
        ),
        BarGroup::with_label("G2", [Bar::with_label("C", 9).blue()]),
    ])
    .block(Block::bordered().title("Bars"))
    .bar_width(3)
    .bar_gap(1)
    .group_gap(2);
    (&chart).render(b.area, &mut b);
    assert_eq!(b[(1, 4)].symbol(), "G");
    assert!(b.content().iter().any(|c| c.symbol() == "█"));

    let mut logo_buf = Buffer::empty(Rect::new(0, 0, 27, 2));
    RatatuiLogo::new(RatatuiLogoSize::Small).render(logo_buf.area, &mut logo_buf);
    assert_eq!(logo_buf[(0, 0)].symbol(), "█");

    let mut mascot_buf = Buffer::empty(Rect::new(0, 0, 32, 16));
    RatatuiMascot::new()
        .set_eye(MascotEyeColor::Red)
        .render(mascot_buf.area, &mut mascot_buf);
    assert!(mascot_buf.content().iter().any(|c| c.bg == Color::Indexed(196)));
}

#[test]
fn canvas_and_chart_render() {
    let mut b = Buffer::empty(Rect::new(0, 0, 24, 10));
    Canvas::default()
        .block(Block::bordered().title("Map"))
        .marker(Marker::Braille)
        .x_bounds([-180.0, 180.0])
        .y_bounds([-90.0, 90.0])
        .paint(|ctx| {
            ctx.draw(&Map {
                resolution: MapResolution::Low,
                color: Color::White,
            });
            ctx.layer();
            ctx.draw(&Circle::new(0.0, 0.0, 40.0, Color::Yellow));
            ctx.draw(&Rectangle::new(-60.0, -30.0, 120.0, 60.0, Color::Cyan));
            ctx.draw(&Area::new(&[(-20.0, -10.0), (20.0, -10.0), (0.0, 20.0)], Color::Green, true));
            ctx.draw(&FilledLine::new(-100.0, -20.0, 100.0, 20.0, -40.0, Color::Blue));
            ctx.draw(&CanvasLine::new(-180.0, 0.0, 180.0, 0.0, Color::Red));
            ctx.draw(&Points::new(&[(0.0, 0.0)], Color::Magenta));
            ctx.print(0.0, 0.0, "O");
        })
        .render(b.area, &mut b);
    assert!(b.content().iter().any(|c| c.symbol() == "O"));

    let data = [(0.0, 0.0), (2.0, 4.0), (4.0, 2.0)];
    let mut cb = Buffer::empty(Rect::new(0, 0, 30, 12));
    let chart = Chart::new(vec![
        Dataset::default()
            .name("s1")
            .marker(Marker::Braille)
            .graph_type(GraphType::Line)
            .style(Style::new().cyan())
            .data(&data),
        Dataset::default()
            .name("s2")
            .marker(Marker::HalfBlock)
            .graph_type(GraphType::Area)
            .fill_to_y(0.0)
            .style(Style::new().green())
            .data(&data),
    ])
    .x_axis(Axis::default().title("X").bounds([0.0, 4.0]).labels(["0", "2", "4"]))
    .y_axis(Axis::default().title("Y").bounds([0.0, 4.0]).labels(["0", "4"]))
    .legend_position(Some(LegendPosition::TopRight));
    chart.render(cb.area, &mut cb);
    assert!(cb.content().iter().any(|c| c.symbol() == "└"));
}

#[test]
fn terminal_viewports_inline_and_test_backend() {
    let mut backend = TestBackend::new(10, 4);
    backend.set_cursor_position((0, 1)).unwrap();
    let mut terminal = Terminal::with_options(
        backend,
        TerminalOptions {
            viewport: Viewport::Inline(2),
        },
    )
    .unwrap();
    let frame = terminal
        .draw(|f| {
            f.render_widget("UI", f.area());
            f.set_cursor_position((2, f.area().y));
        })
        .unwrap();
    assert_eq!(frame.count, 0);
    assert_eq!(terminal.backend().cursor_position(), Position::new(2, 1));
    assert!(terminal.backend().cursor_visible());

    terminal
        .insert_before(3, |buf| {
            buf.set_string(0, 0, "line0", Style::new());
            buf.set_string(0, 1, "line1", Style::new());
            buf.set_string(0, 2, "line2", Style::new());
        })
        .unwrap();
    terminal.backend().assert_scrollback_lines(["          ", "line0     "]);
    terminal.set_viewport_height(3).unwrap();
    terminal.draw(|f| f.render_widget("grow", f.area())).unwrap();
    assert_eq!(terminal.get_frame().area().height, 3);

    terminal.backend_mut().clear_region(ClearType::CurrentLine).unwrap();
    terminal.backend_mut().scroll_region_up(0..4, 1).unwrap();
    terminal.backend_mut().scroll_region_down(0..4, 1).unwrap();
}

#[cfg(feature = "unstable-widget-ref")]
#[test]
fn frame_ext_renders_widget_ref() {
    use ratatui::widgets::{FrameExt, List, ListState};
    let mut terminal = Terminal::new(TestBackend::new(8, 2)).unwrap();
    let list = List::new(["one", "two"]).highlight_symbol(">");
    let mut state = ListState::default().with_selected(Some(1));
    terminal
        .draw(|f| {
            let area = f.area();
            f.render_widget_ref("hdr", Rect::new(0, 0, 8, 1));
            f.render_stateful_widget_ref(&list, area, &mut state);
        })
        .unwrap();
    terminal.backend().assert_buffer_lines([" one    ", ">two    "]);
}
