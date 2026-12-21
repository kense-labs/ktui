import ktui from "..";
struct Label { number: i64 }
fn write_display(out: u8[>..]&, value: Label) { format(out, "item ", value.number); }
fn main() {
    let s = ktui::span("a\nb\r\n");
    assert(s.display() == "ab");
    ktui::to_line(123) { line => assert(line.display() == "123"); };
    ktui::to_span("a\nb") { part => assert(part.content == "a\nb"); };
    var doc = ktui::OwnedText { .. };
    s.to_text() { text => text.into_owned(doc); };
    assert(doc.display() == "ab");
    ktui::to_text(Label { 3 }, write_display) { text => assert(text.content == "item 3"); };
    doc.to_span() { part => assert(part.content == "ab"); };
    assert(ktui::display(true) == "true");
    assert(ktui::display(-42) == "-42");
    assert(ktui::display(ktui::raw_text("a\nb\r\nc")) == "a\nb\nc");
    assert(ktui::display(ktui::masked("secret")) == "******");
    let parts = [ktui::span("a\r"), ktui::span("\nb")];
    let line = ktui::spanned_line(parts);
    let rows = [ktui::raw_line(""), line, ktui::raw_line("")];
    let source = ktui::text_from_lines(rows);
    assert(source.display() == "\na\rb\n");
    var out: u8[>..] = "prefix:";
    ktui::write_display(out, source);
    assert(out == "prefix:\na\rb\n");
    source.to_text() { text => text.into_owned(doc); };
    assert(doc.display() == "\na\rb");
    var buf = ktui::buffer(ktui::rect(0, 0, 6, 2));
    ktui::to_line(Label { 7 }, write_display) { row => buf.render_widget(row, buf.area); };
    ktui::to_span(-123) { part => buf.render_widget(part, ktui::rect(0, 1, 6, 1)); };
    assert(buf.render_to_string() == "item 7\n-123  ");
    print("display passed");
}
