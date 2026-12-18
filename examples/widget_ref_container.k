import ktui from "..";
import os;

fn render(frame: ktui::Frame&) {
    let border = ktui::bordered();
    let hello = [ktui::widget_ref("Hello")];
    let greeting = [ktui::widget_ref(border), ktui::widget_layers(hello, ktui::Margin { 1, 1 })];
    let farewell = ktui::paragraph("Goodbye").with_paragraph_block(ktui::bordered());
    let items = [ktui::widget_layers(greeting), ktui::widget_ref(farewell)];
    let sizes = [ktui::percentage(50), ktui::percentage(50)];
    let container = ktui::widget_stack(items, ktui::vertical(sizes));
    frame.render_widget(container);
}

fn main() {
    for arg in args() {
        if arg == "--snapshot" {
            var t = ktui::Terminal { .. };
            ktui::terminal(t, 10, 6);
            defer t.restore();
            assert(t.draw(render));
            assert(t.current.render_to_string() == "┌────────┐\n│Hello   │\n└────────┘\n┌────────┐\n│Goodbye │\n└────────┘");
            print("widget reference container passed");
            return;
        }
    }
    let ok = ktui::run() { t =>
        var done = false;
        var success = true;
        while !done {
            if !t.draw(render) { success = false; break; }
            let event, status = ktui::poll_event_checked();
            if status == ktui::ReadStatus.InputError { success = false; break; }
            match event { Key k => { done = k.key.kind == ktui::KeyEventKind.Press; }, _ => {}, }
        }
        success
    };
    if !ok { print("terminal unavailable"); }
}
