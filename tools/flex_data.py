"""Generate the Ratatui Flex example data without the Rust runtime."""
from pathlib import Path
import re
import sys

source = (Path(sys.argv[1]) / "examples/apps/flex/src/main.rs").read_text()
data = source.split("const EXAMPLE_DATA:", 1)[1].split("= &[", 1)[1].split("];", 1)[0]
cases = re.findall(r'\(\s*"([^"]*)",\s*&\[([^\]]+)\],?\s*\)', data)
assert len(cases) == data.count("&[") and cases
out = Path(__file__).resolve().parents[1] / "examples/flex_data.k"
with out.open("w") as f:
    f.write('// From ratatui/examples/apps/flex. See RATATUI-LICENSE.txt.\nnamespace flex_data;\nimport ktui from "..";\n')
    f.write('let DESCRIPTIONS = [\n')
    for label, _ in cases:
        f.write(f'    "{label}",\n')
    f.write('];\nfn constraints(i: i64) -> ktui::Constraint[>..] {\n    var out: ktui::Constraint[>..] = [];\n    match i {\n')
    for i, (_, cs) in enumerate(cases):
        f.write(f"        {i} => {{\n")
        for kind,args in re.findall(r'(Min|Max|Percentage|Ratio|Length|Fill)\(([0-9, ]+)\)', cs):
            method = ("constraint_" if kind in ("Min","Max") else "") + kind.lower()
            f.write(f"            out.push(ktui::{method}({args}));\n")
        f.write("        },\n")
    f.write("        _ => assert(false),\n    }\n    return out;\n}\n")
