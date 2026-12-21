// Time the same four visible rows while only the invisible suffix grows.
import ktui from "..";
import os;

fn main() {
    let area = ktui::rect(0, 0, 16, 4);
    var buf = ktui::buffer(area);
    for n in [4, 4096, 65536] {
        var doc = ktui::OwnedText { .. };
        var raw:   u8[>..]         = [];
        var lines: ktui::Line[>..] = [];
        for i in n {
            doc.push_line("hello");
            doc.push_span(" world");
            raw.append("hello world\n");
            lines.push(ktui::raw_line("hello world"));
        }
        for mode in 3 {
            buf.reset();
            var runs = 0;
            let start = clock_ns();
            while runs < 5 || clock_ns() - start < 50000000 {
                match mode {
                    0 => buf.render_widget(doc, area),
                    1 => buf.render_text_widget(area, ktui::raw_text(raw)),
                    _ => buf.render_text_widget(area, ktui::text_from_lines(lines)),
                }
                runs++;
            }
            let ns = (clock_ns() - start) / runs;
            assert(buf.symbol_at(10, 3) == "d");
            print(n, " ", mode, " ", ns);
        }
    }
}
