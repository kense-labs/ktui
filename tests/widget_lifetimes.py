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


def main():
    with tempfile.TemporaryDirectory(dir=ROOT / "tests") as directory:
        probe = Path(directory) / "borrow.k"
        for name, body in CASES.items():
            probe.write_text('import ktui from "../..";\n'
                             'fn build(children: const ktui::WidgetRef[:]) -> ktui::WidgetRef {\n'
                             + body + '\n}\n'
                             'fn main() { let children = [ktui::widget_ref("ok")]; let value = build(children); }\n')
            result = subprocess.run(["k", "check", str(probe), "--color", "never"],
                                    cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            if (result.returncode == 0 or "local" not in result.stdout
                    or not any(word in result.stdout for word in ("dies", "outlive", "escape"))):
                raise RuntimeError(f"{name}: expected a local lifetime error, got {result.stdout!r}")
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
        result = subprocess.run(["k", "check", str(probe), "--color", "never"],
                                cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if result.returncode == 0 or "outlive" not in result.stdout or "saved = view" not in result.stdout:
            raise RuntimeError(f"expected an owned text view lifetime error, got {result.stdout!r}")
        constructors = {"span": "span", "line": "raw_line", "text": "raw_text"}
        for target, constructor in constructors.items():
            probe.write_text(f"""import ktui from "../..";
fn main() {{
    var saved = ktui::{constructor}("");
    ktui::to_{target}(321) {{ view => saved = view; }};
    assert(saved.content == "321");
}}
""")
            result = subprocess.run(["k", "check", str(probe), "--color", "never"],
                                    cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            if result.returncode == 0 or "outlive" not in result.stdout or "saved = view" not in result.stdout:
                raise RuntimeError(f"expected a to_{target} lifetime error, got {result.stdout!r}")
    print(f"{len(CASES)+1+len(constructors)} borrowed widget and text lifetime checks passed")


if __name__ == "__main__":
    main()
