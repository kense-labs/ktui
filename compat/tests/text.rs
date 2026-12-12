use ratatui::{
    layout::{Layout, Rect},
    style::{Color, Modifier, Style, Stylize, palette},
    text::{Line, Masked, Span, Text, ToText},
};
use std::borrow::Cow;

#[test]
fn borrowed_text_and_line_endings() {
    let input = String::from("甲\r\n乙\n");
    let text = Text::raw(&input);
    assert_eq!(text.height(), 2);
    assert!(matches!(
        text.lines[0].spans[0].content,
        Cow::Borrowed("甲")
    ));
    let owned = text.into_owned();
    drop(input);
    assert_eq!(owned.to_string(), "甲\n乙");
    assert_eq!("".to_text().height(), 1);
    let line = Line::from(Span::raw("x\r\ny\n"));
    assert_eq!(line.to_string(), "xy");
    assert_eq!(String::from(line), "x\r\ny\n");
}

#[test]
fn grapheme_styles_and_controls() {
    let s = Span::raw("e\u{301}👩🏽‍💻\r\n\t界").red().under_dashed();
    assert_eq!(s.width(), 7);
    let l = Line::from(s).on_cyan().bold();
    let gs: Vec<_> = l
        .styled_graphemes(Style::new().yellow().underlined())
        .collect();
    assert_eq!(
        gs.iter().map(|g| g.symbol).collect::<Vec<_>>(),
        ["e\u{301}", "👩🏽‍💻", "界"]
    );
    assert_eq!(
        gs[0].style,
        Style::new().red().on_cyan().bold().under_dashed()
    );
    assert_eq!(Text::from(l).width(), 7);
}

#[test]
fn mask_and_record_roundtrip() {
    let secret = Masked::new("例x", '*');
    assert_eq!(secret.to_string(), "**");
    assert!(!format!("{secret:?}").contains("例x"));
    let style = Style::new()
        .fg(palette::material::RED.c500)
        .bg(palette::tailwind::SLATE.c950)
        .add_modifier(Modifier::ALL_UNDERLINES | Modifier::BOLD);
    assert_eq!(style.fg, Some(Color::Rgb(244, 67, 54)));
    assert!(style.has_modifier(Modifier::UNDERLINED));
    assert!(!style.has_modifier(Modifier::empty()));
    assert_eq!(Style::from_bytes(&style.to_bytes()), Some(style));
    assert_eq!(Style::from_bytes(&style.to_bytes()[..15]), None);
}

#[test]
fn text_and_layout_share_one_runtime() {
    std::thread::scope(|s| {
        for thread in 0..4 {
            s.spawn(move || {
                for width in 10..26 {
                    let area = Rect::new(thread, 0, width, 1);
                    let text = Span::raw("👋🏾你好");
                    assert_eq!(text.width(), 6);
                    assert_eq!(text.styled_graphemes(Color::Green).count(), 3);
                    let [left, right] = Layout::horizontal([6, width - 6]).areas(area);
                    assert_eq!(left.right(), right.left());
                }
            });
        }
    });
}

#[cfg(feature = "anstyle")]
#[test]
fn native_style_conversion() {
    let base = Style::new().blue().on_white().bold();
    let native = anstyle::Style::from(base);
    assert_eq!(Style::from(native), base);
}

#[cfg(feature = "macros")]
#[test]
fn macro_constructors() {
    use ratatui::layout::Constraint::*;
    use ratatui::macros::{constraints, line, span, text, vertical};
    let cs = constraints![== 2, == 30 %, == 1 / 3, >= 4, <= 8, *= 1,];
    assert_eq!(
        cs,
        [
            Length(2),
            Percentage(30),
            Ratio(1, 3),
            Min(4),
            Max(8),
            Fill(1)
        ]
    );
    assert_eq!(vertical![*= 1;3], Layout::vertical([Fill(1); 3]));
    let n = 3;
    let body = text!(Style::new().bold()=>line![span!(Color::Red=>"值 {n}"),"✓"],line![".";3]);
    assert_eq!(body.to_string(), "值 3✓\n...");
    assert_eq!(body.lines[0].spans[0].style.fg, Some(Color::Red));
}
