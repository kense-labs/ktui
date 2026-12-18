import ktui from "..";
import os;

fn main() {
    var input: u8[>..] = [];
    read_stdin(input);
    assert(input.len == 8192 * 16);
    var output: u8[>..] = [];
    for i in 8192 {
        let s, valid = ktui::style_from_record(input[16 * i..16 * (i + 1)]);
        assert(valid && s.add_modifier == i && s.sub_modifier == 8191 - i);
        let bg: ktui::Color = ktui::Color.Indexed { index: (i % 256) as u8 };
        assert(s.bg == bg);
        let line: ktui::Color = ktui::Color.Rgb { 255, 0, (i % 256) as u8 };
        assert(s.underline_color == line);
        if i % 18 == 0 { assert(s.fg == ktui::Color.Reset && s.reset_colors == 0); }
        else if i % 18 == 1 { assert(s.fg == ktui::Color.Reset && s.reset_colors == ktui::RESET_FG); }
        else { assert(s.fg == ktui::RECORD_COLORS[i % 18 - 2]); }
        output.append(s.style_record());
    }
    write_stdout(output);
}
