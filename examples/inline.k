import ktui from "..";
import os;

fn basic() {
    print("before the inline UI");
    var terminal = ktui::Terminal { .. };
    if !ktui::init_with_options(terminal, ktui::inline_options(5)) {
        print("ktui: cannot initialize an inline viewport");
        return;
    }
    defer ktui::restore(terminal);
    var insert_logs = false;
    for argument in args() { if argument == "--insert" { insert_logs = true; } }
    var inserted = false;
    var running = true;
    while running {
        let drawn = terminal.draw() { frame =>
            let panel = ktui::bordered()
                .with_border_type(ktui::BorderType.Rounded)
                .with_title(ktui::raw_line(" Inline viewport "));
            frame.render_widget(ktui::paragraph("Normal CLI output stays above.\nPress q or Esc to continue.")
                .with_paragraph_block(panel));
        };
        if !drawn { break; }
        if insert_logs && !inserted {
            assert(terminal.insert_before_lines([ktui::raw_line("inserted-one"), ktui::raw_line("inserted-two")]));
            inserted = true;
        }
        let event, ok = ktui::poll_event(250);
        if !ok { continue; }
        match event {
            Key key_event => {
                if key_event.key.code == ktui::KeyCode.Esc || ktui::is_char(key_event.key.code, 'q') { running = false; }
            },
            _ => {},
        }
    }
    ktui::restore(terminal);
    print("after the inline UI");
}

// Download simulator adapted from Ratatui's inline example (RATATUI-LICENSE.txt).
// Only the main thread owns this model and draws frames.
struct Slot {
    id:       i64 = -1,
    size:     i64 = 0,
    start:    i64 = 0,
    progress: f64 = 0.0,
}
struct Downloads {
    workers:  Slot[4] = [Slot { .. }; 4],
    sizes:    i64[10] = [0; 10],
    next:     i64     = 0,
    finished: i64     = 0,
}

fn draw_downloads(t: ktui::Terminal&, a: const Downloads&, now: i64) -> bool {
    t.draw() { frame =>
        let rows = ktui::vertical([ktui::length(1), ktui::fill()]).with_spacing(1).split(frame.area());
        var total: u8[..32] = "";
        format(total, a.finished, "/10");
        frame.render_widget(ktui::line_gauge(a.finished / 10.0).with_line_gauge_label(ktui::raw_line(total))
            .with_line_gauge_styles(ktui::styled(ktui::Color.Blue), ktui::style()), rows[0]);
        for i in 4 {
            if i >= rows[1].height { break; }
            let row = ktui::rect(rows[1].x, rows[1].y + i, rows[1].width, 1);
            let parts = ktui::horizontal([ktui::length(10), ktui::fill()]).split(row);
            var worker: u8[..32] = "";
            format(worker, "worker ", i);
            frame.render_widget(ktui::styled_span(worker, ktui::styled(ktui::Color.Cyan)), parts[0]);
            let slot = a.workers[i];
            if slot.id < 0 {
                frame.render_widget(ktui::styled_span("idle", ktui::styled(ktui::Color.DarkGray)), parts[1]);
                continue;
            }
            let data = ktui::horizontal([ktui::length(22), ktui::fill()]).split(parts[1]);
            var name:    u8[..32] = "";
            var elapsed: u8[..40] = "";
            format(name, "download  ", slot.id);
            format(elapsed, " (", now - slot.start, "ms)");
            frame.render_widget(ktui::spanned_line([
                ktui::styled_span(name, ktui::styled(ktui::Color.LightGreen).bold()), ktui::span(elapsed)]), data[0]);
            frame.render_widget(ktui::new_gauge(slot.progress)
                .with_gauge_style(ktui::styled(ktui::Color.Yellow)), data[1]);
        }
    }
}

fn downloads(t: ktui::Terminal&, quick: bool) -> bool {
    var a = Downloads { .. };
    for i in 10 { a.sizes[i] = if quick { 10 } else { random_size() }; }
    let pool = download_workers::start();
    defer pool.stop();
    let start = clock_ns();
    for i in 4 { if !start_next(a, pool, i, start) { return false; } }
    while a.finished < 10 {
        if !draw_downloads(t, a, (clock_ns() - start) / 1000000) { return false; }
        let event, status = ktui::poll_event_checked(200);
        if status == ktui::ReadStatus.InputError { return false; }
        if status != ktui::ReadStatus.Timeout {
            match event {
                Key k => {
                    if k.key.kind == ktui::KeyEventKind.Press && (k.key.code.is_char('q') ||
                        (k.key.code.is_char('c') && (k.key.modifiers & ktui::CONTROL) != 0)) {
                        var summary: u8[..96] = "";
                        format(summary, " with ", a.finished, "/10 finished and ", a.next - a.finished, " running");
                        return t.insert_before_lines([ktui::spanned_line([
                            ktui::styled_span("Cancelled", ktui::style().bold()), ktui::span(summary)])]);
                    }
                },
                _ => {},
            }
        }
        loop {
            let update, ready = pool.poll();
            if ready == 0 { break; }
            if ready < 0 { return false; }
            let i = update.worker;
            let slot = a.workers[i];
            if slot.id != update.id { return false; }
            if !update.done {
                a.workers[i].progress = 1.0 * update.downloaded / slot.size;
                continue;
            }
            let elapsed = (clock_ns() - start) / 1000000 - slot.start;
            var worker:   u8[..32] = "";
            var name:     u8[..32] = "";
            var duration: u8[..40] = "";
            format(worker, "worker ", i);
            format(name, "download ", slot.id);
            format(duration, " in ", elapsed, "ms");
            if !t.insert_before_lines([ktui::spanned_line([
                ktui::styled_span(worker, ktui::styled(ktui::Color.Cyan)), ktui::span(" finished "),
                ktui::styled_span(name, ktui::style().bold()), ktui::span(duration)])]) { return false; }
            a.finished++;
            if !start_next(a, pool, i, start) { return false; }
        }
    }
    return t.insert_before_lines([ktui::raw_line("Done!")]);
}

// Keep the renderer above independent of the threaded runtime so the
// frame comparison can exercise it with a deterministic model.
import download_workers;

fn random_size() -> i64 {
    var bytes: u8[2] = [0, 0];
    while random_bytes(bytes) {
        let n = (bytes[0] as i64) * 256 + bytes[1];
        if n < 65000 { return n % 1000; }
    }
    return 10;
}

fn start_next(a: Downloads&, pool: const download_workers::Pool&, i: i64, start: i64) -> bool {
    if a.next == a.sizes.len { a.workers[i] = Slot { .. }; return true; }
    let slot = Slot { id: a.next, size: a.sizes[a.next], start: (clock_ns() - start) / 1000000, .. };
    if !pool.submit(i, slot.id, slot.size) { return false; }
    a.workers[i] = slot;
    a.next++;
    return true;
}

fn check_workers() {
    // A one-message buffer forces workers to share the channel. Check
    // per-job ordering without assuming an order across threads.
    let pool = download_workers::start(1);
    defer pool.stop();
    let sizes = [0, 1, 10, 21];
    var received = [0; 4];
    var complete = [false; 4];
    for i in 4 { assert(pool.submit(i, 10 + i, sizes[i])); }
    let deadline = clock_ns() + 5000000000;
    var finished = 0;
    while finished < 4 {
        assert(clock_ns() < deadline);
        let update, status = pool.poll();
        assert(status >= 0);
        if status == 0 { sleep_ms(1); continue; }
        let i = update.worker;
        assert(!complete[i] && update.id == 10 + i);
        if update.done {
            assert(received[i] == sizes[i] && update.downloaded == sizes[i]);
            complete[i] = true;
            finished++;
        } else {
            let next = received[i] + 10;
            assert(update.downloaded == (if next > sizes[i] { sizes[i] } else { next }));
            received[i] = update.downloaded;
        }
    }
    // Exercise shutdown with no consumer and a full update channel.
    for i in 4 { assert(pool.submit(i, 20 + i, 999)); }
    sleep_ms(150);
}

fn main() {
    var quick = false;
    for arg in args() {
        if arg == "--basic" || arg == "--insert" { basic(); return; }
        if arg == "--snapshot" {
            check_workers();
            var t = ktui::Terminal { .. };
            ktui::terminal(t, 80, 6);
            defer t.restore();
            var a = Downloads { next: 10, finished: 9, .. };
            a.workers[2] = Slot { id: 9, size: 20, progress: 0.5, .. };
            assert(draw_downloads(t, a, 100));
            let output = t.current.render_to_string();
            assert(ktui::contains_bytes(output, "9/10") && ktui::contains_bytes(output, "50%"));
            assert(ktui::contains_bytes(output, "download  9 (100ms)") && ktui::contains_bytes(output, "idle"));
            print("inline downloads snapshot passed");
            return;
        }
        if arg == "--quick" { quick = true; }
    }
    let ok = ktui::run_with_options(ktui::inline_options(6)) { t => downloads(t, quick) };
    if !ok { print("inline terminal unavailable"); }
}
