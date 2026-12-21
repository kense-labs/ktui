// A renderer is a static function or closure supplied by the application.
// The stateful form keeps the state separate from the borrowed description.
namespace ktui;

fn render_widget_ref<W, F>(frame: Frame&, widget: const W&, target: Rect) {
    F(widget, target, frame.buffer);
}

fn render_stateful_widget_ref<W, S, F>(frame: Frame&, widget: const W&, state: S&, target: Rect) {
    F(widget, target, frame.buffer, state);
}

fn render_stack<W, F>(frame: Frame&, widgets: const W[:], layout: Layout, area: Rect) {
    assert(widgets.len == layout.constraints.len);
    let chunks = layout.split(area);
    for widget, i in widgets {
        F(widget, chunks[i], frame.buffer);
    }
}

// Borrowed entries share the lifetime of their descriptions. A stack gives
// each child one layout chunk, layers render in order over the same region.
// Slot delegates to the application so mutable state stays outside the tree.
enum WidgetRef {
    Empty,
    String { text: const u8[:] },
    Stack { children: const WidgetRef[:], layout: Layout },
    Layers { children: const WidgetRef[:], margin: Margin },
    Slot { index: i64 },
    Span { value: const Span& },
    Line { value: const Line& },
    Text { value: const Text& },
    Masked { value: const Masked& },
    Paragraph { value: const Paragraph& },
    Block { value: const Block& },
    Clear { value: const Clear& },
    Fill { value: const Fill& },
    Shadow { value: const Shadow& },
    List { value: const List& },
    Table { value: const Table& },
    Scrollbar { value: const Scrollbar& },
    Tabs { value: const Tabs& },
    Gauge { value: const Gauge& },
    LineGauge { value: const LineGauge& },
    Sparkline { value: const Sparkline& },
    BarChart { value: const BarChart& },
    Chart { value: const Chart& },
    Monthly { value: const Monthly& },
    RatatuiLogo { value: const RatatuiLogo& },
    RatatuiMascot { value: const RatatuiMascot& },
    OwnedText { value: const OwnedText& },
}

fn widget_ref(text: const u8[:]) -> WidgetRef { WidgetRef.String { text: text } }
fn widget_ref(w: const Span&) -> WidgetRef { WidgetRef.Span { value: w } }
fn widget_ref(w: const Line&) -> WidgetRef { WidgetRef.Line { value: w } }
fn widget_ref(w: const Text&) -> WidgetRef { WidgetRef.Text { value: w } }
fn widget_ref(w: const OwnedText&) -> WidgetRef { WidgetRef.OwnedText { value: w } }
fn widget_ref(w: const Masked&) -> WidgetRef { WidgetRef.Masked { value: w } }
fn widget_ref(w: const Paragraph&) -> WidgetRef { WidgetRef.Paragraph { value: w } }
fn widget_ref(w: const Block&) -> WidgetRef { WidgetRef.Block { value: w } }
fn widget_ref(w: const Clear&) -> WidgetRef { WidgetRef.Clear { value: w } }
fn widget_ref(w: const Fill&) -> WidgetRef { WidgetRef.Fill { value: w } }
fn widget_ref(w: const Shadow&) -> WidgetRef { WidgetRef.Shadow { value: w } }
fn widget_ref(w: const List&) -> WidgetRef { WidgetRef.List { value: w } }
fn widget_ref(w: const Table&) -> WidgetRef { WidgetRef.Table { value: w } }
fn widget_ref(w: const Scrollbar&) -> WidgetRef { WidgetRef.Scrollbar { value: w } }
fn widget_ref(w: const Tabs&) -> WidgetRef { WidgetRef.Tabs { value: w } }
fn widget_ref(w: const Gauge&) -> WidgetRef { WidgetRef.Gauge { value: w } }
fn widget_ref(w: const LineGauge&) -> WidgetRef { WidgetRef.LineGauge { value: w } }
fn widget_ref(w: const Sparkline&) -> WidgetRef { WidgetRef.Sparkline { value: w } }
fn widget_ref(w: const BarChart&) -> WidgetRef { WidgetRef.BarChart { value: w } }
fn widget_ref(w: const Chart&) -> WidgetRef { WidgetRef.Chart { value: w } }
fn widget_ref(w: const Monthly&) -> WidgetRef { WidgetRef.Monthly { value: w } }
fn widget_ref(w: const RatatuiLogo&) -> WidgetRef { WidgetRef.RatatuiLogo { value: w } }
fn widget_ref(w: const RatatuiMascot&) -> WidgetRef { WidgetRef.RatatuiMascot { value: w } }

fn widget_stack(children: const WidgetRef[:], layout: Layout) -> WidgetRef {
    assert(children.len == layout.constraints.len);
    return WidgetRef.Stack { children: children, layout: layout };
}

fn widget_layers(children: const WidgetRef[:], margin: Margin = Margin { .. }) -> WidgetRef {
    return WidgetRef.Layers { children: children, margin: margin };
}

fn widget_slot(index: i64) -> WidgetRef { WidgetRef.Slot { index: index } }

struct WidgetJob { widget: const WidgetRef&, area: Rect }

// Use a work list so nesting depth does not consume the call stack. Push
// children in reverse to retain painter order for overlaps and callbacks.
fn render_widget_tree<F>(frame: Frame&, root: const WidgetRef&, area: Rect) {
    var job = WidgetJob { root, area };
    var pending: WidgetJob[>..<] = [];
    loop {
        let target = job.area;
        match job.widget {
            Empty => {},
            String s => frame.render_widget(s.text, target),
            Slot s => F(s.index, target, frame),
            Stack stack => {
                assert(stack.children.len == stack.layout.constraints.len);
                let parts = stack.layout.split(target);
                for n in stack.children.len {
                    let i = stack.children.len - 1 - n;
                    pending.push(WidgetJob { stack.children[i], parts[i] });
                }
            },
            Layers layers => {
                let inner = target.inner(layers.margin);
                for n in layers.children.len {
                    let i = layers.children.len - 1 - n;
                    pending.push(WidgetJob { layers.children[i], inner });
                }
            },
            Span w => frame.render_widget(w.value, target),
            Line w => frame.render_widget(w.value, target),
            Text w => frame.render_widget(w.value, target),
            OwnedText w => frame.render_widget(w.value, target),
            Masked w => frame.render_widget(w.value, target),
            Paragraph w => frame.render_widget(w.value, target),
            Block w => frame.render_widget(w.value, target),
            Clear w => frame.render_widget(w.value, target),
            Fill w => frame.render_widget(w.value, target),
            Shadow w => frame.render_widget(w.value, target),
            List w => frame.render_widget(w.value, target),
            Table w => frame.render_widget(w.value, target),
            Scrollbar w => frame.render_widget(w.value, target),
            Tabs w => frame.render_widget(w.value, target),
            Gauge w => frame.render_widget(w.value, target),
            LineGauge w => frame.render_widget(w.value, target),
            Sparkline w => frame.render_widget(w.value, target),
            BarChart w => frame.render_widget(w.value, target),
            Chart w => frame.render_widget(w.value, target),
            Monthly w => frame.render_widget(w.value, target),
            RatatuiLogo w => frame.render_widget(w.value, target),
            RatatuiMascot w => frame.render_widget(w.value, target),
        }
        if pending.len == 0 { break; }
        job = pending.pop();
    }
}

// Unbound slots are optional and leave the existing cells untouched.
fn render_widget(frame: Frame&, widget: WidgetRef, target: Rect) {
    frame.render_widget_tree(widget, target) { index, area, f => };
}
fn render_widget(frame: Frame&, widget: WidgetRef) {
    frame.render_widget(widget, frame.area());
}

fn render_widget_ref<W>(frame: Frame&, widget: const W&, target: Rect) {
    frame.render_widget(widget, target);
}

fn render_stateful_widget_ref<W, S>(frame: Frame&, widget: const W&, state: S&, target: Rect) {
    frame.render_stateful_widget(widget, state, target);
}

fn render_stateful_stack<W, S, F>(frame: Frame&, widgets: const W[:], states: S[:], layout: Layout, area: Rect) {
    assert(widgets.len == states.len && widgets.len == layout.constraints.len);
    let parts = layout.split(area);
    for widget, i in widgets { F(widget, parts[i], frame.buffer, states[i]); }
}

fn render_stateful_stack<W, S>(frame: Frame&, widgets: const W[:], states: S[:], layout: Layout, area: Rect) {
    assert(widgets.len == states.len && widgets.len == layout.constraints.len);
    let parts = layout.split(area);
    for widget, i in widgets { frame.render_stateful_widget(widget, states[i], parts[i]); }
}

// A buffer can host the same widgets as a frame. Its temporary frame only
// borrows the grid; rendering here never submits a frame or changes a cursor.
fn render_widget<W>(buf: Buffer&, widget: const W&, target: Rect) {
    var position = Position { .. };
    var visible = false;
    var frame = Frame { buffer: buf, cursor_position: position, cursor_visible: visible, .. };
    frame.render_widget(widget, target);
}

fn render_stateful_widget<W, S>(buf: Buffer&, widget: const W&, state: S&, target: Rect) {
    var position = Position { .. };
    var visible = false;
    var frame = Frame { buffer: buf, cursor_position: position, cursor_visible: visible, .. };
    frame.render_stateful_widget(widget, state, target);
}

fn render_widget_ref<W, F>(buf: Buffer&, widget: const W&, target: Rect) {
    F(widget, target, buf);
}

fn render_stateful_widget_ref<W, S, F>(buf: Buffer&, widget: const W&, state: S&, target: Rect) {
    F(widget, target, buf, state);
}

fn render_widget_ref<W>(buf: Buffer&, widget: const W&, target: Rect) {
    buf.render_widget(widget, target);
}

fn render_stateful_widget_ref<W, S>(buf: Buffer&, widget: const W&, state: S&, target: Rect) {
    buf.render_stateful_widget(widget, state, target);
}

// String literals are already borrowed slices, not references to a value.
fn render_widget_ref(frame: Frame&, text: const u8[:], target: Rect) {
    frame.buffer.render_widget(text, target);
}
fn render_widget_ref(buf: Buffer&, text: const u8[:], target: Rect) {
    buf.render_widget(text, target);
}

fn render_widget(frame: Frame&, mask: Masked, area: Rect) {
    let content = mask.value();
    frame.render_widget(raw_text(content), area);
}

fn render_widget(frame: Frame&, mask: Masked) { frame.render_widget(mask, frame.area()); }
