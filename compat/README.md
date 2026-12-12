# 在 Rust 中使用 ktui

本目录提供名为 `ratatui` 的本地 Cargo 包，接口基线为 Ratatui 0.30.2。使用布局、几何、样式、文本和缓冲区的 Rust 代码可以保留 `ratatui::layout`、`ratatui::style`、`ratatui::text`、`ratatui::buffer` 和对应宏的导入。已支持部分 `ratatui::widgets` 组件和自定义组件接口。终端、后端以及其余内置组件仍需移植。包版本用于匹配基线，不能据此推断整个应用可直接切换。

## 接入

安装 K 编译器、C 编译器及支持 Rust 2024 的工具链。以应用与 ktui 目录平级为例，在应用的 `Cargo.toml` 中指定路径。

```toml
[dependencies]
ratatui = { path = "../ktui/compat" }
```

```rust
use ratatui::layout::{Constraint::*, Layout, Rect};

fn main() {
    let area = Rect::new(0, 0, 80, 24);
    let [header, body] = Layout::vertical([Length(3), Fill(1)])
        .spacing(1)
        .areas(area);
    assert_eq!(header.height, 3);
    assert_eq!(body, Rect::new(0, 4, 80, 20));
}
```

Cargo 构建脚本使用 `k`，也可以通过 `K_COMPILER` 指定可执行文件。请保留整个 ktui 目录。构建脚本从上级目录导入 K 源码，并将 K 运行时和布局实现静态链接到应用。应用运行时无需安装 K 编译器。

## 样式与文本

```rust
use ratatui::macros::{line, span, text};
use ratatui::style::{Color, Style, Stylize};

let n = 3;
let title = span!(Color::Cyan => "任务 {n}");
let report = text![line![title, " ✓".green()], "就绪".bold()];
assert_eq!(report.height(), 2);
assert_eq!(report.lines[1].width(), 4);
assert_eq!(report.lines[1].spans[0].style, Style::new().bold());
```

- `style` 支持命名色、索引色、RGB、重置、修饰符组合和五种下划线。Material 与 Tailwind 的 500 个色值从 [palette.k](../src/domain/palette.k) 生成。样式可通过 `Style::to_bytes` 和 `Style::from_bytes` 交换 [16 字节记录](../interop/README.md)。
- `text` 提供 `Span`、`Line`、`Text`、`StyledGrapheme` 和 `Masked`。简单 ASCII 可直接计数，其他文本的默认列宽和字素边界通过 K 计算。`width_cjk` 使用 Rust 的 `unicode-width`。为避免调试日志泄露内容，`Masked` 的 Debug 和 Display 都输出遮罩，上游 Debug 会显示原文。
- 默认打开 `macros`、`underline-color`、`layout-cache` 和 `std`。可选 `anstyle` 和 `palette` 提供外部颜色类型转换，`serde` 支持布局和样式序列化。关闭默认特性后仍需要标准库。
- `ratatui::macros` 提供 `constraint!`、`constraints!`、`horizontal!`、`vertical!`、`span!`、`line!`、`text!` 和 `row!`。

## 缓冲区

- `buffer` 提供 `Buffer`、`Cell`、`CellDiffOption`、`CellWidth` 和 `BufferDiff`。坐标以区域左上角的全局位置为准。写入字符串按字素裁剪，无法完整容纳宽字符时停止。直接用 `Cell::set_symbol` 写入多字素字符串时，默认最多占一列。
- `diff_iter` 要求两帧的起点和宽度一致，只比较共有行。两帧相同且没有 `AlwaysUpdate` 时跳过编码。否则首次迭代时将两帧编码交给 K，并按 K 返回的下标顺序借用新帧单元格。此路径会分配与共有区域大小及符号字节数相关的临时空间。上游迭代器可直接遍历两帧，无需此分配。
- `symbols::merge::MergeStrategy` 支持替换、精确合并和模糊合并。第一次合并时由 K 生成边框字符查找表，后续调用复用。

## 组件

通过 `Widget::render` 将文本、`Clear`、`Fill`、`Block`、`Gauge`、`LineGauge` 或 `Sparkline` 写入缓冲区。支持自定义 `StatefulWidget` 和切片状态。实现引用上的 `Widget` 可以多次绘制同一组件。开启 `unstable-widget-ref` 后可使用 `WidgetRef` 与 `StatefulWidgetRef` trait 对象。

```rust
use ratatui::{prelude::*, widgets::{Block, Gauge}};

let area = Rect::new(0, 0, 20, 3);
let mut buf = Buffer::empty(area);
let gauge = Gauge::default()
    .block(Block::bordered().title("任务"))
    .percent(50)
    .gauge_style(Color::Green);
(&gauge).render(area, &mut buf);
assert_eq!(buf[(0, 0)].symbol(), "┌");
```

`Block` 支持上下标题、12 种边框、`border!` 宏、内边距、边框合并及自定义阴影。迷你图支持九种标记、双向绘制、空值和独立样式。构建脚本从 [K 像素表](../src/domain/pixels.k) 生成象限、六分格和八分格的 Rust 常量。

### 段落和集合

- `Paragraph` 支持对齐、`Wrap`、滚动和边框。启用 `unstable-rendered-line-info` 可使用 `line_count` 和 `line_width`。需要断行时 Rust 把字素宽度和可断行空白标记交给 K，按返回的范围绘制原始符号及样式。
- `List`、`Table` 支持无状态和带状态两种绘制方式。用 `ListState` 保留滚动位置、循环导航或持续跟随最后一项。用 `TableState` 分别选择行和列。表格支持跨列、表头、表尾及多行内容。无外边距且高度不足时优先保留表尾。
- `Tabs` 支持分隔符、标题两侧填充和可选选中项。`Scrollbar` 支持四个方向，`ScrollbarState` 分别记录内容长度、视口长度和当前位置。

```rust
use ratatui::{prelude::*, widgets::{List, ListState}};

let mut buf = Buffer::empty(Rect::new(0, 0, 8, 2));
let items = List::new(["one", "two", "three"]).highlight_symbol("> ");
let mut state = ListState::default().with_follow_last();
StatefulWidget::render(&items, buf.area, &mut buf, &mut state);
assert_eq!(state.selected(), Some(2));
assert_eq!(state.offset(), 1);
assert_eq!(buf[(0, 1)].symbol(), ">");
```

## 行为和验证

- 支持六种约束、七种 Flex、两个方向、边距、正间距和重叠，支持 `areas`、`try_areas`、`split`、`spacers` 和 `split_with_spacers`。位置、尺寸、偏移、矩形迭代和居中在同一模块提供。
- 默认启用 `layout-cache`。每个 Rust 线程单独保存 500 个结果，容量可用 `Layout::init_cache` 调整。关闭默认特性可禁用缓存。`serde` 特性提供布局和几何类型的序列化。
- 缓存未命中时，Rust 编码约束并将两个独立切片交给 [K 入口](bridge.k)。[C 适配器](host.c) 在同一线程内启动、调用和关闭 K 运行时。进入 K 的文本、布局和缓冲区请求共享互斥锁并串行执行。返回的矩形由 Rust 持有。
- 在 ktui 根目录运行 `python3 tests/compat.py ../ratatui-reference`。脚本检查上游版本，运行 Cargo 集成测试，再将[同一份 Rust 客户端](../tests/compat.rs) 分别链接到固定版本的 ratatui 和本包，逐行比较首次输出。另可运行 `cargo test --locked --no-default-features --manifest-path compat/Cargo.toml` 验证无缓存配置。
