"""Convert pinned upstream color swatches to K constants."""
import re
from pathlib import Path
import sys

root = Path(__file__).resolve().parents[1]
repo = Path(sys.argv[1])
palettes = repo / "ratatui-core/src/style/palette"
(root / "RATATUI-LICENSE.txt").write_bytes((repo / "LICENSE").read_bytes())


def rgb(code):
    value = int(code, 16)
    return f"Color.Rgb {{ r: {value >> 16}, g: {value >> 8 & 255}, b: {value & 255} }}"


with (root / "src/domain/palette.k").open("w") as out:
    out.write("// Color values from ratatui-core, see RATATUI-LICENSE.txt and tools/palettes.py.\nnamespace ktui;\n")
    main = ["c50"] + [f"c{i*100}" for i in range(1, 10)]
    types = {"Palette": main + ["c950"], "AccentedPalette": main + ["a100", "a200", "a400", "a700"],
             "NonAccentedPalette": main}
    for name, fields in types.items():
        out.write(f"\nstruct {name} {{\n")
        for field in fields:
            out.write(f"    {field}: Color,\n")
        out.write("}\n")
    for family in ["tailwind", "material"]:
        text = (palettes / (family + ".rs")).read_text()
        pattern = (r"pub const (\w+): Palette = Palette \{([^}]+)\}" if family == "tailwind"
                   else r"pub const (\w+): \[u32; \d+\] = \[([^\]]+)\]")
        for name, data in re.findall(pattern, text):
            colors = re.findall(r"0x[0-9A-Fa-f]{6}", data)
            kind = next(k for k in types if len(types[k]) == len(colors))
            out.write(f"\nlet {family.upper()}_{name} = {kind} {{\n")
            for field, color in zip(types[kind], colors):
                out.write(f"    {field}: {rgb(color)},\n")
            out.write("};\n")
        for name, color in re.findall(r"pub const (\w+): Color = Color::from_u32\((0x\w+)\);", text):
            out.write(f"let {family.upper()}_{name}: Color = {rgb(color)};\n")

pixels = (repo / "ratatui-core/src/symbols/pixel.rs").read_text()
with (root / "src/domain/pixels.k").open("w") as out:
    out.write("// Pixel masks from ratatui-core, see RATATUI-LICENSE.txt and tools/palettes.py.\nnamespace ktui;\n")
    for name, length, chars in re.findall(r"pub const (\w+): \[char; (\d+)\] = \[([^\]]+)\]", pixels):
        points = [f"0x{ord(ch):X}" for ch in re.findall(r"'(.)'", chars)]
        if len(points) != int(length):
            raise ValueError(name)
        out.write(f"\nlet {name}: u32[{length}] = [\n")
        for i in range(0, len(points), 8):
            out.write("    " + ", ".join(points[i:i+8]) + ",\n")
        out.write("];\n")

from textwrap import dedent
import json

widgets = repo / "ratatui-widgets/src"
logo = (widgets / "logo.rs").read_text()
mascot = (widgets / "mascot.rs").read_text()
logos = re.findall(r'indoc! \{"\n([^"]+)"\}', logo)
image = re.search(r'const RATATUI_MASCOT: &str = indoc::indoc! \{"\n([^"]+)"', mascot)
with (root / "src/presentation/branding_data.k").open("w") as out:
    out.write("// Static designs from ratatui-widgets, see RATATUI-LICENSE.txt.\nnamespace ktui;\n")
    for name, text in zip(["TINY_LOGO", "SMALL_LOGO"], logos):
        value = json.dumps(dedent(text).rstrip("\n"), ensure_ascii=False)
        out.write(f"let {name} = {value};\n")
    rows = dedent(image[1]).translate(str.maketrans("█░▒▓", "rtbc")).splitlines()
    if len(rows) != 32:
        raise ValueError("unexpected mascot dimensions")
    out.write("let MASCOT_ROWS: const u8[:][32] = [\n")
    for row in rows:
        out.write(f'    "{row}",\n')
    out.write("];\n")

world = (widgets / "canvas/world.rs").read_text()
with (root / "src/presentation/world_data.k").open("w") as out:
    out.write("// Coastlines from ratatui-widgets/canvas/world.rs, see RATATUI-LICENSE.txt.\n")
    out.write("// Source data http://www.gnuplotting.org/plotting-the-world-revisited\nnamespace ktui;\n")
    for name, n in (("HIGH", 5125), ("LOW", 1166)):
        body = world.split(f"WORLD_{name}_RESOLUTION:", 1)[1].split("= [", 1)[1].split("];", 1)[0]
        coords = re.findall(r"\(([-.0-9]+), ([-.0-9]+)\)", body)
        if len(coords) != n:
            raise ValueError(f"unexpected {name} resolution data")
        out.write(f"let WORLD_{name}_RESOLUTION: DataPoint[{n}] = [\n")
        for x, y in coords:
            out.write(f"    DataPoint {{ {x}, {y} }},\n")
        out.write("];\n")
