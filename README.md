# ktui

`ktui` 是用 [K](https://github.com/kense-labs/klang) 编写的终端 UI 库，编程模型对标 [ratatui](https://github.com/ratatui/ratatui)：应用把组件绘制到双缓冲 `Buffer`，`Terminal` 计算差异，ANSI 后端只向终端发送变化的单元格。

该实现不是 Rust 绑定，也不依赖 Rust/crossterm。绘制、文本、布局、组件、事件模型均由 K 提供；`src/native.c` 只封装操作系统 TTY、终端尺寸、输入序列和标准输出。

## 功能

| 模块 | 内容 |
| --- | --- |
| `geometry` | `Position`、`Size`、`Rect`、`Margin`、`Padding`，裁剪/交集/并集/对齐、`clamp_position`、`rect_rows`、`rect_columns` |
| `style` | 16 色、亮色、256 色、RGB、下划线颜色、9 种修饰符、样式合成 |
| `unicode` / `text` | UTF-8 解码、终端列宽、组合字符、ZWJ emoji/旗帜/Hangul 聚合、`Span` / `Line` / `Text` |
| `buffer` | 定宽单元格、宽字符占位、局部样式、缓冲区合并（`merge_buffer`）、结构差异、测试文本快照 |
| `layout` / `symbols` | `Length`、`Percentage`、`Ratio`、`Min`、`Max`、`Fill`，六种 `Flex`、负间距重叠（`with_overlap`）、`centered` 居中辅助、Normal/Rounded/Double/Thick、边框合并和滚动条符号集 |
| `terminal` / `backend` | 双缓冲、增量刷新、自动缩放、光标查询、Fullscreen/Inline/Fixed viewport、鼠标/焦点/粘贴控制 |
| `event` | kitty/xterm 键盘协议、修饰键、Press/Repeat/Release、SGR/X10 鼠标、Resize、Focus、Bracketed Paste |
| 基础组件 | `Block`（支持独立 `title_style` 与多组上下标题）、`Clear`、`Fill`、`Paragraph`（滚动、对齐、自动/单词换行、`line_count`） |
| 集合组件 | 有状态 `List`、`Table`，选择项可见性滚动、滚动留白、`select_none`/`scroll_*_by`、表头/表尾、`Row.top_margin`、`HighlightSpacing`、2D 行/列/单元格选中与横向列滚动（`column_offset`）、列约束、Clamp/Wrap/跟随末项导航 |
| 指示组件 | `Tabs`（支持左右内边距、分隔符与样式构造器）、多行 `Gauge`（`gauge_percent` 与默认百分比）、`LineGauge`、多行/反向 `Sparkline`、`Scrollbar`（符号集与独立箭头样式）、`ScrollbarState` |
| 图形组件 | 垂直/水平及分组（`BarGroup`）`BarChart`、带轴标题/图例的 `Chart`（Scatter/Line，Dot/Block/HalfBlock/Braille）、`Canvas`（点、线、折线、矩形、圆、网格、`draw_label` 文本标签，支持 HalfBlock/Braille） |
| 日历组件 | `Monthly`、`CalendarEventStore`、公历日期运算、ISO 周数、相邻月份、月/星期表头 |

## 快速开始

要求 `k` 在 `PATH` 中。应用根文件声明本地包：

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
k run examples/inline.k
k run examples/calendar.k
```

构建独立程序：

```sh
k build examples/dashboard.k -o dashboard
./dashboard
```

始终用 `defer ktui::restore(terminal)` 恢复 termios、光标和普通屏幕。`init`/`restore` 支持嵌套原生模式计数，但应用仍应在每个退出路径调用 `restore`。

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

## 文本与生命周期

`Span`、`Line`、`Text` 借用 UTF-8 字节切片。字符串字面量可直接使用；动态文本由应用状态持有，在绘制调用期间传入即可。切片数组也遵循 K 的生命周期规则：如果数组会被保存到后续语句，先单独绑定数组，再构造借用它的组件。

```k
let cells = [ktui::raw_text("name"), ktui::raw_text("value")];
let row = ktui::text_row(cells);
```

`Cell.symbol` 最多存 32 字节，可覆盖常见组合重音、旗帜、肤色修饰和 ZWJ emoji；超长 grapheme cluster 会省略放不下的后续字节。实现包含常用 grapheme 聚合和 Hangul 组合规则，但不是完整的 Unicode UAX #29 分段器，宽度仍使用内置 Unicode 区间表。

## 测试

```sh
./tests/run.sh
python3 tests/native_pty.py  # POSIX：真实伪终端集成测试
```

测试覆盖几何、布局、样式、grapheme/宽字符、边框合并、精确组件输出、有状态选择、图表/画布、日期与日历、三种 viewport、Inline 局部滚动插入、手动渲染、ANSI 后端和第二帧零差异。PTY 测试实际启动 Inline 示例及事件探针，模拟光标响应、插入日志，并发送 kitty/xterm 键、鼠标、粘贴和 UTF-8 输入。原生层在 macOS/Linux POSIX 路径使用 `termios`/`poll`/`ioctl`，Windows 路径使用 Console API；Windows 仍应在目标平台 CI 再验证。

## 与 ratatui 的边界

- API 采用 K 的构造器、UFCS 和静态重载，不追求 Rust 源码兼容。
- Fullscreen、Inline、Fixed 及 Inline `insert_before` 已可用；Rust 第三方 backend trait 的通用对象接口未复刻。
- 布局实现确定性的约束分配与 `Max` 重分配，不使用 cassowary；复杂冲突约束的优先级结果可能与 ratatui 不同。
- 事件是同步轮询，不含异步 event stream；Windows 粘贴由控制台键盘事件表达。
- Calendar 已内置，使用纯 K `Date` 而非 jiff。Logo/Mascot 和实验性 `WidgetRef` 不属于当前组件集。
