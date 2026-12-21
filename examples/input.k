// K ports of user-input and input-form. Use --form for three-field entry.
import ktui from "..";
import os;
import json;

root struct Editor {
    active:    bool    = false,
    cursor:    i64     = 0,
    input:     u8[>..] = [],
    messages:  u8[>..] = [],
    submitted: i64     = 0,
}

fn previous(bytes: const u8[:], index: i64) -> i64 {
    var i = 0;
    while i < index {
        let end, width = ktui::next_grapheme(bytes, i);
        if end >= index { return i; }
        i = end;
    }
    return 0;
}

fn insert(editor: Editor&, bytes: const u8[:]) {
    for b in bytes {
        editor.input.insert_at(editor.cursor, b);
        editor.cursor++;
    }
    // Inserting before an existing mark can join the two into one cluster.
    var i = 0;
    while i < editor.cursor {
        let end, width = ktui::next_grapheme(editor.input, i);
        i = end;
    }
    editor.cursor = i;
}

fn edit(editor: Editor&, key: ktui::KeyCode) -> bool {
    if !editor.active {
        if key.is_char('e') { editor.active = true; }
        return !key.is_char('q');
    }
    match key {
        Char c => {
            var bytes: u8[>..] = [];
            push_utf8(bytes, c.ch);
            editor.insert(bytes);
        },
        Enter => {
            format(editor.messages, editor.submitted, ": ", editor.input, "\n");
            editor.submitted++;
            editor.input.clear();
            editor.cursor = 0;
        },
        Esc => { editor.active = false; },
        Left => { editor.cursor = previous(editor.input, editor.cursor); },
        Right => {
            let end, width = ktui::next_grapheme(editor.input, editor.cursor);
            editor.cursor = end;
        },
        Backspace => {
            let start = previous(editor.input, editor.cursor);
            while editor.cursor > start { editor.cursor--; editor.input.remove_at(editor.cursor); }
        },
        _ => {},
    }
    return true;
}

fn cursor(frame: ktui::Frame&, x: i64, y: i64) {
    if x < frame.area().right() && y < frame.area().bottom() {
        frame.set_cursor_position(ktui::Position { x: x as u16, y: y as u16 });
    }
}

fn render(frame: ktui::Frame&, editor: const Editor&) {
    let areas = ktui::split_vertical(frame.area(), [ktui::length(1), ktui::length(3), ktui::constraint_min(1)]);
    let bold = ktui::style().bold();
    let help = [
        ktui::span("Press "),
        ktui::styled_span(if editor.active { "Esc" } else { "q" }, bold),
        ktui::span(if editor.active { " to stop editing, " } else { " to exit, " }),
        ktui::styled_span(if editor.active { "Enter" } else { "e" }, bold),
        ktui::styled_span(if editor.active { " to record the message" } else { " to start editing." },
            if editor.active { ktui::style() } else { bold }),
    ];
    let line = ktui::spanned_line(help);
    if !areas[0].is_empty() {
        frame.buffer.set_line(areas[0].x, areas[0].y,
            if editor.active { line } else { line.patch_style(ktui::style().rapid_blink()) }, areas[0].width);
    }
    let box = ktui::bordered().with_title(ktui::raw_line("Input"));
    let inner = box.inner(areas[1]);
    let position = ktui::string_width(editor.input[..editor.cursor]);
    let shift = if position >= inner.width && inner.width > 0 { position - inner.width + 1 } else { 0 };
    let style = if editor.active { ktui::styled(ktui::Color.Yellow) } else { ktui::style() };
    frame.render_widget(ktui::paragraph(editor.input).with_paragraph_block(box)
        .with_paragraph_style(style).with_scroll(shift, 0), areas[1]);
    if editor.active && !inner.is_empty() { cursor(frame, inner.x + position - shift, inner.y); }
    frame.render_widget(ktui::paragraph(editor.messages).with_paragraph_block(
        ktui::bordered().with_title(ktui::raw_line("Messages"))), areas[2]);
}

root struct Form {
    focus:     i64     = 0,
    first:     u8[>..] = [],
    last:      u8[>..] = [],
    age:       i64     = 0,
    submitted: bool    = false,
}

fn name_key(text: u8[>..]&, key: ktui::KeyCode) {
    match key {
        Char c => push_utf8(text, c.ch),
        Backspace => {
            let start = previous(text, text.len);
            while text.len > start { text.remove_at(text.len - 1); }
        },
        _ => {},
    }
}

fn edit(form: Form&, key: ktui::KeyCode) -> bool {
    if key == ktui::KeyCode.Esc { return false; }
    if key == ktui::KeyCode.Enter { form.submitted = true; return false; }
    if key == ktui::KeyCode.Tab { form.focus = (form.focus + 1) % 3; }
    else if form.focus == 0 { name_key(form.first, key); }
    else if form.focus == 1 { name_key(form.last, key); }
    else if key == ktui::KeyCode.Backspace { form.age /= 10; }
    else if key == ktui::KeyCode.Up || key.is_char('k') { if form.age < 130 { form.age++; } }
    else if key == ktui::KeyCode.Down || key.is_char('j') { if form.age > 0 { form.age--; } }
    else {
        match key {
            Char c => {
                if c.ch >= '0' && c.ch <= '9' {
                    let next = form.age * 10 + c.ch - '0';
                    if next <= 130 { form.age = next; }
                }
            },
            _ => {},
        }
    }
    return true;
}

fn render(frame: ktui::Frame&, form: const Form&) {
    let labels = ["First Name: ", "Last Name: ", "Age: "];
    var age: u8[>..] = [];
    format(age, form.age);
    let areas = ktui::split_vertical(frame.area(), [ktui::length(1), ktui::length(1), ktui::length(1)]);
    for label, i in labels {
        let area = areas[i];
        if area.is_empty() { continue; }
        let text = if i == 0 { form.first[..] } else if i == 1 { form.last[..] } else { age[..] };
        let end = frame.buffer.set_string(area.x, area.y, label, ktui::style().bold());
        frame.buffer.set_string(end, area.y, text, ktui::style());
        if form.focus == i {
            let x = area.x + label.len + ktui::string_width(text);
            frame.set_cursor_position(ktui::Position { x: (if x > 65535 { 65535 } else { x }) as u16, y: area.y });
        }
    }
}

fn submission(form: Form&) -> u8[>..] {
    var out: u8[>..] = [];
    out.append("{\n  \"first_name\": {\n    \"value\": ");
    json::format_string(out, form.first);
    out.append("\n  },\n  \"last_name\": {\n    \"value\": ");
    json::format_string(out, form.last);
    format(out, "\n  },\n  \"age\": {\n    \"value\": ", form.age, "\n  }\n}");
    return out;
}

fn snapshots() {
    var t = ktui::Terminal { .. };
    ktui::terminal(t, 64, 10);
    defer t.restore();
    var editor = Editor { active: true, .. };
    editor.insert("界é!");
    editor.edit(ktui::KeyCode.Left);
    editor.edit(ktui::KeyCode.Backspace);
    assert(editor.input == "界!" && editor.cursor == 3);
    editor.insert("a");
    assert(t.draw() { frame => render(frame, editor); });
    assert(t.cursor_position.x == 4);
    editor.edit(ktui::KeyCode.Enter);
    assert(t.draw() { frame => render(frame, editor); });
    assert(ktui::contains_bytes(t.current.render_to_string(), "0: 界a!"));
    var form = Form { .. };
    form.edit(ktui::KeyCode.Char { ch: 'A' });
    form.edit(ktui::KeyCode.Tab);
    form.edit(ktui::KeyCode.Tab);
    for c in "1309" { form.edit(ktui::KeyCode.Char { ch: c }); }
    assert(form.age == 130 && form.first == "A");
    form.edit(ktui::KeyCode.Down);
    assert(t.draw() { frame => render(frame, form); });
    assert(ktui::contains_bytes(t.current.render_to_string(), "Age: 129"));
    assert(!form.edit(ktui::KeyCode.Enter) && form.submitted);
    print("input and form snapshots passed");
}

fn main() {
    var use_form = false;
    for arg in args() {
        if arg == "--snapshot" { snapshots(); return; }
        if arg == "--form" { use_form = true; }
    }
    var editor = Editor { .. };
    var form = Form { .. };
    let ok = ktui::run() { t =>
        var success = true;
        var running = true;
        while running {
            let drawn = t.draw() { frame =>
                if use_form { render(frame, form); } else { render(frame, editor); }
            };
            if !drawn { success = false; break; }
            let event, received = ktui::read_event();
            if !received { success = false; break; }
            match event {
                Key k => {
                    if k.key.kind == ktui::KeyEventKind.Release { continue; }
                    running = if use_form { form.edit(k.key.code) } else { editor.edit(k.key.code) };
                },
                Paste p => {
                    if editor.active {
                        var clean: u8[>..] = [];
                        for b in p.text { if b >= 32 && b != 127 { clean.push(b); } }
                        editor.insert(clean);
                    }
                },
                _ => {},
            }
        }
        success
    };
    if !ok { print("terminal unavailable"); }
    else if form.submitted { print(submission(form)); }
    else if use_form { print("Canceled"); }
}
