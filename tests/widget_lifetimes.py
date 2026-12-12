"""Ensure borrowed widget trees cannot escape their descriptions or backing slices."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent.parent
CASES = {
    "owned": 'var local = ktui::OwnedText { .. }; local.push_line("x"); return ktui::widget_ref(local);',
    "description": 'let local = ktui::paragraph("x"); return ktui::widget_ref(local);',
    "children": 'let local = [ktui::widget_ref("x")]; return ktui::widget_layers(local);',
    "layout": 'let local = [ktui::length(1)]; return ktui::widget_stack(children,ktui::vertical(local));',
    "text": 'let local: u8[1] = [120]; return ktui::widget_ref(local);',
}


def reject_escape(probe, name, marker="local"):
    result = subprocess.run(["k", "check", str(probe), "--color", "never"],
                            cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    words = ("dies", "outlive", "escape") if marker == "local" else ("outlive",)
    if (result.returncode == 0 or marker not in result.stdout
            or not any(word in result.stdout for word in words)):
        raise RuntimeError(f"{name}: expected a lifetime error, got {result.stdout!r}")


def main():
    with tempfile.TemporaryDirectory(dir=ROOT / "tests") as directory:
        probe = Path(directory) / "borrow.k"
        for name, body in CASES.items():
            probe.write_text('import ktui from "../..";\n'
                             'fn build(children: const ktui::WidgetRef[:]) -> ktui::WidgetRef {\n'
                             + body + '\n}\n'
                             'fn main() { let children = [ktui::widget_ref("ok")]; let value = build(children); }\n')
            reject_escape(probe, name)
        probe.write_text('''import ktui from "../..";
fn build() -> ktui::Text {
    var local = ktui::OwnedText { .. };
    local.push_span("x");
    var saved = ktui::raw_text("");
    local.with_text() { view => saved = view; };
    return saved;
}
fn main() { let x = build(); }
''')
        reject_escape(probe, "owned text", "saved = view")
        probe.write_text("""import ktui from "../..";
fn build() -> ktui::Block {
    let local = [ktui::block_title(ktui::raw_line("x"))];
    return ktui::new_block().with_positioned_titles(local);
}
fn main() { let panel = build(); }
""")
        reject_escape(probe, "title slice")
        probe.write_text("""import ktui from "../..";
fn main() {
    var c = ktui::word_wrapper(ktui::raw_text("abc"),2);
    var saved = ktui::WrappedLine { width: 0, alignment: ktui::Alignment.Left, .. };
    let ok = c.next_line() { view => saved = view; };
    assert(ok && saved.graphemes.len == 2);
}
""")
        reject_escape(probe, "composed row", "saved = view")
        constructors = {"span": "span", "line": "raw_line", "text": "raw_text"}
        for target, constructor in constructors.items():
            probe.write_text(f"""import ktui from "../..";
fn main() {{
    var saved = ktui::{constructor}("");
    ktui::to_{target}(321) {{ view => saved = view; }};
    assert(saved.content == "321");
}}
""")
            reject_escape(probe, f"to_{target}", "saved = view")
        probe.write_text("""import ktui from "../..";
fn build() -> ktui::CellStream {
    var local = ktui::Terminal { .. };
    var last = ktui::Position { .. };
    var state = ktui::StreamState.Fresh;
    return ktui::CellStream { local.previous,local.current,last,state };
}
fn main() { let stream = build(); }
""")
        reject_escape(probe, "cell stream")
        probe.write_text("""import ktui from "../..";
fn main() {
    var local = ktui::Terminal { .. };
    local.terminal(2,1);
    let empty: ktui::Cell[0] = [];
    var saved: const ktui::Cell[:] = empty;
    fn capture(start: ktui::Position, cells: const ktui::Cell[:]) -> bool {
        saved = cells;
        return true;
    }
    assert(local.flush_stream() { out,plan,stream =>
        stream.try_each_run(capture) { u => false }
    });
    assert(saved.len == 2);
}
""")
        reject_escape(probe, "cell run", "saved = cells")
    print(f"{len(CASES)+5+len(constructors)} borrowed widget, text and stream lifetime checks passed")


if __name__ == "__main__":
    main()
