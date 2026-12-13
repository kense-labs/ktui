# ktui

[![CI](https://github.com/kense-labs/ktui/actions/workflows/ci.yml/badge.svg)](https://github.com/kense-labs/ktui/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/kense-labs/ktui)](https://github.com/kense-labs/ktui/releases)
[![Coverage](https://img.shields.io/badge/coverage-100.00%25-brightgreen)](tests/coverage.py)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

English · [简体中文](README.zh-CN.md)

Build terminal interfaces in [K](https://github.com/kense-labs/klang) on macOS, Linux and Windows. Draw widgets into a frame and let `Terminal` compare it with the previous frame. The ANSI backend writes just the changed cells and cursor state.

K applications need the K toolchain (verified on `k v0.5.0` for macOS/Linux and `k v0.4.1` for Windows) and a C compiler. Both POSIX ([posix_input.k](src/infrastructure/posix_input.k)) and Windows ([windows_input.k](src/infrastructure/windows_input.k)) input decoders run in pure K; [native.c](src/infrastructure/native.c) provides only thin OS syscall shims. Rust is optional—only needed for upstream comparisons and the separate [Cargo compatibility package](compat/README.md) or [style adapters](interop/README.md).

[Examples](EXAMPLES.md) · [Architecture](ARCHITECTURE.md) · [API index](API.md) · [Method index](METHODS.md) · [Ratatui migration and verification](PARITY.md) · [Changelog](CHANGELOG.md) · [Security](SECURITY.md)

## Install & Releases

Download prebuilt release bundles (pure-K package + demo binaries + `SHA256SUMS`) for macOS ARM64, Linux x64, and Windows x64 from [GitHub Releases](https://github.com/kense-labs/ktui/releases), or clone the repository directly.

## Quick start

With `k` on your PATH, run these commands from the repository root. Press `q` to quit the demo.

```sh
k run examples/hello.k
k build examples/dashboard.k -o dashboard
./dashboard
```

To use a local checkout, put `main.k` next to the `ktui` directory. Run `k run main.k` from that parent directory.

```k
import ktui from "./ktui";

fn main() {
    var terminal = ktui::Terminal { .. };
    if !ktui::init(terminal) { return; }
    defer ktui::restore(terminal);

    var running = true;
    while running {
        let drawn = terminal.draw() { frame =>
            frame.render_widget("hello world");
        };
        if !drawn { break; }

        let event, ok = ktui::poll_event(100);
        if !ok { continue; }
        match event {
            Key key_event => {
                if ktui::is_char(key_event.key.code, 'q') { running = false; }
            },
            _ => {},
        }
    }
}
```

Use `defer` to restore the screen, cursor and terminal mode on normal return and when a K exception unwinds. Each nested raw-mode acquisition needs a matching release. In callbacks managed by `ktui::run` or `ktui::run_with_options`, `ktui::panic(message)` runs callback defers and attempts to restore the terminal before aborting. A direct `abort`, a failed assertion or a forced process exit can bypass cleanup.

## What you can build

| Area | Features |
| --- | --- |
| Layout | Horizontal and vertical splits, six constraint types, seven flex modes, positive spacing, overlap, margins and spacer rectangles |
| Text and color | Styled spans, lines and paragraphs, Unicode graphemes, wide cells, ANSI and RGB colors, Material and Tailwind palettes, HSL, HSLuv and Okhsv |
| Input | Keyboard press, repeat and release, kitty and xterm sequences, mouse, resize, focus and bracketed paste |
| Widgets | Blocks, titles, borders, shadows, lists, tables, tabs, gauges, sparklines, scrollbars and calendars |
| Graphics | Grouped bar charts, line, scatter, area and bar plots, canvas layers, labels, shapes, maps and custom drawing |
| Backends | Native ANSI output, in-memory `TestBackend`, custom synchronous writers, scrollback and cursor inspection |

## Architecture

Import `ktui` through the [package entry point](ktui.k). The four layers share a K namespace. Their source dependencies are checked by [isolated builds](tests/architecture.py).

| Layer | Responsibility |
| --- | --- |
| [Domain](src/domain) | Geometry, constraint solving, styles, text segmentation, cell buffers and events |
| [Application](src/application) | Frame submission, viewports, resizing and backend contracts |
| [Presentation](src/presentation) | Widgets, stateful rendering and composition |
| [Infrastructure](src/infrastructure) | Native terminal sessions, POSIX and Windows I/O, ANSI output and local dates |

Presentation and infrastructure depend on the application and domain layers. They can be built independently. See the [dependency diagram](ARCHITECTURE.md).

## Layout and drawing

`Length`, `Percentage`, `Ratio`, `Min`, `Max` and `Fill` describe how panes share space. Use `split_with_spacers` to inspect both panes and gaps. `with_overlap` allows neighboring panes to overlap. The single-threaded LRU cache keeps 500 layouts by default. `init_layout_cache(n)` clears and resizes it. Pass zero to disable it.

By default, `LayoutTies.Ratatui` checks binary64 rounding at cell boundaries for fixed ratios in all six non-Legacy modes and for weighted `Flex.SpaceBetween` splits. The matrix calculation handles 2 to 12 panes. In a fitting fixed layout with distributed gaps, a trailing zero-width target keeps its exact rounded position. Other zero-width targets follow their leading edge. An integral target can move by one cell only when both ends move together. Use `layout.with_ties(ktui::LayoutTies.Rational)` to keep the fractional boundary instead. For example, splitting 97 columns into ratios 10/200, 57/200 and 133/200 puts the third pane at offset 32 by default and 33 with rational ties. The cache distinguishes both policies. Other solver paths are unchanged.

Inside a draw callback, pass the widget and its target rectangle to the frame.

```k
let panel = ktui::bordered()
    .with_border_type(ktui::BorderType.Rounded)
    .with_title(ktui::raw_line("Status"));
let p = ktui::paragraph("ready")
    .with_paragraph_block(panel)
    .with_wrap(true);
frame.render_widget(p, frame.area());
```

Declare `Terminal` directly as a local or global K `root struct` and pass it by reference. `draw` checks the size, prepares a new frame, draws the widgets, computes updates and submits them with the cursor state. A successful submission advances the frame count. `try_draw` lets the callback cancel submission.

For manual drawing, `flush` writes the diff and `swap_buffers` establishes the next baseline. Manage the cursor separately if needed.

```k
var frame = terminal.get_frame();
frame.render_widget("manual", frame.area());
assert(terminal.flush());
terminal.swap_buffers();
```

`apply_buffer` submits a manually drawn frame with a hidden cursor. `apply_buffer_with_cursor` takes a cursor position. `completed_frame()` borrows the last successful frame. Read it before mutating the terminal again. Its `area` is the screen at submission time and `buffer.area` is the viewport.

### Viewports and scrollback

`init` defaults to fullscreen. Fixed viewports use a rectangle supplied by the caller. Inline mode reserves rows on the current screen, starting at column zero of the cursor row. It can overwrite existing text on that row. When needed, the screen scrolls to make room.

```k
var terminal = ktui::Terminal { .. };
if !ktui::init_with_options(terminal, ktui::inline_options(5)) { return; }
defer ktui::restore(terminal);
```

Use `init_with_cursor_position` to supply a known position. Otherwise, on POSIX, inline initialization waits up to 500 ms for a cursor report. A [large paste during startup](PARITY.md#posix-光标查询) stays in order with surrounding keystrokes. The adapter ignores apparent replies inside bracketed paste. The input queue starts at 1 KiB, grows as needed and releases the extra storage when drained or when the outermost raw session ends. A timeout or allocation failure can still prevent initialization.

To add a log above an inline UI, call `insert_before` with a row count and drawing callback, or pass lines directly.

```k
assert(terminal.insert_before_lines([
    ktui::raw_line("job completed"),
]));
```

`Inline(0)` supports log insertion without a bottom UI. Insertion has no effect in other viewport modes. Use `set_viewport_height` to change the inline height. `window_size` reports character and pixel dimensions.

### Mouse and focus events

After `init`, the terminal reports clicks, drags, scrolling and focus changes. Call `terminal.set_mouse_motion(true)` to receive movement without a pressed button. Turning motion off keeps drag tracking. Turning mouse capture off with `set_mouse_capture(false)` also disables motion.

On POSIX and Windows, `poll_event_checked` skips queued mouse and focus reports that the current session has disabled. It keeps the original timeout and continues to the next eligible event. Capture setters return `false` outside an active session. Use one input reader and restore nested sessions in reverse order. In-memory terminals leave native subscriptions unchanged.

A nested fullscreen session reuses the active alternate screen. After closing the inner session, draw the outer frame again. The first native draw repaints the viewport even if its content is unchanged. Subsequent frames use cell differences as usual.

### Extended keyboard input

On a POSIX terminal that supports the kitty keyboard protocol, call `terminal.set_extended_keyboard(true)` after initialization. This requests unambiguous escape sequences, event types and escape encoding for all keys. A successful write does not confirm support. Repeating the call has no effect. Disable it with `set_extended_keyboard(false)` or let `restore` pop the mode. Windows uses native console records and returns `false` when asked to enable this VT mode.

- Check `key.kind` for press, repeat or release before performing a one-shot action. Use `key.modifiers` for shortcuts and `key.state` for the independent `ktui::KEYPAD`, `ktui::CAPS_LOCK` and `ktui::NUM_LOCK` flags. For example, `(key.state & ktui::KEYPAD) != 0` distinguishes a keypad digit from a digit in the number row when the terminal reports its origin.
- Kitty reports function keys through F35. `KeyCode.Media` and `KeyCode.Modifier` carry a typed `code` field. See the [key types](src/domain/event.k) and [event tracing example](examples/errors.k).
- When upgrading, add `state: 0` or `..` to explicit `KeyEvent` initializers and handle the two new variants in exhaustive matches.

### Testing a frame

An in-memory terminal captures ANSI bytes in `terminal.output`. You can also assert the contents of the frame directly.

```k
var terminal = ktui::Terminal { .. };
ktui::terminal(terminal, 20, 4);
defer ktui::restore(terminal);
assert(terminal.draw() { frame => frame.render_widget("test"); });
assert(terminal.current.render_to_string() == "test                \n                    \n                    \n                    ");
```

Use `TestBackend` for cursor state, committed cells and scrollback. A rejected frame leaves the frame count unchanged.

```k
var b = ktui::TestBackend { .. };
b.test_backend(4, 1);
var t = ktui::Terminal { .. };
ktui::terminal(t, 4, 1);
defer t.restore();
var frame = t.get_frame();
frame.render_widget("test");
frame.set_cursor_position(ktui::Position { x: 3, y: 0 });
assert(t.apply_buffer_to(b));
b.assert_buffer_lines([ktui::raw_line("test")]);
b.assert_cursor_position(ktui::Position { x: 3, y: 0 });
assert(b.show_cursor_count == 1);
```

In this example only two log lines fit above the UI. The first line moves into scrollback.

```k
var b = ktui::TestBackend { .. };
b.test_backend(4,3);
var t = ktui::Terminal { .. };
t.terminal_for(b,ktui::inline_options(1));
defer t.restore();
assert(t.draw_to(b) { frame => frame.render_widget("UI"); });
assert(t.insert_before_to(b,3) { rows =>
    rows.set_string(0,0,"one",ktui::style());
    rows.set_string(0,1,"two",ktui::style());
    rows.set_string(0,2,"last",ktui::style());
});
assert(b.scrollback.render_to_string() == "one ");
assert(b.screen.render_to_string() == "two \nlast\nUI  ");
```

The test backend retains up to 65,535 history lines. `clear_to` clears the viewport while preserving the cursor, `set_viewport_height_to` changes the inline height, and `autoresize_to` synchronizes dimensions immediately.

## Text, buffers and lifetimes

`Span`, `Line` and `Text` borrow UTF-8 data. Keep dynamically built text and arrays alive through rendering. Bind arrays before constructing a widget that borrows them.

```k
let cells = [ktui::raw_text("name"), ktui::raw_text("value")];
let row = ktui::text_row(cells);
```

Use `cell_row` for column spans. Zero skips the cell and a large span stops at the table boundary.

```k
let heading = [ktui::table_cell(ktui::raw_text("总计")).with_column_span(2)];
let rows = [ktui::cell_row(heading)];
let widths = [ktui::length(8), ktui::length(8)];
frame.render_widget(ktui::table(rows, widths).with_flex(ktui::Flex.Center));
```

- A string widget draws one line. Use `paragraph` or `raw_text` for multiline text. Horizontal paragraph scrolling affects unwrapped, left-aligned lines. Scrolling into a wide grapheme keeps it intact. Wrapping ignores control characters such as tabs and retains zero-width word boundaries.
- Segmentation follows [Unicode 17 extended grapheme rules](https://www.unicode.org/reports/tr29/tr29-47.html). Width calculations use unicode-width 0.2.3 rules. Individual terminals and fonts can disagree.
- `Cell.symbol` holds up to 32 bytes inline. The buffer owns any remaining bytes. Use `symbol_at` to read a whole glyph and `copy_glyph` to copy it with its style. `buf.area` defines the visible bounds.
- Consume borrowed `CellUpdate` values before the next draw. Preserve their order, including wide-glyph cleanup. `try_append_codepoint` can reserve additional cells when a variation selector changes a glyph's width.
- `each_position` visits a rectangle in row order. `each_styled_grapheme` visits a span or line. Keep the source stable while `each_diff` runs.

### Collections and indicators

Lists display complete items by default. Enable `with_partial_items()` to show a clipped final item. Set `with_item_count` when navigating before the first draw. Lists and tables have no highlight symbol by default.

Tables can clip the final row. An empty constraint array lets the table infer the column count. Use `Clear` first when drawing over existing content.

For horizontal scrolling, set `TableState.column_offset` to the first column to show. A selection to its left now leaves the manual offset unchanged. To follow the selection instead, set `table.auto_scroll_columns = true`. This counts spanned columns individually and limits navigation to the supplied widths. An explicit zero-width column can remain hidden. Try `k run examples/lists.k -- table --offline --scroll-columns` in a narrow terminal and move with `h` and `l`.

Braille sparklines combine two samples per cell. `with_max(0)` sets an explicit zero maximum. Omit it for automatic scaling. `horizontal_bar_chart` places values at the start of each bar.

### Keeping and editing text

Use [OwnedText](src/domain/owned_text.k) to retain text after its source goes out of scope. Declare it as a local or global K root. Calling `into_owned(doc)` on a `Text`, `Line` or `Span` replaces the document. `push_span` appends to the last line and creates the first line if needed. Save this example in `examples/`.

```k
import ktui from "..";

fn main() {
    var doc = ktui::OwnedText { .. };
    ktui::raw_text("Build ").into_owned(doc);
    doc.push_span(ktui::styled_span("ready", ktui::style().bold()));
    doc.push_line("Run tests");
    assert(doc.replace_span(1, 0, ktui::span("Tests passed")));

    var buf = ktui::buffer(ktui::rect(0, 0, 12, 2));
    buf.render_widget(doc, buf.area);
    print(buf.render_to_string());
}
```

Render the document directly or use `doc.with_text() { text => ... };` to pass a borrowed view to a paragraph or table. Keep that view inside the callback. Use `lines_mut()` and `line_spans_mut(row)` to edit styles and alignment. Leave storage offsets unchanged. `replace_span` uses zero-based indices and returns false for an invalid position. An empty document has zero lines. `raw_text("")` has one empty line.

For a long document, `doc.with_text_window(first, count) { text => ... };` borrows a range of logical lines, starting at zero. Negative values clamp to zero. A start past the end produces an empty view. Direct rendering and `ktui::widget_ref(doc)` build descriptors for visible rows only. In a [four-row benchmark](PARITY.md#文本视口), drawing the first four of 65,536 lines took 0.419 µs on macOS, down from 237.369 µs.

Run `k run examples/log_viewer.k` to try the [log viewer](examples/log_viewer.k). Scroll with `j` and `k`, press `G` to follow the tail, `a` to append, `g` to return to the top and `q` to quit.

### Displaying values as plain text

Use `to_span`, `to_line` or `to_text` to borrow a formatted value inside a callback. Use `into_owned` there to keep a copy. The default writer uses K formatting for ordinary values. Pass a writer for application types or a specific number format.

```k
import ktui from "..";

struct Progress { done: i64, total: i64 }

fn progress_label(out: u8[>..]&, value: Progress) {
    format(out, value.done, "/", value.total, " files");
}

fn main() {
    var doc = ktui::OwnedText { .. };
    ktui::to_text(Progress { 3, 8 }, progress_label) { text =>
        text.into_owned(doc);
    };
    assert(doc.display() == "3/8 files");
    ktui::to_span(42) { part => assert(part.content == "42"); };
    ktui::to_line("a\nb") { line => assert(line.display() == "ab"); };
}
```

`display()` returns owned bytes. `ktui::write_display(out, value)` appends to an existing buffer. Both omit styling. Spans and lines drop LF and CRLF. Text joins logical rows with LF. A masked value emits only its replacement characters.

### Reading one visual row at a time

Use `word_wrapper(text, width, trim)` to break text at word boundaries. Each successful `next_line` call lends a `WrappedLine` to the callback. Its `graphemes`, `width` in terminal cells and `alignment` are available until the callback returns. Empty rows still count. Zero width or exhausted input returns `false`.

```k
import ktui from "..";

fn main() {
    let text = ktui::raw_text("one two three");
    var rows = ktui::word_wrapper(text, 7, true);
    var buf = ktui::buffer(ktui::rect(0, 0, 7, 2));
    for y in 2 {
        let ok = rows.next_line() { row =>
            buf.render_widget(row, ktui::rect(0, y, 7, 1));
        };
        assert(ok);
    }
    assert(buf.render_to_string() == "one two\nthree  ");
}
```

For one row per logical line, use `line_truncator(text, width)`. Call `rows.set_horizontal_offset(n)` before the next row to skip columns on left-aligned lines. Fully skipped graphemes keep their styles with an empty symbol. An offset inside a wide glyph keeps the whole glyph. Both composers borrow the source. Wrapping plans one logical line at a time.

Run [the numbered text example](examples/line_composer.k) with `k run examples/line_composer.k`. Press `w` to switch between wrapping and clipping, `h` or `l` to scroll in clipping mode and `q` to quit.

### Optional blocks and title positions

Call `widget.inner_if_some(area)` to reserve space for borders, padding and titles. A widget without a block returns the original area. In this example, changing the default position moves “Ready” to the bottom. “Build” stays at the top.

```k
import ktui from "..";

fn main() {
    let titles = [
        ktui::block_title(ktui::raw_line("Build"), ktui::TitlePosition.Top),
        ktui::block_title(ktui::raw_line("Ready")),
    ];
    let panel = ktui::new_block().with_positioned_titles(titles)
        .with_title_position(ktui::TitlePosition.Bottom);
    let body = ktui::paragraph("done").with_paragraph_block(panel);
    let area = ktui::rect(0, 0, 10, 3);
    assert(body.inner_if_some(area) == ktui::rect(0, 1, 10, 1));
    var buf = ktui::buffer(area);
    buf.render_widget(body, area);
    assert(buf.render_to_string() == "Build     \ndone      \nReady     ");
}
```

`with_title` and `with_titles` follow the default position. Use `with_top_title` and `with_bottom_title` to pin a caption. For several interleaved titles, pass an ordered slice to `with_positioned_titles` and keep it alive through the draw. `with_title_alignment` sets both rows. Apply `with_bottom_title_alignment` afterwards to override the bottom row.

Run [the interactive example](examples/block_titles.k) with `k run examples/block_titles.k`. Press `m` to move the status, `b` to toggle the block and `q` to quit.

## Borrowed widgets and composition

`widget_ref` borrows a string or widget. `widget_stack` assigns children to layout slots, while `widget_layers` draws children in sequence over the same area. An empty reference reserves its slot. Keep the children and layout constraints alive for the entire draw.

The next two complete programs use the same relative import as the examples directory. Save each in a subdirectory of the repository. Here two slots share a list but keep independent selection and scroll state.

```k
import ktui from "..";

fn main() {
    var t = ktui::Terminal { .. };
    t.terminal(8,2);
    defer t.restore();
    let items = [ktui::list_item("a"),ktui::list_item("b"),ktui::list_item("c")];
    let list = ktui::List { items: items,highlight_symbol: ">",.. };
    var states = [ktui::ListState { selected: 0,.. },ktui::ListState { selected: 2,.. }];
    let children = [ktui::widget_slot(0),ktui::widget_slot(1)];
    let widths = [ktui::fill(),ktui::fill()];
    let tree = ktui::widget_stack(children,ktui::horizontal(widths));
    assert(t.draw() { frame =>
        frame.render_widget_tree(tree,frame.area()) { id,area,f =>
            f.render_stateful_widget_ref(list,states[id],area);
        };
    });
    assert(t.current.render_to_string() == ">a   b  \n b  >c  ");
}
```

`widget_slot(id)` passes an application-defined ID to the rendering callback. Unbound slots remain empty. For homogeneous widgets, `render_stateful_stack` pairs widgets with state values. See [mixed widgets](examples/widget_ref_container.k) and [lifetime tests](tests/widget_lifetimes.py).

## Custom backends

Provide a size function and a submission callback. The callback borrows a `BackendFrame` and returns whether the entire frame was accepted. This example counts the cell updates needed for two identical frames.

```k
import ktui from "..";

struct Counter { updates: i64 = 0 }
fn measure(b: const Counter&) -> ktui::Size { ktui::Size { 12,1 } }
fn submit(b: Counter&, packet: ktui::BackendFrame) -> bool {
    b.updates += packet.updates.len;
    return true;
}

fn main() {
    var t = ktui::Terminal { .. };
    var b = Counter { .. };
    t.terminal_for(b,ktui::fullscreen_options(),measure);
    defer t.restore();
    for i in 2 {
        assert(t.draw_to(b,measure,submit) { frame => frame.render_widget("steady"); });
    }
    assert(b.updates == 12);
}
```

An ANSI backend can write `packet.ansi` synchronously. A cell-oriented backend applies `clear_previous`, `clear_current`, the ordered updates, then cursor position and visibility. Rejection invalidates the baseline and cursor cache for the next draw. `terminal_for` leaves device modes alone. See the [mirror backend](tests/custom_backend.k) and [retry tests](tests/terminal.k).

### Streaming cell updates

For a backend that only needs cells, `draw_cells_to` skips the update array and ANSI encoding. This counter receives the same 12 updates as the example above. The second frame still calls `present` with an empty stream.

```k
import ktui from "..";

struct Sink { writes: i64 = 0 }
fn size(b: const Sink&) -> ktui::Size { ktui::Size { 12,1 } }
fn present(b: Sink&, plan: ktui::FramePlan, stream: ktui::CellStream&) -> bool {
    return stream.try_each_update() { update =>
        b.writes++;
        true
    };
}

fn main() {
    var t = ktui::Terminal { .. };
    var sink = Sink { .. };
    t.terminal_for(sink,ktui::fullscreen_options(),size);
    defer t.restore();
    for i in 2 {
        assert(t.draw_cells_to(sink,size,present) { frame => frame.render_widget("steady"); });
    }
    assert(sink.writes == 12 && t.output_bytes().len == 0);
}
```

Call either `try_each_update` or `try_each_run` once per submission, even when the frame is unchanged. The second option groups adjacent changed printable ASCII cells with identical styles on one row. Replace `present` above with this version to count each group in one call. The second callback handles individual updates, including wide glyphs.

```k
fn present(b: Sink&, plan: ktui::FramePlan, stream: ktui::CellStream&) -> bool {
    fn run(start: ktui::Position, cells: const ktui::Cell[:]) -> bool {
        b.writes += cells.len;
        return true;
    }
    return stream.try_each_run(run) { update =>
        b.writes++;
        true
    };
}
```

Borrowed cells and updates are valid only during their callbacks. A display should clear the regions in `plan` first, apply updates in order, then apply the cursor and flush. Returning `false` from either callback stops traversal immediately. A failed submission preserves the last completed frame and forces a full repaint on retry. Use `try_draw_cells_to` for cancellable drawing and `apply_cells_to` for a manually prepared frame.

Native ANSI uses grouped writes. In [paired benchmarks](PARITY.md#连续-ascii-写入) against `30b2b6b` on macOS, Linux ARM64 and Windows x64, full redraws took 36–40% less time. Static and scrolling frames took 1–5% longer. Grouped and per-cell ANSI bytes matched across 15,616 test cases on each platform.

After a successful submission, native ANSI and streaming backends [copy up to 128 changed cells](PARITY.md#增量复制已提交帧) into the completed frame. Larger changes and complex glyphs use a full copy.

## Examples

From the repository root, try a dashboard, the layout explorer or a plot.

```sh
k run examples/plot.k -- demo --unicode false --tick-rate 100
k run examples/demo2.k
k run examples/explorer.k -- flex
```

- `k run examples/lists.k -- table` lets you select rows and columns with the arrow keys. Add `--offline` for fixed data.
- `k run examples/lists.k -- async-github --offline` displays sample pull requests. Without `--offline` the demo uses `curl` to fetch public pull requests and is subject to GitHub's anonymous rate limit.
- `k run examples/plot.k -- volatility-surface` plots a simulated surface. Rotate with the arrow keys, zoom with `z` and `x`, and pause with Space.
- `k run examples/errors.k -- tracing` keeps the ten latest events. Adding `--log` appends keystrokes to `tracing.log`. Avoid entering sensitive text. Paste events record only their byte count.
- `k run examples/errors.k -- panic` exercises cleanup. Press `p` for a managed panic, `h` then `p` for a catchable exception, `e` for an ordinary error or `q` to exit normally.

The [inline demo](examples/inline.k) runs ten simulated downloads on four K worker threads. The main thread owns the terminal. Compile it first because the TinyCC runner cannot execute the worker threads.

```sh
k build examples/inline.k -o /tmp/ktui-inline
/tmp/ktui-inline --quick
```

On Windows, build with `k build examples/inline.k -o inline.exe` and run `.\inline.exe --quick`. Press `q` or Ctrl+C to cancel. See the [example catalogue](EXAMPLES.md) for other modes.

## Tests

For macOS or Linux, run these commands from the repository root in an active Python virtual environment.

```sh
python3 -m pip install -r tests/requirements.txt
./tests/run.sh
python3 tests/widget_lifetimes.py
python3 tests/native_pty.py
python3 tests/apps_pty.py
```

On Windows, install K and its standard library outside the project directory. The native tests need the directory containing `klang.h` and a C compiler. Add `--cc zig` to use Zig.

```powershell
python tests/regression.py
python tests/widget_lifetimes.py
python tests/windows.py --include "<directory containing klang.h>"
```

The native Windows tests create isolated consoles and exercise input, UTF-8, resizing, cursor state, worker completion and cancellation, and panic cleanup. ConPTY resizing requires a Windows host that implements `ResizePseudoConsole`.

### Ratatui comparisons

The [verification script](tests/verify.sh) also requires Rust and a clean checkout of the pinned upstream revision. Run it in the Python environment above.

```sh
git clone https://github.com/ratatui/ratatui.git ../ratatui-reference
git -C ../ratatui-reference checkout --detach f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a
./tests/verify.sh ../ratatui-reference --jobs 3
```

Default comparisons allow a complete upstream replay to match an input with multiple observed outputs. `--strict` fails on first-run differences and includes live stress tests for dense layouts and high Fill weights. `--live-dense` adds those stress tests to the default comparison. See [PARITY.md](PARITY.md) for the exact scope, counterexamples and reproduction commands.

## Migration status

The K API uses constructors, static overloads and borrowed callbacks. Port applications through [the API index](API.md) and [method index](METHODS.md). The [optional Rust package](compat/README.md) now covers layout, style, text, buffer, built-in widgets (`Block`, `Paragraph`, `List`, `Table`, `Tabs`, `Scrollbar`, `Gauge`, `LineGauge`, `Sparkline`, `BarChart`, `RatatuiLogo`, `RatatuiMascot`, `Canvas`, `Chart`), `Backend`/`TestBackend`, and `Terminal`/`Frame`/`Viewport`/`FrameExt` (33,310/33,310 first-run parity rows). Live OS terminal backends (Crossterm/Termion/Termwiz) and external third-party crates remain outside `compat`.

- The layout solver handles common cases analytically and uses a weighted simplex solver for selected conflicts. The tableau has an 8 MiB limit. Unsupported or nonconvergent cases can fall back to analytic allocation.
- With two overlapping panes, the allocator checks both boundaries after alignment. If either pane would extend outside the viewport, the solver adjusts the pane sizes and spacing together. All 11,907 cases in the overlapping pair suite matched Ratatui on the first run.
- For three or more overlapping panes, `Flex.Legacy` accounts for the overlap at both edges and checks every pane after distributing spare space. If a run of minimum widths cannot fit, earlier panes take priority when the cost is equal.
- Large `SpaceAround` layouts account for both the number of `Min` panes and their fixed `Length` neighbors. Tests cover positive gaps, overlap, partial-cell rounding and layouts with up to 65,535 panes.
- Large `Fill` weights can outweigh a `Min` constraint. For example, with 120 columns, `Min(4)` followed by sixteen `Fill(65535)` panes gives the first pane zero columns after rounding. For nonnegative spacing outside `Legacy`, the solver also handles mixtures with `Length`, `Percentage`, `Ratio`, `Max` and `Fill(0)`. Competing requests of equal priority may require the bounded simplex solver.
- Input uses synchronous polling. `poll_event_checked` distinguishes timeouts and input errors. Both POSIX ([posix_input.k](src/infrastructure/posix_input.k), with a 16 MiB bracketed-paste cap) and Windows ([windows_input.k](src/infrastructure/windows_input.k), decoding UTF-16 surrogates, repeats, mouse/wheel, and capture filters) run in pure K; `native.c` is reduced to thin OS syscall shims (`SIGWINCH` self-pipe wakeup, async-signal-safe `SIGTERM`/`SIGHUP`/`SIGQUIT` + `atexit` terminal restoration on POSIX; raw Win32 Console API I/O on Windows). Windows delivers pasted characters as keyboard records. Handle both press and repeat events for held keys.
- Package metadata, licensing, governance, and CI/CD live in [k.kcl](k.kcl), [k.lock](k.lock), [LICENSE](LICENSE) (MIT), [CHANGELOG.md](CHANGELOG.md), [SECURITY.md](SECURITY.md), [.github/workflows/ci.yml](.github/workflows/ci.yml), and [.github/workflows/release.yml](.github/workflows/release.yml).
- Calendar dates range from year −9999 through 9999. Month and weekday names are in English.

### Verification snapshot

| Check | Result |
| --- | --- |
| Independent layer builds | 4 passed (macOS ARM64, Linux ARM64, Windows 11 x64) |
| Windows 11 x64 (`10.0.22631.4890` real host) | Clang 22 `native.c -Wall -Wextra -Werror` (0 warnings), 4 DDD layers, 20 regressions (incl. pure-K `windows_input.k` and `edge_paths.k`), 5 compile checks, 16 snapshots, 13 lifetime checks, **8/8 real Win32 Console & ConPTY probes** (incl. 4-thread inline downloads, Ctrl+C cancel, panic restore), Cargo `compat` (36+4 / 31) & `interop` (6/6) |
| POSIX end-to-end | 74 scenarios on macOS (`native_pty` 19 incl. `SIGTERM` restore, `apps_pty` 54, `posix_input` Clang ASan+UBSan); Linux ARM64 Docker verified GCC `-Wall -Wextra -Werror`, 20 K regressions, 16 example snapshots, GCC ASan+UBSan (`edge_paths`/`posix_input`/`windows_input`), live PTYs, and `interop` Cargo |
| Source coverage (`tests/coverage.py`) | **100.00%** total `src/**/*.k` (27,636/27,636 across all 49 files), **100.00%** pure logic-only excl. data tables (8,895/8,895); all 4 DDD layers **100.00%** (CI gate 100.0%) |
| Layout fixtures | 760 matched |
| Formal verification | 529 model obligations passed. Layout certificates cover 281,628 inputs cumulatively |
| Full parity (84 suites) | 326,937/328,995 first-run matches, 2,058 upstream variants, 0 unresolved (macOS, K v0.4.1) |
| Rust `compat` parity | 33,310/33,310 first-run matches; 36 Cargo integration tests (`--all-features`), 31 (`--no-default-features`) |

When the available width of a horizontal split or the height of a vertical split is zero, all panes and spacers share the same origin. The solver preserves the other dimension and skips constraint allocation. See the [benchmark](PARITY.md#分割方向长度为零).

A targeted paragraph and widget run matched all 37,604 inputs across 17 suites on the first run. This includes 14,904 paragraph cases covering alignment, wrapping, Unicode and scrolling. Unwrapped paragraphs render the visible prefix without allocating a glyph array for the whole line. See the [benchmark](PARITY.md#段落换行性能).

Ratatui interprets the lower bound of `Min` as a signed 16-bit value. Outside `Legacy`, values from 32,768 to 65,535 behave like `Min(0)` and still share extra space. `Legacy` keeps its separate unsigned size preference. All 68 [boundary cases](tests/formal/signed_minima.py) matched on the first run and passed independent optimality checks. The pane and spacer coordinates were identical on macOS, Linux ARM64 and Windows 11 x64.

An earlier targeted run matched all 42,580 inputs across 17 suites on the first run. It covered geometry, pair layouts, overlap, backends, viewports, row insertion and interactive examples.

A separate layout and application run matched 40,771 of 40,880 inputs across 13 suites on the first run. All 109 differences matched on replay, including three full application frames. The joint optimality audit failed. All 106 K layouts and 104 upstream layouts passed. The [two upstream exceptions](tests/audits/f711172-zero-runs/mixed-fills) were zero-weight layouts.

**84 suites covered 328,995 inputs.** The first run matched 327,050, including all 1,156 sparse frame checks. Another 1,944 matched on replay, including 2 flex application frames. Weighted layout 721 remained unmatched after 32 replays, so this run failed. A separate run of all 1,008 weighted cases passed, with 974 first-run matches and 34 replay matches. The [title comparison](PARITY.md#标题位置与坐标上限) uses translated reference pixels at the coordinate limit. A separate original-coordinate run matched all 4,280 frames returned by Ratatui. The other 40 inputs triggered upstream panics. Strict first-run equality and [joint decimal optimality](PARITY.md#spacebetween-临界点) still fail.

With `LayoutTies.Rational`, all [121,435 tested layouts](PARITY.md#分数临界值验证) passed the rational checks and produced identical panes and spacers on macOS, Linux ARM64 and Windows x64. Reading the upstream decimal approximations of 1/3 literally still rejects 18 of these frames.

The [layout solver](PARITY.md#临界布局矩阵压缩) now stores at most 49,815 double-precision coefficients, down from 199,809 for rounding ties. In 4,235 test cases, the pivot counts and all 67,760 coordinate bit patterns matched the previous solver on macOS, Linux ARM64 and Windows x64. On macOS, median uncached layout time at a rounding tie fell by 42–49% for three panes and 54–55% for twelve.

For [37,014 distributed layouts](PARITY.md#分布式间隔与比例布局), 35,517 matched Ratatui immediately and 1,497 on replay. The fix restored 83 zero-width anchors and prevented nine `Max(2)` panes from growing to three cells. The [previously unmatched case](tests/audits/f711172-distributed-variants.json) now matches the first recorded replay and the exact rational solution.

All 5,016 [fixed targets](tests/formal/distributed_spans.k) kept their requested lengths on all three platforms. One target position remained unmatched after 32 upstream replays. A separate sample reproduced it 19 times in 256 runs.

Right-aligned and centered layouts can round the leading margin independently of the first pane’s end. All [22,700 fixed ratio cases](PARITY.md#右对齐和居中比例布局) matched Ratatui on the first run. The default policy changed 338 frames. Z3 reproduced those frames using binary64 arithmetic. Rational mode preserved the exact decimal solution in all 22,700 cases.

For fixed targets with spacing or overlap, `Flex.Start` can round the two ends of a gap independently. The default policy uses Ratatui’s binary64 arithmetic at exact rounding thresholds for 2–12 panes. `LayoutTies.Rational` keeps the fractional result. The [Start comparison](tests/fixed_ratio_edges.py) matched Ratatui on the first run for all 142,086 layouts across six nonnegative spacings. Rational mode matched the integer model for every input. The two policies chose different cumulative endpoints in 2,653 cases.

The [overlap comparison](PARITY.md#左对齐比例与重叠) covers 59,579 layouts. On the same Ratatui outputs, first-run differences fell from 796 to 17. All 17 matched on replay. The exact decimal model certified all 59,579 rational frames and 58,802 default frames. Ratatui also produced each of the 777 remaining default frames in a separate run.

In a separate [fixed ratio run](tests/audits/f711172-fixed-ratios/anchored), 716 of 756 frames matched immediately and 40 on replay. The rational-only model accepted 752 of the 756 emitted frames. The four exceptions matched both the IEEE 754 model and Ratatui. See [verification details](PARITY.md#固定比例与间隔取整).

The domain solver uses integer fractions for weighted layouts. At an exact rounding threshold, [SpaceBetween](src/domain/layout_between.k) can round the two ends of a gap independently. This bounded path handles 2–12 panes with at least two positive fills and only fixed targets alongside them. The [independent projection](tests/formal/between_projection.py) reproduced all 159 eligible frames. All 1,386 weighted and wide-ratio frames agreed across macOS, Linux ARM64 and Windows x64.

After the full run, we optimized division for large ratios. All 103,138 geometry and layout outputs across 21 suites were byte-for-byte identical before and after the optimization. On macOS, the [65,535-pane benchmark](tests/wide_ratio_benchmark.k) fell from 16.07 ms to 0.40 ms per split. Three platforms checked all 65,535 right edges and another 4,096 vertical layouts against arbitrary-precision fractions.

With 41 columns, `Fill(139)` and `Fill(61)` put the first boundary at 28.495. Rounding to hundredths and then to cells gives 29. The solver now computes cumulative shares with integers. For 20,000 equal panes, median time per uncached split fell from 279 to 93 µs on macOS. All 1,008 new layouts produced identical output on macOS, Linux ARM64 and Windows x64.

The rational splits passed all 1,008 [weighted](tests/formal/weighted_boundaries.py) and 378 [wide-ratio](tests/formal/wide_ratios.py) checks before projection. The captured decimal model certified 986 and 360 emitted frames respectively. Only those count toward the cumulative total. The 40 exceptions include 18 cases involving one third and 22 affected by intermediate rounding.

**Ratatui reproduced all 48 decimal exceptions in the three earlier suites.** The [recorded runs](tests/audits/f711172-decimal-witnesses.json) matched 39 immediately and nine on replay. The [Z3 binary64 model](tests/formal/ieee64.py) agreed numerically with all 1,254 native coordinates in 159 weighted layouts on macOS, Linux ARM64 and Windows x64. At 240 coordinates only the sign of zero differed, with no effect on the cells. The strict decimal checks still fail. See [verification details](PARITY.md#十进制反例与浮点验证).

The [earlier projection](tests/formal/weighted_projection.py) converted only the final coordinates to binary64. The [coordinate trace](tests/audits/f711172-weighted-boundaries/coordinates.txt) shows why intermediate rounding matters. See the [benchmark and counterexamples](PARITY.md#权重分配与边界取整).

The [weighted layout check](tests/formal/heavy_fills.py) certified 720 optimal K frames, including 480 unique optima. The separate live stress test failed. Of 480 upstream calls, 314 matched, 138 exceeded two seconds, 20 exited with errors and [eight returned different coordinates](tests/audits/f711172-heavy-fills.json). The K results for those eight inputs matched the rounded unique optima.

The [mixed Fill check](tests/formal/mixed_fills.py) certified 432 unique optima. The separate live comparison failed. Of 384 upstream calls, 279 matched, 100 exceeded two seconds, three exited with errors and [two returned different frames](tests/audits/f711172-mixed-fills.json). Both K frames matched the rounded unique optima.

Full replacement remains in progress. In the latest live dense-layout run, 13 of 24 upstream calls matched, 10 timed out and one reported `ObjectiveUnbounded`. All 24 K frames had independent unique-optimum certificates for the captured constraints. These certificates cover the model and tested inputs. They do not establish first-run equality or verify every K and C execution path.
