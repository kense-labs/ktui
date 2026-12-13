// This source is compiled unmodified with each Cargo dependency.
use ratatui::layout::{Constraint::*, Direction::*, Flex::*, Layout, Margin, Offset, Rect};

fn main() {
    style_and_text();
    palette_and_records();
    swatches();
    macro_client();
    unicode_cases();
    buffer_cases();
    widget_cases();
    block_cases();
    indicator_cases();
    paragraph_cases();
    collection_cases();
    scrollbar_cases();
    table_cases();
    row_cases();
    barchart_cases();
    branding_cases();
    canvas_cases();
    chart_cases();
    terminal_cases();
    collection_navigation::main();
    collection_windows::main();
    for axis in [Horizontal, Vertical] {
        for flex in [
            Start,
            End,
            Center,
            SpaceBetween,
            SpaceAround,
            SpaceEvenly,
            Legacy,
        ] {
            for gap in [-1, 0, 2] {
                for size in [0, 1, 19, 36, 73, 120] {
                    let area = Rect::new(3, 7, size, size);
                    for cs in [
                        [Length(2), Length(3), Length(4)],
                        [Min(2), Length(1), Fill(2)],
                        [Ratio(1, 3), Percentage(20), Fill(1)],
                        [Max(5), Length(3), Min(1)],
                        [Fill(3), Fill(2), Fill(1)],
                    ] {
                        let layout = Layout::new(axis, cs)
                            .flex(flex)
                            .spacing(gap)
                            .horizontal_margin(1)
                            .vertical_margin(2);
                        let panes = layout.areas::<3>(area);
                        let gaps = layout.spacers::<4>(area);
                        assert_eq!(area.try_layout::<3>(&layout).unwrap(), panes);
                        assert_eq!(area.layout_vec(&layout), panes);
                        assert!(layout.try_areas::<4>(area).is_err());
                        println!("{axis:?} {flex:?} {gap} {size} {cs:?} {panes:?} {gaps:?}");
                    }
                }
            }
        }
    }
    for r in [
        Rect::ZERO,
        Rect::new(3, 1, 9, 7),
        Rect::new(65531, 65532, 8, 9),
        Rect::MAX,
    ] {
        for m in [0, 2, 32768, 65535] {
            let margin = Margin::new(m, m);
            println!(
                "{} {} {} {} {}",
                r,
                r.inner(margin),
                r.outer(margin),
                r + Offset::MAX,
                r - Offset::MIN
            );
        }
    }
}

fn style_and_text() {
    use ratatui::style::{Color, Modifier, Style, Stylize};
    use ratatui::text::{Line, Masked, Span, Text};
    const BASE: Style = Style::new().on_light_blue().italic().under_dotted();
    for i in 0..8192u32 {
        let mask = |n: u32| Modifier::from_bits_retain((n % 8192) as u16);
        let a = Style {
            add_modifier: mask(i),
            sub_modifier: mask(i * 97 + 3),
            ..Style::new()
        };
        let b = Style {
            add_modifier: mask(i * 113 + 1),
            sub_modifier: mask(i * 17 + 7),
            ..Style::new()
        };
        let p = a.patch(b);
        let r = a.remove_modifier(b.add_modifier);
        let m = a.add_modifier(b.sub_modifier);
        println!(
            "mask {i} {} {} {} {} {} {} {}",
            p.add_modifier.bits(),
            p.sub_modifier.bits(),
            r.add_modifier.bits(),
            r.sub_modifier.bits(),
            m.add_modifier.bits(),
            m.sub_modifier.bits(),
            a.has_modifier(b.add_modifier)
        );
    }
    for s in [
        "reset",
        "bright-red",
        "grey",
        "dark_grey",
        "Light Silver",
        "#F0aE22",
        "255",
        "+42",
        "256",
        "#123",
        "💡",
        "orange",
    ] {
        println!("color {s} {:?}", s.parse::<Color>().map(|c| c.to_string()));
    }
    for s in [
        "",
        "a",
        "中文",
        "👩🏽‍💻",
        "e\u{301}",
        "🇨🇳",
        "❤\u{fe0f}",
        "👨‍👩‍👧‍👦",
        "\t\r\nhi\n",
        "\u{200b}\u{a0} ",
        "가",
        "नमस्ते",
        "a\0b",
        "1️⃣",
        "👩🏽‍💻中文e\u{301}",
        "a\r\nb\n",
    ] {
        let span = Span::styled(s, BASE).yellow().bold().under_curled();
        let line = Line::from(vec!["→".red(), span.clone(), 42.green()])
            .centered()
            .on_black();
        let mut t = Text::styled(s, Color::Cyan).right_aligned();
        t.push_line(line.clone());
        t.push_span("!".italic());
        let borrowed = Text::from(&t);
        assert_eq!(borrowed.clone().into_owned(), t);
        assert_eq!(String::from(line.clone()), format!("→{s}42"));
        let gs: Vec<_> = line
            .styled_graphemes(Style::new().dim())
            .map(|g| {
                (
                    g.symbol,
                    g.is_whitespace(),
                    g.style.fg,
                    g.style.bg,
                    g.style.add_modifier.bits(),
                    g.style.sub_modifier.bits(),
                )
            })
            .collect();
        println!(
            "text {s:?} {t:?} {} {} {} {} {:?} {:?} {:?}",
            span.width(),
            line.width(),
            t.width(),
            t.height(),
            gs,
            t.to_string(),
            Masked::new(s, '*').value()
        );
    }
}

fn palette_and_records() {
    use palette::{Hsl, Hsluv, LinSrgb, Srgb};
    use ratatui::style::{Color, Modifier, Style};
    for c in [
        Color::from_hsl(Hsl::new(-240., 0.5, 0.75)),
        Color::from_hsluv(Hsluv::new(120., 50., 75.)),
        Color::from(Srgb::new(0.2f32, 0.4, 0.8)),
        Color::from(LinSrgb::new(0.2f64, 0.4, 0.8)),
    ] {
        println!("converted {c}");
    }
    for s in [
        Style::new(),
        Style::reset(),
        Style::new()
            .green()
            .on_yellow()
            .under_curled()
            .underline_color(Color::Red),
        Style::new()
            .fg(Color::Rgb(2, 5, 8))
            .bg(Color::Indexed(48))
            .remove_modifier(Modifier::BOLD),
    ] {
        let json = serde_json::to_string(&s).unwrap();
        let back: Style = serde_json::from_str(&json).unwrap();
        assert_eq!(back, s);
        println!("record {json} {s:?}");
    }
}

fn macro_client() {
    use ratatui::macros::{constraint, constraints, horizontal, line, span, text, vertical};
    use ratatui::style::{Style, Stylize};
    let n = 3;
    let area = Rect::new(1, 2, 100, 36);
    let cs = constraints![== n+1, == 25 %, == 1 / 5, >= 2, <= 4, *= 1];
    assert_eq!(cs[1], constraint!(==25%));
    let h = horizontal![== n+1, == 25 %, == 1 / 5, >= 2, <= 4, *= 1];
    assert_eq!(h, Layout::horizontal(cs));
    println!(
        "macro {:?} {:?}",
        h.split(area),
        vertical![*= 1; 3].split(area)
    );
    let title = span!(Style::new().red() => "第 {n} 项");
    let row = line!(Style::new().bold()=>title,"✓".green(),span!(" {}",n));
    let body = text!(Style::new().underlined()=>row,line!["-";3],line![]);
    let repeats = text!["abc";2];
    println!(
        "macro {:?} {} {} {:?}",
        body.to_string(),
        body.width(),
        body.height(),
        repeats.to_string()
    );
}

fn unicode_cases() {
    use ratatui::{style::Style, text::Span};
    for cp in 0x1780..=0x17af {
        let s = format!("ក្{}", char::from_u32(cp).unwrap());
        let span = Span::raw(s);
        println!("coeng {cp:X} {}", span.width());
    }
    for s in ["👶\u{308}‍👶‍👶", "👶🏿‍👶🏿", "👶\u{308}🏿", "👶‍👶\u{308}‍👶"]
    {
        println!("emoji {s:?} {}", Span::raw(s).width());
    }
    for encoded in include_str!("clusters.txt").lines() {
        let bytes = encoded
            .as_bytes()
            .chunks_exact(2)
            .map(|pair| u8::from_str_radix(std::str::from_utf8(pair).unwrap(), 16).unwrap())
            .collect();
        let span = Span::raw(String::from_utf8(bytes).unwrap());
        let visible: Vec<_> = span
            .styled_graphemes(Style::new())
            .map(|g| g.symbol.len())
            .collect();
        println!("cluster {encoded} {} {visible:?}", span.width());
    }
}

#[allow(deprecated)]
fn buffer_cases() {
    use ratatui::{
        buffer::{Buffer, Cell, CellDiffOption::*, CellWidth},
        style::{Color, Style},
        symbols::merge::MergeStrategy,
    };
    let modes = [
        Default::default(),
        Skip,
        AlwaysUpdate,
        ForcedWidth(3.try_into().unwrap()),
    ];
    let examples = [
        " ",
        "a",
        "界",
        "e\u{301}",
        "❤️",
        "abc",
        "",
        "👩‍👩‍👧‍👧👩‍👩‍👧‍👧",
        "\u{301}",
        "👨🏿‍❤️‍💋‍👨🏿",
    ];
    for s in examples {
        for t in examples {
            for p in modes {
                for q in modes {
                    let mut a = Buffer::empty(Rect::new(3, 4, 5, 2));
                    a.set_string(3, 4, ".1234", Color::Blue);
                    let mut b = a.clone();
                    a[(3, 4)].set_symbol(s).set_diff_option(p);
                    b[(3, 4)].set_symbol(t).set_diff_option(q);
                    b[(5, 4)].set_style(Style::new().bg(Color::Yellow));
                    println!(
                        "{s:?} {t:?} {p:?} {q:?} {} {} {:?}",
                        a[(3, 4)].cell_width(),
                        b[(3, 4)].cell_width(),
                        a.diff_iter(&b).map(|(x, y, _)| (x, y)).collect::<Vec<_>>()
                    );
                }
            }
        }
        for width in 0..=6 {
            let mut buf = Buffer::filled(Rect::new(3, 4, 6, 1), Cell::new("-"));
            let end = buf.set_stringn(3, 4, format!("{s}\r\n界x"), width, Color::Red);
            println!(
                "{end:?} {:?} {}",
                format!("{buf:?}"),
                serde_json::to_string(&buf).unwrap()
            );
        }
    }
    let mut symbols: Vec<_> = ('─'..='╿').map(|c| c.to_string()).collect();
    symbols.extend(["", "x", "──", " "].map(String::from));
    for mode in [
        MergeStrategy::Replace,
        MergeStrategy::Exact,
        MergeStrategy::Fuzzy,
    ] {
        for a in &symbols {
            println!(
                "{mode:?} {a:?} {:?}",
                symbols.iter().map(|b| mode.merge(a, b)).collect::<Vec<_>>()
            );
        }
    }
}

fn widget_cases() {
    use ratatui::{
        prelude::*,
        widgets::{Clear, Fill, StatefulWidgetRef, WidgetRef},
    };
    struct Stamp;
    impl StatefulWidget for &Stamp {
        type State = [u8];
        fn render(self, r: Rect, b: &mut Buffer, state: &mut [u8]) {
            state[0] += 1;
            format!("{}", state[0]).render(r, b)
        }
    }
    let stamp: &dyn StatefulWidgetRef<State = [u8]> = &&Stamp;
    let mut state = [0];
    for s in [
        "a",
        "界",
        "\u{301}x",
        "x\u{200b}",
        "ab界d",
        "❤️·",
        "\r\nt",
        "👨🏿‍❤️‍💋‍👨🏿",
        "",
        "क्षि",
    ] {
        for align in [Alignment::Left, Alignment::Center, Alignment::Right] {
            for x in [1, 4] {
                for width in 0..=6 {
                    let area = Rect::new(x, 2, width, 3);
                    let mut buf = Buffer::empty(Rect::new(3, 3, 6, 2));
                    Fill::new(".").on_blue().render(buf.area, &mut buf);
                    let a = Span::raw(s).bold().red();
                    let line = Line::from(vec!["=".into(), a.clone(), "z".into()]).on_green();
                    let text =
                        Text::from(vec![line.clone(), Line::from(a.clone()).right_aligned()])
                            .alignment(align)
                            .italic();
                    let aligned = line.alignment(align);
                    for w in [&(&a) as &dyn WidgetRef, &&aligned, &&text] {
                        let mut temp = buf.clone();
                        w.render_ref(area, &mut temp);
                        println!("{}", serde_json::to_string(&temp).unwrap());
                    }
                    Some(s).render(area, &mut buf);
                    Clear.render(Rect::new(4, 3, width, 1), &mut buf);
                    state[0] = 0;
                    stamp.render_ref(Rect::new(6, 4, 1, 1), &mut buf, &mut state);
                    println!("{}", serde_json::to_string(&buf).unwrap());
                }
            }
        }
    }
}

fn block_cases() {
    use ratatui::{
        border,
        layout::Offset,
        prelude::*,
        symbols::merge::MergeStrategy,
        widgets::{Block, BorderType::*, Borders, Padding, Shadow, TitlePosition, dimmed},
    };
    const SIDES: Borders = border!(LEFT, RIGHT);
    for kind in [
        Plain,
        Rounded,
        Double,
        Thick,
        LightDoubleDashed,
        HeavyDoubleDashed,
        LightTripleDashed,
        HeavyTripleDashed,
        LightQuadrupleDashed,
        HeavyQuadrupleDashed,
        QuadrantInside,
        QuadrantOutside,
    ] {
        for mask in 0..16 {
            let sides = Borders::from_bits_retain(mask);
            for (width, height) in [(0, 0), (1, 1), (3, 2), (5, 3), (8, 3), (12, 4)] {
                for titles in [false, true] {
                    let r = Rect::new(2, 2, width, height);
                    let mut buf = Buffer::empty(Rect::new(1, 1, 12, 5));
                    let mut block = Block::new()
                        .borders(sides)
                        .border_type(kind)
                        .border_style(Color::Cyan)
                        .on_blue()
                        .padding(Padding::new(1, 2, 0, 1));
                    if titles {
                        block = block
                            .title("a")
                            .title_top(Line::from("中b").centered())
                            .title_top(Line::from("xy").centered())
                            .title_bottom(Line::from("abc界").right_aligned())
                            .title("zt")
                            .title_position(TitlePosition::Bottom)
                            .title_style(Color::Yellow)
                            .shadow(Shadow::custom(dimmed()).offset(Offset::new(-1, 1)).red());
                    } else {
                        Block::new()
                            .borders(SIDES)
                            .render(Rect::new(3, 1, 2, 5), &mut buf);
                        block = block
                            .merge_borders(if mask % 2 == 0 {
                                MergeStrategy::Exact
                            } else {
                                MergeStrategy::Fuzzy
                            })
                            .shadow(Shadow::medium_shade().green());
                    }
                    (&block).render(r, &mut buf);
                    println!(
                        "{kind} {sides:?} {:?} {:?} {:?} {}",
                        block.horizontal_space(),
                        block.vertical_space(),
                        Some(block).inner_if_some(r),
                        serde_json::to_string(&buf).unwrap()
                    );
                }
            }
        }
    }
}

fn indicator_cases() {
    use ratatui::{
        prelude::*,
        symbols::{self, Marker::*},
        widgets::{
            Block as FrameBlock, Gauge, LineGauge, RenderDirection::*, Sparkline, SparklineBar,
        },
    };
    println!(
        "{:?} {:?} {:?} {:?}",
        symbols::pixel::QUADRANTS,
        symbols::pixel::SEXTANTS,
        symbols::pixel::OCTANTS,
        symbols::braille::BRAILLE
    );
    for w in [0, 1, 2, 4, 6, 9, 12] {
        for h in [1, 2, 4] {
            let area = Rect::new(1, 2, w, h);
            let mut base = Buffer::empty(Rect::new(2, 2, 10, 4));
            base.set_style(base.area, Style::new().on_blue().bold());
            let draw = |widget: &dyn ratatui::widgets::WidgetRef| {
                let mut b = base.clone();
                widget.render_ref(area, &mut b);
                println!("{}", serde_json::to_string(&b).unwrap());
            };
            for ratio in [0., 0.005, 0.125, 0.33, 0.5, 0.875, 0.999, 1.] {
                for custom in [false, true] {
                    let mut g = Gauge::default()
                        .ratio(ratio)
                        .gauge_style(Style::new().green().on_red())
                        .use_unicode(custom);
                    let mut l = LineGauge::default()
                        .ratio(ratio)
                        .filled_style(Color::Green)
                        .unfilled_style(Color::Red);
                    if custom {
                        g = g.label(Span::raw("界").cyan());
                        l = l
                            .label("x")
                            .filled_symbol("#")
                            .unfilled_symbol(".")
                            .block(FrameBlock::bordered());
                    }
                    draw(&&g);
                    draw(&&l);
                }
            }
            for marker in [
                Dot,
                Block,
                Bar,
                Braille,
                HalfBlock,
                Quadrant,
                Sextant,
                Octant,
                Custom('*'),
            ] {
                for direction in [LeftToRight, RightToLeft] {
                    for max in [None, Some(0), Some(13)] {
                        let mut spark = Sparkline::default()
                            .data(
                                [
                                    Some(3),
                                    Some(7),
                                    None,
                                    None,
                                    Some(u64::MAX),
                                    Some(0),
                                    Some(12),
                                ]
                                .into_iter()
                                .enumerate()
                                .map(|(i, value)| {
                                    SparklineBar::from(value).style(if i % 2 == 0 {
                                        Style::new().red()
                                    } else {
                                        Style::new().green()
                                    })
                                }),
                            )
                            .marker(marker)
                            .direction(direction)
                            .absent_value_symbol("!")
                            .absent_value_style(Color::Yellow);
                        if let Some(m) = max {
                            spark = spark.max(m);
                        }
                        draw(&&spark);
                    }
                }
            }
        }
    }
}

fn paragraph_cases() {
    use ratatui::{
        prelude::*,
        widgets::{Block, Paragraph, Wrap},
    };
    for input in [
        "",
        "abc def ghij",
        "a  b c",
        "    ",
        "  abc  ",
        "a\u{a0}b\u{200b}c",
        "界a界",
        "🧑🏽‍🚒 ab",
        "a\n\nb\n",
        "\u{301}  a\tbc",
    ] {
        for width in [0, 1, 2, 3, 5, 8] {
            for align in [Alignment::Left, Alignment::Right, Alignment::Center] {
                for wrap in [None, Some(false), Some(true)] {
                    for (v, h, boxed) in [(0, 0, false), (1, 2, false), (0, 1, true), (2, 0, true)]
                    {
                        let mut text = Text::raw(input).italic();
                        text.push_line(
                            Line::from(vec![Span::raw(" hi ").red(), Span::raw("界!").green()])
                                .right_aligned(),
                        );
                        let mut p = Paragraph::new(text)
                            .alignment(align)
                            .scroll((v, h))
                            .on_blue();
                        if let Some(trim) = wrap {
                            p = p.wrap(Wrap { trim })
                        }
                        if boxed {
                            p = p.block(Block::bordered().title("a"))
                        }
                        let area = Rect::new(1, 1, width, 5);
                        let mut b = Buffer::filled(area, ratatui::buffer::Cell::new("."));
                        (&p).render(area, &mut b);
                        println!(
                            "{input:?} {width} {align:?} {wrap:?} {v} {h} {boxed} {} {} {}",
                            p.line_count(width),
                            p.line_width(),
                            serde_json::to_string(&b).unwrap()
                        );
                    }
                }
            }
        }
    }
}

fn collection_cases() {
    use ratatui::{
        prelude::*,
        widgets::{
            List, ListDirection::*, ListHighlightSpacing::*, ListItem, ListState, SelectionMode,
            Tabs,
        },
    };
    for dir in [TopToBottom, BottomToTop] {
        for spacing in [Always, WhenSelected, Never] {
            for height in [0, 1, 2, 4, 7] {
                for selected in [None, Some(0), Some(1), Some(4), Some(99)] {
                    for padding in [0, 1, 5] {
                        for offset in [0, 3] {
                            let list = List::new([
                                ListItem::new("a\nb").italic(),
                                ListItem::new("2"),
                                ListItem::new("中\n3\n4"),
                                ListItem::new("abc"),
                                ListItem::new("hey\nyou"),
                            ])
                            .highlight_spacing(spacing.clone())
                            .highlight_style(Style::new().on_red())
                            .highlight_symbol(Line::from("界").green())
                            .scroll_padding(padding)
                            .direction(dir)
                            .repeat_highlight_symbol(offset != 0);
                            let mut state = ListState::default()
                                .with_offset(offset)
                                .with_selected(selected);
                            let mut b = Buffer::empty(Rect::new(2, 1, 6, height));
                            StatefulWidget::render(&list, b.area, &mut b, &mut state);
                            println!(
                                "{dir:?} {spacing:?} {height} {selected:?} {padding} {offset} {state:?} {}",
                                serde_json::to_string(&b).unwrap()
                            );
                        }
                    }
                }
            }
        }
    }
    for mode in [SelectionMode::Clamp, SelectionMode::Wrap] {
        for count in [None, Some(0), Some(1), Some(7), Some(usize::MAX)] {
            for sel in [None, Some(0), Some(5), Some(usize::MAX)] {
                let mut s = ListState::default()
                    .with_selection_mode(mode)
                    .with_item_count(count)
                    .with_selected(sel)
                    .with_offset(2);
                let mut states = vec![s];
                s.select_next();
                states.push(s);
                s.scroll_down_by(65535);
                states.push(s);
                s.select_previous();
                states.push(s);
                s.scroll_up_by(65535);
                states.push(s);
                s.follow_last();
                states.push(s);
                println!("{states:?} {}", serde_json::to_string(&states).unwrap());
            }
        }
    }
    for selected in [None, Some(0), Some(1), Some(9)] {
        for width in 0..13 {
            let mut b = Buffer::empty(Rect::new(0, 0, width, 1));
            Tabs::new(["ab", "界", "cd"])
                .select(selected)
                .divider("◆")
                .padding("<", ">")
                .render(b.area, &mut b);
            println!("{}", serde_json::to_string(&b).unwrap());
        }
    }
}

fn scrollbar_cases() {
    use ratatui::{
        prelude::*,
        widgets::{Scrollbar, ScrollbarOrientation::*, ScrollbarState},
    };
    for side in [VerticalLeft, VerticalRight, HorizontalTop, HorizontalBottom] {
        for size in [0, 1, 2, 3, 6, 11] {
            for (n, v) in [
                (0, 0),
                (1, 0),
                (10, 3),
                (5, 7),
                (usize::MAX, usize::MAX - 2),
            ] {
                for pos in [0, 3, usize::MAX] {
                    for arrows in [false, true] {
                        let area = if side.is_vertical() {
                            Rect::new(1, 1, 2, size)
                        } else {
                            Rect::new(1, 1, size, 2)
                        };
                        let mut b = Buffer::filled(area, ratatui::buffer::Cell::new("."));
                        let mut bar = Scrollbar::new(side.clone())
                            .style(Color::Yellow)
                            .thumb_style(Color::Green);
                        if !arrows {
                            bar = bar.begin_symbol(None).end_symbol(None).track_symbol(None)
                        }
                        let mut s = ScrollbarState::new(n)
                            .position(pos)
                            .viewport_content_length(v);
                        bar.render(area, &mut b, &mut s);
                        s.next();
                        let next = s.get_position();
                        s.prev();
                        println!(
                            "{side} {size} {n} {v} {pos} {arrows} {next} {s:?} {} {} {}",
                            s.is_at_start(),
                            s.is_at_end(),
                            serde_json::to_string(&b).unwrap()
                        );
                    }
                }
            }
        }
    }
}

fn table_cases() {
    use ratatui::{
        prelude::*,
        widgets::{Cell, Row, Table, TableHighlightSpacing, TableState},
    };
    for width in [1, 3, 6, 10, 16] {
        for height in [1, 2, 3, 5, 9] {
            for selected in [None, Some((0, 1)), Some((2, 2)), Some((99, 99))] {
                for config in 0..4 {
                    for span in [0, 1, 2] {
                        for offset in [0, 2] {
                            let mut table = Table::default()
                                .rows([
                                    Row::new([
                                        Cell::new("abcdef").column_span(span).red(),
                                        Cell::new("界").bold(),
                                        Cell::new("!"),
                                    ]),
                                    Row::new(["a\nb", "cd", "e"]).height(2).bottom_margin(1),
                                    Row::new(["三", "four", "end"]).top_margin(1).blue(),
                                    Row::new(["-", "x", "?"]),
                                ])
                                .highlight_symbol(">")
                                .scroll_padding(offset)
                                .row_highlight_style(Style::new().on_blue())
                                .column_highlight_style(Style::new().yellow())
                                .cell_highlight_style(Style::new().bold().on_red());
                            if config % 2 == 1 {
                                table = table
                                    .header(Row::new(["#", "A", "B"]).green())
                                    .footer(Row::new(["z", "y", "x"]).italic());
                            }
                            if config >= 2 {
                                table = table
                                    .widths([Length(2), Fill(1), Length(3)])
                                    .highlight_spacing(TableHighlightSpacing::Always);
                            }
                            let mut state = TableState::new()
                                .with_offset(offset)
                                .with_selected_cell(selected);
                            let mut b = Buffer::empty(Rect::new(2, 1, width, height));
                            StatefulWidget::render(&table, b.area, &mut b, &mut state);
                            println!(
                                "{width} {height} {selected:?} {config} {span} {offset} {state:?} {}",
                                serde_json::to_string(&b).unwrap()
                            );
                        }
                    }
                }
            }
        }
    }
}

// The pinned upstream row! resolves this absolute crate path. Point it
// at the very same widget types exported by the dependency under test.
extern crate self as ratatui_widgets;
pub mod table {
    pub use ratatui::widgets::{Cell, Row};
}
fn row_cases() {
    use ratatui::{macros::row, prelude::*};
    let cells = [
        row![],
        row!["a";3],
        row![
            "a",
            Span::raw("中").red(),
            table::Cell::new("z").column_span(2),
        ],
    ];
    println!("{cells:?}");
}

fn barchart_cases() {
    use ratatui::{
        prelude::*,
        symbols,
        widgets::{Bar, BarChart, BarGroup, Block},
    };
    for dir in [Direction::Vertical, Direction::Horizontal] {
        for bw in [1, 3, 5] {
            for gap in [0, 1] {
                for max in [None, Some(8)] {
                    for (w, h) in [(1, 1), (4, 3), (9, 5), (16, 4), (20, 7), (12, 8)] {
                        let mut chart = BarChart::grouped([
                            BarGroup::with_label(
                                Line::from("G1").centered(),
                                [
                                    Bar::with_label("A", 0).red(),
                                    Bar::with_label("界", 3).text_value("中!").value_style(Style::new().bold()),
                                    Bar::with_label("B", 7).green(),
                                ],
                            ),
                            BarGroup::with_label(
                                Line::from("G2").right_aligned(),
                                [Bar::with_label("C", 10).blue()],
                            ),
                        ])
                        .block(Block::bordered().title("BC"))
                        .direction(dir)
                        .bar_width(bw)
                        .bar_gap(gap)
                        .group_gap(2)
                        .bar_set(if bw == 3 { symbols::bar::THREE_LEVELS } else { symbols::bar::NINE_LEVELS })
                        .bar_style(Style::new().yellow())
                        .value_style(Style::new().on_black())
                        .label_style(Style::new().cyan());
                        if let Some(m) = max {
                            chart = chart.max(m);
                        }
                        let mut b = Buffer::empty(Rect::new(1, 2, w, h));
                        (&chart).render(b.area, &mut b);
                        println!(
                            "bc {dir:?} {bw} {gap} {max:?} {w}x{h} {}",
                            serde_json::to_string(&b).unwrap()
                        );
                    }
                }
            }
        }
    }
}

fn branding_cases() {
    use ratatui::{
        prelude::*,
        widgets::{MascotEyeColor, RatatuiLogo, RatatuiLogoSize, RatatuiMascot},
    };
    for size in [RatatuiLogoSize::Tiny, RatatuiLogoSize::Small] {
        for (w, h) in [(1, 1), (8, 1), (15, 2), (27, 2), (30, 4), (0, 2)] {
            let mut b = Buffer::empty(Rect::new(2, 1, w, h));
            RatatuiLogo::new(size).render(b.area, &mut b);
            println!("logo {size:?} {w}x{h} {}", serde_json::to_string(&b).unwrap());
        }
    }
    for eye in [MascotEyeColor::Default, MascotEyeColor::Red] {
        for (w, h) in [(1, 1), (10, 5), (20, 10), (32, 16), (35, 18), (0, 0)] {
            let mut b = Buffer::empty(Rect::new(1, 1, w, h));
            RatatuiMascot::new().set_eye(eye).render(b.area, &mut b);
            println!("mascot {eye:?} {w}x{h} {}", serde_json::to_string(&b).unwrap());
        }
    }
}

fn canvas_cases() {
    use ratatui::{
        prelude::*,
        symbols::Marker,
        widgets::{
            Block,
            canvas::{Area, Canvas, Circle, FilledLine, Line as CanvasLine, Map, MapResolution, Points, Rectangle},
        },
    };
    let markers = [
        Marker::Dot,
        Marker::Block,
        Marker::Bar,
        Marker::Braille,
        Marker::HalfBlock,
        Marker::Quadrant,
        Marker::Sextant,
        Marker::Octant,
        Marker::Custom('*'),
    ];
    for marker in markers {
        for (w, h) in [(1, 1), (8, 4), (16, 8), (24, 12)] {
            let mut b = Buffer::empty(Rect::new(1, 1, w, h));
            Canvas::default()
                .block(Block::bordered())
                .background_color(Color::DarkGray)
                .marker(marker)
                .x_bounds([-10.0, 10.0])
                .y_bounds([-10.0, 10.0])
                .paint(|ctx| {
                    ctx.draw(&Map {
                        resolution: MapResolution::Low,
                        color: Color::Gray,
                    });
                    ctx.draw(&FilledLine::new(-12.0, -5.0, 12.0, 6.0, -2.0, Color::Blue));
                    ctx.layer();
                    ctx.draw(&Circle::new(1.5, -1.0, 5.5, Color::Yellow));
                    ctx.draw(&Rectangle::new(-6.0, -4.0, 10.0, 7.0, Color::Cyan));
                    ctx.draw(&Area::new(&[(-4.0, -4.0), (5.0, -2.0), (0.0, 6.0)], Color::Green, true));
                    ctx.draw(&Area::new(&[(-8.0, 2.0), (-2.0, 8.0), (2.0, 2.0)], Color::Magenta, false));
                    ctx.draw(&CanvasLine::new(-15.0, 10.0, 15.0, -10.0, Color::Red));
                    ctx.draw(&Points::new(&[(-5.0, 5.0), (0.0, 0.0), (5.0, -5.0)], Color::White));
                    ctx.print(-2.0, 3.0, Line::from("hi").bold());
                })
                .render(b.area, &mut b);
            println!("canvas {marker:?} {w}x{h} {}", serde_json::to_string(&b).unwrap());
        }
    }
}

fn chart_cases() {
    use ratatui::{
        prelude::*,
        symbols::Marker,
        widgets::{Axis, Block, Chart, Dataset, GraphType, LegendPosition},
    };
    let s1 = [(0.0, 1.0), (2.5, 4.0), (5.0, 2.0), (8.0, 5.0), (10.0, 3.0)];
    let s2 = [(0.0, 3.0), (3.0, 1.0), (7.0, 4.5), (10.0, 0.5)];
    let positions = [
        LegendPosition::Top,
        LegendPosition::TopRight,
        LegendPosition::TopLeft,
        LegendPosition::Left,
        LegendPosition::Right,
        LegendPosition::Bottom,
        LegendPosition::BottomRight,
        LegendPosition::BottomLeft,
    ];
    for gt in [GraphType::Scatter, GraphType::Line, GraphType::Bar, GraphType::Area] {
        for pos in positions {
            for (w, h) in [(10, 5), (24, 10), (36, 14)] {
                let mut b = Buffer::empty(Rect::new(1, 1, w, h));
                let chart = Chart::new(vec![
                    Dataset::default()
                        .name("one")
                        .marker(Marker::Braille)
                        .graph_type(gt)
                        .fill_to_y(1.0)
                        .style(Style::new().cyan())
                        .data(&s1),
                    Dataset::default()
                        .name("two")
                        .marker(Marker::Dot)
                        .graph_type(GraphType::Scatter)
                        .style(Style::new().red())
                        .data(&s2),
                ])
                .block(Block::bordered().title("Plot"))
                .style(Style::new().on_black())
                .x_axis(
                    Axis::default()
                        .title("X")
                        .style(Style::new().gray())
                        .bounds([0.0, 10.0])
                        .labels(["0", "5", "10"])
                        .labels_alignment(Alignment::Center),
                )
                .y_axis(
                    Axis::default()
                        .title("Y")
                        .style(Style::new().gray())
                        .bounds([0.0, 5.0])
                        .labels(["0", "2.5", "5"])
                        .labels_alignment(Alignment::Right),
                )
                .hidden_legend_constraints((Constraint::Ratio(1, 2), Constraint::Ratio(1, 2)))
                .legend_position(Some(pos));
                chart.render(b.area, &mut b);
                println!(
                    "chart {gt:?} {pos:?} {w}x{h} {}",
                    serde_json::to_string(&b).unwrap()
                );
            }
        }
    }
}

fn terminal_cases() {
    use ratatui::{
        backend::{Backend, ClearType, ScrollByRegion, TestBackend},
        prelude::*,
        widgets::{FrameExt, List, ListState},
        TerminalOptions, Viewport,
    };
    let dump = |tag: &str, t: &Terminal<TestBackend>| {
        let b = t.backend();
        println!(
            "term {tag} cur={:?} vis={} q={} s={} h={} buf={} sb={}",
            b.cursor_position(),
            b.cursor_visible(),
            b.cursor_position_query_count(),
            b.show_cursor_count(),
            b.hide_cursor_count(),
            serde_json::to_string(b.buffer()).unwrap(),
            serde_json::to_string(b.scrollback()).unwrap(),
        );
    };

    // Fullscreen lifecycle: draw, cursor, FrameExt, resize, clear (6 rows)
    let mut t = Terminal::new(TestBackend::new(8, 3)).unwrap();
    let c0 = t
        .draw(|f| {
            let area = f.area();
            f.render_widget("hello", area);
            f.set_cursor_position((3, 0));
        })
        .unwrap();
    println!("term fs-c0 {} {}", c0.count, c0.area);
    dump("fs-0", &t);
    let list = List::new(["a", "界"]).highlight_symbol(">");
    let mut ls = ListState::default().with_selected(Some(1));
    t.draw(|f| {
        let area = f.area();
        f.render_stateful_widget_ref(&list, area, &mut ls);
    })
    .unwrap();
    dump("fs-1", &t);
    t.backend_mut().resize(6, 2);
    t.draw(|f| {
        let area = f.area();
        f.render_widget_ref("wide!", area);
        f.set_cursor_position((1, 1));
    })
    .unwrap();
    dump("fs-2", &t);
    t.clear().unwrap();
    dump("fs-3", &t);
    t.backend_mut().clear_region(ClearType::UntilNewLine).unwrap();
    dump("fs-4", &t);

    // Fixed viewport lifecycle (6 rows)
    let mut tb = TestBackend::with_lines(["01234567", "abcdefgh", "ABCDEFGH", "zzzzzzzz"]);
    tb.set_cursor_position((7, 3)).unwrap();
    let mut tf = Terminal::with_options(
        tb,
        TerminalOptions {
            viewport: Viewport::Fixed(Rect::new(2, 1, 4, 2)),
        },
    )
    .unwrap();
    tf.draw(|f| {
        let a = f.area();
        f.render_widget("XY", a);
        f.set_cursor_position((a.x + 1, a.y));
    })
    .unwrap();
    dump("fx-0", &tf);
    tf.clear().unwrap();
    dump("fx-1", &tf);
    tf.resize(Rect::new(0, 2, 8, 2)).unwrap();
    dump("fx-2", &tf);
    tf.draw(|f| f.render_widget("bottom", f.area())).unwrap();
    dump("fx-3", &tf);
    tf.clear().unwrap();
    dump("fx-4", &tf);
    tf.resize(Rect::new(0, 1, 8, 1)).unwrap();
    tf.clear().unwrap();
    dump("fx-5", &tf);

    // Inline viewports: normal, bottom-anchored, full-height, zero-height, insert_before, set_viewport_height (18 rows)
    for (start_y, vh) in [(0, 2), (2, 2), (1, 4), (3, 1), (0, 0)] {
        let mut b = TestBackend::with_lines(["r00000", "r11111", "r22222", "r33333"]);
        b.set_cursor_position((0, start_y)).unwrap();
        let mut ti = Terminal::with_options(
            b,
            TerminalOptions {
                viewport: Viewport::Inline(vh),
            },
        )
        .unwrap();
        ti.draw(|f| {
            let a = f.area();
            f.render_widget("UI", a);
            if a.height > 0 {
                f.set_cursor_position((1, a.y));
            }
        })
        .unwrap();
        dump(&format!("in-{start_y}-{vh}-0"), &ti);
        ti.insert_before(2, |buf| {
            buf.set_string(0, 0, "界a", Style::new().green());
            buf.set_string(0, 1, "log2", Style::new().red());
        })
        .unwrap();
        dump(&format!("in-{start_y}-{vh}-1"), &ti);
        ti.set_viewport_height(if vh == 0 { 2 } else { 3 }).unwrap();
        ti.draw(|f| f.render_widget("next", f.area())).unwrap();
        dump(&format!("in-{start_y}-{vh}-2"), &ti);
    }

    // with_cursor_position + scroll regions (3 rows)
    let mut b = TestBackend::with_lines(["aaaa", "bbbb", "cccc", "dddd"]);
    b.scroll_region_up(0..3, 1).unwrap();
    b.scroll_region_down(1..4, 1).unwrap();
    let mut tc = Terminal::with_cursor_position(
        b,
        TerminalOptions {
            viewport: Viewport::Inline(2),
        },
        Position::new(0, 2),
    )
    .unwrap();
    dump("cp-0", &tc);
    tc.draw(|f| f.render_widget("ok", f.area())).unwrap();
    dump("cp-1", &tc);
    tc.backend_mut().resize(5, 5);
    tc.autoresize().unwrap();
    dump("cp-2", &tc);
}
