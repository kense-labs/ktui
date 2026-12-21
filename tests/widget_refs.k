import ktui from "..";

struct Entry { label: const u8[:] }

fn draw_entry(w: const Entry&, area: ktui::Rect, buf: ktui::Buffer&, seen: i64&) {
    buf.set_stringn(area.x, area.y, w.label, area.width, ktui::style());
    seen++;
}

fn check_tree() {
    var t = ktui::Terminal { .. };
    t.terminal_with_options(20, 10, ktui::fixed_options(ktui::rect(3, 2, 12, 4)));
    defer t.restore();
    let border = ktui::bordered();
    let heading = ktui::styled_line("head", ktui::style().bold());
    let widths = [ktui::length(5), ktui::fill()];
    let columns = [ktui::widget_slot(1), ktui::widget_slot(0)];
    let heights = [ktui::length(1), ktui::length(1)];
    let rows = [ktui::widget_ref(heading), ktui::widget_stack(columns, ktui::horizontal(widths))];
    let body = ktui::widget_stack(rows, ktui::vertical(heights).with_margin(ktui::Margin { 1, 1 }));
    let layers: ktui::WidgetRef[4] = [
        ktui::widget_ref("overwritten"), ktui::widget_ref(border),
        ktui::WidgetRef.Empty, body,
    ];
    let tree = ktui::widget_layers(layers);
    let entries = [Entry { "right" }, Entry { "left" }];
    var visits: i64[2] = [0, 0];
    var order = 0;
    for i in 3 {
        assert(t.draw() { frame =>
            frame.render_widget_tree(tree, frame.area()) { id, region, f =>
                order = order * 10 + id;
                f.render_stateful_widget_ref(entries[id], visits[id], region, draw_entry);
            };
        });
        assert(t.current.render_to_string() == "┌──────────┐\n│head      │\n│left right│\n└──────────┘");
        assert(t.current.cell(4, 3).style.effective_modifiers() == ktui::BOLD);
        if i > 0 { assert(t.output.len == 0); }
    }
    assert(visits[0] == 3 && visits[1] == 3 && order == 101010);
    assert(t.draw() { frame =>
        frame.render_widget_ref(tree, frame.area());
    });
    assert(t.current.render_to_string() == "┌──────────┐\n│head      │\n│          │\n└──────────┘");
}

fn check_state() {
    var t = ktui::Terminal { .. };
    t.terminal(8, 2);
    defer t.restore();
    let parts = [ktui::fill(), ktui::fill()];
    let items = [ktui::list_item("a"), ktui::list_item("b"), ktui::list_item("c")];
    let list = ktui::List { items: items, highlight_symbol: ">", .. };
    let pair = [list, list];
    var states = [ktui::ListState { selected: 0, .. }, ktui::ListState { selected: 2, .. }];
    assert(t.draw() { f =>
        f.render_stateful_stack(pair, states, ktui::horizontal(parts), f.area());
    });
    assert(states[0].offset == 0 && states[1].offset == 1);
    assert(t.current.render_to_string() == ">a   b  \n b  >c  ");
    assert(t.draw() { f =>
        f.render_stateful_widget_ref(list, states[1], f.area());
    });
    assert(t.current.render_to_string() == " b      \n>c      ");
    let custom = [Entry { "left" }, Entry { "right" }];
    var hits: i64[2] = [7, 9];
    assert(t.draw() { f =>
        f.render_stateful_stack(custom, hits, ktui::horizontal(parts), f.area(), draw_entry);
    });
    assert(hits[0] == 8 && hits[1] == 10);
    assert(t.current.render_to_string() == "leftrigh\n        ");
}

fn check_strings() {
    var t = ktui::Terminal { .. };
    t.terminal_with_options(20, 20, ktui::fixed_options(ktui::rect(10, 10, 4, 2)));
    defer t.restore();
    assert(t.draw() { f =>
        f.render_widget_ref("hello", ktui::rect(9, 9, 10, 10));
        f.render_widget("x", ktui::rect(1, 1, 1, 1));
        f.render_widget("Y", ktui::rect(10, 11, 4, 0));
    });
    assert(t.current.render_to_string() == "hell\n    ");
    assert(t.draw() { f =>
        f.render_widget("a\nb界");
        f.render_widget(ktui::WidgetRef.Empty);
    });
    assert(t.current.render_to_string() == "ab界\n    ");
}
fn main() {
    check_tree();
    check_state();
    check_strings();
    check_owned_leaf();
    check_buffer();
    check_large_tree();
    check_leaves();
    print("borrowed widget and state tests passed");
}

fn check_buffer() {
    var grid = ktui::buffer(ktui::rect(4, 5, 8, 3));
    grid.render_widget("a", ktui::rect(4, 5, 1, 1));
    grid.render_widget_ref("b", ktui::rect(5, 5, 1, 1));
    assert(grid.render_to_string() == "ab      \n        \n        ");
    grid.reset();
    let p = ktui::paragraph("Hello").with_paragraph_block(ktui::bordered());
    grid.render_widget(p, grid.area);
    assert(grid.render_to_string() == "┌──────┐\n│Hello │\n└──────┘");
    grid.reset();
    let title = ktui::raw_line("header");
    let body = ktui::raw_text("one\ntwo");
    let children = [ktui::widget_ref(title), ktui::widget_ref(body)];
    let constraints = [ktui::length(1), ktui::fill()];
    let tree = ktui::widget_stack(children, ktui::vertical(constraints));
    grid.render_widget_ref(tree, grid.area);
    assert(grid.render_to_string() == "header  \none     \ntwo     ");
    grid.reset();
    let items = [ktui::list_item("cat"), ktui::list_item("dog")];
    let list = ktui::List { items: items, highlight_symbol: ">", .. };
    var state = ktui::ListState { selected: 1, .. };
    grid.render_stateful_widget_ref(list, state, grid.area);
    assert(grid.render_to_string() == " cat    \n>dog    \n        ");
    let entry = Entry { "tail" };
    var hits = 0;
    grid.render_stateful_widget_ref(entry, hits, ktui::rect(4, 7, 8, 1), draw_entry);
    assert(hits == 1 && grid.render_to_string() == " cat    \n>dog    \ntail    ");
    grid.render_widget_ref(entry, ktui::rect(4, 5, 8, 1)) { e, area, b =>
        b.render_widget(e.label, area);
    };
    assert(grid.render_to_string() == "tail    \n>dog    \ntail    ");
}

// Force work list growth while earlier siblings are still pending.
fn check_large_tree() {
    var t = ktui::Terminal { .. };
    t.terminal(2, 1);
    defer t.restore();
    var leaves: ktui::WidgetRef[>..] = [];
    for i in 257 { leaves.push(ktui::widget_slot(i)); }
    let group = ktui::widget_layers(leaves);
    let children = [group, group, ktui::widget_ref("OK")];
    let root = ktui::widget_layers(children);
    var seen = 0;
    assert(t.draw() { f =>
        f.render_widget_tree(root, f.area()) { index, region, child =>
            assert(index == seen % 257 && region == ktui::rect(0, 0, 2, 1));
            child.render_widget("xx", region);
            seen++;
        };
    });
    assert(seen == 514 && t.current.render_to_string() == "OK");
}

// Exercise every built-in leaf through the ordinary and borrowed dispatch
// paths. Use nonblank cells so clear and transparent content are observable.
fn compare_leaf<W>(widget: W) {
    let entry = ktui::widget_ref(widget);
    let area = ktui::rect(3, 2, 32, 12);
    for target in [area, ktui::rect(4, 3, 6, 3), ktui::rect(3, 2, 0, 0)] {
        var plain = ktui::filled_buffer(area, ktui::Cell { symbol: ".", .. });
        var borrowed = ktui::filled_buffer(area, ktui::Cell { symbol: ".", .. });
        plain.render_widget(widget, target);
        borrowed.render_widget(entry, target);
        ktui::assert_cells(plain, borrowed);
    }
}

fn check_leaves() {
    compare_leaf("hello");
    compare_leaf(ktui::span("界"));
    compare_leaf(ktui::raw_line("line"));
    compare_leaf(ktui::raw_text("abc\nxyz"));
    compare_leaf(ktui::masked("xyz", 0x2022));
    compare_leaf(ktui::paragraph("paragraph"));
    compare_leaf(ktui::bordered());
    compare_leaf(ktui::Clear {});
    compare_leaf(ktui::Fill { symbol: "#", .. });
    compare_leaf(ktui::Shadow { symbol: "x", .. });
    let items = [ktui::list_item("item")];
    compare_leaf(ktui::list(items));
    let cells = [ktui::raw_text("value")];
    let rows = [ktui::text_row(cells)];
    let widths = [ktui::fill()];
    compare_leaf(ktui::table(rows, widths));
    compare_leaf(ktui::Scrollbar { content_length: 22, .. });
    let titles = [ktui::raw_line("a"), ktui::raw_line("b")];
    compare_leaf(ktui::tabs(titles));
    compare_leaf(ktui::new_gauge(0.3));
    compare_leaf(ktui::line_gauge(0.7));
    let data: u64[3] = [1, 0, 3];
    compare_leaf(ktui::sparkline(data));
    let bars = [ktui::bar(3, "a")];
    compare_leaf(ktui::bar_chart(bars));
    let points = [ktui::DataPoint { 0.0, 0.0 }, ktui::DataPoint { 1.0, 1.0 }];
    let series = [ktui::dataset(points)];
    compare_leaf(ktui::chart(series));
    compare_leaf(ktui::monthly(ktui::date(2026, 12, 1)));
    compare_leaf(ktui::RatatuiLogo { .. });
    compare_leaf(ktui::RatatuiMascot { .. });
}

fn check_owned_leaf() {
    var doc = ktui::OwnedText { .. };
    doc.push_line("first");
    doc.push_line("second");
    let title = ktui::raw_line("title");
    let children = [ktui::widget_ref(title), ktui::widget_ref(doc)];
    let heights = [ktui::length(1), ktui::fill()];
    let tree = ktui::widget_stack(children, ktui::vertical(heights));
    let area = ktui::rect(4, 5, 6, 3);
    var buf = ktui::buffer(area);
    buf.render_widget(tree, area);
    assert(buf.render_to_string() == "title \nfirst \nsecond");
    // Keep the same tree while replacing the document's backing arrays.
    doc.clear();
    doc.push_line("new");
    for i in 1024 { doc.push_line("tail"); }
    buf.reset();
    buf.render_widget(tree, area);
    assert(buf.render_to_string() == "title \nnew   \ntail  ");
}
