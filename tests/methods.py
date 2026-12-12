"""Track explicitly declared public functions by owner at the pinned revision."""
from collections import defaultdict
from pathlib import Path
import argparse
import re
import subprocess

from parity import REV, TESTS

ROOT = TESTS.parent
# Target names are checked against declarations in ktui. Empty entries are
# deliberately left visible for review instead of guessing from spelling.
ALIASES = {
    "line":"into_single_line=into_single_line",
    "AccentedPalette":"from_variants=accented_palette",
    "NonAccentedPalette":"from_variants=non_accented_palette",
    "Padding":"zero=zero_padding horizontal=horizontal_padding vertical=vertical_padding uniform=uniform_padding proportional=proportional_padding symmetric=symmetric_padding",
    "init": "try_init=init try_init_with_options=init_with_options",
    "Monthly": "new=monthly show_surrounding=with_surrounding_dates show_week_numbers=with_week_numbers default_style=with_calendar_style first_day_of_week=with_first_weekday block=with_calendar_block width=monthly_width height=monthly_height",
    "CalendarEventStore": "today=add_today add=add_calendar_event",
    "TestBackend": "new=test_backend buffer=TestBackend.screen cursor_visible=TestBackend.visible cursor_position=TestBackend.position",
    "Buffer": "empty=buffer filled=filled_buffer with_lines=buffer_with_lines get=cell get_mut=Buffer.content cell_mut=Buffer.content merge=merge_buffer diff_iter=each_diff",
    "Cell": "merge_symbol=merge_cell_symbol set_symbol=set_symbol set_char=set_codepoint set_fg=fg set_bg=bg set_style=set_style set_skip=set_diff_option",
    "Layout": "vertical=vertical horizontal=horizontal new=new_layout init_cache=init_layout_cache",
    "Rows":"new=rect_rows", "Columns":"new=rect_columns", "Positions":"new=each_position",
    "Rect": "new=rect clamp=clamp_rect rows=rect_rows columns=rect_columns positions=each_position",
    "Color": "from_u32=color_from_u32 from_hsl=color_from_hsl from_hsluv=color_from_hsluv",
    "Style":"new=style reset=reset_style",
    "MergeStrategy":"merge=merge_symbols", "LineStyle":"merge=merge_border_parts",
    "Terminal": "new=terminal with_options=terminal_with_options with_cursor_position=init_with_cursor_position current_buffer_mut=Terminal.current hide_cursor=hide_terminal_cursor show_cursor=show_terminal_cursor get_cursor=cursor_position get_cursor_position=cursor_position set_cursor=set_terminal_cursor_position set_cursor_position=set_terminal_cursor_position resize=resize_terminal size=terminal_size",
    "Frame":"buffer_mut=Frame.buffer set_cursor=set_cursor_position",
    "Line":"raw=raw_line styled=styled_line spans=spanned_line alignment=aligned_line left_aligned=aligned_line centered=aligned_line right_aligned=aligned_line width=line_width styled_graphemes=each_styled_grapheme iter=Line.spans",
    "Masked":"new=masked",
    "Span":"raw=span styled=styled_span width=span_width styled_graphemes=each_styled_grapheme into_left_aligned_line=aligned_line into_centered_line=aligned_line into_right_aligned_line=aligned_line",
    "Text":"raw=raw_text styled=styled_text width=text_width height=text_height alignment=aligned_text left_aligned=aligned_text centered=aligned_text right_aligned=aligned_text iter=Text.lines",
    "Bar":"new=bar with_label=bar text_value=with_text_value",
    "BarGroup":"new=bar_group with_label=with_group_label",
    "BarChart":"max=with_max new=bar_chart vertical=bar_chart horizontal=horizontal_bar_chart data=BarChart.bars block=with_barchart_block grouped=BarChart.groups",
    "Shadow":"overlay=Shadow block=FULL_BLOCK light_shade=Shadow.symbol medium_shade=Shadow.symbol dark_shade=Shadow.symbol custom=render_shadow_with new=render_shadow_with",
    "shadow":"dimmed=Shadow.dimmed",
    "Block":"bordered=bordered new=new_block title_top=with_top_title title_bottom=with_bottom_title style=with_block_style title_position=with_title_position merge_borders=with_border_merging",
    "BorderType":"border_symbols=border_set to_border_set=border_set",
    "Painter":"get_point=canvas_coordinates paint=draw_canvas_coordinate bounds=CanvasContext",
    "Context":"new=render_canvas marker=set_marker draw=draw layer=layer print=draw_label",
    "Canvas":"block=with_canvas_block paint=render_canvas background_color=with_canvas_style marker=with_canvas_marker",
    "Axis":"title=with_axis_title style=with_axis_style labels=with_axis_labels",
    "Dataset":"name=named_dataset",
    "Chart":"new=chart block=with_chart_block x_axis=with_axes y_axis=with_axes",
    "Gauge":"block=with_gauge_block percent=gauge_percent ratio=new_gauge use_unicode=with_unicode",
    "LineGauge":"block=with_line_gauge_block ratio=line_gauge line_set=with_line_gauge_symbols filled_symbol=with_line_gauge_symbols unfilled_symbol=with_line_gauge_symbols label=with_line_gauge_label filled_style=with_line_gauge_styles unfilled_style=with_line_gauge_styles",
    "ListItem":"new=list_item height=text_height width=text_width",
    "ListState":"is_following_last=ListState.following_last",
    "List":"new=list block=with_list_block highlight_symbol=with_highlight highlight_style=with_highlight repeat_highlight_symbol=with_repeat_highlight direction=with_list_direction len=List.items is_empty=List.items",
    "RatatuiLogo":"tiny=LogoSize small=LogoSize", "RatatuiMascot":"set_eye=RatatuiMascot.eye",
    "Paragraph":"new=paragraph block=with_paragraph_block alignment=aligned_text left_aligned=aligned_text centered=aligned_text right_aligned=aligned_text",
    "WordWrapper":"new=word_wrapper", "LineTruncator":"new=line_truncator set_horizontal_offset=set_horizontal_offset",
    "Scrollbar":"orientation_and_symbol=with_scrollbar_symbols symbols=with_scrollbar_symbols",
    "ScrollbarState":"new=scrollbar_state prev=previous_scroll next=next_scroll first=first_scroll last=last_scroll is_at_end=is_at_scroll_end",
    "Sparkline":"max=with_max block=with_sparkline_block bar_set=with_sparkline_bar_set direction=with_sparkline_direction",
    "SparklineBar":"style=with_sparkline_bar_style",
    "TableCell":"new=table_cell",
    "Row":"new=text_row",
    "TableState":"with_selected_cell=select_cell",
    "Table":"new=table block=with_table_block row_highlight_style=with_table_highlight highlight_symbol=with_table_highlight highlight_spacing=with_table_highlight_spacing",
    "Tabs":"new=tabs block=with_tabs_block select=select_tab divider=with_tabs_divider padding=with_tabs_padding padding_left=with_tabs_padding padding_right=with_tabs_padding",
}
ALIASES = {owner:dict(pair.split("=") for pair in entries.split()) for owner,entries in ALIASES.items()}
ADAPTERS = {"CrosstermBackend","TermionBackend","TermwizBackend","TerminaBackend"}


def rust_functions(repo):
    for src in sorted(repo.glob("ratatui*/src")):
        for file in sorted(src.rglob("*.rs")):
            owner = file.stem
            lines = file.read_text().splitlines()
            for n,line in enumerate(lines,1):
                if line == "#[cfg(test)]" and n < len(lines) and lines[n].startswith("mod "):
                    break
                impl = re.match(r"^impl(?:<.*?>)?\s+(\w+)",line)
                if impl:
                    owner = impl[1]
                    if file.parent.name == "table" and owner == "Cell":
                        owner = "TableCell"
                    if file.parent.name == "canvas" and owner in ("Area","Circle","Line","FilledLine","Points","Rectangle"):
                        owner = "Canvas"+owner
                match = re.match(r"^(    )?pub (?:const )?(?:async )?fn (\w+)",line)
                if match:
                    yield file.relative_to(repo), n, owner if match[1] else file.stem, match[2]


def k_entries():
    symbols, receivers = {},{}
    for file in sorted((ROOT/"src").rglob("*.k")):
        source = file.read_text()
        for m in re.finditer(r"^(?:root )?(?:struct|enum|fn|let) (\w+)",source,re.M):
            symbols.setdefault(m[1],file.relative_to(ROOT).as_posix())
        for m in re.finditer(r"^(?:root )?struct (\w+) \{(.*?)\n?\}(?=\n|$)",source,re.M|re.S):
            for field in re.findall(r"(?:^|,|\n)\s*(\w+)\s*:",m[2]):
                symbols[f"{m[1]}.{field}"] = file.relative_to(ROOT).as_posix()
        for m in re.finditer(r"^fn (\w+)(?:<[^>]+>)?\(\w+: (?:const )?(\w+)",source,re.M):
            receivers[(m[2],m[1])] = file.relative_to(ROOT).as_posix()
    return symbols,receivers


def target_for(owner,fn,symbols,receivers):
    if owner == "Terminal" and fn in ("backend","backend_mut"):
        return "调用方持有后端", "apply_buffer_to" if fn == "backend_mut" else "flush_with"
    if owner in ADAPTERS:
        return "原生适配", "init" if fn == "new" else "flush_with"
    if owner in ("Line","Text","Span") and fn in ("into_owned","iter_mut","push_line","push_span"):
        target = ("lines_mut" if owner == "Text" else "line_spans_mut") if fn == "iter_mut" else fn
        if target not in symbols:
            raise ValueError(f"missing owned text entry {target}")
        return "OwnedText",target
    target = ALIASES.get(owner,{}).get(fn)
    if target:
        if target not in symbols:
            raise ValueError(f"missing target {target} for {owner}.{fn}")
        return "迁移入口",target
    if owner == "init" and fn in symbols:
        return "同名函数",fn
    if owner == "Constraint" and fn in symbols:
        return "同名函数",fn
    for name in (fn,"with_"+fn):
        if (owner,name) in receivers:
            return "接收者匹配",name
    field = owner+"."+fn.removesuffix("_mut").removeprefix("with_").removeprefix("get_")
    if field in symbols:
        return "字段",field
    if fn == "new" and owner in symbols:
        return "结构构造",owner
    return "待核对",None


TRAIT_ENTRIES = {
    "FrameExt": {"render_widget_ref":"render_widget_ref", "render_stateful_widget_ref":"render_stateful_widget_ref"},
    "WidgetRef":{"render_ref":"render_widget_ref"}, "StatefulWidgetRef":{"render_ref":"render_stateful_widget_ref"},
    "Widget":{"render":"render_widget"}, "StatefulWidget":{"render":"render_stateful_widget"},
    "Styled":{"style":"Span.style", "set_style":"Span.style"},
    "Stylize":{"bg":"bg","fg":"fg","reset":"reset_style","add_modifier":"add_modifier","remove_modifier":"remove_modifier"},
    "ToLine":{"to_line":"to_line"}, "ToSpan":{"to_span":"to_span"}, "ToText":{"to_text":"to_text"},
    "CellWidth":{"cell_width":"string_width"}, "DateStyler":{"get_style":"render_monthly_with"},
    "Shape":{"draw":"draw"}, "BlockExt":{"inner_if_some":"inner_if_some"},
    "LineComposer":{"next_line":"next_line"}, "CellEffect":{"apply":"render_shadow_with"},
}
BACKEND_NAMES = {"draw":"draw_updates", "save_cursor_position":"save_cursor",
                 "restore_cursor_position":"restore_cursor", "get_cursor":"get_cursor_position",
                 "set_cursor":"set_cursor_position"}


def trait_index(repo,symbols,receivers):
    rows = []
    for file in sorted(repo.glob("ratatui*/src/**/*.rs")):
        source = file.read_text()
        for trait in re.finditer(r"^pub trait (\w+).*?\n}",source,re.M|re.S):
            owner = trait[1]
            for method in re.finditer(r"^    fn (\w+)",trait[0],re.M):
                fn = method[1]
                n = source.count("\n",0,trait.start()+method.start())+1
                url = f"https://github.com/ratatui/ratatui/blob/{REV}/{file.relative_to(repo)}#L{n}"
                if owner in ("Backend","ScrollByRegion"):
                    kind = "TestBackend"
                    target = BACKEND_NAMES.get(fn,fn)
                    path = receivers["TestBackend",target]
                elif owner.startswith(("Into","From")) and owner.removeprefix("Into").removeprefix("From")+"Backend" in ADAPTERS:
                    module = owner.removeprefix("Into").removeprefix("From").lower()
                    path = f"interop/src/{module}.rs"
                    adapter = (ROOT / path).read_text()
                    if f"pub trait {owner}<" not in adapter or f"fn {fn}(" not in adapter:
                        raise ValueError(f"missing Rust style adapter {owner}.{fn}")
                    kind,target = "可选 Rust 样式适配",fn
                else:
                    kind = "K 迁移示例"
                    target = TRAIT_ENTRIES[owner][fn]
                    receiver = "Buffer" if owner in ("Widget","StatefulWidget","WidgetRef","StatefulWidgetRef") else "Block"
                    path = receivers.get((receiver,target),symbols[target])
                link = f"[`{target}`]({path})" if target else "—"
                rows.append(f"| [`{owner}.{fn}`]({url}) | {kind} | {link} |")
    return rows


def generate(repo):
    symbols,receivers = k_entries()
    groups = defaultdict(list)
    missing = []
    for file,n,owner,fn in rust_functions(repo):
        kind,target = target_for(owner,fn,symbols,receivers)
        if not target:
            missing.append(f"{owner}.{fn}")
        source = receivers.get((owner,target),symbols.get(target))
        link = f"[`{target}`]({source})" if target else "—"
        url = f"https://github.com/ratatui/ratatui/blob/{REV}/{file}#L{n}"
        groups[file.parts[0]].append(f"| [`{owner}.{fn}`]({url}) | {kind} | {link} |")
    count = sum(map(len,groups.values()))
    traits = trait_index(repo,symbols,receivers)
    doc = ["# 函数和方法迁移检查", "",
        f"基线 `{REV[:12]}` 共扫描到 {count} 处显式 pub fn 和 pub const fn 声明，{len(missing)} 处待核对。",
        f"按源码定位，另列出 {len(traits)} 处 trait 显式方法。未展开宏或重导出。表中列出可用于迁移的入口，未验证签名、参数和行为完全一致。字段读写需遵守 K 的借用规则。部分名称使用 K 的类型名以区分同名类型。", "",
        "更新命令为 `python3 tests/methods.py RATATUI --write`。行为验证见 [PARITY.md](PARITY.md)。",""]
    doc.extend(["## Trait 方法", "",
                "后端列以 TestBackend 展示，自定义后端通过 terminal_for 初始化。draw_to 交付 BackendFrame，draw_cells_to 通过 CellStream 逐格提交。Styled 以 Span 的字段操作为例。ToLine、ToSpan、ToText 在回调内提供无样式视图，可传入自定义格式化函数。含可选边框组件的控件通过 inner_if_some 计算内容区域。上游私有模块 reflow 中的逐行接口对应 K 领域层的 LineComposer，next_line 在回调中提供一行。", "",
                "| 上游源码 | 定位方式 | K 入口 |", "| --- | --- | --- |",*traits,""])
    for crate,rows in groups.items():
        doc.extend(["## "+crate,"","| 上游源码 | 定位方式 | K 入口 |","| --- | --- | --- |",*rows,""])
    return "\n".join(doc),count,missing


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("repo",type=Path)
    parser.add_argument("--write",action="store_true")
    args = parser.parse_args()
    if subprocess.check_output(["git","-C",args.repo,"rev-parse","HEAD"],text=True).strip()!=REV:
        parser.error(f"expected {REV}")
    doc,count,missing = generate(args.repo)
    path = ROOT/"METHODS.md"
    if args.write:
        path.write_text(doc)
    if not count or path.read_text()!=doc:
        raise SystemExit("Method registry differs from METHODS.md")
    print(f"{count} public function declarations, {len(missing)} pending review")
    if args.write:
        print(" ".join(missing))
