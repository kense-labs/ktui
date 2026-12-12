use ratatui::layout::{Layout, Rect};
#[test]
fn basic() {
    let [a, b] = Layout::horizontal([2, 3]).areas(Rect::new(0, 0, 10, 5));
    assert_eq!(a.width, 2);
    assert_eq!(b.x, 2);
}

use ratatui::layout::{Constraint::*, Direction, Flex, Margin, Offset, Position, Size, Spacing};
#[cfg(feature = "layout-cache")]
use std::{num::NonZeroUsize, rc::Rc};

#[test]
#[cfg(feature = "layout-cache")]
fn cache_eviction_and_owned_results() {
    Layout::init_cache(NonZeroUsize::new(1).unwrap());
    let spec = Layout::vertical([Length(2), Fill(1)]).margin(1);
    let area = Rect::new(1, 2, 20, 10);
    let (a, g) = spec.split_with_spacers(area);
    assert!(Rc::ptr_eq(&a, &spec.split(area)));
    assert!(Rc::ptr_eq(&g, &spec.split_with_spacers(area).1));
    assert_eq!(spec.clone().spacing(1).areas::<2>(area)[1].height, 5);
    assert!(!Rc::ptr_eq(&a, &spec.split(area)));
    assert_eq!(&*a, &[Rect::new(2, 3, 18, 2), Rect::new(2, 5, 18, 6)]);
    assert_eq!(spec.spacers::<3>(area), *g);
    assert!(area.try_layout::<3>(&spec).is_err());
    assert_eq!(area.layout_vec(&spec), *a);
}

#[test]
fn geometry_and_extremes() {
    let r = Rect::new(10, 20, 7, 5);
    assert_eq!(r + Offset::MIN, Rect::new(0, 0, 7, 5));
    assert_eq!(r - Offset::MIN, Rect::new(65528, 65530, 7, 5));
    assert_eq!(r.positions().last(), Some(Position::new(16, 24)));
    assert_eq!(r.columns().next_back(), Some(Rect::new(16, 20, 1, 5)));
    assert_eq!(r.rows().next(), Some(Rect::new(10, 20, 7, 1)));
    assert_eq!(r.inner(Margin::new(2, 1)).outer(Margin::new(2, 1)), r);
    assert_eq!(r.centered(Length(3), Length(1)), Rect::new(12, 22, 3, 1));
    assert_eq!(Rect::from(Size::MAX).area(), 65535 * 65535);
    assert_eq!(
        Layout::horizontal([Ratio(u32::MAX, u32::MAX)]).split(r)[0],
        r
    );
    assert_eq!(Layout::default().split_with_spacers(r).1.as_ref(), &[r]);
    assert_eq!(Spacing::from(i32::MIN), Spacing::Overlap(32768));
    assert_eq!(Spacing::from(i32::MAX), Spacing::Space(32767));
}

#[test]
fn concurrent_callers() {
    std::thread::scope(|scope| {
        for id in 0..8 {
            scope.spawn(move || {
                for width in 32..64 {
                    let area = Rect::new(id, 3, width, 9);
                    let layout = Layout::default()
                        .direction(Direction::Horizontal)
                        .constraints([Length(id), Fill(1)])
                        .flex(Flex::Start)
                        .spacing(1);
                    let [a, b] = area.layout(&layout);
                    assert_eq!(a.width, id);
                    assert_eq!(b.x, 2 * id + 1);
                    assert_eq!(b.right(), area.right());
                }
            });
        }
    });
}

#[test]
fn large_around() {
    let mut cs = vec![Length(1); 256];
    cs[..4].copy_from_slice(&[Min(6), Length(9), Min(2), Min(1)]);
    cs[255] = Length(9);
    let r = Layout::horizontal(&cs)
        .spacing(1)
        .flex(Flex::SpaceAround)
        .split(Rect::new(0, 0, 525, 1));
    assert_eq!((r[1].width, r[255].width), (6, 3));
}

#[test]
fn named_modes_and_constraint_conversions() {
    assert_eq!("SpaceEvenly".parse::<Flex>().unwrap(), Flex::SpaceEvenly);
    assert!("Vertical".parse::<Direction>().unwrap().perpendicular() == Direction::Horizontal);
    assert!(Flex::SpaceBetween.is_space_between());
    assert!(Ratio(1, 2).is_ratio());
    assert_eq!(Length(8).as_ref(), &Length(8));
    assert_eq!(
        ratatui::layout::Constraint::from_fills([1, 2]),
        [Fill(1), Fill(2)]
    );
}
