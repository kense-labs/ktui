"""Generate demo2's offline sample data from the pinned MIT source."""
import json
import re
import sys
from pathlib import Path

tabs = Path(sys.argv[1]) / "examples/apps/demo2/src/tabs"
out = Path(__file__).resolve().parents[1] / "examples/demo2_data.k"
recipe = (tabs / "recipe.rs").read_text()
email = (tabs / "email.rs").read_text()
trace = (tabs / "traceroute.rs").read_text()
ingredients = re.findall(r'quantity: "(.*?)",\s+name: "(.*?)",', recipe)
emails = re.findall(r'from: "(.*?)",\s+subject: "(.*?)",\s+body: "(.*?)",', email)
cities = dict(re.findall(r"const (\w+): \(f64, f64\) = \((.*?)\);", trace))
hops = re.findall(r'Hop::new\("(.*?)", "(.*?)", (\w+)\)', trace)
ping = [int(n) for n in re.findall(r"\d+", trace.split("let mut data = [")[1].split("];")[0])]
if (len(ingredients),len(emails),len(hops)) != (11,5,29):
    raise ValueError("unexpected demo2 fixture size")
with out.open("w") as f:
    f.write('// Sample data from ratatui/examples/apps/demo2. See RATATUI-LICENSE.txt.\n')
    f.write('namespace demo2_data;\nimport ktui from "..";\n')
    for name, items in [('INGREDIENTS',ingredients),('MAIL',emails),('HOSTS',[h[:2] for h in hops])]:
        f.write(f'let {name} = [\n')
        for item in items:
            f.write("    " + json.dumps([json.loads('"'+v+'"') for v in item]) + ",\n")
        f.write("];\n")
    f.write("let LOCATIONS = [\n")
    for _, _, city in hops:
        f.write("    ktui::DataPoint { " + cities[city] + " },\n")
    f.write("];\n")
    f.write(f"let PING: u64[{len(ping)}] = {ping};\n")
