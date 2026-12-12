use super::line;
#[derive(Debug, Clone, Copy, Eq, PartialEq, Hash)]
pub struct Set<'a> {
    pub top_left: &'a str,
    pub top_right: &'a str,
    pub bottom_left: &'a str,
    pub bottom_right: &'a str,
    pub vertical_left: &'a str,
    pub vertical_right: &'a str,
    pub horizontal_top: &'a str,
    pub horizontal_bottom: &'a str,
}
impl Default for Set<'_> {
    fn default() -> Self {
        PLAIN
    }
}
const fn from_lines(l: line::Set<'static>) -> Set<'static> {
    Set {
        top_left: l.top_left,
        top_right: l.top_right,
        bottom_left: l.bottom_left,
        bottom_right: l.bottom_right,
        vertical_left: l.vertical,
        vertical_right: l.vertical,
        horizontal_top: l.horizontal,
        horizontal_bottom: l.horizontal,
    }
}
pub const PLAIN: Set<'static> = from_lines(line::NORMAL);
pub const ROUNDED: Set<'static> = from_lines(line::ROUNDED);
pub const DOUBLE: Set<'static> = from_lines(line::DOUBLE);
pub const THICK: Set<'static> = from_lines(line::THICK);
pub const LIGHT_DOUBLE_DASHED: Set<'static> = from_lines(line::LIGHT_DOUBLE_DASHED);
pub const HEAVY_DOUBLE_DASHED: Set<'static> = from_lines(line::HEAVY_DOUBLE_DASHED);
pub const LIGHT_TRIPLE_DASHED: Set<'static> = from_lines(line::LIGHT_TRIPLE_DASHED);
pub const HEAVY_TRIPLE_DASHED: Set<'static> = from_lines(line::HEAVY_TRIPLE_DASHED);
pub const LIGHT_QUADRUPLE_DASHED: Set<'static> = from_lines(line::LIGHT_QUADRUPLE_DASHED);
pub const HEAVY_QUADRUPLE_DASHED: Set<'static> = from_lines(line::HEAVY_QUADRUPLE_DASHED);
pub const QUADRANT_TOP_LEFT: &str = "▘";
pub const QUADRANT_TOP_RIGHT: &str = "▝";
pub const QUADRANT_BOTTOM_LEFT: &str = "▖";
pub const QUADRANT_BOTTOM_RIGHT: &str = "▗";
pub const QUADRANT_TOP_HALF: &str = "▀";
pub const QUADRANT_BOTTOM_HALF: &str = "▄";
pub const QUADRANT_LEFT_HALF: &str = "▌";
pub const QUADRANT_RIGHT_HALF: &str = "▐";
pub const QUADRANT_TOP_LEFT_BOTTOM_LEFT_BOTTOM_RIGHT: &str = "▙";
pub const QUADRANT_TOP_LEFT_TOP_RIGHT_BOTTOM_LEFT: &str = "▛";
pub const QUADRANT_TOP_LEFT_TOP_RIGHT_BOTTOM_RIGHT: &str = "▜";
pub const QUADRANT_TOP_RIGHT_BOTTOM_LEFT_BOTTOM_RIGHT: &str = "▟";
pub const QUADRANT_TOP_LEFT_BOTTOM_RIGHT: &str = "▚";
pub const QUADRANT_TOP_RIGHT_BOTTOM_LEFT: &str = "▞";
pub const QUADRANT_BLOCK: &str = "█";
pub const ONE_EIGHTH_TOP_EIGHT: &str = "▔";
pub const ONE_EIGHTH_BOTTOM_EIGHT: &str = "▁";
pub const ONE_EIGHTH_LEFT_EIGHT: &str = "▏";
pub const ONE_EIGHTH_RIGHT_EIGHT: &str = "▕";
pub const ONE_EIGHTH_WIDE: Set<'static> = Set {
    top_left: "▁",
    top_right: "▁",
    bottom_left: "▔",
    bottom_right: "▔",
    vertical_left: "▏",
    vertical_right: "▕",
    horizontal_top: "▁",
    horizontal_bottom: "▔",
};
pub const ONE_EIGHTH_TALL: Set<'static> = Set {
    top_left: "▕",
    top_right: "▏",
    bottom_left: "▕",
    bottom_right: "▏",
    vertical_left: "▕",
    vertical_right: "▏",
    horizontal_top: "▔",
    horizontal_bottom: "▁",
};
pub const PROPORTIONAL_WIDE: Set<'static> = Set {
    top_left: "▄",
    top_right: "▄",
    bottom_left: "▀",
    bottom_right: "▀",
    vertical_left: "█",
    vertical_right: "█",
    horizontal_top: "▄",
    horizontal_bottom: "▀",
};
pub const PROPORTIONAL_TALL: Set<'static> = Set {
    top_left: "█",
    top_right: "█",
    bottom_left: "█",
    bottom_right: "█",
    vertical_left: "█",
    vertical_right: "█",
    horizontal_top: "▀",
    horizontal_bottom: "▄",
};
pub const FULL: Set<'static> = Set {
    top_left: "█",
    top_right: "█",
    bottom_left: "█",
    bottom_right: "█",
    vertical_left: "█",
    vertical_right: "█",
    horizontal_top: "█",
    horizontal_bottom: "█",
};
pub const EMPTY: Set<'static> = Set {
    top_left: " ",
    top_right: " ",
    bottom_left: " ",
    bottom_right: " ",
    vertical_left: " ",
    vertical_right: " ",
    horizontal_top: " ",
    horizontal_bottom: " ",
};
pub const QUADRANT_INSIDE: Set<'static> = Set {
    top_left: "▗",
    top_right: "▖",
    bottom_left: "▝",
    bottom_right: "▘",
    vertical_left: "▐",
    vertical_right: "▌",
    horizontal_top: "▄",
    horizontal_bottom: "▀",
};
pub const QUADRANT_OUTSIDE: Set<'static> = Set {
    top_left: "▛",
    top_right: "▜",
    bottom_left: "▙",
    bottom_right: "▟",
    vertical_left: "▌",
    vertical_right: "▐",
    horizontal_top: "▀",
    horizontal_bottom: "▄",
};
