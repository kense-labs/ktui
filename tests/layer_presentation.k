import ktui from "..";

fn main() {
    let area = ktui::rect(2, 3, 8, 4);
    let plain = ktui::paragraph("data");
    assert(plain.inner_if_some(area) == area);
    let mixed = [ktui::block_title(ktui::raw_line("x")),
        ktui::block_title(ktui::raw_line("y"), ktui::TitlePosition.Top)];
    let panel = ktui::new_block().with_positioned_titles(mixed);
    let top = plain.with_paragraph_block(panel);
    assert(top.inner_if_some(area) == ktui::rect(2, 4, 8, 3));
    let both = panel.with_title_position(ktui::TitlePosition.Bottom);
    let framed = plain.with_paragraph_block(both);
    assert(framed.inner_if_some(area) == ktui::rect(2, 4, 8, 2));
    var t = ktui::Terminal { .. };
    t.terminal(4, 1);
    var frame = t.get_frame();
    let items = [ktui::list_item("one"), ktui::list_item("last")];
    var selection = ktui::ListState { .. };
    selection.follow_last();
    frame.render_stateful_widget(ktui::list(items), selection);
    assert(selection.selected == 1 && frame.buffer.render_to_string() == "last");
}
