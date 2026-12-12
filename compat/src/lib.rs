#![cfg_attr(feature = "macros", doc = include_str!("../README.md"))]
pub mod buffer;
pub mod layout;
pub mod style;
pub mod symbols;
pub mod text;
pub mod widgets;

// All exports share K's data stacks and globals, even across modules.
static RUNTIME: std::sync::Mutex<()> = std::sync::Mutex::new(());
pub mod prelude {
    pub use crate::buffer::{self, Buffer};
    pub use crate::layout::{
        self, Alignment, Constraint, Direction, HorizontalAlignment, Layout, Margin, Position,
        Rect, Size, VerticalAlignment,
    };
    pub use crate::style::{self, Color, Modifier, Style, Styled, Stylize};
    pub use crate::symbols;
    pub use crate::text::{self, Line, Masked, Span, Text, ToLine, ToSpan, ToText};
    pub use crate::widgets::{BlockExt, StatefulWidget, Widget};
}

#[cfg(feature = "macros")]
pub mod macros;
