# 上游类型与宏迁移索引

由 `python3 tests/inventory.py RATATUI --write` 从 `f71117211185` 生成。
按源码扫描 pub struct、enum、type、trait、两组位标志和 macro_rules。包含条件编译和内部模块中的公开声明。未解析重导出、关联方法、宏展开或实际可见性。链接指向 K 入口或可选 Rust 适配库，函数定位见 [METHODS.md](METHODS.md)，行为覆盖见 [PARITY.md](PARITY.md)。

## ratatui

| 文件 | 声明 | 迁移方式 | K 入口 |
| --- | --- | --- | --- |
| [init.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui/src/init.rs) | `DefaultTerminal` | K 表达 | [`Terminal`](src/application/terminal.k) |
| [widgets/stateful_widget_ref.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui/src/widgets/stateful_widget_ref.rs) | `StatefulWidgetRef` | K 表达 | [`render_stateful_widget_ref`](src/presentation/widgets.k) [`render_stateful_stack`](src/presentation/widgets.k) |
| [widgets/widget_ref.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui/src/widgets/widget_ref.rs) | `WidgetRef` | K 表达 | [`WidgetRef`](src/presentation/widgets.k) [`widget_ref`](src/presentation/widgets.k) [`render_widget_ref`](src/presentation/widgets.k) [`widget_stack`](src/presentation/widgets.k) [`widget_layers`](src/presentation/widgets.k) [`widget_slot`](src/presentation/widgets.k) [`render_widget_tree`](src/presentation/widgets.k) |
| [widgets.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui/src/widgets.rs) | `FrameExt` | K 表达 | [`render_widget_ref`](src/presentation/widgets.k) [`render_stateful_widget_ref`](src/presentation/widgets.k) |

## ratatui-calendar

| 文件 | 声明 | 迁移方式 | K 入口 |
| --- | --- | --- | --- |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-calendar/src/lib.rs) | `Monthly` | 同名声明 | [`Monthly`](src/presentation/calendar.k) |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-calendar/src/lib.rs) | `DateStyler` | K 表达 | [`render_monthly_with`](src/presentation/calendar.k) |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-calendar/src/lib.rs) | `CalendarEventStore` | 同名声明 | [`CalendarEventStore`](src/domain/calendar.k) |

## ratatui-core

| 文件 | 声明 | 迁移方式 | K 入口 |
| --- | --- | --- | --- |
| [backend/test.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs) | `TestBackend` | 同名声明 | [`TestBackend`](src/infrastructure/test_backend.k) |
| [backend.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs) | `ClearType` | 同名声明 | [`ClearType`](src/domain/frame.k) |
| [backend.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs) | `WindowSize` | 同名声明 | [`WindowSize`](src/domain/frame.k) |
| [backend.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs) | `Backend` | K 表达 | [`BackendFrame`](src/application/submission.k) [`terminal_for`](src/application/submission.k) [`draw_to`](src/infrastructure/memory.k) [`apply_buffer_to`](src/infrastructure/memory.k) [`flush_with`](src/infrastructure/submission.k) |
| [backend.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs) | `ScrollByRegion` | K 表达 | [`scroll_region_up`](src/infrastructure/ansi.k) [`scroll_region_down`](src/infrastructure/ansi.k) |
| [buffer/buffer.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs) | `Buffer` | 同名声明 | [`Buffer`](src/domain/buffer.k) |
| [buffer/cell.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/cell.rs) | `CellDiffOption` | 同名声明 | [`CellDiffOption`](src/domain/buffer.k) |
| [buffer/cell.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/cell.rs) | `Cell` | 同名声明 | [`Cell`](src/domain/buffer.k) |
| [buffer/cell_width.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/cell_width.rs) | `CellWidth` | K 表达 | [`cell_width`](src/domain/buffer.k) |
| [buffer/diff.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/diff.rs) | `BufferDiff` | K 表达 | [`each_diff`](src/domain/buffer.k) |
| [layout/alignment.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/alignment.rs) | `Alignment` | 同名声明 | [`Alignment`](src/domain/geometry.k) |
| [layout/alignment.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/alignment.rs) | `HorizontalAlignment` | K 表达 | [`Alignment`](src/domain/geometry.k) |
| [layout/alignment.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/alignment.rs) | `VerticalAlignment` | 同名声明 | [`VerticalAlignment`](src/domain/geometry.k) |
| [layout/constraint.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/constraint.rs) | `Constraint` | 同名声明 | [`Constraint`](src/domain/layout.k) |
| [layout/direction.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/direction.rs) | `Direction` | 同名声明 | [`Direction`](src/domain/layout.k) |
| [layout/flex.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/flex.rs) | `Flex` | 同名声明 | [`Flex`](src/domain/layout.k) |
| [layout/layout.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs) | `Spacing` | K 表达 | [`with_spacing`](src/domain/layout.k) [`with_overlap`](src/domain/layout.k) |
| [layout/layout.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs) | `Layout` | 同名声明 | [`Layout`](src/domain/layout.k) |
| [layout/margin.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/margin.rs) | `Margin` | 同名声明 | [`Margin`](src/domain/geometry.k) |
| [layout/offset.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/offset.rs) | `Offset` | 同名声明 | [`Offset`](src/domain/geometry.k) |
| [layout/position.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/position.rs) | `Position` | 同名声明 | [`Position`](src/domain/geometry.k) |
| [layout/rect/iter.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect/iter.rs) | `Rows` | K 表达 | [`rect_rows`](src/domain/geometry.k) |
| [layout/rect/iter.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect/iter.rs) | `Columns` | K 表达 | [`rect_columns`](src/domain/geometry.k) |
| [layout/rect/iter.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect/iter.rs) | `Positions` | K 表达 | [`each_position`](src/domain/geometry.k) |
| [layout/rect.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs) | `Rect` | 同名声明 | [`Rect`](src/domain/geometry.k) |
| [layout/size.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/size.rs) | `Size` | 同名声明 | [`Size`](src/domain/geometry.k) |
| [style/anstyle.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/anstyle.rs) | `TryFromColorError` | 可选 Rust 样式适配 | [`TryFromColorError`](interop/src/anstyle.rs) |
| [style/color.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/color.rs) | `Color` | 同名声明 | [`Color`](src/domain/style.k) |
| [style/color.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/color.rs) | `ParseColorError` | K 表达 | [`parse_color`](src/domain/style.k) |
| [style/palette/material.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/palette/material.rs) | `AccentedPalette` | 同名声明 | [`AccentedPalette`](src/domain/palette.k) |
| [style/palette/material.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/palette/material.rs) | `NonAccentedPalette` | 同名声明 | [`NonAccentedPalette`](src/domain/palette.k) |
| [style/palette/tailwind.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/palette/tailwind.rs) | `Palette` | 同名声明 | [`Palette`](src/domain/palette.k) |
| [style/stylize.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/stylize.rs) | `Styled` | K 表达 | [`Style`](src/domain/style.k) |
| [style/stylize.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/stylize.rs) | `Stylize` | K 表达 | [`styled`](src/domain/style.k) |
| [style.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style.rs) | `Modifier` | K 表达 | [`add_modifier`](src/domain/style.k) [`remove_modifier`](src/domain/style.k) |
| [style.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style.rs) | `Style` | 同名声明 | [`Style`](src/domain/style.k) |
| [symbols/bar.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/symbols/bar.rs) | `Set` | K 表达 | [`BLOCK_EIGHTHS`](src/domain/symbols.k) |
| [symbols/block.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/symbols/block.rs) | `Set` | K 表达 | [`BAR_EIGHTHS`](src/domain/symbols.k) |
| [symbols/border.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/symbols/border.rs) | `Set` | K 表达 | [`BorderSet`](src/domain/symbols.k) |
| [symbols/line.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/symbols/line.rs) | `Set` | K 表达 | [`LineSet`](src/domain/symbols.k) |
| [symbols/marker.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/symbols/marker.rs) | `Marker` | 同名声明 | [`Marker`](src/presentation/charts.k) |
| [symbols/merge.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/symbols/merge.rs) | `MergeStrategy` | 同名声明 | [`MergeStrategy`](src/domain/symbol_merge.k) |
| [symbols/scrollbar.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/symbols/scrollbar.rs) | `Set` | K 表达 | [`ScrollbarSymbolSet`](src/domain/symbols.k) |
| [terminal/frame.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/frame.rs) | `Frame` | 同名声明 | [`Frame`](src/domain/frame.k) |
| [terminal/frame.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/frame.rs) | `CompletedFrame` | 同名声明 | [`CompletedFrame`](src/domain/frame.k) |
| [terminal/viewport.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/viewport.rs) | `Viewport` | 同名声明 | [`Viewport`](src/domain/frame.k) |
| [terminal.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal.rs) | `Terminal` | 同名声明 | [`Terminal`](src/application/terminal.k) |
| [terminal.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal.rs) | `TerminalOptions` | 同名声明 | [`TerminalOptions`](src/domain/frame.k) |
| [text/grapheme.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/grapheme.rs) | `StyledGrapheme` | 同名声明 | [`StyledGrapheme`](src/domain/text.k) |
| [text/line.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs) | `Line` | 同名声明 | [`Line`](src/domain/text.k) |
| [text/line.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs) | `ToLine` | K 表达 | [`to_line`](src/domain/text_display.k) |
| [text/masked.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/masked.rs) | `Masked` | 同名声明 | [`Masked`](src/domain/text.k) |
| [text/span.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/span.rs) | `Span` | 同名声明 | [`Span`](src/domain/text.k) |
| [text/span.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/span.rs) | `ToSpan` | K 表达 | [`to_span`](src/domain/text_display.k) |
| [text/text.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs) | `Text` | 同名声明 | [`Text`](src/domain/text.k) |
| [text/text.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs) | `ToText` | K 表达 | [`to_text`](src/domain/text_display.k) |
| [widgets/stateful_widget.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/widgets/stateful_widget.rs) | `StatefulWidget` | K 表达 | [`render_stateful_widget`](src/presentation/widgets.k) |
| [widgets/widget.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/widgets/widget.rs) | `Widget` | K 表达 | [`render_widget`](src/presentation/widgets.k) |

## ratatui-crossterm

| 文件 | 声明 | 迁移方式 | K 入口 |
| --- | --- | --- | --- |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-crossterm/src/lib.rs) | `CrosstermBackend` | 共用原生实现 | [`init`](src/infrastructure/terminal.k) [`flush_with`](src/infrastructure/submission.k) [`poll_event_checked`](src/infrastructure/input.k) |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-crossterm/src/lib.rs) | `IntoCrossterm` | 可选 Rust 样式适配 | [`style_record`](src/infrastructure/style_record.k) [`style_from_record`](src/infrastructure/style_record.k) |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-crossterm/src/lib.rs) | `FromCrossterm` | 可选 Rust 样式适配 | [`style_record`](src/infrastructure/style_record.k) [`style_from_record`](src/infrastructure/style_record.k) |

## ratatui-macros

| 文件 | 声明 | 迁移方式 | K 入口 |
| --- | --- | --- | --- |
| [layout.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-macros/src/layout.rs) | `constraint` | K 表达 | [`length`](src/domain/layout.k) [`fill`](src/domain/layout.k) [`percentage`](src/domain/layout.k) [`ratio`](src/domain/layout.k) [`constraint_min`](src/domain/layout.k) [`constraint_max`](src/domain/layout.k) |
| [layout.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-macros/src/layout.rs) | `constraints` | K 表达 | [`Constraint`](src/domain/layout.k) |
| [layout.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-macros/src/layout.rs) | `vertical` | K 表达 | [`vertical`](src/domain/layout.k) |
| [layout.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-macros/src/layout.rs) | `horizontal` | K 表达 | [`horizontal`](src/domain/layout.k) |
| [line.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-macros/src/line.rs) | `line` | K 表达 | [`spanned_line`](src/domain/text.k) |
| [row.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-macros/src/row.rs) | `row` | K 表达 | [`text_row`](src/presentation/collections.k) |
| [span.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-macros/src/span.rs) | `span` | K 表达 | [`span`](src/domain/text.k) |
| [text.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-macros/src/text.rs) | `text` | K 表达 | [`text_from_lines`](src/domain/text.k) |

## ratatui-termina

| 文件 | 声明 | 迁移方式 | K 入口 |
| --- | --- | --- | --- |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termina/src/lib.rs) | `TerminaBackend` | 共用原生实现 | [`init`](src/infrastructure/terminal.k) [`flush_with`](src/infrastructure/submission.k) [`poll_event_checked`](src/infrastructure/input.k) |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termina/src/lib.rs) | `IntoTermina` | 可选 Rust 样式适配 | [`style_record`](src/infrastructure/style_record.k) [`style_from_record`](src/infrastructure/style_record.k) |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termina/src/lib.rs) | `FromTermina` | 可选 Rust 样式适配 | [`style_record`](src/infrastructure/style_record.k) [`style_from_record`](src/infrastructure/style_record.k) |

## ratatui-termion

| 文件 | 声明 | 迁移方式 | K 入口 |
| --- | --- | --- | --- |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termion/src/lib.rs) | `TermionBackend` | 共用原生实现 | [`init`](src/infrastructure/terminal.k) [`flush_with`](src/infrastructure/submission.k) [`poll_event_checked`](src/infrastructure/input.k) |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termion/src/lib.rs) | `FromTermion` | 可选 Rust 样式适配 | [`style_record`](src/infrastructure/style_record.k) [`style_from_record`](src/infrastructure/style_record.k) |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termion/src/lib.rs) | `IntoTermion` | 可选 Rust 样式适配 | [`style_record`](src/infrastructure/style_record.k) [`style_from_record`](src/infrastructure/style_record.k) |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termion/src/lib.rs) | `SetRegion` | K 表达 | [`set_scroll_region`](src/infrastructure/ansi.k) |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termion/src/lib.rs) | `ResetRegion` | K 表达 | [`reset_scroll_region`](src/infrastructure/ansi.k) |

## ratatui-termwiz

| 文件 | 声明 | 迁移方式 | K 入口 |
| --- | --- | --- | --- |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termwiz/src/lib.rs) | `TermwizBackend` | 共用原生实现 | [`init`](src/infrastructure/terminal.k) [`flush_with`](src/infrastructure/submission.k) [`poll_event_checked`](src/infrastructure/input.k) |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termwiz/src/lib.rs) | `FromTermwiz` | 可选 Rust 样式适配 | [`style_record`](src/infrastructure/style_record.k) [`style_from_record`](src/infrastructure/style_record.k) |
| [lib.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termwiz/src/lib.rs) | `IntoTermwiz` | 可选 Rust 样式适配 | [`style_record`](src/infrastructure/style_record.k) [`style_from_record`](src/infrastructure/style_record.k) |

## ratatui-widgets

| 文件 | 声明 | 迁移方式 | K 入口 |
| --- | --- | --- | --- |
| [barchart/bar.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart/bar.rs) | `Bar` | 同名声明 | [`Bar`](src/presentation/barchart.k) |
| [barchart/bar_group.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart/bar_group.rs) | `BarGroup` | 同名声明 | [`BarGroup`](src/presentation/barchart.k) |
| [barchart.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs) | `BarChart` | 同名声明 | [`BarChart`](src/presentation/barchart.k) |
| [block/padding.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/padding.rs) | `Padding` | 同名声明 | [`Padding`](src/domain/geometry.k) |
| [block/shadow.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/shadow.rs) | `Shadow` | 同名声明 | [`Shadow`](src/presentation/blocks.k) |
| [block/shadow.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/shadow.rs) | `CellEffect` | K 表达 | [`render_shadow_with`](src/presentation/blocks.k) |
| [block/shadow.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/shadow.rs) | `Dimmed` | K 表达 | [`Shadow`](src/presentation/blocks.k) |
| [block.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs) | `Block` | 同名声明 | [`Block`](src/presentation/blocks.k) |
| [block.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs) | `TitlePosition` | K 表达 | [`with_title`](src/presentation/blocks.k) [`with_bottom_title`](src/presentation/blocks.k) |
| [block.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs) | `BlockExt` | K 表达 | [`inner`](src/domain/geometry.k) |
| [borders.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/borders.rs) | `Borders` | K 表达 | [`BORDER_ALL`](src/presentation/blocks.k) |
| [borders.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/borders.rs) | `BorderType` | 同名声明 | [`BorderType`](src/presentation/blocks.k) |
| [canvas/area.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas/area.rs) | `Area` | K 表达 | [`CanvasArea`](src/presentation/canvas.k) |
| [canvas/circle.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas/circle.rs) | `Circle` | K 表达 | [`CanvasCircle`](src/presentation/canvas.k) |
| [canvas/line.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas/line.rs) | `Line` | K 表达 | [`CanvasLine`](src/presentation/canvas.k) |
| [canvas/line.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas/line.rs) | `FilledLine` | K 表达 | [`CanvasFilledLine`](src/presentation/canvas.k) |
| [canvas/map.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas/map.rs) | `MapResolution` | 同名声明 | [`MapResolution`](src/presentation/canvas.k) |
| [canvas/map.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas/map.rs) | `Map` | K 表达 | [`CanvasMap`](src/presentation/canvas.k) |
| [canvas/points.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas/points.rs) | `Points` | K 表达 | [`CanvasPoints`](src/presentation/canvas.k) |
| [canvas/rectangle.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas/rectangle.rs) | `Rectangle` | K 表达 | [`CanvasRectangle`](src/presentation/canvas.k) |
| [canvas.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs) | `Shape` | K 表达 | [`draw_shape`](src/presentation/canvas.k) |
| [canvas.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs) | `Label` | K 表达 | [`draw_label`](src/presentation/canvas.k) |
| [canvas.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs) | `Painter` | K 表达 | [`canvas_coordinates`](src/presentation/canvas.k) [`draw_canvas_coordinate`](src/presentation/canvas.k) |
| [canvas.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs) | `Context` | K 表达 | [`CanvasContext`](src/presentation/canvas.k) |
| [canvas.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs) | `Canvas` | 同名声明 | [`Canvas`](src/presentation/canvas.k) |
| [chart.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs) | `Axis` | 同名声明 | [`Axis`](src/presentation/charts.k) |
| [chart.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs) | `GraphType` | 同名声明 | [`GraphType`](src/presentation/charts.k) |
| [chart.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs) | `LegendPosition` | 同名声明 | [`LegendPosition`](src/presentation/charts.k) |
| [chart.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs) | `Dataset` | 同名声明 | [`Dataset`](src/presentation/charts.k) |
| [chart.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs) | `Chart` | 同名声明 | [`Chart`](src/presentation/charts.k) |
| [clear.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/clear.rs) | `Clear` | 同名声明 | [`Clear`](src/presentation/blocks.k) |
| [fill.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/fill.rs) | `Fill` | 同名声明 | [`Fill`](src/presentation/blocks.k) |
| [gauge.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs) | `Gauge` | 同名声明 | [`Gauge`](src/presentation/indicators.k) |
| [gauge.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs) | `LineGauge` | 同名声明 | [`LineGauge`](src/presentation/indicators.k) |
| [list/highlight_spacing.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/highlight_spacing.rs) | `ListHighlightSpacing` | K 表达 | [`HighlightSpacing`](src/presentation/collections.k) |
| [list/item.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/item.rs) | `ListItem` | 同名声明 | [`ListItem`](src/presentation/collections.k) |
| [list/state.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs) | `ListState` | 同名声明 | [`ListState`](src/domain/navigation.k) |
| [list/state.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs) | `SelectionMode` | 同名声明 | [`SelectionMode`](src/domain/navigation.k) |
| [list.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list.rs) | `List` | 同名声明 | [`List`](src/presentation/collections.k) |
| [list.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list.rs) | `ListDirection` | 同名声明 | [`ListDirection`](src/presentation/collections.k) |
| [logo.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/logo.rs) | `RatatuiLogo` | 同名声明 | [`RatatuiLogo`](src/presentation/branding.k) |
| [logo.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/logo.rs) | `Size` | K 表达 | [`LogoSize`](src/presentation/branding.k) |
| [mascot.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/mascot.rs) | `MascotEyeColor` | 同名声明 | [`MascotEyeColor`](src/presentation/branding.k) |
| [mascot.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/mascot.rs) | `RatatuiMascot` | 同名声明 | [`RatatuiMascot`](src/presentation/branding.k) |
| [paragraph.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/paragraph.rs) | `Paragraph` | 同名声明 | [`Paragraph`](src/presentation/paragraph.k) |
| [paragraph.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/paragraph.rs) | `Wrap` | K 表达 | [`with_wrap`](src/presentation/paragraph.k) |
| [reflow.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/reflow.rs) | `LineComposer` | K 表达 | [`render_paragraph_line`](src/presentation/paragraph.k) |
| [reflow.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/reflow.rs) | `WrappedLine` | K 表达 | [`TextRange`](src/presentation/paragraph.k) |
| [reflow.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/reflow.rs) | `WordWrapper` | K 表达 | [`wrap_glyphs`](src/presentation/paragraph.k) |
| [reflow.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/reflow.rs) | `LineTruncator` | K 表达 | [`render_glyph_range`](src/presentation/paragraph.k) |
| [scrollbar.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs) | `Scrollbar` | 同名声明 | [`Scrollbar`](src/presentation/scrollbar.k) |
| [scrollbar.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs) | `ScrollbarOrientation` | 同名声明 | [`ScrollbarOrientation`](src/presentation/scrollbar.k) |
| [scrollbar.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs) | `ScrollbarState` | 同名声明 | [`ScrollbarState`](src/domain/scrolling.k) |
| [scrollbar.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs) | `ScrollDirection` | 同名声明 | [`ScrollDirection`](src/domain/scrolling.k) |
| [sparkline.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/sparkline.rs) | `Sparkline` | 同名声明 | [`Sparkline`](src/presentation/indicators.k) |
| [sparkline.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/sparkline.rs) | `RenderDirection` | 同名声明 | [`RenderDirection`](src/presentation/indicators.k) |
| [sparkline.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/sparkline.rs) | `SparklineBar` | 同名声明 | [`SparklineBar`](src/presentation/indicators.k) |
| [table/cell.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/cell.rs) | `Cell` | K 表达 | [`TableCell`](src/presentation/collections.k) |
| [table/highlight_spacing.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/highlight_spacing.rs) | `TableHighlightSpacing` | K 表达 | [`HighlightSpacing`](src/presentation/collections.k) |
| [table/row.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/row.rs) | `Row` | 同名声明 | [`Row`](src/presentation/collections.k) |
| [table/state.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs) | `TableState` | 同名声明 | [`TableState`](src/domain/navigation.k) |
| [table.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs) | `Table` | 同名声明 | [`Table`](src/presentation/collections.k) |
| [tabs.rs](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/tabs.rs) | `Tabs` | 同名声明 | [`Tabs`](src/presentation/indicators.k) |
