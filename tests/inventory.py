"""Check source-level migration targets. A matching name is not a behavioral test."""
import argparse
from pathlib import Path
import re
from parity import REV, TESTS

ROOT = TESTS.parent
# Deliberately include definitions inside bitflags! and exclude local items in tests.
PUBLIC = re.compile(r"^(?:pub |    pub (?=struct (?:Borders|Modifier):))(?:struct|trait|type|enum) (\w+)", re.M)
K_DECL = re.compile(r"^(?:root )?(?:fn|enum|struct|let) (\w+)", re.M)
TARGETS = {
    "DefaultTerminal":"Terminal", "FrameExt":"render_widget_ref render_stateful_widget_ref", "Widget":"render_widget",
    "StatefulWidget":"render_stateful_widget", "WidgetRef":"WidgetRef widget_ref render_widget_ref widget_stack widget_layers widget_slot render_widget_tree",
    "StatefulWidgetRef":"render_stateful_widget_ref render_stateful_stack", "DateStyler":"render_monthly_with",
    "Backend":"BackendFrame terminal_for draw_to apply_buffer_to flush_with", "ScrollByRegion":"scroll_region_up scroll_region_down",
    "CellWidth":"cell_width", "BufferDiff":"each_diff", "HorizontalAlignment":"Alignment",
    "Spacing":"with_spacing with_overlap",
    "Rows":"rect_rows", "Columns":"rect_columns", "Positions":"each_position",
    "Modifier":"add_modifier remove_modifier", "ParseColorError":"parse_color",
    "Styled":"Style", "Stylize":"styled", "ToSpan":"to_span", "ToLine":"to_line", "ToText":"to_text",
    "Borders":"BORDER_ALL", "BlockExt":"inner", "TitlePosition":"with_title with_bottom_title",
    "CellEffect":"render_shadow_with", "Dimmed":"Shadow", "Shape":"draw_shape",
    "Context":"CanvasContext", "Painter":"canvas_coordinates draw_canvas_coordinate", "Label":"draw_label",
    "Area":"CanvasArea", "Circle":"CanvasCircle", "Rectangle":"CanvasRectangle", "Map":"CanvasMap",
    "FilledLine":"CanvasFilledLine", "Points":"CanvasPoints",
    "ListHighlightSpacing":"HighlightSpacing", "TableHighlightSpacing":"HighlightSpacing",
    "Wrap":"with_wrap", "WordWrapper":"wrap_glyphs", "LineTruncator":"render_glyph_range",
    "LineComposer":"render_paragraph_line", "WrappedLine":"TextRange",
    "SetRegion":"set_scroll_region", "ResetRegion":"reset_scroll_region",
    "text":"text_from_lines", "row":"text_row", "span":"span", "line":"spanned_line",
    "constraint":"length fill percentage ratio constraint_min constraint_max",
    "constraints":"Constraint", "vertical":"vertical", "horizontal":"horizontal",
}
SPECIAL = {
    ("canvas/line.rs","Line"):"CanvasLine", ("logo.rs","Size"):"LogoSize",
    ("table/cell.rs","Cell"):"TableCell", ("symbols/bar.rs","Set"):"BLOCK_EIGHTHS",
    ("symbols/block.rs","Set"):"BAR_EIGHTHS", ("symbols/border.rs","Set"):"BorderSet",
    ("symbols/line.rs","Set"):"LineSet", ("symbols/scrollbar.rs","Set"):"ScrollbarSymbolSet",
}

def migration(path, name):
    if re.fullmatch(r"(Into|From)(Crossterm|Termion|Termina|Termwiz)",name):
        return "可选 Rust 样式适配", "style_record style_from_record"
    if name == "TryFromColorError":
        return "可选 Rust 样式适配", "TryFromColorError"
    if name.startswith(("Into","From")):
        return "Rust 专用", ""
    if name.endswith("Backend") and name not in ("Backend","TestBackend"):
        return "共用原生实现", "init flush_with poll_event_checked"
    for (suffix, symbol), target in SPECIAL.items():
        if path.endswith(suffix) and name == symbol:
            return "K 表达", target
    if name in TARGETS:
        return "K 表达", TARGETS[name]
    return "同名声明", name

def generate(repo):
    adapter = "interop/src/anstyle.rs"
    if "pub enum TryFromColorError" not in (ROOT / adapter).read_text():
        raise ValueError("missing anstyle conversion error")
    loc = {"TryFromColorError":adapter}
    for p in sorted((ROOT/"src").rglob("*.k")):
        for symbol in K_DECL.findall(p.read_text()):
            if p.name == "widgets.k" and symbol in ("render_widget", "render_stateful_widget"):
                loc[symbol] = p.relative_to(ROOT).as_posix()
            else:
                loc.setdefault(symbol,p.relative_to(ROOT).as_posix())
    lines = ["# 上游类型与宏迁移索引", "",
        f"由 `python3 tests/inventory.py RATATUI --write` 从 `{REV[:12]}` 生成。",
        "按源码扫描 pub struct、enum、type、trait、两组位标志和 macro_rules。包含条件编译和内部模块中的公开声明。未解析重导出、关联方法、宏展开或实际可见性。链接指向 K 入口或可选 Rust 适配库，函数定位见 [METHODS.md](METHODS.md)，行为覆盖见 [PARITY.md](PARITY.md)。", ""]
    count = 0
    for src in sorted(repo.glob("ratatui*/src")):
        rows = []
        for file in sorted(src.rglob("*.rs")):
            text = file.read_text()
            names = PUBLIC.findall(text)
            if src.parent.name == "ratatui-macros":
                names += re.findall(r"^macro_rules! (\w+)", text, re.M)
            for name in names:
                path = file.relative_to(src).as_posix()
                kind, targets = migration(path,name)
                links = " ".join(f"[`{sym}`]({loc[sym]})" for sym in targets.split())
                url = f"https://github.com/ratatui/ratatui/blob/{REV}/{src.parent.name}/src/{path}"
                rows.append(f"| [{path}]({url}) | `{name}` | {kind} | {links or '无直接对应'} |")
        if rows:
            lines += ["## "+src.parent.name, "", "| 文件 | 声明 | 迁移方式 | K 入口 |", "| --- | --- | --- | --- |", *rows, ""]
            count += len(rows)
    return "\n".join(lines), count

def check_examples(repo):
    entries = (ROOT/"EXAMPLES.md").read_text()
    apps = sorted(p.name for p in (repo/"examples/apps").iterdir() if (p/"Cargo.toml").exists())
    states = sorted(p.stem for p in (repo/"examples/concepts/state/src/bin").glob("*.rs"))
    for name in apps+states:
        if f"`{name}`" not in entries:
            raise ValueError(f"missing example {name}")
    for source in re.findall(r"examples/([a-z_]+\.k)",entries):
        if not (ROOT/"examples"/source).is_file():
            raise ValueError(f"missing source {source}")
    return len(apps),len(states)

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("upstream", type=Path)
    parser.add_argument("--write",action="store_true")
    args = parser.parse_args()
    doc,count = generate(args.upstream)
    path = ROOT/"API.md"
    if args.write:
        path.write_text(doc)
    if not count or doc != path.read_text():
        raise SystemExit("Upstream declaration inventory differs from API.md")
    print(f"{count} upstream declarations indexed")
    apps,states = check_examples(args.upstream)
    print(f"{apps} applications and {states} state examples indexed")
