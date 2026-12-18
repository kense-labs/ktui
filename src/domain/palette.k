// Color values from ratatui-core, see RATATUI-LICENSE.txt and tools/palettes.py.
namespace ktui;

struct Palette {
    c50:  Color,
    c100: Color,
    c200: Color,
    c300: Color,
    c400: Color,
    c500: Color,
    c600: Color,
    c700: Color,
    c800: Color,
    c900: Color,
    c950: Color,
}

struct AccentedPalette {
    c50:  Color,
    c100: Color,
    c200: Color,
    c300: Color,
    c400: Color,
    c500: Color,
    c600: Color,
    c700: Color,
    c800: Color,
    c900: Color,
    a100: Color,
    a200: Color,
    a400: Color,
    a700: Color,
}

struct NonAccentedPalette {
    c50:  Color,
    c100: Color,
    c200: Color,
    c300: Color,
    c400: Color,
    c500: Color,
    c600: Color,
    c700: Color,
    c800: Color,
    c900: Color,
}

let TAILWIND_SLATE = Palette {
    c50:  Color.Rgb { r: 248, g: 250, b: 252 },
    c100: Color.Rgb { r: 241, g: 245, b: 249 },
    c200: Color.Rgb { r: 226, g: 232, b: 240 },
    c300: Color.Rgb { r: 203, g: 213, b: 225 },
    c400: Color.Rgb { r: 148, g: 163, b: 184 },
    c500: Color.Rgb { r: 100, g: 116, b: 139 },
    c600: Color.Rgb { r: 71, g: 85, b: 105 },
    c700: Color.Rgb { r: 51, g: 65, b: 85 },
    c800: Color.Rgb { r: 30, g: 41, b: 59 },
    c900: Color.Rgb { r: 15, g: 23, b: 42 },
    c950: Color.Rgb { r: 2, g: 6, b: 23 },
};

let TAILWIND_GRAY = Palette {
    c50:  Color.Rgb { r: 249, g: 250, b: 251 },
    c100: Color.Rgb { r: 243, g: 244, b: 246 },
    c200: Color.Rgb { r: 229, g: 231, b: 235 },
    c300: Color.Rgb { r: 209, g: 213, b: 219 },
    c400: Color.Rgb { r: 156, g: 163, b: 175 },
    c500: Color.Rgb { r: 107, g: 114, b: 128 },
    c600: Color.Rgb { r: 75, g: 85, b: 99 },
    c700: Color.Rgb { r: 55, g: 65, b: 81 },
    c800: Color.Rgb { r: 31, g: 41, b: 55 },
    c900: Color.Rgb { r: 17, g: 24, b: 39 },
    c950: Color.Rgb { r: 3, g: 7, b: 18 },
};

let TAILWIND_ZINC = Palette {
    c50:  Color.Rgb { r: 250, g: 250, b: 250 },
    c100: Color.Rgb { r: 244, g: 244, b: 245 },
    c200: Color.Rgb { r: 228, g: 228, b: 231 },
    c300: Color.Rgb { r: 212, g: 212, b: 216 },
    c400: Color.Rgb { r: 161, g: 161, b: 170 },
    c500: Color.Rgb { r: 113, g: 113, b: 122 },
    c600: Color.Rgb { r: 82, g: 82, b: 91 },
    c700: Color.Rgb { r: 63, g: 63, b: 70 },
    c800: Color.Rgb { r: 39, g: 39, b: 42 },
    c900: Color.Rgb { r: 24, g: 24, b: 27 },
    c950: Color.Rgb { r: 9, g: 9, b: 11 },
};

let TAILWIND_NEUTRAL = Palette {
    c50:  Color.Rgb { r: 250, g: 250, b: 250 },
    c100: Color.Rgb { r: 245, g: 245, b: 245 },
    c200: Color.Rgb { r: 229, g: 229, b: 229 },
    c300: Color.Rgb { r: 212, g: 212, b: 212 },
    c400: Color.Rgb { r: 163, g: 163, b: 163 },
    c500: Color.Rgb { r: 115, g: 115, b: 115 },
    c600: Color.Rgb { r: 82, g: 82, b: 82 },
    c700: Color.Rgb { r: 64, g: 64, b: 64 },
    c800: Color.Rgb { r: 38, g: 38, b: 38 },
    c900: Color.Rgb { r: 23, g: 23, b: 23 },
    c950: Color.Rgb { r: 10, g: 10, b: 10 },
};

let TAILWIND_STONE = Palette {
    c50:  Color.Rgb { r: 250, g: 250, b: 249 },
    c100: Color.Rgb { r: 245, g: 245, b: 244 },
    c200: Color.Rgb { r: 231, g: 229, b: 228 },
    c300: Color.Rgb { r: 214, g: 211, b: 209 },
    c400: Color.Rgb { r: 168, g: 162, b: 158 },
    c500: Color.Rgb { r: 120, g: 113, b: 108 },
    c600: Color.Rgb { r: 87, g: 83, b: 78 },
    c700: Color.Rgb { r: 68, g: 64, b: 60 },
    c800: Color.Rgb { r: 41, g: 37, b: 36 },
    c900: Color.Rgb { r: 28, g: 25, b: 23 },
    c950: Color.Rgb { r: 12, g: 10, b: 9 },
};

let TAILWIND_RED = Palette {
    c50:  Color.Rgb { r: 254, g: 242, b: 242 },
    c100: Color.Rgb { r: 254, g: 226, b: 226 },
    c200: Color.Rgb { r: 254, g: 202, b: 202 },
    c300: Color.Rgb { r: 252, g: 165, b: 165 },
    c400: Color.Rgb { r: 248, g: 113, b: 113 },
    c500: Color.Rgb { r: 239, g: 68, b: 68 },
    c600: Color.Rgb { r: 220, g: 38, b: 38 },
    c700: Color.Rgb { r: 185, g: 28, b: 28 },
    c800: Color.Rgb { r: 153, g: 27, b: 27 },
    c900: Color.Rgb { r: 127, g: 29, b: 29 },
    c950: Color.Rgb { r: 69, g: 10, b: 10 },
};

let TAILWIND_ORANGE = Palette {
    c50:  Color.Rgb { r: 255, g: 247, b: 237 },
    c100: Color.Rgb { r: 255, g: 237, b: 213 },
    c200: Color.Rgb { r: 254, g: 215, b: 170 },
    c300: Color.Rgb { r: 253, g: 186, b: 116 },
    c400: Color.Rgb { r: 251, g: 146, b: 60 },
    c500: Color.Rgb { r: 249, g: 115, b: 22 },
    c600: Color.Rgb { r: 234, g: 88, b: 12 },
    c700: Color.Rgb { r: 194, g: 65, b: 12 },
    c800: Color.Rgb { r: 154, g: 52, b: 18 },
    c900: Color.Rgb { r: 124, g: 45, b: 18 },
    c950: Color.Rgb { r: 67, g: 20, b: 7 },
};

let TAILWIND_AMBER = Palette {
    c50:  Color.Rgb { r: 255, g: 251, b: 235 },
    c100: Color.Rgb { r: 254, g: 243, b: 199 },
    c200: Color.Rgb { r: 253, g: 230, b: 138 },
    c300: Color.Rgb { r: 252, g: 211, b: 77 },
    c400: Color.Rgb { r: 251, g: 191, b: 36 },
    c500: Color.Rgb { r: 245, g: 158, b: 11 },
    c600: Color.Rgb { r: 217, g: 119, b: 6 },
    c700: Color.Rgb { r: 180, g: 83, b: 9 },
    c800: Color.Rgb { r: 146, g: 64, b: 14 },
    c900: Color.Rgb { r: 120, g: 53, b: 15 },
    c950: Color.Rgb { r: 69, g: 26, b: 3 },
};

let TAILWIND_YELLOW = Palette {
    c50:  Color.Rgb { r: 254, g: 252, b: 232 },
    c100: Color.Rgb { r: 254, g: 249, b: 195 },
    c200: Color.Rgb { r: 254, g: 240, b: 138 },
    c300: Color.Rgb { r: 253, g: 224, b: 71 },
    c400: Color.Rgb { r: 250, g: 204, b: 21 },
    c500: Color.Rgb { r: 234, g: 179, b: 8 },
    c600: Color.Rgb { r: 202, g: 138, b: 4 },
    c700: Color.Rgb { r: 161, g: 98, b: 7 },
    c800: Color.Rgb { r: 133, g: 77, b: 14 },
    c900: Color.Rgb { r: 113, g: 63, b: 18 },
    c950: Color.Rgb { r: 66, g: 32, b: 6 },
};

let TAILWIND_LIME = Palette {
    c50:  Color.Rgb { r: 247, g: 254, b: 231 },
    c100: Color.Rgb { r: 236, g: 252, b: 203 },
    c200: Color.Rgb { r: 217, g: 249, b: 157 },
    c300: Color.Rgb { r: 190, g: 242, b: 100 },
    c400: Color.Rgb { r: 163, g: 230, b: 53 },
    c500: Color.Rgb { r: 132, g: 204, b: 22 },
    c600: Color.Rgb { r: 101, g: 163, b: 13 },
    c700: Color.Rgb { r: 77, g: 124, b: 15 },
    c800: Color.Rgb { r: 63, g: 98, b: 18 },
    c900: Color.Rgb { r: 54, g: 83, b: 20 },
    c950: Color.Rgb { r: 26, g: 46, b: 5 },
};

let TAILWIND_GREEN = Palette {
    c50:  Color.Rgb { r: 240, g: 253, b: 244 },
    c100: Color.Rgb { r: 220, g: 252, b: 231 },
    c200: Color.Rgb { r: 187, g: 247, b: 208 },
    c300: Color.Rgb { r: 134, g: 239, b: 172 },
    c400: Color.Rgb { r: 74, g: 222, b: 128 },
    c500: Color.Rgb { r: 34, g: 197, b: 94 },
    c600: Color.Rgb { r: 22, g: 163, b: 74 },
    c700: Color.Rgb { r: 21, g: 128, b: 61 },
    c800: Color.Rgb { r: 22, g: 101, b: 52 },
    c900: Color.Rgb { r: 20, g: 83, b: 45 },
    c950: Color.Rgb { r: 5, g: 46, b: 22 },
};

let TAILWIND_EMERALD = Palette {
    c50:  Color.Rgb { r: 236, g: 253, b: 245 },
    c100: Color.Rgb { r: 209, g: 250, b: 229 },
    c200: Color.Rgb { r: 167, g: 243, b: 208 },
    c300: Color.Rgb { r: 110, g: 231, b: 183 },
    c400: Color.Rgb { r: 52, g: 211, b: 153 },
    c500: Color.Rgb { r: 16, g: 185, b: 129 },
    c600: Color.Rgb { r: 5, g: 150, b: 105 },
    c700: Color.Rgb { r: 4, g: 120, b: 87 },
    c800: Color.Rgb { r: 6, g: 95, b: 70 },
    c900: Color.Rgb { r: 6, g: 78, b: 59 },
    c950: Color.Rgb { r: 2, g: 44, b: 34 },
};

let TAILWIND_TEAL = Palette {
    c50:  Color.Rgb { r: 240, g: 253, b: 250 },
    c100: Color.Rgb { r: 204, g: 251, b: 241 },
    c200: Color.Rgb { r: 153, g: 246, b: 228 },
    c300: Color.Rgb { r: 94, g: 234, b: 212 },
    c400: Color.Rgb { r: 45, g: 212, b: 191 },
    c500: Color.Rgb { r: 20, g: 184, b: 166 },
    c600: Color.Rgb { r: 13, g: 148, b: 136 },
    c700: Color.Rgb { r: 15, g: 118, b: 110 },
    c800: Color.Rgb { r: 17, g: 94, b: 89 },
    c900: Color.Rgb { r: 19, g: 78, b: 74 },
    c950: Color.Rgb { r: 4, g: 47, b: 46 },
};

let TAILWIND_CYAN = Palette {
    c50:  Color.Rgb { r: 236, g: 254, b: 255 },
    c100: Color.Rgb { r: 207, g: 250, b: 254 },
    c200: Color.Rgb { r: 165, g: 243, b: 252 },
    c300: Color.Rgb { r: 103, g: 232, b: 249 },
    c400: Color.Rgb { r: 34, g: 211, b: 238 },
    c500: Color.Rgb { r: 6, g: 182, b: 212 },
    c600: Color.Rgb { r: 8, g: 145, b: 178 },
    c700: Color.Rgb { r: 14, g: 116, b: 144 },
    c800: Color.Rgb { r: 21, g: 94, b: 117 },
    c900: Color.Rgb { r: 22, g: 78, b: 99 },
    c950: Color.Rgb { r: 8, g: 51, b: 68 },
};

let TAILWIND_SKY = Palette {
    c50:  Color.Rgb { r: 240, g: 249, b: 255 },
    c100: Color.Rgb { r: 224, g: 242, b: 254 },
    c200: Color.Rgb { r: 186, g: 230, b: 253 },
    c300: Color.Rgb { r: 125, g: 211, b: 252 },
    c400: Color.Rgb { r: 56, g: 189, b: 248 },
    c500: Color.Rgb { r: 14, g: 165, b: 233 },
    c600: Color.Rgb { r: 2, g: 132, b: 199 },
    c700: Color.Rgb { r: 3, g: 105, b: 161 },
    c800: Color.Rgb { r: 7, g: 89, b: 133 },
    c900: Color.Rgb { r: 12, g: 74, b: 110 },
    c950: Color.Rgb { r: 8, g: 47, b: 73 },
};

let TAILWIND_BLUE = Palette {
    c50:  Color.Rgb { r: 239, g: 246, b: 255 },
    c100: Color.Rgb { r: 219, g: 234, b: 254 },
    c200: Color.Rgb { r: 191, g: 219, b: 254 },
    c300: Color.Rgb { r: 147, g: 197, b: 253 },
    c400: Color.Rgb { r: 96, g: 165, b: 250 },
    c500: Color.Rgb { r: 59, g: 130, b: 246 },
    c600: Color.Rgb { r: 37, g: 99, b: 235 },
    c700: Color.Rgb { r: 29, g: 78, b: 216 },
    c800: Color.Rgb { r: 30, g: 64, b: 175 },
    c900: Color.Rgb { r: 30, g: 58, b: 138 },
    c950: Color.Rgb { r: 23, g: 37, b: 84 },
};

let TAILWIND_INDIGO = Palette {
    c50:  Color.Rgb { r: 238, g: 242, b: 255 },
    c100: Color.Rgb { r: 224, g: 231, b: 255 },
    c200: Color.Rgb { r: 199, g: 210, b: 254 },
    c300: Color.Rgb { r: 165, g: 180, b: 252 },
    c400: Color.Rgb { r: 129, g: 140, b: 248 },
    c500: Color.Rgb { r: 99, g: 102, b: 241 },
    c600: Color.Rgb { r: 79, g: 70, b: 229 },
    c700: Color.Rgb { r: 67, g: 56, b: 202 },
    c800: Color.Rgb { r: 55, g: 48, b: 163 },
    c900: Color.Rgb { r: 49, g: 46, b: 129 },
    c950: Color.Rgb { r: 30, g: 27, b: 75 },
};

let TAILWIND_VIOLET = Palette {
    c50:  Color.Rgb { r: 245, g: 243, b: 255 },
    c100: Color.Rgb { r: 237, g: 233, b: 254 },
    c200: Color.Rgb { r: 221, g: 214, b: 254 },
    c300: Color.Rgb { r: 196, g: 181, b: 253 },
    c400: Color.Rgb { r: 167, g: 139, b: 250 },
    c500: Color.Rgb { r: 139, g: 92, b: 246 },
    c600: Color.Rgb { r: 124, g: 58, b: 237 },
    c700: Color.Rgb { r: 109, g: 40, b: 217 },
    c800: Color.Rgb { r: 91, g: 33, b: 182 },
    c900: Color.Rgb { r: 76, g: 29, b: 149 },
    c950: Color.Rgb { r: 46, g: 16, b: 101 },
};

let TAILWIND_PURPLE = Palette {
    c50:  Color.Rgb { r: 250, g: 245, b: 255 },
    c100: Color.Rgb { r: 243, g: 232, b: 255 },
    c200: Color.Rgb { r: 233, g: 213, b: 255 },
    c300: Color.Rgb { r: 216, g: 180, b: 254 },
    c400: Color.Rgb { r: 192, g: 132, b: 252 },
    c500: Color.Rgb { r: 168, g: 85, b: 247 },
    c600: Color.Rgb { r: 147, g: 51, b: 234 },
    c700: Color.Rgb { r: 126, g: 34, b: 206 },
    c800: Color.Rgb { r: 107, g: 33, b: 168 },
    c900: Color.Rgb { r: 88, g: 28, b: 135 },
    c950: Color.Rgb { r: 59, g: 7, b: 100 },
};

let TAILWIND_FUCHSIA = Palette {
    c50:  Color.Rgb { r: 253, g: 244, b: 255 },
    c100: Color.Rgb { r: 250, g: 232, b: 255 },
    c200: Color.Rgb { r: 245, g: 208, b: 254 },
    c300: Color.Rgb { r: 240, g: 171, b: 252 },
    c400: Color.Rgb { r: 232, g: 121, b: 249 },
    c500: Color.Rgb { r: 217, g: 70, b: 239 },
    c600: Color.Rgb { r: 192, g: 38, b: 211 },
    c700: Color.Rgb { r: 162, g: 28, b: 175 },
    c800: Color.Rgb { r: 134, g: 25, b: 143 },
    c900: Color.Rgb { r: 112, g: 26, b: 117 },
    c950: Color.Rgb { r: 74, g: 4, b: 78 },
};

let TAILWIND_PINK = Palette {
    c50:  Color.Rgb { r: 253, g: 242, b: 248 },
    c100: Color.Rgb { r: 252, g: 231, b: 243 },
    c200: Color.Rgb { r: 251, g: 207, b: 232 },
    c300: Color.Rgb { r: 249, g: 168, b: 212 },
    c400: Color.Rgb { r: 244, g: 114, b: 182 },
    c500: Color.Rgb { r: 236, g: 72, b: 153 },
    c600: Color.Rgb { r: 219, g: 39, b: 119 },
    c700: Color.Rgb { r: 190, g: 24, b: 93 },
    c800: Color.Rgb { r: 157, g: 23, b: 77 },
    c900: Color.Rgb { r: 131, g: 24, b: 67 },
    c950: Color.Rgb { r: 80, g: 7, b: 36 },
};

let TAILWIND_ROSE = Palette {
    c50:  Color.Rgb { r: 255, g: 241, b: 242 },
    c100: Color.Rgb { r: 255, g: 228, b: 230 },
    c200: Color.Rgb { r: 254, g: 205, b: 211 },
    c300: Color.Rgb { r: 253, g: 164, b: 175 },
    c400: Color.Rgb { r: 251, g: 113, b: 133 },
    c500: Color.Rgb { r: 244, g: 63, b: 94 },
    c600: Color.Rgb { r: 225, g: 29, b: 72 },
    c700: Color.Rgb { r: 190, g: 18, b: 60 },
    c800: Color.Rgb { r: 159, g: 18, b: 57 },
    c900: Color.Rgb { r: 136, g: 19, b: 55 },
    c950: Color.Rgb { r: 76, g: 5, b: 25 },
};
let TAILWIND_BLACK: Color = Color.Rgb { r: 0, g: 0, b: 0 };
let TAILWIND_WHITE: Color = Color.Rgb { r: 255, g: 255, b: 255 };

let MATERIAL_RED = AccentedPalette {
    c50:  Color.Rgb { r: 255, g: 235, b: 238 },
    c100: Color.Rgb { r: 255, g: 205, b: 210 },
    c200: Color.Rgb { r: 239, g: 154, b: 154 },
    c300: Color.Rgb { r: 229, g: 115, b: 115 },
    c400: Color.Rgb { r: 239, g: 83, b: 80 },
    c500: Color.Rgb { r: 244, g: 67, b: 54 },
    c600: Color.Rgb { r: 229, g: 57, b: 53 },
    c700: Color.Rgb { r: 211, g: 47, b: 47 },
    c800: Color.Rgb { r: 198, g: 40, b: 40 },
    c900: Color.Rgb { r: 183, g: 28, b: 28 },
    a100: Color.Rgb { r: 255, g: 138, b: 128 },
    a200: Color.Rgb { r: 255, g: 82, b: 82 },
    a400: Color.Rgb { r: 255, g: 23, b: 68 },
    a700: Color.Rgb { r: 213, g: 0, b: 0 },
};

let MATERIAL_PINK = AccentedPalette {
    c50:  Color.Rgb { r: 252, g: 228, b: 236 },
    c100: Color.Rgb { r: 248, g: 187, b: 208 },
    c200: Color.Rgb { r: 244, g: 143, b: 177 },
    c300: Color.Rgb { r: 240, g: 98, b: 146 },
    c400: Color.Rgb { r: 236, g: 64, b: 122 },
    c500: Color.Rgb { r: 233, g: 30, b: 99 },
    c600: Color.Rgb { r: 216, g: 27, b: 96 },
    c700: Color.Rgb { r: 194, g: 24, b: 91 },
    c800: Color.Rgb { r: 173, g: 20, b: 87 },
    c900: Color.Rgb { r: 136, g: 14, b: 79 },
    a100: Color.Rgb { r: 255, g: 128, b: 171 },
    a200: Color.Rgb { r: 255, g: 64, b: 129 },
    a400: Color.Rgb { r: 245, g: 0, b: 87 },
    a700: Color.Rgb { r: 197, g: 17, b: 98 },
};

let MATERIAL_PURPLE = AccentedPalette {
    c50:  Color.Rgb { r: 243, g: 229, b: 245 },
    c100: Color.Rgb { r: 225, g: 190, b: 231 },
    c200: Color.Rgb { r: 206, g: 147, b: 216 },
    c300: Color.Rgb { r: 186, g: 104, b: 200 },
    c400: Color.Rgb { r: 171, g: 71, b: 188 },
    c500: Color.Rgb { r: 156, g: 39, b: 176 },
    c600: Color.Rgb { r: 142, g: 36, b: 170 },
    c700: Color.Rgb { r: 123, g: 31, b: 162 },
    c800: Color.Rgb { r: 106, g: 27, b: 154 },
    c900: Color.Rgb { r: 74, g: 20, b: 140 },
    a100: Color.Rgb { r: 234, g: 128, b: 252 },
    a200: Color.Rgb { r: 224, g: 64, b: 251 },
    a400: Color.Rgb { r: 213, g: 0, b: 249 },
    a700: Color.Rgb { r: 170, g: 0, b: 255 },
};

let MATERIAL_DEEP_PURPLE = AccentedPalette {
    c50:  Color.Rgb { r: 237, g: 231, b: 246 },
    c100: Color.Rgb { r: 209, g: 196, b: 233 },
    c200: Color.Rgb { r: 179, g: 157, b: 219 },
    c300: Color.Rgb { r: 149, g: 117, b: 205 },
    c400: Color.Rgb { r: 126, g: 87, b: 194 },
    c500: Color.Rgb { r: 103, g: 58, b: 183 },
    c600: Color.Rgb { r: 94, g: 53, b: 177 },
    c700: Color.Rgb { r: 81, g: 45, b: 168 },
    c800: Color.Rgb { r: 69, g: 39, b: 160 },
    c900: Color.Rgb { r: 49, g: 27, b: 146 },
    a100: Color.Rgb { r: 179, g: 136, b: 255 },
    a200: Color.Rgb { r: 124, g: 77, b: 255 },
    a400: Color.Rgb { r: 101, g: 31, b: 255 },
    a700: Color.Rgb { r: 98, g: 0, b: 234 },
};

let MATERIAL_INDIGO = AccentedPalette {
    c50:  Color.Rgb { r: 232, g: 234, b: 246 },
    c100: Color.Rgb { r: 197, g: 202, b: 233 },
    c200: Color.Rgb { r: 159, g: 168, b: 218 },
    c300: Color.Rgb { r: 121, g: 134, b: 203 },
    c400: Color.Rgb { r: 92, g: 107, b: 192 },
    c500: Color.Rgb { r: 63, g: 81, b: 181 },
    c600: Color.Rgb { r: 57, g: 73, b: 171 },
    c700: Color.Rgb { r: 48, g: 63, b: 159 },
    c800: Color.Rgb { r: 40, g: 53, b: 147 },
    c900: Color.Rgb { r: 26, g: 35, b: 126 },
    a100: Color.Rgb { r: 140, g: 158, b: 255 },
    a200: Color.Rgb { r: 83, g: 109, b: 254 },
    a400: Color.Rgb { r: 61, g: 90, b: 254 },
    a700: Color.Rgb { r: 48, g: 79, b: 254 },
};

let MATERIAL_BLUE = AccentedPalette {
    c50:  Color.Rgb { r: 227, g: 242, b: 253 },
    c100: Color.Rgb { r: 187, g: 222, b: 251 },
    c200: Color.Rgb { r: 144, g: 202, b: 249 },
    c300: Color.Rgb { r: 100, g: 181, b: 246 },
    c400: Color.Rgb { r: 66, g: 165, b: 245 },
    c500: Color.Rgb { r: 33, g: 150, b: 243 },
    c600: Color.Rgb { r: 30, g: 136, b: 229 },
    c700: Color.Rgb { r: 25, g: 118, b: 210 },
    c800: Color.Rgb { r: 21, g: 101, b: 192 },
    c900: Color.Rgb { r: 13, g: 71, b: 161 },
    a100: Color.Rgb { r: 130, g: 177, b: 255 },
    a200: Color.Rgb { r: 68, g: 138, b: 255 },
    a400: Color.Rgb { r: 41, g: 121, b: 255 },
    a700: Color.Rgb { r: 41, g: 98, b: 255 },
};

let MATERIAL_LIGHT_BLUE = AccentedPalette {
    c50:  Color.Rgb { r: 225, g: 245, b: 254 },
    c100: Color.Rgb { r: 179, g: 229, b: 252 },
    c200: Color.Rgb { r: 129, g: 212, b: 250 },
    c300: Color.Rgb { r: 79, g: 195, b: 247 },
    c400: Color.Rgb { r: 41, g: 182, b: 246 },
    c500: Color.Rgb { r: 3, g: 169, b: 244 },
    c600: Color.Rgb { r: 3, g: 155, b: 229 },
    c700: Color.Rgb { r: 2, g: 136, b: 209 },
    c800: Color.Rgb { r: 2, g: 119, b: 189 },
    c900: Color.Rgb { r: 1, g: 87, b: 155 },
    a100: Color.Rgb { r: 128, g: 216, b: 255 },
    a200: Color.Rgb { r: 64, g: 196, b: 255 },
    a400: Color.Rgb { r: 0, g: 176, b: 255 },
    a700: Color.Rgb { r: 0, g: 145, b: 234 },
};

let MATERIAL_CYAN = AccentedPalette {
    c50:  Color.Rgb { r: 224, g: 247, b: 250 },
    c100: Color.Rgb { r: 178, g: 235, b: 242 },
    c200: Color.Rgb { r: 128, g: 222, b: 234 },
    c300: Color.Rgb { r: 77, g: 208, b: 225 },
    c400: Color.Rgb { r: 38, g: 198, b: 218 },
    c500: Color.Rgb { r: 0, g: 188, b: 212 },
    c600: Color.Rgb { r: 0, g: 172, b: 193 },
    c700: Color.Rgb { r: 0, g: 151, b: 167 },
    c800: Color.Rgb { r: 0, g: 131, b: 143 },
    c900: Color.Rgb { r: 0, g: 96, b: 100 },
    a100: Color.Rgb { r: 132, g: 255, b: 255 },
    a200: Color.Rgb { r: 24, g: 255, b: 255 },
    a400: Color.Rgb { r: 0, g: 229, b: 255 },
    a700: Color.Rgb { r: 0, g: 184, b: 212 },
};

let MATERIAL_TEAL = AccentedPalette {
    c50:  Color.Rgb { r: 224, g: 242, b: 241 },
    c100: Color.Rgb { r: 178, g: 223, b: 219 },
    c200: Color.Rgb { r: 128, g: 203, b: 196 },
    c300: Color.Rgb { r: 77, g: 182, b: 172 },
    c400: Color.Rgb { r: 38, g: 166, b: 154 },
    c500: Color.Rgb { r: 0, g: 150, b: 136 },
    c600: Color.Rgb { r: 0, g: 137, b: 123 },
    c700: Color.Rgb { r: 0, g: 121, b: 107 },
    c800: Color.Rgb { r: 0, g: 105, b: 92 },
    c900: Color.Rgb { r: 0, g: 77, b: 64 },
    a100: Color.Rgb { r: 167, g: 255, b: 235 },
    a200: Color.Rgb { r: 100, g: 255, b: 218 },
    a400: Color.Rgb { r: 29, g: 233, b: 182 },
    a700: Color.Rgb { r: 0, g: 191, b: 165 },
};

let MATERIAL_GREEN = AccentedPalette {
    c50:  Color.Rgb { r: 232, g: 245, b: 233 },
    c100: Color.Rgb { r: 200, g: 230, b: 201 },
    c200: Color.Rgb { r: 165, g: 214, b: 167 },
    c300: Color.Rgb { r: 129, g: 199, b: 132 },
    c400: Color.Rgb { r: 102, g: 187, b: 106 },
    c500: Color.Rgb { r: 76, g: 175, b: 80 },
    c600: Color.Rgb { r: 67, g: 160, b: 71 },
    c700: Color.Rgb { r: 56, g: 142, b: 60 },
    c800: Color.Rgb { r: 46, g: 125, b: 50 },
    c900: Color.Rgb { r: 27, g: 94, b: 32 },
    a100: Color.Rgb { r: 185, g: 246, b: 202 },
    a200: Color.Rgb { r: 105, g: 240, b: 174 },
    a400: Color.Rgb { r: 0, g: 230, b: 118 },
    a700: Color.Rgb { r: 0, g: 200, b: 83 },
};

let MATERIAL_LIGHT_GREEN = AccentedPalette {
    c50:  Color.Rgb { r: 241, g: 248, b: 233 },
    c100: Color.Rgb { r: 220, g: 237, b: 200 },
    c200: Color.Rgb { r: 197, g: 225, b: 165 },
    c300: Color.Rgb { r: 174, g: 213, b: 129 },
    c400: Color.Rgb { r: 156, g: 204, b: 101 },
    c500: Color.Rgb { r: 139, g: 195, b: 74 },
    c600: Color.Rgb { r: 124, g: 179, b: 66 },
    c700: Color.Rgb { r: 104, g: 159, b: 56 },
    c800: Color.Rgb { r: 85, g: 139, b: 47 },
    c900: Color.Rgb { r: 51, g: 105, b: 30 },
    a100: Color.Rgb { r: 204, g: 255, b: 144 },
    a200: Color.Rgb { r: 178, g: 255, b: 89 },
    a400: Color.Rgb { r: 118, g: 255, b: 3 },
    a700: Color.Rgb { r: 100, g: 221, b: 23 },
};

let MATERIAL_LIME = AccentedPalette {
    c50:  Color.Rgb { r: 249, g: 251, b: 231 },
    c100: Color.Rgb { r: 240, g: 244, b: 195 },
    c200: Color.Rgb { r: 230, g: 238, b: 156 },
    c300: Color.Rgb { r: 220, g: 231, b: 117 },
    c400: Color.Rgb { r: 212, g: 225, b: 87 },
    c500: Color.Rgb { r: 205, g: 220, b: 57 },
    c600: Color.Rgb { r: 192, g: 202, b: 51 },
    c700: Color.Rgb { r: 175, g: 180, b: 43 },
    c800: Color.Rgb { r: 158, g: 157, b: 36 },
    c900: Color.Rgb { r: 130, g: 119, b: 23 },
    a100: Color.Rgb { r: 244, g: 255, b: 129 },
    a200: Color.Rgb { r: 238, g: 255, b: 65 },
    a400: Color.Rgb { r: 198, g: 255, b: 0 },
    a700: Color.Rgb { r: 174, g: 234, b: 0 },
};

let MATERIAL_YELLOW = AccentedPalette {
    c50:  Color.Rgb { r: 255, g: 253, b: 231 },
    c100: Color.Rgb { r: 255, g: 249, b: 196 },
    c200: Color.Rgb { r: 255, g: 245, b: 157 },
    c300: Color.Rgb { r: 255, g: 241, b: 118 },
    c400: Color.Rgb { r: 255, g: 238, b: 88 },
    c500: Color.Rgb { r: 255, g: 235, b: 59 },
    c600: Color.Rgb { r: 253, g: 216, b: 53 },
    c700: Color.Rgb { r: 251, g: 192, b: 45 },
    c800: Color.Rgb { r: 249, g: 168, b: 37 },
    c900: Color.Rgb { r: 245, g: 127, b: 23 },
    a100: Color.Rgb { r: 255, g: 255, b: 141 },
    a200: Color.Rgb { r: 255, g: 255, b: 0 },
    a400: Color.Rgb { r: 255, g: 234, b: 0 },
    a700: Color.Rgb { r: 255, g: 214, b: 0 },
};

let MATERIAL_AMBER = AccentedPalette {
    c50:  Color.Rgb { r: 255, g: 248, b: 225 },
    c100: Color.Rgb { r: 255, g: 236, b: 179 },
    c200: Color.Rgb { r: 255, g: 224, b: 130 },
    c300: Color.Rgb { r: 255, g: 213, b: 79 },
    c400: Color.Rgb { r: 255, g: 202, b: 40 },
    c500: Color.Rgb { r: 255, g: 193, b: 7 },
    c600: Color.Rgb { r: 255, g: 179, b: 0 },
    c700: Color.Rgb { r: 255, g: 160, b: 0 },
    c800: Color.Rgb { r: 255, g: 143, b: 0 },
    c900: Color.Rgb { r: 255, g: 111, b: 0 },
    a100: Color.Rgb { r: 255, g: 229, b: 127 },
    a200: Color.Rgb { r: 255, g: 215, b: 64 },
    a400: Color.Rgb { r: 255, g: 196, b: 0 },
    a700: Color.Rgb { r: 255, g: 171, b: 0 },
};

let MATERIAL_ORANGE = AccentedPalette {
    c50:  Color.Rgb { r: 255, g: 243, b: 224 },
    c100: Color.Rgb { r: 255, g: 224, b: 178 },
    c200: Color.Rgb { r: 255, g: 204, b: 128 },
    c300: Color.Rgb { r: 255, g: 183, b: 77 },
    c400: Color.Rgb { r: 255, g: 167, b: 38 },
    c500: Color.Rgb { r: 255, g: 152, b: 0 },
    c600: Color.Rgb { r: 251, g: 140, b: 0 },
    c700: Color.Rgb { r: 245, g: 124, b: 0 },
    c800: Color.Rgb { r: 239, g: 108, b: 0 },
    c900: Color.Rgb { r: 230, g: 81, b: 0 },
    a100: Color.Rgb { r: 255, g: 209, b: 128 },
    a200: Color.Rgb { r: 255, g: 171, b: 64 },
    a400: Color.Rgb { r: 255, g: 145, b: 0 },
    a700: Color.Rgb { r: 255, g: 109, b: 0 },
};

let MATERIAL_DEEP_ORANGE = AccentedPalette {
    c50:  Color.Rgb { r: 251, g: 233, b: 231 },
    c100: Color.Rgb { r: 255, g: 204, b: 188 },
    c200: Color.Rgb { r: 255, g: 171, b: 145 },
    c300: Color.Rgb { r: 255, g: 138, b: 101 },
    c400: Color.Rgb { r: 255, g: 112, b: 67 },
    c500: Color.Rgb { r: 255, g: 87, b: 34 },
    c600: Color.Rgb { r: 244, g: 81, b: 30 },
    c700: Color.Rgb { r: 230, g: 74, b: 25 },
    c800: Color.Rgb { r: 216, g: 67, b: 21 },
    c900: Color.Rgb { r: 191, g: 54, b: 12 },
    a100: Color.Rgb { r: 255, g: 158, b: 128 },
    a200: Color.Rgb { r: 255, g: 110, b: 64 },
    a400: Color.Rgb { r: 255, g: 61, b: 0 },
    a700: Color.Rgb { r: 221, g: 44, b: 0 },
};

let MATERIAL_BROWN = NonAccentedPalette {
    c50:  Color.Rgb { r: 239, g: 235, b: 233 },
    c100: Color.Rgb { r: 215, g: 204, b: 200 },
    c200: Color.Rgb { r: 188, g: 170, b: 164 },
    c300: Color.Rgb { r: 161, g: 136, b: 127 },
    c400: Color.Rgb { r: 141, g: 110, b: 99 },
    c500: Color.Rgb { r: 121, g: 85, b: 72 },
    c600: Color.Rgb { r: 109, g: 76, b: 65 },
    c700: Color.Rgb { r: 93, g: 64, b: 55 },
    c800: Color.Rgb { r: 78, g: 52, b: 46 },
    c900: Color.Rgb { r: 62, g: 39, b: 35 },
};

let MATERIAL_GRAY = NonAccentedPalette {
    c50:  Color.Rgb { r: 250, g: 250, b: 250 },
    c100: Color.Rgb { r: 245, g: 245, b: 245 },
    c200: Color.Rgb { r: 238, g: 238, b: 238 },
    c300: Color.Rgb { r: 224, g: 224, b: 224 },
    c400: Color.Rgb { r: 189, g: 189, b: 189 },
    c500: Color.Rgb { r: 158, g: 158, b: 158 },
    c600: Color.Rgb { r: 117, g: 117, b: 117 },
    c700: Color.Rgb { r: 97, g: 97, b: 97 },
    c800: Color.Rgb { r: 66, g: 66, b: 66 },
    c900: Color.Rgb { r: 33, g: 33, b: 33 },
};

let MATERIAL_BLUE_GRAY = NonAccentedPalette {
    c50:  Color.Rgb { r: 236, g: 239, b: 241 },
    c100: Color.Rgb { r: 207, g: 216, b: 220 },
    c200: Color.Rgb { r: 176, g: 190, b: 197 },
    c300: Color.Rgb { r: 144, g: 164, b: 174 },
    c400: Color.Rgb { r: 120, g: 144, b: 156 },
    c500: Color.Rgb { r: 96, g: 125, b: 139 },
    c600: Color.Rgb { r: 84, g: 110, b: 122 },
    c700: Color.Rgb { r: 69, g: 90, b: 100 },
    c800: Color.Rgb { r: 55, g: 71, b: 79 },
    c900: Color.Rgb { r: 38, g: 50, b: 56 },
};
let MATERIAL_BLACK: Color = Color.Rgb { r: 0, g: 0, b: 0 };
let MATERIAL_WHITE: Color = Color.Rgb { r: 255, g: 255, b: 255 };
