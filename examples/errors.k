// Terminal panic handling, recoverable exceptions and in-screen tracing. See RATATUI-LICENSE.txt.
import ktui from "..";
import exception;
import os;

enum Failure { None, Error, Panic }
struct State { trace: bool = false, hook: bool = true, log: u8[>..] = [] }

fn flag_names(out: u8[>..]&, flags: u8, names: const (const u8[:])[:]) {
    var first = true;
    for name, i in names {
        if (flags & (1 << i)) == 0 { continue; }
        if !first { out.append(" | "); }
        out.append(name);
        first = false;
    }
    if first { out.append("0x0"); }
    out.push(')');
}

fn modifiers(out: u8[>..]&, flags: u8) {
    out.append("KeyModifiers(");
    flag_names(out, flags, ["SHIFT", "CONTROL", "ALT", "SUPER", "HYPER", "META"]);
}

fn describe_key(out: u8[>..]&, code: ktui::KeyCode) {
    match code {
        Char c => {
            out.append("Char('");
            if c.ch == 39 || c.ch == 92 { out.push(92); }
            if c.ch < 32 || c.ch == 127 {
                out.append("\\u{");
                format_int(out, c.ch, 16, 1, '0');
                out.push('}');
            } else { out.push_utf8(c.ch); }
            out.append("')");
        },
        F f => format(out, "F(", f.number, ")"),
        Backspace => out.append("Backspace"),
        Enter => out.append("Enter"),
        Left => out.append("Left"),
        Right => out.append("Right"),
        Up => out.append("Up"),
        Down => out.append("Down"),
        Home => out.append("Home"),
        End => out.append("End"),
        PageUp => out.append("PageUp"),
        PageDown => out.append("PageDown"),
        Tab => out.append("Tab"),
        BackTab => out.append("BackTab"),
        Delete => out.append("Delete"),
        Insert => out.append("Insert"),
        Null => out.append("Null"),
        Esc => out.append("Esc"),
        CapsLock => out.append("CapsLock"),
        ScrollLock => out.append("ScrollLock"),
        NumLock => out.append("NumLock"),
        PrintScreen => out.append("PrintScreen"),
        Pause => out.append("Pause"),
        Menu => out.append("Menu"),
        KeypadBegin => out.append("KeypadBegin"),
        Media k => {
            let label = match k.code {
                Play => "Play",
                Pause => "Pause",
                PlayPause => "PlayPause",
                Reverse => "Reverse",
                Stop => "Stop",
                FastForward => "FastForward",
                Rewind => "Rewind",
                TrackNext => "TrackNext",
                TrackPrevious => "TrackPrevious",
                Record => "Record",
                LowerVolume => "LowerVolume",
                RaiseVolume => "RaiseVolume",
                MuteVolume => "MuteVolume",
            };
            format(out, "Media(", label, ")");
        },
        Modifier k => {
            let label = match k.code {
                LeftShift => "LeftShift",
                LeftControl => "LeftControl",
                LeftAlt => "LeftAlt",
                LeftSuper => "LeftSuper",
                LeftHyper => "LeftHyper",
                LeftMeta => "LeftMeta",
                RightShift => "RightShift",
                RightControl => "RightControl",
                RightAlt => "RightAlt",
                RightSuper => "RightSuper",
                RightHyper => "RightHyper",
                RightMeta => "RightMeta",
                IsoLevel3Shift => "IsoLevel3Shift",
                IsoLevel5Shift => "IsoLevel5Shift",
            };
            format(out, "Modifier(", label, ")");
        },
    }
}

fn describe(out: u8[>..]&, event: const ktui::Event..&) {
    match event {
        Key k => {
            out.append("Key(KeyEvent { code: ");
            describe_key(out, k.key.code);
            out.append(", modifiers: ");
            modifiers(out, k.key.modifiers);
            let kind = match k.key.kind { Press => "Press", Repeat => "Repeat", Release => "Release", };
            format(out, ", kind: ", kind, ", state: KeyEventState(");
            flag_names(out, k.key.state, ["KEYPAD", "CAPS_LOCK", "NUM_LOCK"]);
            out.append(" })");
        },
        Resize r => format(out, "Resize(", r.width, ", ", r.height, ")"),
        FocusGained => out.append("FocusGained"),
        FocusLost => out.append("FocusLost"),
        Paste p => format(out, "Paste(", p.text.len, " bytes)"),
        Mouse m => {
            let kind = match m.kind {
                Down => "Down", Up => "Up", Drag => "Drag", Moved => "Moved",
                ScrollUp => "ScrollUp", ScrollDown => "ScrollDown",
                ScrollLeft => "ScrollLeft", ScrollRight => "ScrollRight",
            };
            format(out, "Mouse(MouseEvent { kind: ", kind);
            if m.kind == ktui::MouseEventKind.Down || m.kind == ktui::MouseEventKind.Up || m.kind == ktui::MouseEventKind.Drag {
                let button = match m.button { Left => "Left", Right => "Right", Middle => "Middle", None => "None", };
                format(out, "(", button, ")");
            }
            format(out, ", column: ", m.x, ", row: ", m.y, ", modifiers: ");
            modifiers(out, m.modifiers);
            out.append(" })");
        },
    }
}

fn record(s: State&, event: const ktui::Event..&) {
    var next: u8[>..] = [];
    describe(next, event);
    var rows = 1;
    if s.log.len > 0 { next.push('\n'); rows++; }
    for c in s.log {
        if c == '\n' { rows++; }
        if rows > 10 { break; }
        next.push(c);
    }
    s.log.clear();
    s.log.append(next);
}

fn view(t: ktui::Terminal&, s: const State&) -> bool {
    t.draw() { frame =>
        if s.trace {
            let panel = ktui::bordered().with_title(ktui::raw_line("Tracing example. Press 'q' to quit."));
            frame.render_widget(ktui::paragraph(s.log).with_paragraph_block(panel));
        } else {
            let panel = ktui::bordered().with_title(ktui::raw_line("Panic Handler Demo"));
            let lines = [
                ktui::raw_line(if s.hook { "Panic hook is currently: Enabled" } else { "Panic hook is currently: Disabled" }),
                ktui::raw_line(""),
                ktui::raw_line("Press `p` to cause a panic"),
                ktui::raw_line("Press `e` to cause an error"),
                ktui::raw_line("Press `h` to disable the panic hook"),
                ktui::raw_line("Press `q` to quit"),
                ktui::raw_line(""),
                ktui::raw_line("When your app panics without a panic hook, you will likely have to"),
                ktui::raw_line("reset your terminal afterwards with the `reset` command"),
                ktui::raw_line(""),
                ktui::raw_line("Try first with the panic handler enabled, and then with it disabled"),
                ktui::raw_line("to see the difference"),
            ];
            frame.render_widget(ktui::paragraph_from_text(ktui::text_from_lines(lines).aligned_text(ktui::Alignment.Center))
                .with_paragraph_block(panel));
        }
    }
}
fn main() {
    var s = State { .. };
    var save = false;
    for arg in args() {
        if arg == "--log" { save = true; }
        if arg == "tracing" { s.trace = true; }
        if arg == "--snapshot" {
            var t = ktui::Terminal { .. };
            ktui::terminal(t, 80, 12);
            assert(view(t, s) && ktui::contains_bytes(t.current.render_to_string(), "currently: Enabled"));
            s.trace = true;
            let enter = ktui::key(ktui::KeyCode.Enter); s.record(enter);
            assert(view(t, s) && ktui::contains_bytes(t.current.render_to_string(), "code: Enter"));
            print("error and tracing snapshots passed");
            return;
        }
    }
    save = save && s.trace;
    if save && !append_file("tracing.log", "INFO Starting tracing example\n") {
        print("Cannot open tracing.log");
        return;
    }
    var failure = Failure.None;
    fn body() {
        let ok = ktui::run() { t =>
            var success = true;
            loop {
                if !view(t, s) { success = false; break; }
                let event, status = ktui::poll_event_checked(if s.trace { 100 } else { -1 });
                if status == ktui::ReadStatus.InputError { success = false; break; }
                if status == ktui::ReadStatus.Timeout { continue; }
                if s.trace {
                    s.record(event);
                    if save {
                        var row: u8[>..] = [];
                        row.append("DEBUG ");
                        describe(row, event);
                        row.push('\n');
                        if !append_file("tracing.log", row) { success = false; break; }
                    }
                    match event {
                        Key k => { if k.key.kind == ktui::KeyEventKind.Press && k.key.code.is_char('q') { break; } },
                        _ => {},
                    }
                    continue;
                }
                match event {
                    Key k => {
                        if k.key.kind == ktui::KeyEventKind.Release { continue; }
                        let key = k.key.code;
                        if key == ktui::KeyCode.Esc || key.is_char('q') { break; }
                        if key.is_char('h') { s.hook = false; }
                        else if key.is_char('p') {
                            if s.hook { ktui::panic("intentional demo panic"); }
                            // Keep the unhooked demonstration safe in a real
                            // shell by unwinding to the outer error handler.
                            exception::throw(Failure.Panic);
                        }
                        else if key.is_char('e') { failure = Failure.Error; break; }
                    },
                    _ => {},
                }
            }
            success
        };
        if !ok { print("terminal unavailable"); }
    }
    exception::try<Failure>(body) { err => failure = err; };
    if save {
        if append_file("tracing.log", "INFO Exiting tracing example\n") { print("See the tracing.log file for the logs"); }
        else { print("Cannot write tracing.log"); }
    }
    if failure == Failure.Panic {
        print("unhandled demo exception: intentional demo panic");
        exit(1);
    }
    if failure == Failure.Error { print("intentional demo error"); exit(1); }
}
