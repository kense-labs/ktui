"""Convert the tea menu from ratatui's MIT table-detail-tea example."""
import json
from pathlib import Path
import re
import sys

source = Path(sys.argv[1]) / "examples/apps/table-detail-tea/src/main.rs"
menu = source.read_text().split("const TEAS:", 1)[1].split("];", 1)[0]
teas = re.findall(r'Tea \{([^}]+)\}', menu)
rows = [re.findall(r'\w+: "(.*?)",', tea) for tea in teas]
assert len(rows) == 14 and all(len(row) == 6 for row in rows)
out = Path(__file__).resolve().parents[1] / "examples/tea_data.k"
out.write_text("// From ratatui/examples/apps/table-detail-tea. See RATATUI-LICENSE.txt.\n"
               "namespace tea_data;\nlet MENU = [\n" +
               "".join("    " + json.dumps(row, ensure_ascii=False) + ",\n" for row in rows) + "];\n")
