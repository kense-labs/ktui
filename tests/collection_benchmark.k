// Measure selection jumps over single-line entries on a 12-row viewport.
import ktui from "..";
import os;

fn measure(count: i64) {
    var items: ktui::ListItem[>..] = [];
    for i in count { items.push(ktui::list_item("item")); }
    let list = ktui::list(items).with_highlight("> ",ktui::style());
    var buf = ktui::buffer(ktui::rect(0,0,12,12));
    let runs = if count > 1000 { 10 } else { 1000 };
    var start = clock_ns();
    for i in (runs+2) {
        var state = ktui::ListState { selected: count-1, .. };
        if i == 2 { start = clock_ns(); }
        ktui::render_list(buf,buf.area,list,state);
        assert(state.offset == count-12 && buf.cell(0,11).symbol == ">");
    }
    print(count," items ns/frame=",(clock_ns()-start)/runs);
}

fn main() { for count in [16,256,4096] { measure(count); } }
