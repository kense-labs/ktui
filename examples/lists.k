// List, table and scrolling examples. Use --offline for deterministic GitHub data.
// Adapted from ratatui/examples/apps, see RATATUI-LICENSE.txt.
import ktui from "..";
import tea_data;
import pulls;
import os;
import terminal_theme;

let APPS = ["todo-list", "table", "table-detail-tea", "async-github", "scrollbar"];
let TODOS = ["Rewrite everything with Rust!", "Rewrite all of your tui apps with Ratatui",
    "Pet your cat", "Walk with your dog", "Pay the bills", "Refactor list example"];
let NOTES = [
    "I can't hold my inner voice. He tells me to rewrite the complete universe with Rust",
    "Yes, you heard that right. Go and replace your tui with Ratatui.",
    "Minnak loves to be pet by you! Don't forget to pet and give some treats!",
    "Max is bored, go walk with him!",
    "Pay the train subscription!!!",
    "If you see this info that means I completed this task!"];
let CONTACTS = [
    ["Ada", "Rivera", "Cedar St", "Austin, TX"], ["Ali", "Chen", "Park Ln", "Denver, CO"],
    ["Bea", "Fox", "Gate Pl", "Boston, MA"], ["Cara", "Young", "West St", "Salem, OR"],
    ["Dan", "Ellis", "North Rd", "Sacramento, CA"], ["Eli", "Davis", "First Ave", "Oakland, CA"],
    ["Finn", "Clark", "Pond Dr", "Boulder, CO"], ["Gina", "Green", "Spring Ln", "Tampa, FL"],
    ["Hana", "Evans", "Grove Pl", "Phoenix, AZ"], ["Ira", "Shaw", "Oak Rd", "Chicago, IL"],
    ["Jo", "Bell", "Pine St", "Albany, NY"], ["Kai", "Lane", "Elm Rd", "Portland, OR"],
    ["Lee", "Park", "River Way", "Madison, WI"], ["Mei", "Nelson", "Rose Blvd", "Seattle, WA"],
    ["Nina", "Blake", "Union Ave", "Boise, ID"], ["Omar", "Wood", "Main St", "Bend, OR"],
    ["Pia", "Jones", "Market St", "Tulsa, OK"], ["Rui", "Miller", "Hill Rd", "Richmond, VA"],
    ["Sam", "Yu", "Birch Ave", "San Diego, CA"], ["Zoe", "King", "Orchard Way", "Atlanta, GA"]];
let PALETTE = [ktui::TAILWIND_BLUE, ktui::TAILWIND_EMERALD, ktui::TAILWIND_INDIGO, ktui::TAILWIND_RED];

struct Contacts {
    fields: u8[..96][60] = [""; 60],
    widths: i64[3]       = [0; 3],
}

// First names are unique and pre-sorted. Choose other fields once per session.
fn make_contacts(book: Contacts&, offline: bool) {
    for person, i in CONTACTS {
        var seed: u8[5] = [0; 5];
        if !offline { random_bytes(seed); }
        let surname = CONTACTS[(i + seed[0]) % CONTACTS.len][1];
        let road = CONTACTS[(i + seed[1]) % CONTACTS.len][2];
        let city = CONTACTS[(i + seed[2]) % CONTACTS.len][3];
        format(book.fields[i * 3], "\n", person[0], " ", surname, "\n");
        format(book.fields[i * 3 + 1], "\n", 10 + i + seed[3], " ", road, "\n", city, " ", 10000 + 317 * i + seed[4], "\n");
        format(book.fields[i * 3 + 2], "\n", person[0], ".", surname, "@example.org\n");
        for j in 3 {
            let width = ktui::raw_text(book.fields[i * 3 + j]).text_width();
            if width > book.widths[j] { book.widths[j] = width; }
        }
    }
}

enum Phase { Loading, Ready, Failed }
enum Command { None, Load }
enum Action { Next, Previous, Reload, Success, Failure, Tick }
struct Model {
    app:            i64,
    phase:          Phase            = Phase.Ready,
    tick:           i64              = 0,
    tea_count:      i64              = tea_data::MENU.len,
    tea_error:      const u8[:]      = "Load failed",
    pull_count:     i64              = 0,
    offline:        bool             = false,
    indexed:        bool             = false,
    scroll_columns: bool             = false,
    list:           ktui::ListState  = ktui::ListState { .. },
    table:          ktui::TableState = ktui::TableState { selected: 0, .. },
    done:           bool[6]          = [false, true, false, false, true, true],
    contacts:       Contacts         = Contacts { .. },
    theme:          i64              = 0,
    x:              i64              = 0,
    y:              i64              = 0,
}

fn update(m: Model&, action: Action) -> Command {
    if m.phase == Phase.Loading {
        if action == Action.Success {
            m.phase = Phase.Ready;
            m.table = ktui::TableState { selected: 0, .. };
            if (m.app == 3 && m.pull_count == 0) || (m.app == 2 && m.tea_count == 0) { m.table.select_none(); }
        } else if action == Action.Failure { m.phase = Phase.Failed; }
        else if action == Action.Tick { m.tick++; }
    } else if action == Action.Reload {
        m.phase = Phase.Loading;
        m.tick = 0;
        return Command.Load;
    } else if m.phase == Phase.Ready {
        if action == Action.Next {
            if m.app == 2 { m.table.select_next(m.tea_count); }
            else if m.pull_count > 0 { m.table.select_next(m.pull_count); }
        } else if action == Action.Previous {
            if m.app == 2 { m.table.select_previous(m.tea_count); }
            else if m.pull_count > 0 { m.table.select_previous(m.pull_count); }
        }
    }
    return Command.None;
}

fn handle(m: Model&, code: ktui::KeyCode, shift: bool = false) -> Command {
    let up = code.is_char('k') || code == ktui::KeyCode.Up;
    let down = code.is_char('j') || code == ktui::KeyCode.Down;
    let left = code.is_char('h') || code == ktui::KeyCode.Left;
    let right = code.is_char('l') || code == ktui::KeyCode.Right;
    if m.app == 0 {
        if up { m.list.select_previous(TODOS.len); }
        else if down { m.list.select_next(TODOS.len); }
        else if left { m.list.select_none(); }
        else if code.is_char('g') || code == ktui::KeyCode.Home { m.list.select_first(); }
        else if code.is_char('G') || code == ktui::KeyCode.End { m.list.select_last(TODOS.len); }
        else if code.is_char('t') {
            m.list.selection_mode = if m.list.selection_mode == ktui::SelectionMode.Clamp { ktui::SelectionMode.Wrap } else { ktui::SelectionMode.Clamp };
        } else if (right || code == ktui::KeyCode.Enter) && m.list.selected >= 0 {
            let i = m.list.selected;
            m.done[i] = !m.done[i];
        }
    } else if m.app == 1 {
        if up || down {
            let delta = if up { -1 } else { 1 };
            m.table.select((m.table.selected + CONTACTS.len + delta) % CONTACTS.len);
        } else if code.is_char('L') || (right && shift) { m.theme = (m.theme + 1) % 4; }
        else if code.is_char('H') || (left && shift) { m.theme = (m.theme + 3) % 4; }
        else if left { m.table.select_previous_column(3); }
        else if right { m.table.select_next_column(3); }
    } else if m.app == 4 {
        if up && m.y > 0 { m.y--; }
        if down && m.y < 65535 { m.y++; }
        if left && m.x > 0 { m.x--; }
        if right && m.x < 65535 { m.x++; }
    } else {
        if code.is_char('r') { return m.update(Action.Reload); }
        if up { return m.update(Action.Previous); }
        if down { return m.update(Action.Next); }
    }
    return Command.None;
}

fn todo_color(indexed: bool, color: ktui::Color, index: u8) -> ktui::Color {
    if indexed { return ktui::Color.Indexed { index: index }; }
    return color;
}

fn todo(frame: ktui::Frame&, m: Model&) {
    let indexed = m.indexed;
    let normal = todo_color(indexed, ktui::TAILWIND_SLATE.c950, 16);
    let alternate = todo_color(indexed, ktui::TAILWIND_SLATE.c900, 17);
    let selected = todo_color(indexed, ktui::TAILWIND_SLATE.c800, 18);
    let text = todo_color(indexed, ktui::TAILWIND_SLATE.c200, 252);
    let completed = todo_color(indexed, ktui::TAILWIND_GREEN.c500, 41);
    let header = ktui::bg(ktui::styled(todo_color(indexed, ktui::TAILWIND_SLATE.c100, 255)),
        todo_color(indexed, ktui::TAILWIND_BLUE.c800, 25));
    let sections = ktui::split_vertical(frame.area(), [ktui::length(2), ktui::fill(), ktui::length(2)]);
    let content = ktui::split_vertical(sections[1], [ktui::fill(), ktui::fill()]);
    let center = ktui::Alignment.Center;
    frame.render_widget(ktui::paragraph_from_text(ktui::raw_text("Ratatui Todo List Example").aligned_text(center))
        .with_paragraph_style(ktui::style().bold()), sections[0]);
    let mode = if m.list.selection_mode == ktui::SelectionMode.Clamp { "clamp" } else { "wrap" };
    var footer: u8[>..] = [];
    format(footer, "Use ↓↑ to move, ← to unselect, → to change status, g/G to go top/bottom.\nt: toggle clamp/wrap (", mode, ") | q/Esc: quit");
    frame.render_widget(ktui::paragraph_from_text(ktui::raw_text(footer).aligned_text(center)), sections[2]);
    let panel = ktui::Block { .. }.with_borders(ktui::BORDER_TOP).with_border_set(ktui::EMPTY_BORDER)
        .with_border_style(header).with_block_style(ktui::bg(ktui::style(), normal));
    var labels: u8[..128][6] = [""; 6];
    for title, i in TODOS {
        labels[i].append(if m.done[i] { " ✓ " } else { " ☐ " });
        labels[i].append(title);
    }
    var items: ktui::ListItem[>..] = [];
    for i in TODOS.len {
        var item = ktui::list_item_from_text(ktui::raw_text(labels[i]).styled_text(
            ktui::styled(if m.done[i] { completed } else { text })));
        item.style = ktui::bg(ktui::style(), if i % 2 == 0 { normal } else { alternate });
        items.push(item);
    }
    let list = ktui::list(items).with_list_block(panel.with_title(ktui::raw_line("TODO List").aligned_line(center)))
        .with_highlight(">", ktui::bg(ktui::style().bold(), selected)).with_highlight_spacing(ktui::HighlightSpacing.Always);
    frame.render_stateful_widget(list, m.list, content[0]);
    var info: u8[>..] = [];
    let index = m.list.selected;
    if index < 0 { info.append("Nothing selected..."); }
    else { format(info, if m.done[index] { "✓ DONE: " } else { "☐ TODO: " }, NOTES[index]); }
    let details = panel.with_title(ktui::raw_line("TODO Info").aligned_line(center)).with_padding(ktui::horizontal_padding(1));
    frame.render_widget(ktui::paragraph(info).with_paragraph_block(details).with_paragraph_style(ktui::styled(text)).with_wrap(false), content[1]);
}

fn tea_page(frame: ktui::Frame&, m: Model&) {
    let panel = ktui::bordered().with_title(ktui::raw_line(" Teas "));
    if m.phase == Phase.Loading {
        let spinner = ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"];
        var text: u8[..64] = "";
        format(text, spinner[m.tick % 10], " Loading the tea menu");
        frame.render_widget(ktui::paragraph(text).with_paragraph_block(
            panel.with_bottom_title(ktui::raw_line(" (q) quit "))));
        return;
    }
    if m.phase == Phase.Failed {
        var text: u8[>..] = [];
        format(text, "Couldn't load the tea menu: ", m.tea_error);
        frame.render_widget(ktui::paragraph(text).with_wrap(true).with_paragraph_block(
            panel.with_bottom_title(ktui::raw_line(" (r) retry | (q) quit "))));
        return;
    }
    let areas = ktui::split_vertical(frame.area(), [ktui::fill(), ktui::fill()]);
    var cells: ktui::Text[42] = [ktui::Text { .. }; 42];
    for i in m.tea_count {
        for j in 3 { cells[3 * i + j] = ktui::raw_text(tea_data::MENU[i][j]); }
    }
    var rows: ktui::Row[>..] = [];
    for i in m.tea_count { rows.push(ktui::text_row(cells[3 * i..3 * i + 3])); }
    let header = [ktui::raw_text("Name"), ktui::raw_text("Kind"), ktui::raw_text("Origin")];
    let widths = [ktui::length(18), ktui::length(8), ktui::fill()];
    var table = ktui::table(rows, widths).with_table_block(panel)
        .with_table_highlight("", ktui::style().reversed());
    table.header = ktui::text_row(header);
    table.header.style = ktui::style().bold();
    table.has_header = true;
    frame.render_stateful_widget(table, m.table, areas[0]);
    let box = ktui::bordered().with_bottom_title(ktui::raw_line(" (↑/↓) select | (r) reload | (q) quit "));
    if m.table.selected < 0 {
        frame.render_widget(ktui::paragraph("No tea selected").with_paragraph_block(box), areas[1]);
        return;
    }
    let entry = tea_data::MENU[m.table.selected];
    var detail: u8[>..]  = [];
    var title:  u8[..64] = "";
    format(title, " ", entry[0], " ");
    format(detail, "Brew at ", entry[3], " for ", entry[4], ".\n\n", entry[5]);
    let detail_panel = box.with_title(ktui::raw_line(title)).with_padding(ktui::uniform_padding(1));
    frame.render_widget(ktui::paragraph(detail).with_wrap(true).with_paragraph_block(detail_panel), areas[1]);
}

fn table_page(frame: ktui::Frame&, m: Model&) {
    let areas = ktui::split_vertical(frame.area(), [ktui::constraint_min(5), ktui::length(4)]);
    let color = PALETTE[m.theme];
    let slate = ktui::TAILWIND_SLATE;
    let text = ktui::styled(slate.c200);
    let accent = ktui::styled(color.c400);
    let header = [ktui::raw_text("Name"), ktui::raw_text("Address"), ktui::raw_text("Email")];
    var cells: ktui::TableCell[60] = [ktui::TableCell { .. }; 60];
    for i in cells.len { cells[i] = ktui::table_cell(ktui::raw_text(m.contacts.fields[i])); }
    cells[10] = ktui::table_cell(ktui::raw_text(
        "\n[no address or email address is available for this person]\n")).with_column_span(2);
    var rows: ktui::Row[>..] = [];
    for i in CONTACTS.len {
        var row = ktui::cell_row(cells[3 * i..3 * i + 3]);
        row.height = 4;
        row.style = text.on(if i % 2 == 0 { slate.c950 } else { slate.c900 });
        rows.push(row);
    }
    let sizes = m.contacts.widths;
    let widths = [ktui::length(sizes[0] + 1), ktui::constraint_min(sizes[1] + 1), ktui::constraint_min(sizes[2])];
    let bar = ktui::raw_text("\n █ \n █ \n");
    var table = ktui::table(rows, widths).with_table_highlight(bar, accent.reversed())
        .with_column_highlight_style(accent).with_cell_highlight_style(ktui::styled(color.c600).reversed())
        .with_table_highlight_spacing(ktui::HighlightSpacing.Always);
    table.auto_scroll_columns = m.scroll_columns;
    table.style = ktui::style().on(slate.c950);
    table.header = ktui::text_row(header);
    table.header.style = text.on(color.c900);
    table.has_header = true;
    frame.render_stateful_widget(table, m.table, areas[0]);
    let scroll = ktui::Scrollbar { position: (4 * m.table.selected) as u64,
        content_length: (4 * (CONTACTS.len - 1)) as u64, style: ktui::styled(ktui::Color.Reset), arrows: false, .. };
    frame.render_widget(scroll, areas[0].inner(ktui::Margin { vertical: 1, horizontal: 1 }));
    let help = ktui::raw_text("(Esc) quit | (↑) move up | (↓) move down | (←) move left | (→) move right\n(Shift + →) next color | (Shift + ←) previous color");
    let panel = ktui::bordered().with_border_type(ktui::BorderType.Double).with_border_style(accent);
    frame.render_widget(ktui::paragraph_from_text(help.aligned_text(ktui::Alignment.Center))
        .with_paragraph_style(text.on(slate.c950)).with_paragraph_block(panel), areas[1]);
}

fn scrollbars(frame: ktui::Frame&, m: const Model&) {
    let quarter = ktui::percentage(25);
    let rows = ktui::split_vertical(frame.area(), [ktui::constraint_min(1), quarter, quarter, quarter, quarter]);
    let bold = ktui::style().bold();
    let gray = ktui::styled(ktui::Color.Gray);
    let heading = ktui::Block { .. }.with_title_alignment(ktui::Alignment.Center)
        .with_title(ktui::styled_line("Use h j k l or ◄ ▲ ▼ ► to scroll ", bold));
    frame.render_widget(heading, rows[0]);
    let sentence = "Veeeeeeeeeeeeeeeery    loooooooooooooooooong   striiiiiiiiiiiiiiiiiiiiiiiiiing.   ";
    var long_line: u8[>..] = [];
    for i in (frame.area().width / sentence.len + 4) { long_line.append(sentence); }
    long_line.push('\n');
    let red = ktui::styled(ktui::Color.Red);
    let password = ktui::masked("password").value();
    let parts = [ktui::span("Masked text: "), ktui::styled_span(password, red)];
    let group = [
        ktui::raw_line("This is a line "),
        ktui::styled_line("This is a line   ", red),
        ktui::styled_line("This is a line", ktui::bg(ktui::style(), ktui::Color.DarkGray)),
        ktui::styled_line("This is a longer line", ktui::style().crossed_out()),
        ktui::raw_line(long_line), ktui::styled_line("This is a line", ktui::reset_style()),
        ktui::spanned_line(parts),
    ];
    var lines: ktui::Line[>..] = [];
    lines.append(group);
    lines.append(group);
    let text = ktui::paragraph_from_text(ktui::text_from_lines(lines)).with_paragraph_style(gray);
    let titles = ["Vertical scrollbar with arrows",
        "Vertical scrollbar without arrows, without track symbol and mirrored",
        "Horizontal scrollbar with only begin arrow & custom thumb symbol",
        "Horizontal scrollbar without arrows & custom thumb and track symbol"];
    let bottom = ktui::ScrollbarOrientation.HorizontalBottom;
    let bars = [
        ktui::Scrollbar { begin_symbol: "↑", end_symbol: "↓", .. },
        ktui::Scrollbar { orientation: ktui::ScrollbarOrientation.VerticalLeft, arrows: false, show_track: false, .. },
        ktui::Scrollbar { orientation: bottom, thumb_symbol: "🬋", show_end: false, .. },
        ktui::Scrollbar { orientation: bottom, thumb_symbol: "░", track_symbol: "─", .. },
    ];
    for title, i in titles {
        let area = rows[i + 1];
        let panel = ktui::bordered().with_block_style(gray).with_title(ktui::styled_line(title, bold));
        frame.render_widget(text.with_paragraph_block(panel)
            .with_scroll(if i < 2 { 0 } else { m.x }, if i < 2 { m.y } else { 0 }), area);
        let inset = ktui::Margin { vertical: if i == 1 { 1 } else { 0 }, horizontal: if i >= 2 { 1 } else { 0 } };
        var bar = bars[i];
        bar.position = (if i < 2 { m.y } else { m.x }) as u64;
        bar.content_length = (if i < 2 { lines.len } else { long_line.len }) as u64;
        frame.render_widget(bar, area.inner(inset));
    }
}

fn pull_table(frame: ktui::Frame&, m: Model&, page: const pulls::Page&) {
    let regions = ktui::split_vertical(frame.area(), [ktui::length(1), ktui::fill()]);
    let title = ktui::styled_line("Ratatui async example", ktui::style().bold()).aligned_line(ktui::Alignment.Center);
    frame.render_widget(title, regions[0]);
    let phase = match m.phase {
        Loading => "Loading", Failed => "Error", Ready => if m.offline { "Loaded (offline)" } else { "Loaded" },
    };
    let titles = [ktui::raw_line("Pull Requests"), ktui::raw_line(phase).aligned_line(ktui::Alignment.Right)];
    let panel = ktui::bordered().with_titles(titles).with_bottom_title(ktui::raw_line("j/k to scroll, q to quit"));
    var cells: ktui::Text[>..] = [];
    for entry in page.entries {
        cells.push(ktui::raw_text(page.text[entry.start..entry.title]));
        cells.push(ktui::raw_text(page.text[entry.title..entry.link]));
        cells.push(ktui::raw_text(page.text[entry.link..entry.end]));
    }
    var rows: ktui::Row[>..] = [];
    for i in page.entries.len { rows.push(ktui::text_row(cells[i * 3..i * 3 + 3])); }
    let widths = [ktui::length(5), ktui::fill(), ktui::constraint_max(49)];
    let table = ktui::table(rows, widths).with_table_block(panel)
        .with_table_highlight(">>", ktui::style().on(ktui::Color.Blue))
        .with_table_highlight_spacing(ktui::HighlightSpacing.Always);
    frame.render_stateful_widget(table, m.table, regions[1]);
    if m.phase != Phase.Ready || page.entries.len == 0 {
        let inner = panel.inner(regions[1]);
        let spinner = ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"];
        var msg: u8[>..] = [];
        if m.phase == Phase.Loading { format(msg, spinner[m.tick % 10], " Loading pull requests"); }
        else if m.phase == Phase.Failed { msg.append("Load failed. Press r to retry."); }
        else { msg.append("No open pull requests."); }
        frame.render_widget(ktui::paragraph(msg), inner);
    }
}

fn view(t: ktui::Terminal&, m: Model&, page: const pulls::Page&) -> bool {
    t.draw() { frame =>
        if m.app == 3 { pull_table(frame, m, page); }
        else if m.app == 2 { tea_page(frame, m); }
        else if m.app == 0 { todo(frame, m); }
        else if m.app == 4 { scrollbars(frame, m); }
        else { table_page(frame, m); }
    }
}

fn snapshots() {
    var page = pulls::Page { .. };
    assert(page.parse_page(pulls::SAMPLE) && page.entries.len == 2);
    let markers = ["Todo List", "Ada Rivera", "Sencha", "Pull Requests", "Vertical scrollbar with arrows"];
    var t = ktui::Terminal { .. };
    ktui::terminal(t, 88, 28);
    defer t.restore();
    for name, i in APPS {
        var m = Model { app: i, pull_count: page.entries.len, offline: true, .. };
        if i == 1 { make_contacts(m.contacts, true); }
        if i == 2 || i == 3 {
            assert(m.update(Action.Reload) == Command.Load);
            assert(m.update(Action.Reload) == Command.None);
            m.update(Action.Failure);
            assert(view(t, m, page) && ktui::contains_bytes(t.current.render_to_string(), "Load failed"));
            assert(m.update(Action.Reload) == Command.Load);
            m.update(Action.Success);
        }
        assert(view(t, m, page) && ktui::contains_bytes(t.current.render_to_string(), markers[i]));
        m.handle(ktui::KeyCode.Down);
        m.handle(ktui::KeyCode.Right);
        assert(view(t, m, page));
        if i == 0 { assert(m.done[0]); }
        if i == 1 { assert(m.table.selected == 1 && m.table.selected_column == 0); }
        if i == 2 { assert(ktui::contains_bytes(t.current.render_to_string(), "Gyokuro")); }
        if i == 3 { assert(m.table.selected == 1 && ktui::contains_bytes(t.current.render_to_string(), ">>103")); }
        if i == 4 { assert(m.x == 1 && m.y == 1); }
    }
    print("list and table snapshots passed");
}

fn main() {
    var program: u8[>..] = [];
    var version: u8[>..] = [];
    env("TERM_PROGRAM", program);
    env("TERM_PROGRAM_VERSION", version);
    var m = Model { app: 0, indexed: !terminal_theme::true_color(program, version), .. };
    for arg in args() {
        if arg == "--offline" { m.offline = true; }
        if arg == "--scroll-columns" { m.scroll_columns = true; }
        if arg == "--snapshot" { snapshots(); return; }
        for name, i in APPS { if arg == name { m.app = i; } }
    }
    var page = pulls::Page { .. };
    if m.app == 1 {
        make_contacts(m.contacts, m.offline);
        if m.scroll_columns { m.table.select_column(0); }
    }
    var request = pulls::Request { .. };
    defer request.cancel();
    let ok = ktui::run() { t =>
        var success = true;
        var command = if m.app == 2 || m.app == 3 { m.update(Action.Reload) } else { Command.None };
        var deadline = 0;
        var next_tick = 0;
        loop {
            if command == Command.Load {
                if m.app == 2 {
                    let now = clock_ns();
                    deadline = now + 2000000000;
                    next_tick = now + 80000000;
                }
                else {
                    page.clear();
                    m.pull_count = 0;
                    if m.offline {
                        assert(page.parse_page(pulls::SAMPLE));
                        m.pull_count = page.entries.len;
                        m.update(Action.Success);
                    } else if !request.start() { m.update(Action.Failure); }
                }
                command = Command.None;
            }
            if m.phase == Phase.Loading {
                if m.app == 2 {
                    let now = clock_ns();
                    if now >= deadline { m.update(Action.Success); }
                    else if now >= next_tick { m.update(Action.Tick); next_tick = now + 80000000; }
                }
                else {
                    match request.poll(page) {
                        Loaded => { m.pull_count = page.entries.len; m.update(Action.Success); },
                        Failed => { m.update(Action.Failure); },
                        Pending => { m.update(Action.Tick); },
                    }
                }
            }
            if !view(t, m, page) { success = false; break; }
            var timeout = -1;
            if m.phase == Phase.Loading {
                timeout = 16;
                if m.app == 2 {
                    let wake = if next_tick < deadline { next_tick } else { deadline };
                    let delay = wake - clock_ns();
                    if delay <= 0 { continue; }
                    timeout = (delay + 999999) / 1000000;
                }
            }
            let event, status = ktui::poll_event_checked(timeout);
            if status == ktui::ReadStatus.Timeout { continue; }
            if status == ktui::ReadStatus.InputError { success = false; break; }
            match event {
                Key k => {
                    if k.key.kind == ktui::KeyEventKind.Release { continue; }
                    if k.key.code == ktui::KeyCode.Esc || k.key.code.is_char('q') { break; }
                    command = m.handle(k.key.code, (k.key.modifiers & ktui::SHIFT) != 0);
                },
                _ => {},
            }
        }
        success
    };
    if !ok { print("terminal unavailable"); }
}
