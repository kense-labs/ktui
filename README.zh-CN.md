# ktui

[![CI](https://github.com/kense-labs/ktui/actions/workflows/ci.yml/badge.svg)](https://github.com/kense-labs/ktui/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/kense-labs/ktui)](https://github.com/kense-labs/ktui/releases)
[![Coverage](https://img.shields.io/badge/coverage-100.00%25-brightgreen)](tests/coverage.py)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

[English](README.md) · 简体中文

`ktui` 是用 [K](https://github.com/kense-labs/klang) 编写的终端 UI 库，编程模型对标 [ratatui](https://github.com/ratatui/ratatui)：应用把组件绘制到双缓冲 `Buffer`，`Terminal` 计算差异，ANSI 后端只向终端发送变化的单元格。

应用运行时不依赖 Rust 或 crossterm（已验证编译器基线：macOS/Linux `k v0.5.0`，Windows `k v0.4.1`）。与 Rust 程序交换颜色、修饰符和样式可使用[可选后端适配库](interop/README.md)。绘制、文本、布局、组件以及 POSIX（[posix_input.k](src/infrastructure/posix_input.k)）/ Windows（[windows_input.k](src/infrastructure/windows_input.k)）双端输入解码全部以纯 K 实现，`src/infrastructure/native.c` 仅保留极薄操作系统系统调用封装。迁移前可查阅[行为对照](PARITY.md)、[类型与宏索引](API.md)、[方法索引](METHODS.md)、[示例清单](EXAMPLES.md)、[变更日志](CHANGELOG.md)和[安全策略](SECURITY.md)。

可通过 [GitHub Releases](https://github.com/kense-labs/ktui/releases) 下载 macOS ARM64、Linux x64 与 Windows x64 预构建发行包（含纯 K 源码包、交互式示例二进制与 `SHA256SUMS`），或直接克隆仓库使用。

[K 构建配置](ktui.build) 排除了 `compat`。使用 K 开发应用时无需安装 Rust。行为对照测试用 Rust 编译上游参考程序，单独的兼容性测试才会编译本地 Cargo 包。

已有 Rust 项目可通过[本地 Cargo 兼容包](compat/README.md) 调用 ktui 的布局求解器、Unicode 文本测量和缓冲区差异计算，保留 `ratatui::layout`、`style`、`text`、`buffer`、`widgets`、`backend` 和 `terminal` 的导入。已支持自定义组件、文本、段落、边框、列表、表格、标签页、滚动条、进度条、迷你图、柱状图、品牌标识、画布、折线图、`TestBackend` 与 `Terminal`/`Frame`/`Viewport`（33,310 行对照全部首轮一致）。原生 OS 终端后端（如 Crossterm/Termion/Termwiz）仍需单独接入或移植。

## 架构

[DDD 分层与依赖边界](ARCHITECTURE.md) 说明领域规则、应用流程、组件表现和基础设施的职责。应用继续通过 `import ktui` 使用同一套接口。运行 `python3 tests/architecture.py` 可独立构建四层，并检查跨层依赖。

## 功能

| 模块 | 内容 |
| --- | --- |
| `geometry` | `Position`、`Size`、`Rect`、`Margin`、`Padding`，裁剪/交集/并集/对齐、`clamp_position`、`rect_rows`、`rect_columns` |
| `style` | 16 色、亮色、256 色、RGB、下划线颜色、13 种修饰符、Material 与 Tailwind 调色板、HSL/HSLuv/Okhsv、样式合成 |
| `unicode` / `text` | UTF-8 解码、终端列宽、组合字符、ZWJ emoji/旗帜/Hangul 聚合、`Span` / `Line` / `Text` |
| `buffer` | 定宽单元格、宽字符占位、局部样式、缓冲区合并（`merge_buffer`）、结构差异、测试文本快照 |
| `layout` / `symbols` | `Length`、`Percentage`、`Ratio`、`Min`、`Max`、`Fill`，七种 `Flex`、`split_with_spacers`、默认 500 项的 LRU 缓存、负间距重叠（`with_overlap`）、`centered` 居中辅助、Normal/Rounded/Double/Thick、边框合并和滚动条符号集 |
| `terminal` / `backend` | 双缓冲、增量刷新、自动缩放、光标查询、Fullscreen/Inline/Fixed viewport、鼠标/焦点/粘贴控制 |
| `event` | kitty/xterm 键盘协议、修饰键、Press/Repeat/Release、SGR/X10 鼠标、Resize、Focus、Bracketed Paste |
| 组件组合 | `WidgetRef`、`widget_stack`、`widget_layers`、`widget_slot`、`render_stateful_stack`，支持借用和离屏绘制 |
| 基础组件 | `Block`（支持独立 `title_style` 与多组上下标题）、`Clear`、`Fill`、`Paragraph`（滚动、对齐、自动/单词换行、`line_count`、`line_width`）、`Shadow`、`RatatuiLogo`、`RatatuiMascot` |
| 集合组件 | 有状态 `List`、`Table`，选择项可见性滚动、滚动留白、`select_none`/`scroll_*_by`、表头/表尾、`Row.top_margin`、`HighlightSpacing`、2D 行/列/单元格选中与横向列滚动（`column_offset`）、列约束、Clamp/Wrap/跟随末项导航 |
| 指示组件 | `Tabs`（支持左右内边距、分隔符与样式构造器）、多行 `Gauge`（`gauge_percent` 与默认百分比）、`LineGauge`、多行/反向 `Sparkline`、`Scrollbar`（符号集与独立箭头样式）、`ScrollbarState` |
| 图形组件 | 垂直/水平及分组（`BarGroup`）`BarChart`、`Chart` 支持 Scatter、Line、Area、Bar、八向图例和九种标记。`Canvas` 支持点、线、折线、矩形、圆、多边形、地图、网格、图层、标签和自定义形状 |
| 日历组件 | `Monthly`、`CalendarEventStore`、公历日期运算、ISO 周数、相邻月份、周起点、月/星期表头、本地日期和样式回调 |

## 快速开始

安装 K 工具链和 C 编译器，并将 `k` 加入 `PATH`。将以下内容保存为与 `ktui` 目录同级的 `main.k`，在该目录的上一级执行 `k run main.k`。按 q 退出。

```k
import ktui from "./ktui";

fn main() {
    var terminal = ktui::Terminal { .. };
    if !ktui::init(terminal) { return; }
    defer ktui::restore(terminal);

    var running = true;
    while running {
        let drawn = terminal.draw() { frame =>
            frame.render_widget("hello world");
        };
        if !drawn { break; }

        let event, ok = ktui::poll_event(100);
        if !ok { continue; }
        match event {
            Key key_event => {
                if ktui::is_char(key_event.key.code, 'q') { running = false; }
            },
            _ => {},
        }
    }
}
```

在本目录运行：

```sh
k run examples/hello.k
k run examples/dashboard.k
k build examples/inline.k -o /tmp/ktui-inline
/tmp/ktui-inline
k run examples/calendar.k
k run examples/custom_widget.k
k run examples/widget_ref_container.k
k run examples/explorer.k -- constraint-explorer
k run examples/gallery.k -- colors-rgb
k run examples/constraints.k
k run examples/plot.k -- mouse-drawing
k run examples/errors.k -- tracing
k run examples/errors.k -- panic
```

`color_from_okhsv(hue, saturation, value)` 接收以度为单位的色相，饱和度和明度取 0 到 1。固定色相和饱和度时，可复用 `okhsv_gradient(hue, saturation)` 并调用 `at_value(value)`。实现参考 [palette 的 MIT 许可](PALETTE-LICENSE.txt)，[sRGB 分界值生成器](tools/srgb_thresholds.rs) 仅用于维护数据表。

鼠标绘图支持拖动和线段插值。画圆时取半径的绝对值，只扫描可见行。非有限坐标和超过整数计算范围的圆会跳过。

`tracing` 默认只显示最近十条事件。加上 `--log` 会在当前目录追加写入 `tracing.log`，其中包含按键字符，请勿键入敏感内容。粘贴事件只记录字节数。`panic` 示例中，按 p 调用 `ktui::panic`，终端恢复后由 K 运行时报告致命错误。按 h 禁用此路径后，p 通过可捕获的 K 异常退出，仍会恢复终端。e 返回普通错误。这三种退出状态均为 1，q 正常退出。

构建独立程序：

```sh
k build examples/dashboard.k -o dashboard
./dashboard
```

手动调用 `init` 时用 `defer ktui::restore(terminal)` 在正常返回和 K 异常展开时恢复 termios、光标和普通屏幕。`init`/`restore` 支持嵌套原生模式计数，但应用仍应在每个退出路径调用 `restore`。

在 `ktui::run` 或 `ktui::run_with_options` 的回调及其调用的函数中，可用 `ktui::panic(message)` 终止应用。它保留错误消息，先展开回调并执行其中的 `defer`，再尝试恢复当前终端，最后调用 K 的 `abort`。在绘制回调内触发时，本帧不会提交。手动管理的会话应在直接调用 `abort` 前显式恢复。`ktui::panic` 需要外层有受管会话。它无法拦截其他地方直接触发的 `abort`、断言失败或进程被强制终止。

## Viewport

默认 `init` 使用 Fullscreen。Inline 会查询当前光标位置、预留指定行数且不进入 alternate screen；Fixed 使用调用方给出的非零原点：

```k
var terminal = ktui::Terminal { .. };
if !ktui::init_with_options(terminal, ktui::inline_options(5)) { return; }
defer ktui::restore(terminal);
```

测试环境不查询真实光标，Inline 测试视口从 `(0,0)` 开始。`terminal_with_options` 可分别构造三种视口，`resize_viewport` 支持显式修改区域。

Inline 应用可在视口上方插入日志而不清空或重绘 UI。`insert_before` 接收行数和绘制缓冲的闭包，`insert_before_lines` 是直接插入 `Line[]` 的快捷方式：

```k
assert(terminal.insert_before_lines([
    ktui::raw_line("job completed"),
]));
```

该操作使用 DECSTBM 局部滚动区。非 Inline 视口或插入行数为零时是无操作（`Inline(0)` 仅输出插入日志而不绘制底部 UI）。鼠标、焦点、粘贴捕获和光标可通过 `set_mouse_capture`、`set_paste_capture`、`set_focus_capture`、`show_terminal_cursor`、`set_terminal_cursor_position` 在运行时修改。

## 鼠标与焦点事件

调用 `init` 后，终端默认报告点击、拖动、滚动和焦点变化。需要接收未按键的鼠标移动时，调用 `terminal.set_mouse_motion(true)`。关闭移动跟踪后仍可接收拖动。调用 `set_mouse_capture(false)` 会一并关闭移动跟踪。

在 POSIX 和 Windows 上，`poll_event_checked` 会跳过当前会话已关闭的鼠标和焦点报告，包括排队中的报告，并在原超时时间内继续查找下一个事件。捕获设置在会话未启动或已经恢复时返回 `false`。标准输入应由一个读取者使用，嵌套会话按启动顺序的逆序恢复。内存终端不会改变原生输入设置。

若外层已在使用备用屏幕，内层全屏会话会复用它。关闭内层会话后，请重新绘制外层帧。即使内容相同，首次原生绘制也会重绘整个视口，后续帧恢复差量更新。

## 扩展键盘输入

在支持 kitty 键盘协议的 POSIX 终端初始化后，调用 `terminal.set_extended_keyboard(true)` 请求消除转义歧义、报告事件类型并将所有按键编码为转义序列。返回成功只表示请求已写出，无法确认设备支持。重复开启不会重复入栈。可调用 `set_extended_keyboard(false)` 关闭，或让 `restore` 在退出时恢复。Windows 使用原生控制台记录，开启此 VT 模式时返回 `false`。

- 对于只应执行一次的操作，先检查 `key.kind` 是按下、重复还是释放。用 `key.modifiers` 处理快捷键，用 `key.state` 读取独立的 `ktui::KEYPAD`、`ktui::CAPS_LOCK`、`ktui::NUM_LOCK` 标志。终端能识别小键盘来源时，可用 `(key.state & ktui::KEYPAD) != 0` 区分两种数字键。
- kitty 输入支持到 F35。`KeyCode.Media` 和 `KeyCode.Modifier` 的 `code` 字段分别表示媒体键和独立修饰键。参见[按键类型](src/domain/event.k)和[事件追踪示例](examples/errors.k)。
- 升级时，在显式构造的 `KeyEvent` 中添加 `state: 0` 或 `..`，并为穷举匹配补充两个新分支。

### 布局临界值取整

六种非 Legacy 模式的固定比例布局和加权的 `Flex.SpaceBetween` 布局默认使用 `LayoutTies.Ratatui`，在单元格临界点考虑双精度运算。矩阵计算支持 2 至 12 个窗格。固定目标能放入视口时，分布式间隔布局中，末尾的零宽目标保留按分数取整的位置，其他零宽目标跟随起点。长度为整格的目标只有在两端能同步移动时才会平移一格。调用 `layout.with_ties(ktui::LayoutTies.Rational)` 可保留分数边界。例如把 97 列按 10/200、57/200 和 133/200 划分，第三个窗格的起点默认偏移 32 列，按分数取整时偏移 33 列。缓存区分两种策略，其他求解路径保持原样。

## 绘制模型

K 没有 trait；`render_widget` 和 `render_stateful_widget` 用静态重载达到相同调度效果：

```k
let panel = ktui::bordered()
    .with_border_type(ktui::BorderType.Rounded)
    .with_title(ktui::raw_line("Status"));
let p = ktui::paragraph("ready")
    .with_paragraph_block(panel)
    .with_wrap(true);
frame.render_widget(p, frame.area());
```

`Terminal` 是 K `root struct`，必须在局部或全局直接构造，再通过引用使用。除 `draw` 闭包外，也可手动获取帧并提交：

```k
var frame = terminal.get_frame();
frame.render_widget("manual", frame.area());
assert(terminal.flush());
terminal.swap_buffers();
```

`flush` 只写出差异，`swap_buffers` 才将当前帧设为下一次比较的基线；手动调用时光标字段需按帧状态同步。每次 `draw`：

1. 非测试终端检查尺寸；
2. 重置当前缓冲并执行绘制闭包；
3. 与上一帧比较，串行化 ANSI 移动、SGR 和符号；
4. 设置光标并原子写出本帧字节；
5. 保存当前缓冲作为下一帧基线。

测试终端不写 stdout，可读取 `terminal.output`，或通过 `terminal.current.render_to_string()` 检查快照：

```k
var terminal = ktui::Terminal { .. };
ktui::terminal(terminal, 20, 4);
defer ktui::restore(terminal);
assert(terminal.draw() { frame => frame.render_widget("test"); });
assert(terminal.current.render_to_string() == "test                \n                    \n                    \n                    ");
```

使用 `TestBackend` 可以检查提交后的单元格、滚动记录和光标。提交失败时不会推进帧计数。

```k
var b = ktui::TestBackend { .. };
b.test_backend(4, 1);
var t = ktui::Terminal { .. };
ktui::terminal(t, 4, 1);
defer t.restore();
var frame = t.get_frame();
frame.render_widget("test");
frame.set_cursor_position(ktui::Position { x: 3, y: 0 });
assert(t.apply_buffer_to(b));
b.assert_buffer_lines([ktui::raw_line("test")]);
b.assert_cursor_position(ktui::Position { x: 3, y: 0 });
assert(b.show_cursor_count == 1);
```

### 内联视口和滚动历史

原生终端用 `t.init_with_options(ktui::inline_options(2))` 查询光标。调用方已有位置时，可以调用 `t.init_with_cursor_position(ktui::inline_options(2), position)`，省去查询。两条路径都从光标所在行的第 0 列开始，可能覆盖该行已有的文字。屏幕下方空间不足时会先滚动。

POSIX 行内初始化最多等候 500 毫秒获取光标位置。[启动时粘贴大量文本](PARITY.md#posix-光标查询)时，粘贴内容与前后按键按原顺序交付。括号粘贴里的光标回复样式文本会保留。输入队列从 1 KiB 开始按需增长，读空或退出最外层原始模式时释放额外空间。查询超时或内存分配失败仍可能导致初始化失败。

内存后端对应的初始化方法为 `terminal_for` 和 `terminal_for_with_cursor`。下面的例子把三行日志插到界面上方。屏幕只剩两行可用，最早的一行进入历史记录。

```k
var b = ktui::TestBackend { .. };
b.test_backend(4,3);
var t = ktui::Terminal { .. };
t.terminal_for(b,ktui::inline_options(1));
defer t.restore();
assert(t.draw_to(b) { frame => frame.render_widget("UI"); });
assert(t.insert_before_to(b,3) { rows =>
    rows.set_string(0,0,"one",ktui::style());
    rows.set_string(0,1,"two",ktui::style());
    rows.set_string(0,2,"last",ktui::style());
});
assert(b.scrollback.render_to_string() == "one ");
assert(b.screen.render_to_string() == "two \nlast\nUI  ");
```

用 `t.set_viewport_height_to(b, height)` 更改内联高度，`t.clear_to(b)` 保留光标并清空视口，`t.autoresize_to(b)` 立即同步后端尺寸。`draw_to` 和 `try_draw_to` 对全屏及内联视口自动同步。内存后端的历史记录最多保留最近 65,535 行。

## 文本与生命周期

`Paragraph.with_scroll(x, y)` 的水平偏移只作用于未换行且左对齐的行。偏移落在双列字素中间时会保留整个字素。单列视口会跳过放不下的宽字符，后续字符仍可显示。居中段落分别取视口宽度和可见内容宽度的一半再相减，两者先取整。这与 `Line` 直接平分剩余空间的方式在部分宽度下相差一列。

`Block` 的标题沿用所在位置的边框颜色。用 `with_title_style` 指定标题样式，或给标题中的各个 `Span` 设置颜色。

`Span`、`Line`、`Text` 借用 UTF-8 字节切片。字符串字面量可直接使用；动态文本由应用状态持有，在绘制调用期间传入即可。切片数组也遵循 K 的生命周期规则：如果数组会被保存到后续语句，先单独绑定数组，再构造借用它的组件。

```k
let cells = [ktui::raw_text("name"), ktui::raw_text("value")];
let row = ktui::text_row(cells);
```

需要合并列时用 `cell_row`。跨度为零会跳过该单元格，跨度超过剩余列数时只占用剩余列。

```k
let heading = [ktui::table_cell(ktui::raw_text("总计")).with_column_span(2)];
let rows = [ktui::cell_row(heading)];
let widths = [ktui::length(8), ktui::length(8)];
frame.render_widget(ktui::table(rows, widths).with_flex(ktui::Flex.Center));
```

`sparkline(data).with_marker(ktui::Marker.Braille)` 每格合并两个样本。反向绘制时同时反转格子顺序和格内样本顺序。横向柱状图用 `horizontal_bar_chart(bars)` 让数值从柱子左端开始。已有的 `bar_chart(bars).with_barchart_direction(ktui::Direction.Horizontal)` 保留末端数值和分数格效果。

分段器使用 [Unicode 17.0 UAX #29](https://www.unicode.org/reports/tr29/tr29-47.html) 的扩展字素边界规则。列宽使用 unicode-width 0.2.3 的单码点宽度和序列规则，终端字体及特殊序列的宽度仍可能有差异。运行 `python3 tools/unicode_tables.py` 可再生数据和官方测试用例。

`Cell.symbol` 内联存放不超过 32 字节的 UTF-8 前缀，剩余字节由所属 Buffer 保存。用 `buf.symbol_at(x, y)` 读取完整内容。区域大小以 `buf.area` 为准，`content` 还包含复用空间和扩展存储。用 `dst.copy_glyph(src, origin, target)` 在两个缓冲区之间复制完整字素及样式，两个位置均为 `Position`。读到占位格、位置越界或目标行空间不足时返回 false 并保持目标不变。`transfer_cell` 只复制同坐标原始单元格，区域合并与整帧复制分别用 `merge_buffer` 和 `copy_buffer`。手写 `CellUpdate` 时用 `..` 初始化新增的 `tail` 字段。更新序列借用当前帧，请在下一次绘制前消费。

## 缓冲区与绘制接口

- 用 `buffer_with_lines` 从行构造缓冲区，`filled_buffer` 用内联单元格初始化。通过 `pos_of` 和 `index_of` 转换位置和下标，`try_cell` 返回单元格和成功标志。
- `each_position` 按行遍历区域，`each_styled_grapheme` 遍历 Span 或 Line，`each_diff` 逐个传递相邻帧的更新。回调期间请保持源缓冲区不变。宽表情包含 VS16 时，可能先收到尾部清理，再收到主字符。请保留更新顺序。
- `try_append_codepoint` 在追加变体选择符等使单个字素变宽时重新分配占位格。空间不足、码点无效或目标是占位格时返回 false。
- `with_shadow` 设置有偏移的样式、符号或变暗效果。使用 `render_shadow_with` 传入自定义回调。`CanvasArea` 接收顶点切片和填充选项，`CanvasFilledLine` 接收基线。

- 单线程 LRU 布局缓存默认保留 500 项，与上游 ratatui 默认配置一致。用 `init_layout_cache(n)` 清空并调整容量，`init_layout_cache(0)` 关闭。键包含区域、方向、边距、间距、Flex、临界值取整策略和约束值。命中时仍返回独立的矩形数组。
- `try_draw` 的绘制闭包返回布尔值，失败时不提交。`apply_buffer` 提交手动绘制的帧并隐藏光标，`apply_buffer_with_cursor` 接受光标位置。`completed_frame()` 借用最近成功提交的缓冲区，新帧从 0 开始计数。应在下一次修改终端前消费借用值。缩放后取消绘制或提交失败，可以重新调用它读取上次成功提交的内容。内联模式下 `area` 表示提交时的屏幕范围，`buffer.area` 表示视口。
- `flush_with` 把更新序列和 ANSI 字节交给自定义同步写入闭包。`apply_buffer_with` 在写出成功后更新基线。`apply_buffer_to` 可写入内存 `TestBackend`，支持滚动区、历史记录和光标测试。
- `set_viewport_height` 改变 Inline 高度。`window_size` 返回字符和像素尺寸。`poll_event_checked` 区分事件、超时和输入错误。
- POSIX 轮询保留未收完的 UTF-8、带参数的 CSI、X10 鼠标和括号粘贴。零超时只处理当前可读的数据。单独的 Esc、Alt+[、Alt+O 需要最多 30 ms 区分后续字节，短轮询可在下一次调用时取得结果。粘贴只在完整结束标记后交付，等待期间可以接收缩放事件。未结束的粘贴按内容增长占用内存，在输入出错或退出最外层原始模式时释放。
- `run` 和 `run_with_options` 管理终端初始化和恢复。参考 [自定义组件](examples/custom_widget.k) 和 [异构容器](examples/widget_ref_container.k) 的借用、状态和回调写法。

## 列表、表格与指示组件

列表和表格默认不画选中符号。旧界面要保留箭头，可在列表上调用 `.with_highlight("> ", ktui::style())`，在表格上调用 `.with_table_highlight("> ", ktui::style())`。两个方法还分别接受带样式的 `Line` 和多行 `Text`。表格的表头、表尾和未选中的行会保留符号区域的原有内容，叠绘时可先用 `Clear` 清空区域。

- 列表默认只画完整条目。单个条目比视口高时，默认可能整屏留空。调用 `.with_partial_items()` 可显示最后一个条目的可见部分，反向排列时保留底部几行。
- 表格允许最后一行被裁切。传入空的 `Constraint` 数组可根据表头、正文和表尾的最大单元格数自动分配列。手动设置 `TableState.column_offset` 可指定首个显示列，左侧的选中列不再改变手动偏移。
- 设置 `table.auto_scroll_columns = true` 可自动跟随选中列。此时跨列单元格按占用的列数计数，显式指定列宽时，导航范围受列宽数组长度限制。显式零宽列可能保持隐藏。在窄终端运行 `k run examples/lists.k -- table --offline --scroll-columns`，按 `h` 和 `l` 左右移动。
- `ListState` 从最近一次绘制获取条目数。首次绘制前可用 `with_item_count` 指定数量。选择末项时若数量未知，选择值暂为最大有符号整数，绘制后再读取实际索引。表格的默认导航在绘制时校正越界选择，如需立即限制范围，可向导航方法传入行数或列数。
- 标签栏可用两个 `Line` 设置左右留白，用 `Span` 设置分隔符。宽字放不下时，后续片段仍可使用剩余空间。
- 横向柱状图默认从柱首显示值。调用 `.with_value_at_start(false)` 可恢复柱尾数值和分数刻度。柱状图和迷你图使用 `.with_max(0)` 显式设置零上限，省略时自动计算。用 `bar(value)` 创建无标签柱，`bar(value, "")` 会保留标签行，`.with_text_value("")` 隐藏数值。

### 保存和编辑文本

需要在源字符串离开作用域后保留内容时，可将 [OwnedText](src/domain/owned_text.k) 声明为局部或全局的 K 根结构体。在 `Text`、`Line` 或 `Span` 上调用 `into_owned(doc)` 会替换整个文档。`push_span` 追加到末行，文档为空时会创建第一行。将下例保存在 `examples/` 下即可运行。

```k
import ktui from "..";

fn main() {
    var doc = ktui::OwnedText { .. };
    ktui::raw_text("Build ").into_owned(doc);
    doc.push_span(ktui::styled_span("ready", ktui::style().bold()));
    doc.push_line("Run tests");
    assert(doc.replace_span(1, 0, ktui::span("Tests passed")));

    var buf = ktui::buffer(ktui::rect(0, 0, 12, 2));
    buf.render_widget(doc, buf.area);
    print(buf.render_to_string());
}
```

可以直接绘制文档，或在 `doc.with_text() { text => ... };` 回调中将借用视图传给段落、表格。视图仅在回调内有效。用 `lines_mut()` 和 `line_spans_mut(row)` 修改样式及对齐方式，保留存储偏移量。`replace_span` 的行和片段下标从零开始，位置无效时返回 false。空文档有零行，`raw_text("")` 有一个空行。

长文档可通过 `doc.with_text_window(first, count) { text => ... };` 借用指定范围的逻辑行，首行下标为零。负参数按零处理，起点超出文档时返回空视图。直接绘制和 `ktui::widget_ref(doc)` 都只构造可见行的描述。在 macOS 的[四行视口基准](PARITY.md#文本视口)中，绘制 65,536 行文档的前四行从 237.369 微秒降至 0.419 微秒。

运行 `k run examples/log_viewer.k` 试用[日志查看器](examples/log_viewer.k)。用 `j` 和 `k` 滚动，`G` 跟随末尾，`a` 追加，`g` 回到顶部，`q` 退出。

### 将值转为纯文本

`to_span`、`to_line` 和 `to_text` 在回调内提供格式化后的借用视图。需要保留结果时，在回调中调用 `into_owned`。普通值默认使用 K 的格式化规则。业务类型或特殊数字格式可以传入自定义写入函数。

```k
import ktui from "..";

struct Progress { done: i64, total: i64 }

fn progress_label(out: u8[>..]&, value: Progress) {
    format(out, value.done, "/", value.total, " files");
}

fn main() {
    var doc = ktui::OwnedText { .. };
    ktui::to_text(Progress { 3, 8 }, progress_label) { text =>
        text.into_owned(doc);
    };
    assert(doc.display() == "3/8 files");
    ktui::to_span(42) { part => assert(part.content == "42"); };
    ktui::to_line("a\nb") { line => assert(line.display() == "ab"); };
}
```

`display()` 返回独立的字节数组，`ktui::write_display(out, value)` 将内容追加到已有缓冲区。两者都会移除样式。片段和单行去掉 LF 和 CRLF，多行文本以 LF 连接逻辑行。掩码值只输出替代字符。

### 逐行读取排版结果

`word_wrapper(text, width, trim)` 按单词边界换行。每次成功调用 `next_line` 时，回调借用一个 `WrappedLine`，可读取字素列表 `graphemes`、终端列宽 `width` 和对齐方式 `alignment`。视图只在回调期间有效。空行也会触发回调，宽度为零或输入耗尽时返回 `false`。

```k
import ktui from "..";

fn main() {
    let text = ktui::raw_text("one two three");
    var rows = ktui::word_wrapper(text, 7, true);
    var buf = ktui::buffer(ktui::rect(0, 0, 7, 2));
    for y in 2 {
        let ok = rows.next_line() { row =>
            buf.render_widget(row, ktui::rect(0, y, 7, 1));
        };
        assert(ok);
    }
    assert(buf.render_to_string() == "one two\nthree  ");
}
```

要让每个逻辑行只输出一行，使用 `line_truncator(text, width)`。读取下一行前可调用 `rows.set_horizontal_offset(n)`，按列滚动左对齐的行。完全跳过的字素保留样式，符号为空。偏移落在宽字符内部时保留整个字符。两种模式都借用源文本，换行模式每次只规划一个逻辑行。

运行 `k run examples/line_composer.k` 试用[带行号的文本示例](examples/line_composer.k)。按 `w` 切换换行和截断，截断模式下按 `h` 或 `l` 横向滚动，按 `q` 退出。

### 可选边框与标题位置

用 `widget.inner_if_some(area)` 预留边框、内边距和标题所需的空间。组件没有配置 Block 时返回原区域。下例将默认位置改到底部后，Ready 随之移动，Build 仍在顶部。

```k
import ktui from "..";

fn main() {
    let titles = [
        ktui::block_title(ktui::raw_line("Build"), ktui::TitlePosition.Top),
        ktui::block_title(ktui::raw_line("Ready")),
    ];
    let panel = ktui::new_block().with_positioned_titles(titles)
        .with_title_position(ktui::TitlePosition.Bottom);
    let body = ktui::paragraph("done").with_paragraph_block(panel);
    let area = ktui::rect(0, 0, 10, 3);
    assert(body.inner_if_some(area) == ktui::rect(0, 1, 10, 1));
    var buf = ktui::buffer(area);
    buf.render_widget(body, area);
    assert(buf.render_to_string() == "Build     \ndone      \nReady     ");
}
```

`with_title` 和 `with_titles` 跟随默认位置，`with_top_title` 和 `with_bottom_title` 分别固定在顶部和底部。需要交错排列多个标题时，把有序切片传给 `with_positioned_titles`，并保留切片直到绘制结束。`with_title_alignment` 同时设置上下两行的对齐方式，随后可用 `with_bottom_title_alignment` 单独调整底部。

执行 `k run examples/block_titles.k` 运行[交互示例](examples/block_titles.k)。按 `m` 移动状态文字，`b` 切换边框，`q` 退出。

## 借用组件与组合

`Frame` 和独立的 `Buffer` 都可以调用 `render_widget(widget, area)` 和 `render_stateful_widget(widget, state, area)`。字符串组件在目标与缓冲区的交集内写一行，换行符不会移动到下一行。旧代码如果依赖字符串的多行显示，请改成 `frame.render_widget(ktui::paragraph("one\ntwo"))` 或 `frame.render_widget(ktui::raw_text("one\ntwo"))`。

`widget_ref` 借用字符串或内置组件。可以把不同类型的引用放进同一个数组。`widget_stack` 按布局分配区域，约束数应与子组件数相同。`widget_layers` 按数组顺序在同一区域叠绘，可传入第二个参数 `Margin`。`WidgetRef.Empty` 保留原画面，在布局中仍占用对应的区域。

以下两个完整示例使用与 examples 目录相同的相对导入路径，分别保存在仓库的子目录中即可运行。下面的例子把同一份列表画两次。两个槽位各自使用一份选择和滚动状态。组件、子数组和布局约束的存储都要覆盖整次渲染。

```k
import ktui from "..";

fn main() {
    var t = ktui::Terminal { .. };
    t.terminal(8,2);
    defer t.restore();
    let items = [ktui::list_item("a"),ktui::list_item("b"),ktui::list_item("c")];
    let list = ktui::List { items: items,highlight_symbol: ">",.. };
    var states = [ktui::ListState { selected: 0,.. },ktui::ListState { selected: 2,.. }];
    let children = [ktui::widget_slot(0),ktui::widget_slot(1)];
    let widths = [ktui::fill(),ktui::fill()];
    let tree = ktui::widget_stack(children,ktui::horizontal(widths));
    assert(t.draw() { frame =>
        frame.render_widget_tree(tree,frame.area()) { id,area,f =>
            f.render_stateful_widget_ref(list,states[id],area);
        };
    });
    assert(t.current.render_to_string() == ">a   b  \n b  >c  ");
}
```

`widget_slot(id)` 的编号由应用分配，渲染回调可调用自定义组件、画布或带状态的组件。直接用 `render_widget` 绘制整棵树时，未绑定的槽位留空。同类型组件各自配一份状态时，可用 `render_stateful_stack(widgets, states, layout, area)`。自定义绘制函数可作为最后一个参数传入，依次接收组件、区域、缓冲区和对应的可变状态。

参考 [混合组件示例](examples/widget_ref_container.k) 和 [组件回归](tests/widget_refs.k)。K 使用带类型的借用和静态回调，Rust 的 `Box<dyn WidgetRef>` 需要改写。

## 自定义后端

`Terminal` 计算相邻帧的差异，应用持有后端并提供两个函数。尺寸函数返回列数和行数。提交函数接收借用的 `BackendFrame`，返回本帧是否完整写入。下面的后端统计两帧需要发送的单元格总数。

```k
import ktui from "..";

struct Counter { updates: i64 = 0 }
fn measure(b: const Counter&) -> ktui::Size { ktui::Size { 12,1 } }
fn submit(b: Counter&, packet: ktui::BackendFrame) -> bool {
    b.updates += packet.updates.len;
    return true;
}

fn main() {
    var t = ktui::Terminal { .. };
    var b = Counter { .. };
    t.terminal_for(b,ktui::fullscreen_options(),measure);
    defer t.restore();
    for i in 2 {
        assert(t.draw_to(b,measure,submit) { frame => frame.render_widget("steady"); });
    }
    assert(b.updates == 12);
}
```

- ANSI 后端同步写出 `packet.ansi`。按格绘制的后端依次清理 `clear_previous` 与 `clear_current`，写入 `updates`，再应用光标位置与可见性。借用数据只在提交函数执行期间有效。
- `try_draw_to` 允许绘制闭包取消提交。提交函数返回 `false` 时帧计数保持不变，下次会重绘并重发光标状态。手动构造帧后可调用 `apply_buffer_to(b,submit)`。
- `terminal_for` 不会改变设备模式。接入真实终端时可使用 `init` 和 `restore` 管理设备，再用 `draw_to` 自定义输出。可运行的例子见 [镜像后端](tests/custom_backend.k) 和 [失败重试](tests/terminal.k)。

### 逐格提交

只需要单元格的后端可用 `draw_cells_to`，省去整帧更新数组和 ANSI 编码。下面的计数器和上例一样收到 12 次更新。第二帧没有差异，仍会调用 `present`。

```k
import ktui from "..";

struct Sink { writes: i64 = 0 }
fn size(b: const Sink&) -> ktui::Size { ktui::Size { 12,1 } }
fn present(b: Sink&, plan: ktui::FramePlan, stream: ktui::CellStream&) -> bool {
    return stream.try_each_update() { update =>
        b.writes++;
        true
    };
}

fn main() {
    var t = ktui::Terminal { .. };
    var sink = Sink { .. };
    t.terminal_for(sink,ktui::fullscreen_options(),size);
    defer t.restore();
    for i in 2 {
        assert(t.draw_cells_to(sink,size,present) { frame => frame.render_widget("steady"); });
    }
    assert(sink.writes == 12 && t.output_bytes().len == 0);
}
```

每帧选择 `try_each_update` 或 `try_each_run` 遍历一次，包括没有差异的帧。后者会合并同一行内样式相同、连续变化的可打印 ASCII 单元格。把上例的 `present` 换成下面的实现，就可以一次统计整段。第二个回调处理宽字符等逐格更新。

```k
fn present(b: Sink&, plan: ktui::FramePlan, stream: ktui::CellStream&) -> bool {
    fn run(start: ktui::Position, cells: const ktui::Cell[:]) -> bool {
        b.writes += cells.len;
        return true;
    }
    return stream.try_each_run(run) { update =>
        b.writes++;
        true
    };
}
```

借用的切片和单元格更新只在各自的回调期间有效。显示设备先按 `plan` 清理区域，再顺序写入，最后设置光标并刷新。任一回调返回 `false` 都会立即停止遍历。提交失败会保留上一帧，重试时完整重绘。允许取消绘制时用 `try_draw_cells_to`，手动准备帧后用 `apply_cells_to`。

原生 ANSI 使用按段写入。与 `30b2b6b` 的[配对基准](PARITY.md#连续-ascii-写入)相比，macOS、Linux ARM64 和 Windows x64 上的全屏重绘耗时降低约 36% 至 40%，静态和滚动帧耗时增加约 1% 至 5%。三个平台分别验证了 15,616 组输入，按段和逐格生成的 ANSI 字节完全一致。

原生 ANSI 和流式后端成功提交后，最多[按位置复制 128 个变化单元格](PARITY.md#增量复制已提交帧)。变化更多或涉及复杂字形时复制整帧。

## 仪表盘和布局示例

```sh
k run examples/plot.k -- demo --unicode false --tick-rate 100
k run examples/demo2.k
k run examples/explorer.k -- flex
```

`demo` 默认每 250 毫秒更新，可用 t 切换图形模式。`demo2` 使用 81×18 视口，按 d 启动销毁动画。`flex` 支持滚动和间距调整。在空间不足时，SpaceAround 可能有多个最优布局，同一输入在 Ratatui 各次运行中的分割位置也可能不同。

[Inline 示例](examples/inline.k) 在六行视口中显示十次模拟下载。四个 K 工作线程各有一个任务通道，共用一个有界的进度通道。主线程独占终端，在收到完成消息后插入日志并分配下一项任务。退出时先关闭通道，再等待线程结束，最后释放通道。K 的 TinyCC 即时执行模式不支持工作线程，需先用 `k build examples/inline.k -o /tmp/ktui-inline` 编译，再运行 `/tmp/ktui-inline`。Windows 可用 `k build examples/inline.k -o inline.exe` 和 `.\inline.exe`。按 q 或 Ctrl+C 取消，使用 `--quick` 可快速走完队列。`--basic` 和 `--insert` 保留简单面板和插入日志演示。

## 表格与三维曲面

- `k run examples/lists.k -- table` 显示 20 名联系人。方向键选择行列，Shift 加左右键切换配色。加 `--offline` 可固定数据。
- `k run examples/lists.k -- table-detail-tea` 加载茶单，按 j/k 选择，按 r 重新加载。加载期间重复按 r 不会重启计时。
- `k run examples/plot.k -- volatility-surface` 显示带透视的 25×20 模拟曲面。方向键或 hjkl 旋转，z/x 缩放，p 换色，空格暂停，Ctrl+R 重置模拟。目标更新间隔为 20 毫秒。

## GitHub 列表示例

运行 `k run examples/lists.k -- async-github` 会调用系统 `curl` 读取 Ratatui 仓库的公开 PR 列表。按 `j` 和 `k` 移动，按 `r` 重新加载，按 `q` 退出并取消未完成的请求。请求无需令牌，可能受 GitHub 匿名访问频率限制。使用 `k run examples/lists.k -- async-github --offline` 可直接查看内置样例。常规测试使用本地响应，无需访问 GitHub API。

## 测试

```sh
# 在 Python 虚拟环境中执行
python3 -m pip install -r tests/requirements.txt
./tests/run.sh
python3 tests/widget_lifetimes.py
python3 tests/native_pty.py
python3 tests/apps_pty.py
```

Windows 上将 K 工具链和标准库安装在项目目录之外，避免编译器扫描包内的外部声明。安装 Python 和 clang 后，可在仓库根目录运行以下命令。使用 Zig 编译 C 测试时，给第三条命令加上 `--cc zig`。

```powershell
python tests/regression.py
python tests/widget_lifetimes.py
python tests/windows.py --include "<klang.h 所在目录>"
```

[通用回归](tests/regression.py) 在 Windows 默认使用 `k build`，在 macOS 和 Linux 默认使用 `k run`。两种执行方式运行同一组分层测试、K 回归、编译检查和示例快照。可用 `--engine build` 或 `--engine run` 指定执行方式。带工作线程的 inline 快照在两种模式下都使用独立可执行文件。

[Windows 专测](tests/windows.py) 对每项测试创建独立控制台，避免干扰当前会话的输入队列和代码页。第四项在主屏幕检查 K 子进程依次收到三个 Repeat 和一个 Release、响应 60×16 到 37×9 的窗口变化并正常退出，通过独立管道核对已提交的帧。第五项通过 ConPTY 在全屏模式直接读取子进程的输出，依次检查 READY、INPUT-OK、RESIZED 和正常退出。主机未实现 ResizePseudoConsole 时第五项会报错。第六、七项通过 ConPTY 运行 inline 示例，分别等待下载完成和发送 q 取消，检查终端输出与子进程退出。第八项验证 panic 的退出状态、主屏幕内容、光标、输入输出模式和代码页。使用 `--prebuilt` 在 Windows 运行时，需在测试目录中同时提供 inline.exe 和 errors.exe。

测试覆盖几何、布局、样式、grapheme/宽字符、边框合并、精确组件输出、有状态选择、图表/画布、日期与日历、三种 viewport、Inline 局部滚动插入、手动渲染、ANSI 后端和第二帧零差异。PTY 测试实际启动 Inline 示例及事件探针，模拟光标响应、插入日志，并发送 kitty/xterm 键、鼠标、粘贴和 UTF-8 输入。原生层在 macOS/Linux POSIX 路径使用 `termios`/`poll`/`ioctl`，Windows 路径使用 Console API；Windows 仍应在目标平台 CI 再验证。

交互式按钮示例通过 `set_mouse_motion(true)` 接收未按键的鼠标移动。关闭该选项会恢复拖动跟踪。关闭鼠标捕获或退出终端会一并关闭移动跟踪。按左右键或 h/l 选择，空格切换，q 退出。原计数器通过 `k run examples/custom_widget.k -- --counter` 启动。

`k run examples/input.k -- --form` 提交后按上游格式输出嵌套 JSON，取消时输出 `Canceled`。之前读取单行姓名和年龄的脚本需要更新。

### 与上游对照

在已安装测试依赖的 Python 虚拟环境中执行以下命令。需要 Rust 工具链和固定版本的干净上游仓库。

```sh
git clone https://github.com/ratatui/ratatui.git ../ratatui-reference
git -C ../ratatui-reference checkout --detach f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a
./tests/verify.sh ../ratatui-reference --jobs 3
```

默认对照允许同一输入在上游重放得到完整匹配。`--strict` 遇到首轮差异即判失败，并包含密集布局和高权重 Fill 的现场压力测试。单独添加 `--live-dense` 可在默认对照后追加压力测试。

## 与 ratatui 的兼容进度

目标是在 K 中全面覆盖 ratatui 的应用能力。参见[上游基线、行为对照与验收清单](PARITY.md)。以下为当前已知差异。

- K API 使用构造器、UFCS 和静态重载。Rust 源码兼容范围见 [Cargo 兼容包](compat/README.md)。
- Fullscreen、Inline、Fixed 及 Inline `insert_before` 已可用；Rust 第三方 backend trait 的通用对象接口未复刻。
- 布局以解析分配为主，对识别出的冲突使用加权单纯形求解。矩阵空间上限为 8 MiB。对于部分 Min 和 Length 组合，完整矩阵超限或 SpaceAround 在 11 段以上使用正间距时，可用线性扫描分配并校验最优性。其他长布局先精简成对约束，按未取整的坐标检查省略项，有偏差时尝试完整求解。所需矩阵超限或求解未收敛时回退到解析分配。复杂约束与多解场景可能与上游单次输出不同。
- 事件是同步轮询，不含异步 event stream；POSIX（[posix_input.k](src/infrastructure/posix_input.k)，含 16 MiB 粘贴上限）与 Windows（[windows_input.k](src/infrastructure/windows_input.k)，含 UTF-16 代理对、重复键、鼠标滚轮与捕获过滤）输入解码均以纯 K 实现，`native.c` 仅保留极薄 OS 系统调用封装（POSIX `SIGWINCH` 自管道即时唤醒与 `SIGTERM`/`SIGHUP`/`SIGQUIT`/`atexit` 异步信号安全终端恢复；Windows 原始控制台读写）。Windows 粘贴由控制台键盘事件表达。应用需要支持长按时应处理 Press 和 Repeat。嵌套的原始模式共享剩余次数，最外层恢复时清除未交付的重复缓存。
- 包元数据、MIT 许可、治理文档与三平台 CI/CD 见 [k.kcl](k.kcl)、[k.lock](k.lock)、[LICENSE](LICENSE)、[CHANGELOG.md](CHANGELOG.md)、[SECURITY.md](SECURITY.md)、[.github/workflows/ci.yml](.github/workflows/ci.yml) 与 [.github/workflows/release.yml](.github/workflows/release.yml)。
- Calendar 使用 K 的 `Date`，年份范围为 -9999 到 9999。引用组件使用静态回调。Logo、Mascot 和地图的数据来源及许可见 [PARITY.md](PARITY.md)。

### 验证概况

| 检查 | 结果 |
| --- | --- |
| DDD 分层独立构建 | 4 层通过（macOS ARM64、Linux ARM64、Windows 11 x64） |
| Windows 11 x64（`10.0.22631.4890` 真机） | Clang 22 `native.c -Wall -Wextra -Werror` 零告警、4 层 DDD、20 组回归（含纯 K `windows_input.k` 与 `edge_paths.k`）、5 项编译检查、16 个快照、13 项生命周期检查、**8/8 真 Win32 Console & ConPTY 探针**（含 4 线程内联下载、Ctrl+C 取消、panic 恢复原控制台）、Cargo `compat`（36+4 / 31）与 `interop`（6/6） |
| POSIX 端到端 | macOS 74 场景通过（`native_pty` 19 项含 `SIGTERM` 恢复、`apps_pty` 54 项、`posix_input` Clang ASan+UBSan）；Linux ARM64 容器通过 GCC `-Wall -Wextra -Werror`、20 组 K 回归、16 项示例快照、GCC ASan+UBSan（`edge_paths`/`posix_input`/`windows_input`）、真 PTY 场景与 `interop` Cargo |
| 源码级行覆盖率（`tests/coverage.py`） | `src/**/*.k` 全部 49 文件总计 **100.00%**（27,636/27,636），剔除数据表纯逻辑 **100.00%**（8,895/8,895），DDD 四层均 **100.00%**（CI 门禁 100.0%） |
| 上游布局样例 | 760 项匹配 |
| 形式化验证 | 529 项模型检查通过，布局证书累计覆盖 281,628 个输入 |
| 全量行为对照（84 组） | 326,937/328,995 首轮一致，2,058 项上游重放匹配，0 未解决（macOS，K v0.4.1） |
| Rust 兼容包对照 | 33,310/33,310 首轮一致；Cargo 集成测试 36 项（全特性）、31 项（无默认特性）通过 |

两个窗格重叠时，分配器会在对齐后检查两端边界。如果窗格超出视口，求解器会一起调整窗格尺寸和间隔。双窗格重叠套件的 11,907 项用例与 Ratatui 首轮全部一致。

三个及以上窗格重叠时，`Flex.Legacy` 会考虑两端需要的重叠宽度，在剩余空间分配完毕后检查每个窗格。连续的最小宽度无法全部满足且代价相同时，优先满足排在前面的窗格。

大规模 `SpaceAround` 混合布局会分别计算 `Min` 窗格数量和固定 `Length` 邻居的影响。回归覆盖正间距、重叠、分数宽度取整和最多 65,535 个窗格。

段落和组件的定向严格对照覆盖 17 组，37,604 项首轮全部一致。其中 14,904 项检查段落对齐、换行、Unicode 和滚动。换行时会过滤制表符等控制字符，保留零宽字符对断词的影响。未换行的段落只绘制可见部分，无需为整行分配字素数组。详见[段落基准](PARITY.md#段落换行性能)。

横向分割的可用宽度或纵向分割的可用高度为零时，各分区和间隔的起点相同。求解器保留另一方向的尺寸，跳过约束分配。详见[性能测试](PARITY.md#分割方向长度为零)。

Ratatui 将 `Min` 的下界按 16 位有符号整数处理。在非 `Legacy` 模式下，32,768 到 65,535 的下界等效于 `Min(0)`，窗格仍参与剩余空间分配。`Legacy` 保留单独的无符号尺寸偏好。新增的 [68 个边界用例](tests/formal/signed_minima.py) 首轮均匹配，并通过独立最优性检查。macOS、Linux ARM64 和 Windows 11 x64 上的分区和间隔坐标逐字节一致。

此前定向对照覆盖几何、双分区布局、重叠、后端、视口、行插入和交互示例等 17 组，42,580 项均在首轮匹配。

此前定向对照覆盖 13 组共 40,880 项。40,771 项首轮一致，109 项在相同输入下重放匹配。其中 3 项是 flex_app 整帧。106 项布局差异中，106 个 K 输出和 104 个上游输出通过独立最优性检查。上游 [zero_runs 编号 1603 和 1911](tests/audits/f711172-zero-runs/mixed-fills) 未通过，双方最优性审计失败。

**84 组现场对照共 328,995 个输入。** 首轮一致 327,050 个，含全部 1,156 个增量提交检查点。另有 1,944 个重放匹配，包含 2 个 flex 应用整帧。加权布局编号 721 在 32 次重放后未匹配，这轮全量对照未通过。单独复测全部 1,008 个加权布局时，974 个首轮一致，34 个重放匹配。[标题对照](PARITY.md#标题位置与坐标上限)在坐标上限处使用平移后的上游画面。另按原坐标直接比较，4,280 帧一致，40 个输入触发上游越界。严格首轮一致性和双方十进制最优性检查仍未通过。

启用 `LayoutTies.Rational` 后，[121,435 个布局](PARITY.md#分数临界值验证)全部通过分数模型检查。macOS、Linux ARM64 和 Windows x64 上的窗格和间隔输出一致。把上游对 1/3 的十进制近似值当作精确系数时，仍有 18 帧未通过。

[布局求解器](PARITY.md#临界布局矩阵压缩)处理取整临界点时，矩阵容量上限从 199,809 个双精度数降至 49,815 个。macOS、Linux ARM64 和 Windows x64 上的 4,235 个输入均与旧版换基次数一致，67,760 个坐标逐位相同。在 macOS 上，跳过缓存时，三窗格临界布局的耗时中位数下降 42% 至 49%，十二窗格下降 54% 至 55%。

[37,014 个分布式间隔布局](PARITY.md#分布式间隔与比例布局)中，35,517 个与 Ratatui 首轮一致，1,497 个在重放时匹配。本次修复恢复了 83 个零宽窗格的精确取整位置，另有 9 个 `Max(2)` 窗格不再扩至 3 格。[上次未匹配的输入](tests/audits/f711172-distributed-variants.json)现在与当时记录的第一次重放和精确分数解一致。

三个平台的 [5,016 个整格目标](tests/formal/distributed_spans.k)均保持指定长度。一个目标的位置在上游重放 32 次后仍未匹配，另行独立采样 256 次，其中 19 次复现了该位置。

右对齐和居中布局可独立计算起始留白与首个窗格终点的取整方向。[22,700 个固定比例布局](PARITY.md#右对齐和居中比例布局)全部与 Ratatui 首轮一致。默认策略改变了其中 338 帧，Z3 双精度模型复现了这些结果。分数模式的 22,700 帧均通过精确十进制验证。

固定目标采用正间距或重叠时，`Flex.Start` 可分别计算间隔两端的取整方向。默认策略在 2 至 12 个窗格的取整临界点考虑 Ratatui 的双精度运算。`LayoutTies.Rational` 保留分数结果。[Start 扩展对照](tests/fixed_ratio_edges.py)覆盖六种非负间距，共 142,086 个布局，默认策略全部首轮匹配上游，分数策略全部匹配整数模型。两种策略在 2,653 个输入上选取了不同的累计端点。

[重叠对照](PARITY.md#左对齐比例与重叠)覆盖 59,579 个布局。用同一份上游输出比较，首轮差异从 796 个降至 17 个，17 个均在重放中匹配。精确十进制模型验证了全部 59,579 个分数模式输出和 58,802 个默认模式输出。默认模式其余 777 帧也在单独复测时由 Ratatui 复现。

另一次[固定比例对照](tests/audits/f711172-fixed-ratios/anchored)有 716/756 帧首轮一致，40 帧重放匹配。纯分数模型接受其中 752 个实际输出，另外 4 个与 IEEE 754 模型和上游一致。详见[验证细节](PARITY.md#固定比例与间隔取整)。

领域求解器用整数分数分配权重。恰好落在取整临界点时，[SpaceBetween](src/domain/layout_between.k) 可分别计算间隔两端的取整方向。该路径限于 2 至 12 个窗格，至少两个正权重 Fill，其余为固定目标。[独立投影](tests/formal/between_projection.py)复现了全部 159 个适用整帧。权重和大分母两组共 1,386 帧在 macOS、Linux ARM64 和 Windows x64 上逐字节一致。

全量对照后又优化了大分母除法。优化前后，21 组几何与布局测试共 103,138 个输入的输出逐字节一致。在 macOS 上，[65,535 个窗格的基准](tests/wide_ratio_benchmark.k)中单次分割耗时从 16.07 毫秒降至 0.40 毫秒。三个平台都用任意精度分数核对了全部 65,535 条右边界和另 4,096 个纵向布局。

41 列按 `Fill(139)` 和 `Fill(61)` 分配时，第一条边界在 28.495，先取到百分位再取整得到 29。求解器改用整数计算累计份额。在 macOS 上，20,000 个等权窗格的单次无缓存分割耗时中位数从 279 微秒降至 93 微秒。新增 1,008 个布局在 macOS、Linux ARM64 和 Windows x64 上输出逐字节一致。

投影前的分数布局全部通过 [1,008 项权重检查](tests/formal/weighted_boundaries.py)和 [378 项大分母检查](tests/formal/wide_ratios.py)。实际输出分别有 986 项和 360 项通过原始十进制模型，只有这些计入累计证书数。40 个反例中，18 个涉及三分之一的十进制表示，22 个涉及中间取整。

**此前三个套件中的 48 个十进制反例均在 Ratatui 中复现。** [单独复测](tests/audits/f711172-decimal-witnesses.json)有 39 个首轮一致，9 个重放匹配。macOS、Linux ARM64 和 Windows x64 上，[Z3 双精度模型](tests/formal/ieee64.py)与原生 K 在 159 个加权布局中的 1,254 个坐标数值全部一致。240 个坐标仅零值的符号不同，不影响单元格。严格十进制检查仍未通过。详见[验证说明](PARITY.md#十进制反例与浮点验证)。

此前的[独立投影检查](tests/formal/weighted_projection.py)在求解时不使用 ktui 输出，先求最优坐标，再转为双精度浮点数并取整。macOS 和 Windows x64 的 1,008 帧全部匹配。保留原始十进制系数，仅转换坐标后，18 个反例也全部匹配。该检查未模拟上游求解过程中的中间舍入。[实际坐标记录](tests/audits/f711172-weighted-boundaries/coordinates.txt)当时有 3 个整帧差异。详见[基准与反例](PARITY.md#权重分配与边界取整)。

当 `Fill` 的权重足够大时，满足比例约束的收益可能超过满足 `Min` 最小宽度的收益。例如在 120 列中放置一个 `Min(4)` 和 16 个 `Fill(65535)`，首个窗格取整后宽度为零。在非负间距、非 `Legacy` 模式下，分配器也支持混合 `Length`、`Percentage`、`Ratio`、`Max` 和 `Fill(0)`。同优先级的目标竞争空间时，可能需要调用有容量上限的单纯形求解器。

[高权重布局验证](tests/formal/heavy_fills.py) 的 720 个 K 输出全部通过最优性检查，其中 480 个证明了最优解唯一。单独的现场压力测试未通过。480 次上游调用中，314 次匹配，138 次超过两秒，20 次异常退出，[8 次坐标不同](tests/audits/f711172-heavy-fills.json)。这 8 个输入的 K 输出均与唯一最优解取整后的坐标一致。

[混合权重验证](tests/formal/mixed_fills.py) 的 432 个 K 输出都取得唯一最优解证书。单独的现场对照未通过。384 次上游调用中，279 次匹配，100 次超过两秒，3 次异常退出，[2 次输出不同](tests/audits/f711172-mixed-fills.json)。这两个 K 输出均与唯一最优解取整后的坐标一致。

全面替代仍在进行。最近一次密集布局现场对照中，24 组有 13 组直接匹配，10 组上游超时，1 组上游报告 `ObjectiveUnbounded`。24 个 K 输出均已通过独立唯一最优性验证。证书只覆盖所测输入和捕获的约束，无法证明首轮一致性或所有 K 和 C 执行路径。
