//! Shorthand constructors for layout constraints, styled text and table rows.
pub use crate::{constraint, constraints, horizontal, line, row, span, text, vertical};

#[macro_export]
macro_rules! constraint {
    (>= $v:expr) => {
        $crate::layout::Constraint::Min($v)
    };
    (<= $v:expr) => {
        $crate::layout::Constraint::Max($v)
    };
    (*= $v:expr) => {
        $crate::layout::Constraint::Fill($v)
    };
    (== $v:tt %) => {
        $crate::layout::Constraint::Percentage($v)
    };
    (== $a:tt / $b:tt) => {
        $crate::layout::Constraint::Ratio($a as u32, $b as u32)
    };
    (== $v:expr) => {
        $crate::layout::Constraint::Length($v)
    };
}

// Consume one top-level token at a time. Parenthesized expressions stay intact.
#[macro_export]
macro_rules! constraints {
    (@scan [$($list:expr,)*] [] )=>{[$($list,)*]};
    (@scan [$($list:expr,)*] [] ,)=>{[$($list,)*]};
    (@scan [] [$($current:tt)+] ; $n:expr ,)=>{[$crate::constraint!($($current)+);$n]};
    (@scan [$($list:expr,)*] [$($current:tt)+] , $($rest:tt)*)=>{
        $crate::constraints!(@scan [$($list,)* $crate::constraint!($($current)+),] [] $($rest)*)
    };
    (@scan [$($list:expr,)*] [$($current:tt)*] $token:tt $($rest:tt)*)=>{
        $crate::constraints!(@scan [$($list,)*] [$($current)* $token] $($rest)*)
    };
    (@scan $($invalid:tt)*)=>{compile_error!("invalid layout constraints")};
    ($($input:tt)+)=>{$crate::constraints!(@scan [] [] $($input)+ ,)};
}
#[macro_export]
macro_rules! horizontal {
    ($($input:tt)+)=>{$crate::layout::Layout::horizontal($crate::constraints!($($input)+))};
}
#[macro_export]
macro_rules! vertical {
    ($($input:tt)+)=>{$crate::layout::Layout::vertical($crate::constraints!($($input)+))};
}
#[macro_export]
macro_rules! span {
    ($style:expr => $($input:tt)+)=>{{let style=$style; $crate::span!($($input)+).style(style)}};
    ($style:expr ; $($input:tt)+)=>{$crate::span!($style => $($input)+)};
    ($fmt:literal $(, $($args:tt)*)?)=>{$crate::text::Span::raw(::std::format!($fmt $(, $($args)*)?))};
    ($value:expr)=>{$crate::text::Span::raw(::std::format!("{}",$value))};
}
#[macro_export]
macro_rules! line {
    ()=>{$crate::text::Line::default()};
    ($style:expr => $($input:tt)*)=>{{let style=$style; $crate::line!($($input)*).style(style)}};
    ($item:expr; $n:expr)=>{$crate::text::Line::from(::std::vec![::std::convert::Into::<$crate::text::Span>::into($item);$n])};
    ($($item:expr),+ $(,)?)=>{$crate::text::Line::from(::std::vec![$(::std::convert::Into::<$crate::text::Span>::into($item)),+])};
}
#[macro_export]
macro_rules! text {
    ()=>{$crate::text::Text::default()};
    ($style:expr => $($input:tt)*)=>{{let style=$style; $crate::text!($($input)*).style(style)}};
    ($item:expr; $n:expr)=>{$crate::text::Text::from(::std::vec![::std::convert::Into::<$crate::text::Line>::into($item);$n])};
    ($($item:expr),+ $(,)?)=>{$crate::text::Text::from(::std::vec![$(::std::convert::Into::<$crate::text::Line>::into($item)),+])};
}

/// Construct a table row from heterogeneous cells or a repeated value.
#[macro_export]
macro_rules! row {
    () => { $crate::widgets::Row::default() };
    ($value:expr; $count:expr) => {
        $crate::widgets::Row::new(::std::vec![$crate::widgets::Cell::from($value); $count])
    };
    ($($value:expr),+ $(,)?) => {
        $crate::widgets::Row::new([$($crate::widgets::Cell::from($value)),+])
    };
}
