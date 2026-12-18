// Exercise borrowed rendering without frame encoding, I/O or diff overhead.
import ktui from "..";
import os;

fn measure(count: i64) {
    var entries:     ktui::WidgetRef[>..]  = [];
    var constraints: ktui::Constraint[>..] = [];
    for i in count {
        entries.push(ktui::widget_ref("a"));
        constraints.push(ktui::length(1));
    }
    let tree = ktui::widget_stack(entries, ktui::horizontal(constraints));
    var t = ktui::Terminal { .. };
    t.terminal(count, 1);
    defer t.restore();
    var f = t.get_frame();
    let area = f.area();
    let runs = 200000 / count;
    var start = clock_ns();
    for i in (runs + 10) {
        if i == 10 { start = clock_ns(); }
        f.render_widget(tree, area);
    }
    let elapsed = clock_ns() - start;
    for x in count { assert(f.buffer.cell(x, 0).symbol == "a"); }
    print(count, " children ns/frame=", elapsed / runs);
}

fn main() { for count in [1, 16, 128] { measure(count); } }
