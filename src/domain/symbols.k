// Reusable terminal drawing symbols, matching ratatui's symbol families.
namespace ktui;

let HORIZONTAL = "─";
let VERTICAL = "│";
let DOUBLE_HORIZONTAL = "═";
let DOUBLE_VERTICAL = "║";
let THICK_HORIZONTAL = "━";
let THICK_VERTICAL = "┃";
let TOP_LEFT = "┌";
let TOP_RIGHT = "┐";
let BOTTOM_LEFT = "└";
let BOTTOM_RIGHT = "┘";
let ROUNDED_TOP_LEFT = "╭";
let ROUNDED_TOP_RIGHT = "╮";
let ROUNDED_BOTTOM_LEFT = "╰";
let ROUNDED_BOTTOM_RIGHT = "╯";
let DOUBLE_TOP_LEFT = "╔";
let DOUBLE_TOP_RIGHT = "╗";
let DOUBLE_BOTTOM_LEFT = "╚";
let DOUBLE_BOTTOM_RIGHT = "╝";
let THICK_TOP_LEFT = "┏";
let THICK_TOP_RIGHT = "┓";
let THICK_BOTTOM_LEFT = "┗";
let THICK_BOTTOM_RIGHT = "┛";
let CROSS = "┼";
let DOUBLE_CROSS = "╬";
let THICK_CROSS = "╋";
let VERTICAL_LEFT = "┤";
let VERTICAL_RIGHT = "├";
let HORIZONTAL_DOWN = "┬";
let HORIZONTAL_UP = "┴";
let DOUBLE_VERTICAL_LEFT = "╣";
let DOUBLE_VERTICAL_RIGHT = "╠";
let DOUBLE_HORIZONTAL_DOWN = "╦";
let DOUBLE_HORIZONTAL_UP = "╩";
let THICK_VERTICAL_LEFT = "┫";
let THICK_VERTICAL_RIGHT = "┣";
let THICK_HORIZONTAL_DOWN = "┳";
let THICK_HORIZONTAL_UP = "┻";

let LIGHT_DOUBLE_DASH_VERTICAL = "╎";
let HEAVY_DOUBLE_DASH_VERTICAL = "╏";
let LIGHT_TRIPLE_DASH_VERTICAL = "┆";
let HEAVY_TRIPLE_DASH_VERTICAL = "┇";
let LIGHT_QUADRUPLE_DASH_VERTICAL = "┊";
let HEAVY_QUADRUPLE_DASH_VERTICAL = "┋";
let LIGHT_DOUBLE_DASH_HORIZONTAL = "╌";
let HEAVY_DOUBLE_DASH_HORIZONTAL = "╍";
let LIGHT_TRIPLE_DASH_HORIZONTAL = "┄";
let HEAVY_TRIPLE_DASH_HORIZONTAL = "┅";
let LIGHT_QUADRUPLE_DASH_HORIZONTAL = "┈";
let HEAVY_QUADRUPLE_DASH_HORIZONTAL = "┉";

let FULL_BLOCK = "█";
let UPPER_HALF_BLOCK = "▀";
let LOWER_HALF_BLOCK = "▄";
let LEFT_HALF_BLOCK = "▌";
let RIGHT_HALF_BLOCK = "▐";
let LIGHT_SHADE = "░";
let MEDIUM_SHADE = "▒";
let DARK_SHADE = "▓";
let DOT = "•";
let HALF_BLOCK_UPPER = "▀";
let HALF_BLOCK_LOWER = "▄";
let BRAILLE_BLANK: u32    = 0x2800;
let BRAILLE_DOTS:  u16[8] = [1, 2, 4, 64, 8, 16, 32, 128];
let BLOCK_EIGHTHS = ["", "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█"];
let BAR_EIGHTHS = ["", "▏", "▎", "▍", "▌", "▋", "▊", "▉", "█"];
let SPARKLINE_BARS = [" ", "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█"];

struct LineSet {
    vertical:        const u8[:],
    horizontal:      const u8[:],
    top_right:       const u8[:],
    top_left:        const u8[:],
    bottom_right:    const u8[:],
    bottom_left:     const u8[:],
    vertical_left:   const u8[:],
    vertical_right:  const u8[:],
    horizontal_down: const u8[:],
    horizontal_up:   const u8[:],
    cross:           const u8[:],
}

let NORMAL_LINE_SET = LineSet {
    VERTICAL, HORIZONTAL, TOP_RIGHT, TOP_LEFT, BOTTOM_RIGHT, BOTTOM_LEFT,
    VERTICAL_LEFT, VERTICAL_RIGHT, HORIZONTAL_DOWN, HORIZONTAL_UP, CROSS,
};
let ROUNDED_LINE_SET = LineSet {
    VERTICAL, HORIZONTAL, ROUNDED_TOP_RIGHT, ROUNDED_TOP_LEFT, ROUNDED_BOTTOM_RIGHT, ROUNDED_BOTTOM_LEFT,
    VERTICAL_LEFT, VERTICAL_RIGHT, HORIZONTAL_DOWN, HORIZONTAL_UP, CROSS,
};
let DOUBLE_LINE_SET = LineSet {
    DOUBLE_VERTICAL, DOUBLE_HORIZONTAL, DOUBLE_TOP_RIGHT, DOUBLE_TOP_LEFT, DOUBLE_BOTTOM_RIGHT, DOUBLE_BOTTOM_LEFT,
    DOUBLE_VERTICAL_LEFT, DOUBLE_VERTICAL_RIGHT, DOUBLE_HORIZONTAL_DOWN, DOUBLE_HORIZONTAL_UP, DOUBLE_CROSS,
};
let THICK_LINE_SET = LineSet {
    THICK_VERTICAL, THICK_HORIZONTAL, THICK_TOP_RIGHT, THICK_TOP_LEFT, THICK_BOTTOM_RIGHT, THICK_BOTTOM_LEFT,
    THICK_VERTICAL_LEFT, THICK_VERTICAL_RIGHT, THICK_HORIZONTAL_DOWN, THICK_HORIZONTAL_UP, THICK_CROSS,
};

struct ScrollbarSymbolSet {
    track: const u8[:],
    thumb: const u8[:],
    begin: const u8[:],
    end:   const u8[:],
}
let VERTICAL_SCROLLBAR_SET = ScrollbarSymbolSet { VERTICAL, FULL_BLOCK, "↑", "↓" };
let HORIZONTAL_SCROLLBAR_SET = ScrollbarSymbolSet { HORIZONTAL, FULL_BLOCK, "←", "→" };
let DOUBLE_VERTICAL_SCROLLBAR_SET = ScrollbarSymbolSet { DOUBLE_VERTICAL, FULL_BLOCK, "▲", "▼" };
let DOUBLE_HORIZONTAL_SCROLLBAR_SET = ScrollbarSymbolSet { DOUBLE_HORIZONTAL, FULL_BLOCK, "◄", "►" };

struct BorderSet {
    top:          const u8[:],
    bottom:       const u8[:],
    left:         const u8[:],
    right:        const u8[:],
    top_left:     const u8[:],
    top_right:    const u8[:],
    bottom_left:  const u8[:],
    bottom_right: const u8[:],
}

let ONE_EIGHTH_WIDE = BorderSet { "▁", "▔", "▏", "▕", "▁", "▁", "▔", "▔" };
let ONE_EIGHTH_TALL = BorderSet { "▔", "▁", "▕", "▏", "▕", "▏", "▕", "▏" };
let PROPORTIONAL_WIDE = BorderSet { "▄", "▀", "█", "█", "▄", "▄", "▀", "▀" };
let PROPORTIONAL_TALL = BorderSet { "▀", "▄", "█", "█", "█", "█", "█", "█" };
let FULL_BORDER = BorderSet { "█", "█", "█", "█", "█", "█", "█", "█" };
let EMPTY_BORDER = BorderSet { " ", " ", " ", " ", " ", " ", " ", " " };
