import ktui from "..";

fn main() {
    var t = ktui::Terminal { .. };
    t.terminal(4,1);
    var frame = t.get_frame();
    let items = [ktui::list_item("one"),ktui::list_item("last")];
    var selection = ktui::ListState { .. };
    selection.follow_last();
    frame.render_stateful_widget(ktui::list(items),selection);
    assert(selection.selected == 1 && frame.buffer.render_to_string() == "last");
}
