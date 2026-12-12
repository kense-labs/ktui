# 函数和方法迁移检查

基线 `f71117211185` 共扫描到 528 处显式 pub fn 和 pub const fn 声明，0 处待核对。
按源码定位，另列出 47 处 trait 显式方法。未展开宏或重导出。表中列出可用于迁移的入口，未验证签名、参数和行为完全一致。字段读写需遵守 K 的借用规则。部分名称使用 K 的类型名以区分同名类型。

更新命令为 `python3 tests/methods.py RATATUI --write`。行为验证见 [PARITY.md](PARITY.md)。

## Trait 方法

后端列以 TestBackend 展示，自定义后端通过 terminal_for 初始化。draw_to 交付 BackendFrame，draw_cells_to 通过 CellStream 逐格提交。Styled 以 Span 的字段操作为例。ToLine、ToSpan、ToText 在回调内提供无样式视图，可传入自定义格式化函数。含可选边框组件的控件通过 inner_if_some 计算内容区域。上游私有模块 reflow 中的逐行接口对应 K 领域层的 LineComposer，next_line 在回调中提供一行。

| 上游源码 | 定位方式 | K 入口 |
| --- | --- | --- |
| [`StatefulWidgetRef.render_ref`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui/src/widgets/stateful_widget_ref.rs#L71) | K 迁移示例 | [`render_stateful_widget_ref`](src/presentation/widgets.k) |
| [`WidgetRef.render_ref`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui/src/widgets/widget_ref.rs#L94) | K 迁移示例 | [`render_widget_ref`](src/presentation/widgets.k) |
| [`FrameExt.render_widget_ref`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui/src/widgets.rs#L729) | K 迁移示例 | [`render_widget_ref`](src/presentation/widgets.k) |
| [`FrameExt.render_stateful_widget_ref`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui/src/widgets.rs#L758) | K 迁移示例 | [`render_stateful_widget_ref`](src/presentation/widgets.k) |
| [`DateStyler.get_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-calendar/src/lib.rs#L490) | K 迁移示例 | [`render_monthly_with`](src/presentation/calendar.k) |
| [`Backend.draw`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L169) | TestBackend | [`draw_updates`](src/infrastructure/test_backend.k) |
| [`Backend.append_lines`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L176) | TestBackend | [`append_lines`](src/infrastructure/test_backend.k) |
| [`Backend.hide_cursor`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L198) | TestBackend | [`hide_cursor`](src/infrastructure/test_backend.k) |
| [`Backend.show_cursor`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L205) | TestBackend | [`show_cursor`](src/infrastructure/test_backend.k) |
| [`Backend.get_cursor_position`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L215) | TestBackend | [`get_cursor_position`](src/infrastructure/test_backend.k) |
| [`Backend.set_cursor_position`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L232) | TestBackend | [`set_cursor_position`](src/infrastructure/test_backend.k) |
| [`Backend.save_cursor_position`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L248) | TestBackend | [`save_cursor`](src/infrastructure/test_backend.k) |
| [`Backend.restore_cursor_position`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L261) | TestBackend | [`restore_cursor`](src/infrastructure/test_backend.k) |
| [`Backend.get_cursor`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L273) | TestBackend | [`get_cursor_position`](src/infrastructure/test_backend.k) |
| [`Backend.set_cursor`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L285) | TestBackend | [`set_cursor_position`](src/infrastructure/test_backend.k) |
| [`Backend.clear`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L308) | TestBackend | [`clear`](src/infrastructure/test_backend.k) |
| [`Backend.clear_region`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L339) | TestBackend | [`clear_region`](src/infrastructure/test_backend.k) |
| [`Backend.size`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L355) | TestBackend | [`size`](src/infrastructure/test_backend.k) |
| [`Backend.window_size`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L362) | TestBackend | [`window_size`](src/infrastructure/test_backend.k) |
| [`Backend.flush`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L368) | TestBackend | [`flush`](src/infrastructure/test_backend.k) |
| [`ScrollByRegion.scroll_region_up`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L411) | TestBackend | [`scroll_region_up`](src/infrastructure/test_backend.k) |
| [`ScrollByRegion.scroll_region_down`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend.rs#L435) | TestBackend | [`scroll_region_down`](src/infrastructure/test_backend.k) |
| [`CellWidth.cell_width`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/cell_width.rs#L16) | K 迁移示例 | [`string_width`](src/domain/unicode.k) |
| [`Styled.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/stylize.rs#L17) | K 迁移示例 | [`Span.style`](src/domain/text.k) |
| [`Styled.set_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/stylize.rs#L23) | K 迁移示例 | [`Span.style`](src/domain/text.k) |
| [`Stylize.bg`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/stylize.rs#L265) | K 迁移示例 | [`bg`](src/domain/style.k) |
| [`Stylize.fg`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/stylize.rs#L267) | K 迁移示例 | [`fg`](src/domain/style.k) |
| [`Stylize.reset`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/stylize.rs#L269) | K 迁移示例 | [`reset_style`](src/domain/style.k) |
| [`Stylize.add_modifier`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/stylize.rs#L271) | K 迁移示例 | [`add_modifier`](src/domain/style.k) |
| [`Stylize.remove_modifier`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/stylize.rs#L273) | K 迁移示例 | [`remove_modifier`](src/domain/style.k) |
| [`ToLine.to_line`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L939) | K 迁移示例 | [`to_line`](src/domain/text_display.k) |
| [`ToSpan.to_span`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/span.rs#L541) | K 迁移示例 | [`to_span`](src/domain/text_display.k) |
| [`ToText.to_text`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L839) | K 迁移示例 | [`to_text`](src/domain/text_display.k) |
| [`StatefulWidget.render`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/widgets/stateful_widget.rs#L133) | K 迁移示例 | [`render_stateful_widget`](src/presentation/widgets.k) |
| [`Widget.render`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/widgets/widget.rs#L73) | K 迁移示例 | [`render_widget`](src/presentation/widgets.k) |
| [`IntoCrossterm.into_crossterm`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-crossterm/src/lib.rs#L417) | 可选 Rust 样式适配 | [`into_crossterm`](interop/src/crossterm.rs) |
| [`FromCrossterm.from_crossterm`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-crossterm/src/lib.rs#L426) | 可选 Rust 样式适配 | [`from_crossterm`](interop/src/crossterm.rs) |
| [`IntoTermina.into_termina`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termina/src/lib.rs#L345) | 可选 Rust 样式适配 | [`into_termina`](interop/src/termina.rs) |
| [`FromTermina.from_termina`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termina/src/lib.rs#L351) | 可选 Rust 样式适配 | [`from_termina`](interop/src/termina.rs) |
| [`FromTermion.from_termion`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termion/src/lib.rs#L387) | 可选 Rust 样式适配 | [`from_termion`](interop/src/termion.rs) |
| [`IntoTermion.into_termion`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termion/src/lib.rs#L396) | 可选 Rust 样式适配 | [`into_termion`](interop/src/termion.rs) |
| [`FromTermwiz.from_termwiz`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termwiz/src/lib.rs#L366) | 可选 Rust 样式适配 | [`from_termwiz`](interop/src/termwiz.rs) |
| [`IntoTermwiz.into_termwiz`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termwiz/src/lib.rs#L375) | 可选 Rust 样式适配 | [`into_termwiz`](interop/src/termwiz.rs) |
| [`CellEffect.apply`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/shadow.rs#L92) | K 迁移示例 | [`render_shadow_with`](src/presentation/blocks.k) |
| [`BlockExt.inner_if_some`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L1174) | K 迁移示例 | [`inner_if_some`](src/presentation/blocks.k) |
| [`Shape.draw`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs#L57) | K 迁移示例 | [`draw`](src/infrastructure/terminal.k) |
| [`LineComposer.next_line`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/reflow.rs#L16) | K 迁移示例 | [`next_line`](src/domain/reflow.k) |

## ratatui

| 上游源码 | 定位方式 | K 入口 |
| --- | --- | --- |
| [`init.run`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui/src/init.rs#L323) | 同名函数 | [`run`](src/infrastructure/terminal.k) |
| [`init.run_with_options`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui/src/init.rs#L379) | 同名函数 | [`run_with_options`](src/infrastructure/terminal.k) |
| [`init.init`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui/src/init.rs#L433) | 同名函数 | [`init`](src/infrastructure/terminal.k) |
| [`init.try_init`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui/src/init.rs#L465) | 迁移入口 | [`init`](src/infrastructure/terminal.k) |
| [`init.init_with_options`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui/src/init.rs#L517) | 同名函数 | [`init_with_options`](src/infrastructure/terminal.k) |
| [`init.try_init_with_options`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui/src/init.rs#L560) | 迁移入口 | [`init_with_options`](src/infrastructure/terminal.k) |
| [`init.restore`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui/src/init.rs#L592) | 同名函数 | [`restore`](src/infrastructure/terminal.k) |
| [`init.try_restore`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui/src/init.rs#L622) | 同名函数 | [`try_restore`](src/infrastructure/terminal.k) |

## ratatui-calendar

| 上游源码 | 定位方式 | K 入口 |
| --- | --- | --- |
| [`Monthly.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-calendar/src/lib.rs#L170) | 迁移入口 | [`monthly`](src/presentation/calendar.k) |
| [`Monthly.show_surrounding`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-calendar/src/lib.rs#L193) | 迁移入口 | [`with_surrounding_dates`](src/presentation/calendar.k) |
| [`Monthly.show_weekdays_header`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-calendar/src/lib.rs#L205) | 接收者匹配 | [`show_weekdays_header`](src/presentation/calendar.k) |
| [`Monthly.show_month_header`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-calendar/src/lib.rs#L217) | 接收者匹配 | [`show_month_header`](src/presentation/calendar.k) |
| [`Monthly.show_week_numbers`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-calendar/src/lib.rs#L234) | 迁移入口 | [`with_week_numbers`](src/presentation/calendar.k) |
| [`Monthly.default_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-calendar/src/lib.rs#L246) | 迁移入口 | [`with_calendar_style`](src/presentation/calendar.k) |
| [`Monthly.first_day_of_week`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-calendar/src/lib.rs#L264) | 迁移入口 | [`with_first_weekday`](src/presentation/calendar.k) |
| [`Monthly.block`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-calendar/src/lib.rs#L271) | 迁移入口 | [`with_calendar_block`](src/presentation/calendar.k) |
| [`Monthly.width`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-calendar/src/lib.rs#L278) | 迁移入口 | [`monthly_width`](src/presentation/calendar.k) |
| [`Monthly.height`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-calendar/src/lib.rs#L296) | 迁移入口 | [`monthly_height`](src/presentation/calendar.k) |
| [`CalendarEventStore.today`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-calendar/src/lib.rs#L505) | 迁移入口 | [`add_today`](src/infrastructure/clock.k) |
| [`CalendarEventStore.add`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-calendar/src/lib.rs#L517) | 迁移入口 | [`add_calendar_event`](src/domain/calendar.k) |

## ratatui-core

| 上游源码 | 定位方式 | K 入口 |
| --- | --- | --- |
| [`TestBackend.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs#L75) | 迁移入口 | [`test_backend`](src/infrastructure/test_backend.k) |
| [`TestBackend.with_lines`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs#L92) | 接收者匹配 | [`with_lines`](src/infrastructure/test_backend.k) |
| [`TestBackend.buffer`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs#L115) | 迁移入口 | [`TestBackend.screen`](src/infrastructure/test_backend.k) |
| [`TestBackend.cursor_visible`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs#L120) | 迁移入口 | [`TestBackend.visible`](src/infrastructure/test_backend.k) |
| [`TestBackend.cursor_position`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs#L125) | 迁移入口 | [`TestBackend.position`](src/infrastructure/test_backend.k) |
| [`TestBackend.cursor_position_query_count`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs#L133) | 字段 | [`TestBackend.cursor_position_query_count`](src/infrastructure/test_backend.k) |
| [`TestBackend.show_cursor_count`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs#L138) | 字段 | [`TestBackend.show_cursor_count`](src/infrastructure/test_backend.k) |
| [`TestBackend.hide_cursor_count`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs#L143) | 字段 | [`TestBackend.hide_cursor_count`](src/infrastructure/test_backend.k) |
| [`TestBackend.scrollback`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs#L160) | 字段 | [`TestBackend.scrollback`](src/infrastructure/test_backend.k) |
| [`TestBackend.resize`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs#L165) | 接收者匹配 | [`resize`](src/infrastructure/test_backend.k) |
| [`TestBackend.assert_buffer`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs#L181) | 接收者匹配 | [`assert_buffer`](src/infrastructure/test_backend.k) |
| [`TestBackend.assert_scrollback`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs#L194) | 接收者匹配 | [`assert_scrollback`](src/infrastructure/test_backend.k) |
| [`TestBackend.assert_scrollback_empty`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs#L204) | 接收者匹配 | [`assert_scrollback_empty`](src/infrastructure/test_backend.k) |
| [`TestBackend.assert_buffer_lines`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs#L224) | 接收者匹配 | [`assert_buffer_lines`](src/infrastructure/test_backend.k) |
| [`TestBackend.assert_scrollback_lines`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs#L241) | 接收者匹配 | [`assert_scrollback_lines`](src/infrastructure/test_backend.k) |
| [`TestBackend.assert_cursor_position`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/backend/test.rs#L258) | 接收者匹配 | [`assert_cursor_position`](src/infrastructure/test_backend.k) |
| [`Buffer.empty`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L93) | 迁移入口 | [`buffer`](src/domain/buffer.k) |
| [`Buffer.filled`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L99) | 迁移入口 | [`filled_buffer`](src/domain/buffer.k) |
| [`Buffer.with_lines`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L107) | 迁移入口 | [`buffer_with_lines`](src/domain/buffer.k) |
| [`Buffer.content`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L123) | 字段 | [`Buffer.content`](src/domain/buffer.k) |
| [`Buffer.area`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L128) | 字段 | [`Buffer.area`](src/domain/buffer.k) |
| [`Buffer.get`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L168) | 迁移入口 | [`cell`](src/domain/buffer.k) |
| [`Buffer.get_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L213) | 迁移入口 | [`Buffer.content`](src/domain/buffer.k) |
| [`Buffer.cell`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L241) | 接收者匹配 | [`cell`](src/domain/buffer.k) |
| [`Buffer.cell_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L272) | 迁移入口 | [`Buffer.content`](src/domain/buffer.k) |
| [`Buffer.index_of`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L323) | 接收者匹配 | [`index_of`](src/domain/buffer.k) |
| [`Buffer.pos_of`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L386) | 接收者匹配 | [`pos_of`](src/domain/buffer.k) |
| [`Buffer.set_string`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L438) | 接收者匹配 | [`set_string`](src/domain/buffer.k) |
| [`Buffer.set_stringn`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L487) | 接收者匹配 | [`set_stringn`](src/domain/buffer.k) |
| [`Buffer.set_line`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L593) | 接收者匹配 | [`set_line`](src/domain/buffer.k) |
| [`Buffer.set_span`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L661) | 接收者匹配 | [`set_span`](src/domain/buffer.k) |
| [`Buffer.set_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L671) | 接收者匹配 | [`set_style`](src/domain/buffer.k) |
| [`Buffer.resize`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L683) | 接收者匹配 | [`resize`](src/domain/buffer.k) |
| [`Buffer.reset`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L694) | 接收者匹配 | [`reset`](src/domain/buffer.k) |
| [`Buffer.merge`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L701) | 迁移入口 | [`merge_buffer`](src/domain/buffer.k) |
| [`Buffer.diff`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L737) | 接收者匹配 | [`diff`](src/domain/buffer.k) |
| [`Buffer.diff_iter`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/buffer.rs#L772) | 迁移入口 | [`each_diff`](src/domain/buffer.k) |
| [`Cell.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/cell.rs#L95) | 结构构造 | [`Cell`](src/domain/buffer.k) |
| [`Cell.symbol`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/cell.rs#L106) | 字段 | [`Cell.symbol`](src/domain/buffer.k) |
| [`Cell.merge_symbol`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/cell.rs#L147) | 迁移入口 | [`merge_cell_symbol`](src/domain/symbol_merge.k) |
| [`Cell.set_symbol`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/cell.rs#L157) | 迁移入口 | [`set_symbol`](src/domain/buffer.k) |
| [`Cell.set_char`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/cell.rs#L171) | 迁移入口 | [`set_codepoint`](src/domain/buffer.k) |
| [`Cell.set_fg`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/cell.rs#L178) | 迁移入口 | [`fg`](src/domain/style.k) |
| [`Cell.set_bg`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/cell.rs#L184) | 迁移入口 | [`bg`](src/domain/style.k) |
| [`Cell.set_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/cell.rs#L193) | 迁移入口 | [`set_style`](src/domain/buffer.k) |
| [`Cell.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/cell.rs#L211) | 字段 | [`Cell.style`](src/domain/buffer.k) |
| [`Cell.set_skip`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/cell.rs#L231) | 迁移入口 | [`set_diff_option`](src/domain/buffer.k) |
| [`Cell.set_diff_option`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/cell.rs#L241) | 接收者匹配 | [`set_diff_option`](src/domain/buffer.k) |
| [`Cell.reset`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/buffer/cell.rs#L248) | 接收者匹配 | [`reset`](src/domain/buffer.k) |
| [`Constraint.from_lengths`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/constraint.rs#L234) | 同名函数 | [`from_lengths`](src/domain/layout.k) |
| [`Constraint.from_ratios`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/constraint.rs#L252) | 同名函数 | [`from_ratios`](src/domain/layout.k) |
| [`Constraint.from_percentages`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/constraint.rs#L270) | 同名函数 | [`from_percentages`](src/domain/layout.k) |
| [`Constraint.from_maxes`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/constraint.rs#L288) | 同名函数 | [`from_maxes`](src/domain/layout.k) |
| [`Constraint.from_mins`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/constraint.rs#L306) | 同名函数 | [`from_mins`](src/domain/layout.k) |
| [`Constraint.from_fills`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/constraint.rs#L324) | 同名函数 | [`from_fills`](src/domain/layout.k) |
| [`Direction.perpendicular`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/direction.rs#L28) | 接收者匹配 | [`perpendicular`](src/domain/layout.k) |
| [`Layout.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs#L258) | 迁移入口 | [`new_layout`](src/domain/layout.k) |
| [`Layout.vertical`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs#L282) | 迁移入口 | [`vertical`](src/domain/layout.k) |
| [`Layout.horizontal`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs#L302) | 迁移入口 | [`horizontal`](src/domain/layout.k) |
| [`Layout.init_cache`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs#L347) | 迁移入口 | [`init_layout_cache`](src/application/layout_cache.k) |
| [`Layout.direction`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs#L387) | 接收者匹配 | [`with_direction`](src/domain/layout.k) |
| [`Layout.constraints`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs#L438) | 接收者匹配 | [`with_constraints`](src/domain/layout.k) |
| [`Layout.margin`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs#L461) | 接收者匹配 | [`with_margin`](src/domain/layout.k) |
| [`Layout.horizontal_margin`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs#L483) | 接收者匹配 | [`with_horizontal_margin`](src/domain/layout.k) |
| [`Layout.vertical_margin`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs#L502) | 接收者匹配 | [`with_vertical_margin`](src/domain/layout.k) |
| [`Layout.flex`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs#L543) | 接收者匹配 | [`with_flex`](src/domain/layout.k) |
| [`Layout.spacing`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs#L582) | 接收者匹配 | [`with_spacing`](src/domain/layout.k) |
| [`Layout.areas`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs#L614) | 接收者匹配 | [`areas`](src/application/layout.k) |
| [`Layout.try_areas`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs#L650) | 接收者匹配 | [`try_areas`](src/application/layout.k) |
| [`Layout.spacers`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs#L682) | 接收者匹配 | [`spacers`](src/application/layout.k) |
| [`Layout.split`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs#L725) | 接收者匹配 | [`split`](src/application/layout_cache.k) |
| [`Layout.split_with_spacers`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/layout.rs#L776) | 接收者匹配 | [`split_with_spacers`](src/application/layout.k) |
| [`Margin.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/margin.rs#L44) | 结构构造 | [`Margin`](src/domain/geometry.k) |
| [`Offset.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/offset.rs#L29) | 结构构造 | [`Offset`](src/domain/geometry.k) |
| [`Position.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/position.rs#L82) | 结构构造 | [`Position`](src/domain/geometry.k) |
| [`Position.offset`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/position.rs#L91) | 接收者匹配 | [`offset`](src/domain/geometry.k) |
| [`Rows.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect/iter.rs#L15) | 迁移入口 | [`rect_rows`](src/domain/geometry.k) |
| [`Columns.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect/iter.rs#L77) | 迁移入口 | [`rect_columns`](src/domain/geometry.k) |
| [`Positions.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect/iter.rs#L139) | 迁移入口 | [`each_position`](src/domain/geometry.k) |
| [`Rect.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L179) | 迁移入口 | [`rect`](src/domain/geometry.k) |
| [`Rect.area`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L191) | 接收者匹配 | [`area`](src/domain/geometry.k) |
| [`Rect.is_empty`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L196) | 接收者匹配 | [`is_empty`](src/domain/geometry.k) |
| [`Rect.left`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L201) | 接收者匹配 | [`left`](src/domain/geometry.k) |
| [`Rect.right`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L210) | 接收者匹配 | [`right`](src/domain/geometry.k) |
| [`Rect.top`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L215) | 接收者匹配 | [`top`](src/domain/geometry.k) |
| [`Rect.bottom`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L224) | 接收者匹配 | [`bottom`](src/domain/geometry.k) |
| [`Rect.inner`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L232) | 接收者匹配 | [`inner`](src/domain/geometry.k) |
| [`Rect.outer`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L257) | 接收者匹配 | [`outer`](src/domain/geometry.k) |
| [`Rect.offset`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L285) | 接收者匹配 | [`offset`](src/domain/geometry.k) |
| [`Rect.resize`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L295) | 接收者匹配 | [`resize`](src/domain/geometry.k) |
| [`Rect.union`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L305) | 接收者匹配 | [`union`](src/domain/geometry.k) |
| [`Rect.intersection`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L322) | 接收者匹配 | [`intersection`](src/domain/geometry.k) |
| [`Rect.intersects`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L339) | 接收者匹配 | [`intersects`](src/domain/geometry.k) |
| [`Rect.contains`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L365) | 接收者匹配 | [`contains`](src/domain/geometry.k) |
| [`Rect.clamp`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L397) | 迁移入口 | [`clamp_rect`](src/domain/geometry.k) |
| [`Rect.rows`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L435) | 迁移入口 | [`rect_rows`](src/domain/geometry.k) |
| [`Rect.columns`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L458) | 迁移入口 | [`rect_columns`](src/domain/geometry.k) |
| [`Rect.positions`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L481) | 迁移入口 | [`each_position`](src/domain/geometry.k) |
| [`Rect.as_position`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L495) | 接收者匹配 | [`as_position`](src/domain/geometry.k) |
| [`Rect.as_size`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L503) | 接收者匹配 | [`as_size`](src/domain/geometry.k) |
| [`Rect.centered_horizontally`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L523) | 接收者匹配 | [`centered_horizontally`](src/application/layout.k) |
| [`Rect.centered_vertically`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L541) | 接收者匹配 | [`centered_vertically`](src/application/layout.k) |
| [`Rect.centered`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L561) | 接收者匹配 | [`centered`](src/application/layout.k) |
| [`Rect.layout`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L598) | 接收者匹配 | [`layout`](src/application/layout.k) |
| [`Rect.layout_vec`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L626) | 接收者匹配 | [`layout_vec`](src/application/layout.k) |
| [`Rect.try_layout`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/rect.rs#L656) | 接收者匹配 | [`try_layout`](src/application/layout.k) |
| [`Size.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/size.rs#L64) | 结构构造 | [`Size`](src/domain/geometry.k) |
| [`Size.area`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/layout/size.rs#L72) | 接收者匹配 | [`area`](src/domain/geometry.k) |
| [`Color.from_u32`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/color.rs#L133) | 迁移入口 | [`color_from_u32`](src/domain/style.k) |
| [`Color.from_hsl`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/color.rs#L416) | 迁移入口 | [`color_from_hsl`](src/domain/color_space.k) |
| [`Color.from_hsluv`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/color.rs#L469) | 迁移入口 | [`color_from_hsluv`](src/domain/color_space.k) |
| [`AccentedPalette.from_variants`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/palette/material.rs#L505) | 迁移入口 | [`accented_palette`](src/domain/color_space.k) |
| [`NonAccentedPalette.from_variants`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style/palette/material.rs#L529) | 迁移入口 | [`non_accented_palette`](src/domain/color_space.k) |
| [`Style.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style.rs#L398) | 迁移入口 | [`style`](src/domain/style.k) |
| [`Style.reset`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style.rs#L410) | 迁移入口 | [`reset_style`](src/domain/style.k) |
| [`Style.fg`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style.rs#L433) | 接收者匹配 | [`fg`](src/domain/style.k) |
| [`Style.bg`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style.rs#L450) | 接收者匹配 | [`bg`](src/domain/style.k) |
| [`Style.underline_color`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style.rs#L485) | 接收者匹配 | [`underline_color`](src/domain/style.k) |
| [`Style.add_modifier`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style.rs#L519) | 接收者匹配 | [`add_modifier`](src/domain/style.k) |
| [`Style.remove_modifier`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style.rs#L572) | 接收者匹配 | [`remove_modifier`](src/domain/style.k) |
| [`Style.has_modifier`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style.rs#L591) | 接收者匹配 | [`has_modifier`](src/domain/style.k) |
| [`Style.patch`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/style.rs#L614) | 接收者匹配 | [`patch`](src/domain/style.k) |
| [`MergeStrategy.merge`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/symbols/merge.rs#L302) | 迁移入口 | [`merge_symbols`](src/domain/symbol_merge.k) |
| [`LineStyle.merge`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/symbols/merge.rs#L494) | 迁移入口 | [`merge_border_parts`](src/domain/symbol_merge.k) |
| [`Terminal.backend`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/backend.rs#L16) | 调用方持有后端 | [`flush_with`](src/infrastructure/submission.k) |
| [`Terminal.backend_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/backend.rs#L37) | 调用方持有后端 | [`apply_buffer_to`](src/infrastructure/submission.k) |
| [`Terminal.size`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/backend.rs#L57) | 迁移入口 | [`terminal_size`](src/infrastructure/native.k) |
| [`Terminal.get_frame`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/buffers.rs#L51) | 接收者匹配 | [`get_frame`](src/application/terminal.k) |
| [`Terminal.current_buffer_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/buffers.rs#L72) | 迁移入口 | [`Terminal.current`](src/application/terminal.k) |
| [`Terminal.flush`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/buffers.rs#L97) | 接收者匹配 | [`flush`](src/infrastructure/terminal.k) |
| [`Terminal.swap_buffers`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/buffers.rs#L121) | 接收者匹配 | [`swap_buffers`](src/application/terminal.k) |
| [`Terminal.clear`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/buffers.rs#L156) | 接收者匹配 | [`clear`](src/infrastructure/terminal.k) |
| [`Terminal.hide_cursor`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/cursor.rs#L15) | 迁移入口 | [`hide_terminal_cursor`](src/infrastructure/terminal.k) |
| [`Terminal.show_cursor`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/cursor.rs#L35) | 迁移入口 | [`show_terminal_cursor`](src/infrastructure/terminal.k) |
| [`Terminal.get_cursor`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/cursor.rs#L49) | 迁移入口 | [`cursor_position`](src/infrastructure/native.k) |
| [`Terminal.set_cursor`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/cursor.rs#L59) | 迁移入口 | [`set_terminal_cursor_position`](src/infrastructure/terminal.k) |
| [`Terminal.get_cursor_position`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/cursor.rs#L74) | 迁移入口 | [`cursor_position`](src/infrastructure/native.k) |
| [`Terminal.set_cursor_position`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/cursor.rs#L91) | 迁移入口 | [`set_terminal_cursor_position`](src/infrastructure/terminal.k) |
| [`Frame.area`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/frame.rs#L68) | 接收者匹配 | [`area`](src/domain/frame.k) |
| [`Frame.size`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/frame.rs#L80) | 接收者匹配 | [`size`](src/domain/frame.k) |
| [`Frame.render_widget`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/frame.rs#L106) | 接收者匹配 | [`render_widget`](src/presentation/widgets.k) |
| [`Frame.render_stateful_widget`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/frame.rs#L147) | 接收者匹配 | [`render_stateful_widget`](src/presentation/scrollbar.k) |
| [`Frame.set_cursor_position`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/frame.rs#L166) | 接收者匹配 | [`set_cursor_position`](src/domain/frame.k) |
| [`Frame.set_cursor`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/frame.rs#L184) | 迁移入口 | [`set_cursor_position`](src/domain/frame.k) |
| [`Frame.buffer_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/frame.rs#L210) | 迁移入口 | [`Frame.buffer`](src/domain/frame.k) |
| [`Frame.count`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/frame.rs#L238) | 字段 | [`Frame.count`](src/domain/frame.k) |
| [`Terminal.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/init.rs#L56) | 迁移入口 | [`terminal`](src/application/terminal.k) |
| [`Terminal.with_options`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/init.rs#L122) | 迁移入口 | [`terminal_with_options`](src/application/terminal.k) |
| [`Terminal.with_cursor_position`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/init.rs#L145) | 迁移入口 | [`init_with_cursor_position`](src/infrastructure/terminal.k) |
| [`Terminal.set_viewport_height`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/inline.rs#L36) | 接收者匹配 | [`set_viewport_height`](src/infrastructure/inline.k) |
| [`Terminal.insert_before`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/insert.rs#L109) | 接收者匹配 | [`insert_before`](src/infrastructure/inline.k) |
| [`Terminal.draw`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/render.rs#L81) | 接收者匹配 | [`draw`](src/infrastructure/terminal.k) |
| [`Terminal.try_draw`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/render.rs#L189) | 接收者匹配 | [`try_draw`](src/infrastructure/terminal.k) |
| [`Terminal.apply_buffer`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/render.rs#L239) | 接收者匹配 | [`apply_buffer`](src/infrastructure/terminal.k) |
| [`Terminal.apply_buffer_with_cursor`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/render.rs#L291) | 接收者匹配 | [`apply_buffer_with_cursor`](src/infrastructure/terminal.k) |
| [`Terminal.resize`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/resize.rs#L23) | 迁移入口 | [`resize_terminal`](src/application/terminal.k) |
| [`Terminal.autoresize`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/terminal/resize.rs#L81) | 接收者匹配 | [`autoresize`](src/infrastructure/terminal.k) |
| [`StyledGrapheme.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/grapheme.rs#L24) | 结构构造 | [`StyledGrapheme`](src/domain/text.k) |
| [`StyledGrapheme.is_whitespace`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/grapheme.rs#L31) | 接收者匹配 | [`is_whitespace`](src/domain/text.k) |
| [`line.into_single_line`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L246) | 迁移入口 | [`into_single_line`](src/domain/text.k) |
| [`Line.raw`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L279) | 迁移入口 | [`raw_line`](src/domain/text.k) |
| [`Line.styled`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L314) | 迁移入口 | [`styled_line`](src/domain/text.k) |
| [`Line.spans`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L341) | 迁移入口 | [`spanned_line`](src/domain/text.k) |
| [`Line.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L374) | 字段 | [`Line.style`](src/domain/text.k) |
| [`Line.alignment`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L399) | 迁移入口 | [`aligned_line`](src/domain/text.k) |
| [`Line.left_aligned`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L420) | 迁移入口 | [`aligned_line`](src/domain/text.k) |
| [`Line.centered`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L438) | 迁移入口 | [`aligned_line`](src/domain/text.k) |
| [`Line.right_aligned`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L456) | 迁移入口 | [`aligned_line`](src/domain/text.k) |
| [`Line.width`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L472) | 迁移入口 | [`line_width`](src/domain/text.k) |
| [`Line.styled_graphemes`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L507) | 迁移入口 | [`each_styled_grapheme`](src/domain/text.k) |
| [`Line.patch_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L543) | 接收者匹配 | [`patch_style`](src/domain/text.k) |
| [`Line.reset_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L566) | 接收者匹配 | [`reset_style`](src/domain/text.k) |
| [`Line.iter`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L571) | 迁移入口 | [`Line.spans`](src/domain/text.k) |
| [`Line.iter_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L576) | OwnedText | [`line_spans_mut`](src/domain/owned_text.k) |
| [`Line.push_span`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L594) | OwnedText | [`push_span`](src/domain/owned_text.k) |
| [`Line.into_owned`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/line.rs#L629) | OwnedText | [`into_owned`](src/domain/owned_text.k) |
| [`Masked.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/masked.rs#L32) | 迁移入口 | [`masked`](src/domain/text.k) |
| [`Masked.mask_char`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/masked.rs#L40) | 字段 | [`Masked.mask_char`](src/domain/text.k) |
| [`Masked.value`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/masked.rs#L45) | 接收者匹配 | [`value`](src/domain/text.k) |
| [`Span.raw`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/span.rs#L138) | 迁移入口 | [`span`](src/domain/text.k) |
| [`Span.styled`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/span.rs#L168) | 迁移入口 | [`styled_span`](src/domain/text.k) |
| [`Span.content`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/span.rs#L194) | 字段 | [`Span.content`](src/domain/text.k) |
| [`Span.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/span.rs#L227) | 字段 | [`Span.style`](src/domain/text.k) |
| [`Span.patch_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/span.rs#L252) | 接收者匹配 | [`patch_style`](src/domain/text.k) |
| [`Span.reset_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/span.rs#L277) | 接收者匹配 | [`reset_style`](src/domain/text.k) |
| [`Span.width`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/span.rs#L282) | 迁移入口 | [`span_width`](src/domain/text.k) |
| [`Span.styled_graphemes`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/span.rs#L317) | 迁移入口 | [`each_styled_grapheme`](src/domain/text.k) |
| [`Span.into_left_aligned_line`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/span.rs#L339) | 迁移入口 | [`aligned_line`](src/domain/text.k) |
| [`Span.into_centered_line`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/span.rs#L353) | 迁移入口 | [`aligned_line`](src/domain/text.k) |
| [`Span.into_right_aligned_line`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/span.rs#L367) | 迁移入口 | [`aligned_line`](src/domain/text.k) |
| [`Span.into_owned`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/span.rs#L402) | OwnedText | [`into_owned`](src/domain/owned_text.k) |
| [`Text.raw`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L248) | 迁移入口 | [`raw_text`](src/domain/text.k) |
| [`Text.styled`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L283) | 迁移入口 | [`styled_text`](src/domain/text.k) |
| [`Text.width`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L301) | 迁移入口 | [`text_width`](src/domain/text.k) |
| [`Text.height`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L315) | 迁移入口 | [`text_height`](src/domain/text.k) |
| [`Text.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L343) | 字段 | [`Text.style`](src/domain/text.k) |
| [`Text.patch_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L382) | 接收者匹配 | [`patch_style`](src/domain/text.k) |
| [`Text.reset_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L408) | 接收者匹配 | [`reset_style`](src/domain/text.k) |
| [`Text.alignment`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L460) | 迁移入口 | [`aligned_text`](src/domain/text.k) |
| [`Text.left_aligned`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L483) | 迁移入口 | [`aligned_text`](src/domain/text.k) |
| [`Text.centered`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L503) | 迁移入口 | [`aligned_text`](src/domain/text.k) |
| [`Text.right_aligned`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L523) | 迁移入口 | [`aligned_text`](src/domain/text.k) |
| [`Text.iter`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L528) | 迁移入口 | [`Text.lines`](src/domain/text.k) |
| [`Text.iter_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L533) | OwnedText | [`lines_mut`](src/domain/owned_text.k) |
| [`Text.push_line`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L552) | OwnedText | [`push_line`](src/domain/owned_text.k) |
| [`Text.push_span`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L570) | OwnedText | [`push_span`](src/domain/owned_text.k) |
| [`Text.into_owned`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-core/src/text/text.rs#L613) | OwnedText | [`into_owned`](src/domain/owned_text.k) |

## ratatui-crossterm

| 上游源码 | 定位方式 | K 入口 |
| --- | --- | --- |
| [`CrosstermBackend.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-crossterm/src/lib.rs#L190) | 原生适配 | [`init`](src/infrastructure/terminal.k) |
| [`CrosstermBackend.writer`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-crossterm/src/lib.rs#L199) | 原生适配 | [`flush_with`](src/infrastructure/submission.k) |
| [`CrosstermBackend.writer_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-crossterm/src/lib.rs#L211) | 原生适配 | [`flush_with`](src/infrastructure/submission.k) |

## ratatui-termina

| 上游源码 | 定位方式 | K 入口 |
| --- | --- | --- |
| [`TerminaBackend.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termina/src/lib.rs#L94) | 原生适配 | [`init`](src/infrastructure/terminal.k) |
| [`TerminaBackend.terminal`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termina/src/lib.rs#L103) | 原生适配 | [`flush_with`](src/infrastructure/submission.k) |
| [`TerminaBackend.terminal_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termina/src/lib.rs#L115) | 原生适配 | [`flush_with`](src/infrastructure/submission.k) |

## ratatui-termion

| 上游源码 | 定位方式 | K 入口 |
| --- | --- | --- |
| [`TermionBackend.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termion/src/lib.rs#L124) | 原生适配 | [`init`](src/infrastructure/terminal.k) |
| [`TermionBackend.writer`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termion/src/lib.rs#L133) | 原生适配 | [`flush_with`](src/infrastructure/submission.k) |
| [`TermionBackend.writer_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termion/src/lib.rs#L144) | 原生适配 | [`flush_with`](src/infrastructure/submission.k) |

## ratatui-termwiz

| 上游源码 | 定位方式 | K 入口 |
| --- | --- | --- |
| [`TermwizBackend.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termwiz/src/lib.rs#L125) | 原生适配 | [`init`](src/infrastructure/terminal.k) |
| [`TermwizBackend.with_buffered_terminal`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termwiz/src/lib.rs#L134) | 原生适配 | [`flush_with`](src/infrastructure/submission.k) |
| [`TermwizBackend.buffered_terminal`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termwiz/src/lib.rs#L141) | 原生适配 | [`flush_with`](src/infrastructure/submission.k) |
| [`TermwizBackend.buffered_terminal_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-termwiz/src/lib.rs#L146) | 原生适配 | [`flush_with`](src/infrastructure/submission.k) |

## ratatui-widgets

| 上游源码 | 定位方式 | K 入口 |
| --- | --- | --- |
| [`Bar.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart/bar.rs#L58) | 迁移入口 | [`bar`](src/presentation/barchart.k) |
| [`Bar.with_label`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart/bar.rs#L79) | 迁移入口 | [`bar`](src/presentation/barchart.k) |
| [`Bar.value`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart/bar.rs#L98) | 字段 | [`Bar.value`](src/presentation/barchart.k) |
| [`Bar.label`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart/bar.rs#L134) | 字段 | [`Bar.label`](src/presentation/barchart.k) |
| [`Bar.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart/bar.rs#L148) | 字段 | [`Bar.style`](src/presentation/barchart.k) |
| [`Bar.value_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart/bar.rs#L164) | 字段 | [`Bar.value_style`](src/presentation/barchart.k) |
| [`Bar.text_value`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart/bar.rs#L191) | 迁移入口 | [`with_text_value`](src/presentation/barchart.k) |
| [`BarGroup.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart/bar_group.rs#L39) | 迁移入口 | [`bar_group`](src/presentation/barchart.k) |
| [`BarGroup.with_label`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart/bar_group.rs#L59) | 迁移入口 | [`with_group_label`](src/presentation/barchart.k) |
| [`BarGroup.label`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart/bar_group.rs#L92) | 字段 | [`BarGroup.label`](src/presentation/barchart.k) |
| [`BarGroup.bars`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart/bar_group.rs#L99) | 字段 | [`BarGroup.bars`](src/presentation/barchart.k) |
| [`BarChart.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs#L143) | 迁移入口 | [`bar_chart`](src/presentation/barchart.k) |
| [`BarChart.vertical`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs#L154) | 迁移入口 | [`bar_chart`](src/presentation/barchart.k) |
| [`BarChart.horizontal`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs#L167) | 迁移入口 | [`horizontal_bar_chart`](src/presentation/barchart.k) |
| [`BarChart.grouped`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs#L193) | 迁移入口 | [`BarChart.groups`](src/presentation/barchart.k) |
| [`BarChart.data`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs#L226) | 迁移入口 | [`BarChart.bars`](src/presentation/barchart.k) |
| [`BarChart.block`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs#L236) | 迁移入口 | [`with_barchart_block`](src/presentation/barchart.k) |
| [`BarChart.max`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs#L272) | 迁移入口 | [`with_max`](src/presentation/barchart.k) |
| [`BarChart.bar_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs#L287) | 字段 | [`BarChart.bar_style`](src/presentation/barchart.k) |
| [`BarChart.bar_width`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs#L300) | 字段 | [`BarChart.bar_width`](src/presentation/barchart.k) |
| [`BarChart.bar_gap`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs#L325) | 字段 | [`BarChart.bar_gap`](src/presentation/barchart.k) |
| [`BarChart.bar_set`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs#L334) | 接收者匹配 | [`with_bar_set`](src/presentation/barchart.k) |
| [`BarChart.value_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs#L353) | 字段 | [`BarChart.value_style`](src/presentation/barchart.k) |
| [`BarChart.label_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs#L372) | 接收者匹配 | [`with_label_style`](src/presentation/barchart.k) |
| [`BarChart.group_gap`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs#L379) | 接收者匹配 | [`with_group_gap`](src/presentation/barchart.k) |
| [`BarChart.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs#L393) | 字段 | [`BarChart.style`](src/presentation/barchart.k) |
| [`BarChart.direction`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/barchart.rs#L418) | 字段 | [`BarChart.direction`](src/presentation/barchart.k) |
| [`Padding.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/padding.rs#L50) | 结构构造 | [`Padding`](src/domain/geometry.k) |
| [`Padding.zero`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/padding.rs#L61) | 迁移入口 | [`zero_padding`](src/domain/geometry.k) |
| [`Padding.horizontal`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/padding.rs#L66) | 迁移入口 | [`horizontal_padding`](src/domain/geometry.k) |
| [`Padding.vertical`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/padding.rs#L76) | 迁移入口 | [`vertical_padding`](src/domain/geometry.k) |
| [`Padding.uniform`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/padding.rs#L86) | 迁移入口 | [`uniform_padding`](src/domain/geometry.k) |
| [`Padding.proportional`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/padding.rs#L99) | 迁移入口 | [`proportional_padding`](src/domain/geometry.k) |
| [`Padding.symmetric`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/padding.rs#L112) | 迁移入口 | [`symmetric_padding`](src/domain/geometry.k) |
| [`Padding.left`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/padding.rs#L122) | 字段 | [`Padding.left`](src/domain/geometry.k) |
| [`Padding.right`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/padding.rs#L132) | 字段 | [`Padding.right`](src/domain/geometry.k) |
| [`Padding.top`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/padding.rs#L142) | 字段 | [`Padding.top`](src/domain/geometry.k) |
| [`Padding.bottom`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/padding.rs#L152) | 字段 | [`Padding.bottom`](src/domain/geometry.k) |
| [`Shadow.overlay`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/shadow.rs#L167) | 迁移入口 | [`Shadow`](src/presentation/blocks.k) |
| [`Shadow.block`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/shadow.rs#L184) | 迁移入口 | [`FULL_BLOCK`](src/domain/symbols.k) |
| [`Shadow.light_shade`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/shadow.rs#L197) | 迁移入口 | [`Shadow.symbol`](src/presentation/blocks.k) |
| [`Shadow.medium_shade`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/shadow.rs#L210) | 迁移入口 | [`Shadow.symbol`](src/presentation/blocks.k) |
| [`Shadow.dark_shade`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/shadow.rs#L230) | 迁移入口 | [`Shadow.symbol`](src/presentation/blocks.k) |
| [`Shadow.symbol`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/shadow.rs#L244) | 字段 | [`Shadow.symbol`](src/presentation/blocks.k) |
| [`Shadow.custom`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/shadow.rs#L256) | 迁移入口 | [`render_shadow_with`](src/presentation/blocks.k) |
| [`Shadow.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/shadow.rs#L273) | 迁移入口 | [`render_shadow_with`](src/presentation/blocks.k) |
| [`Shadow.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/shadow.rs#L279) | 字段 | [`Shadow.style`](src/presentation/blocks.k) |
| [`Shadow.offset`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/shadow.rs#L289) | 字段 | [`Shadow.offset`](src/presentation/blocks.k) |
| [`shadow.dimmed`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block/shadow.rs#L353) | 迁移入口 | [`Shadow.dimmed`](src/presentation/blocks.k) |
| [`Block.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L270) | 迁移入口 | [`new_block`](src/presentation/blocks.k) |
| [`Block.bordered`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L293) | 迁移入口 | [`bordered`](src/presentation/blocks.k) |
| [`Block.title`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L366) | 接收者匹配 | [`with_title`](src/presentation/blocks.k) |
| [`Block.title_top`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L397) | 迁移入口 | [`with_top_title`](src/presentation/blocks.k) |
| [`Block.title_bottom`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L426) | 迁移入口 | [`with_bottom_title`](src/presentation/blocks.k) |
| [`Block.title_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L445) | 接收者匹配 | [`with_title_style`](src/presentation/blocks.k) |
| [`Block.title_alignment`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L471) | 接收者匹配 | [`with_title_alignment`](src/presentation/blocks.k) |
| [`Block.title_position`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L494) | 迁移入口 | [`with_title_position`](src/presentation/blocks.k) |
| [`Block.border_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L520) | 接收者匹配 | [`with_border_style`](src/presentation/blocks.k) |
| [`Block.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L562) | 迁移入口 | [`with_block_style`](src/presentation/blocks.k) |
| [`Block.borders`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L581) | 接收者匹配 | [`with_borders`](src/presentation/blocks.k) |
| [`Block.border_type`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L606) | 接收者匹配 | [`with_border_type`](src/presentation/blocks.k) |
| [`Block.border_set`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L626) | 接收者匹配 | [`with_border_set`](src/presentation/blocks.k) |
| [`Block.padding`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L660) | 接收者匹配 | [`with_padding`](src/presentation/blocks.k) |
| [`Block.merge_borders`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L707) | 迁移入口 | [`with_border_merging`](src/presentation/blocks.k) |
| [`Block.shadow`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L731) | 接收者匹配 | [`with_shadow`](src/presentation/blocks.k) |
| [`Block.inner`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L762) | 接收者匹配 | [`inner`](src/presentation/blocks.k) |
| [`Block.horizontal_space`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L1128) | 接收者匹配 | [`horizontal_space`](src/presentation/blocks.k) |
| [`Block.vertical_space`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/block.rs#L1155) | 接收者匹配 | [`vertical_space`](src/presentation/blocks.k) |
| [`BorderType.border_symbols`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/borders.rs#L155) | 迁移入口 | [`border_set`](src/presentation/blocks.k) |
| [`BorderType.to_border_set`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/borders.rs#L173) | 迁移入口 | [`border_set`](src/presentation/blocks.k) |
| [`CanvasArea.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas/area.rs#L37) | 结构构造 | [`CanvasArea`](src/presentation/canvas.k) |
| [`CanvasCircle.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas/circle.rs#L22) | 结构构造 | [`CanvasCircle`](src/presentation/canvas.k) |
| [`CanvasLine.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas/line.rs#L35) | 结构构造 | [`CanvasLine`](src/presentation/canvas.k) |
| [`CanvasFilledLine.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas/line.rs#L234) | 结构构造 | [`CanvasFilledLine`](src/presentation/canvas.k) |
| [`CanvasPoints.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas/points.rs#L16) | 结构构造 | [`CanvasPoints`](src/presentation/canvas.k) |
| [`CanvasRectangle.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas/rectangle.rs#L29) | 结构构造 | [`CanvasRectangle`](src/presentation/canvas.k) |
| [`Painter.get_point`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs#L451) | 迁移入口 | [`canvas_coordinates`](src/presentation/canvas.k) |
| [`Painter.paint`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs#L478) | 迁移入口 | [`draw_canvas_coordinate`](src/presentation/canvas.k) |
| [`Painter.bounds`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs#L495) | 迁移入口 | [`CanvasContext`](src/presentation/canvas.k) |
| [`Context.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs#L559) | 迁移入口 | [`render_canvas`](src/presentation/canvas.k) |
| [`Context.marker`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs#L599) | 迁移入口 | [`set_marker`](src/presentation/canvas.k) |
| [`Context.draw`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs#L605) | 迁移入口 | [`draw`](src/infrastructure/terminal.k) |
| [`Context.layer`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs#L621) | 迁移入口 | [`layer`](src/presentation/canvas.k) |
| [`Context.print`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs#L633) | 迁移入口 | [`draw_label`](src/presentation/canvas.k) |
| [`Canvas.block`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs#L759) | 迁移入口 | [`with_canvas_block`](src/presentation/canvas.k) |
| [`Canvas.x_bounds`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs#L771) | 字段 | [`Canvas.x_bounds`](src/presentation/canvas.k) |
| [`Canvas.y_bounds`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs#L783) | 字段 | [`Canvas.y_bounds`](src/presentation/canvas.k) |
| [`Canvas.paint`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs#L792) | 迁移入口 | [`render_canvas`](src/presentation/canvas.k) |
| [`Canvas.background_color`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs#L801) | 迁移入口 | [`with_canvas_style`](src/presentation/canvas.k) |
| [`Canvas.marker`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/canvas.rs#L846) | 迁移入口 | [`with_canvas_marker`](src/presentation/canvas.k) |
| [`Axis.title`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L61) | 迁移入口 | [`with_axis_title`](src/presentation/charts.k) |
| [`Axis.bounds`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L75) | 字段 | [`Axis.bounds`](src/presentation/charts.k) |
| [`Axis.labels`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L107) | 迁移入口 | [`with_axis_labels`](src/presentation/charts.k) |
| [`Axis.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L135) | 迁移入口 | [`with_axis_style`](src/presentation/charts.k) |
| [`Axis.labels_alignment`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L148) | 接收者匹配 | [`with_labels_alignment`](src/presentation/charts.k) |
| [`Dataset.name`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L350) | 迁移入口 | [`named_dataset`](src/presentation/charts.k) |
| [`Dataset.data`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L369) | 字段 | [`Dataset.data`](src/presentation/charts.k) |
| [`Dataset.marker`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L385) | 接收者匹配 | [`with_marker`](src/presentation/charts.k) |
| [`Dataset.graph_type`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L399) | 字段 | [`Dataset.graph_type`](src/presentation/charts.k) |
| [`Dataset.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L426) | 字段 | [`Dataset.style`](src/presentation/charts.k) |
| [`Dataset.fill_to_y`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L438) | 接收者匹配 | [`with_fill_to_y`](src/presentation/charts.k) |
| [`Chart.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L574) | 迁移入口 | [`chart`](src/presentation/charts.k) |
| [`Chart.block`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L590) | 迁移入口 | [`with_chart_block`](src/presentation/charts.k) |
| [`Chart.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L604) | 字段 | [`Chart.style`](src/presentation/charts.k) |
| [`Chart.x_axis`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L629) | 迁移入口 | [`with_axes`](src/presentation/charts.k) |
| [`Chart.y_axis`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L654) | 迁移入口 | [`with_axes`](src/presentation/charts.k) |
| [`Chart.hidden_legend_constraints`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L707) | 接收者匹配 | [`with_hidden_legend_constraints`](src/presentation/charts.k) |
| [`Chart.legend_position`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/chart.rs#L747) | 接收者匹配 | [`with_legend_position`](src/presentation/charts.k) |
| [`Fill.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/fill.rs#L67) | 结构构造 | [`Fill`](src/presentation/blocks.k) |
| [`Fill.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/fill.rs#L84) | 字段 | [`Fill.style`](src/presentation/blocks.k) |
| [`Fill.symbol`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/fill.rs#L97) | 字段 | [`Fill.symbol`](src/presentation/blocks.k) |
| [`Gauge.block`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L60) | 迁移入口 | [`with_gauge_block`](src/presentation/indicators.k) |
| [`Gauge.percent`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L75) | 迁移入口 | [`gauge_percent`](src/presentation/indicators.k) |
| [`Gauge.ratio`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L97) | 迁移入口 | [`new_gauge`](src/presentation/indicators.k) |
| [`Gauge.label`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L111) | 接收者匹配 | [`with_label`](src/presentation/indicators.k) |
| [`Gauge.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L127) | 字段 | [`Gauge.style`](src/presentation/indicators.k) |
| [`Gauge.gauge_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L137) | 接收者匹配 | [`with_gauge_style`](src/presentation/indicators.k) |
| [`Gauge.use_unicode`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L148) | 迁移入口 | [`with_unicode`](src/presentation/indicators.k) |
| [`LineGauge.block`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L306) | 迁移入口 | [`with_line_gauge_block`](src/presentation/indicators.k) |
| [`LineGauge.ratio`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L320) | 迁移入口 | [`line_gauge`](src/presentation/indicators.k) |
| [`LineGauge.line_set`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L341) | 迁移入口 | [`with_line_gauge_symbols`](src/presentation/indicators.k) |
| [`LineGauge.filled_symbol`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L349) | 迁移入口 | [`with_line_gauge_symbols`](src/presentation/indicators.k) |
| [`LineGauge.unfilled_symbol`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L356) | 迁移入口 | [`with_line_gauge_symbols`](src/presentation/indicators.k) |
| [`LineGauge.label`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L366) | 迁移入口 | [`with_line_gauge_label`](src/presentation/indicators.k) |
| [`LineGauge.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L382) | 字段 | [`LineGauge.style`](src/presentation/indicators.k) |
| [`LineGauge.gauge_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L393) | 接收者匹配 | [`with_gauge_style`](src/presentation/indicators.k) |
| [`LineGauge.filled_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L410) | 迁移入口 | [`with_line_gauge_styles`](src/presentation/indicators.k) |
| [`LineGauge.unfilled_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/gauge.rs#L420) | 迁移入口 | [`with_line_gauge_styles`](src/presentation/indicators.k) |
| [`ListItem.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/item.rs#L115) | 迁移入口 | [`list_item`](src/presentation/collections.k) |
| [`ListItem.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/item.rs#L158) | 字段 | [`ListItem.style`](src/presentation/collections.k) |
| [`ListItem.height`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/item.rs#L184) | 迁移入口 | [`text_height`](src/domain/text.k) |
| [`ListItem.width`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/item.rs#L205) | 迁移入口 | [`text_width`](src/domain/text.k) |
| [`ListState.with_offset`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L132) | 字段 | [`ListState.offset`](src/domain/navigation.k) |
| [`ListState.with_selected`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L149) | 字段 | [`ListState.selected`](src/domain/navigation.k) |
| [`ListState.with_item_count`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L168) | 接收者匹配 | [`with_item_count`](src/domain/navigation.k) |
| [`ListState.with_selection_mode`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L190) | 接收者匹配 | [`with_selection_mode`](src/domain/navigation.k) |
| [`ListState.selection_mode`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L197) | 接收者匹配 | [`with_selection_mode`](src/domain/navigation.k) |
| [`ListState.selection_mode_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L202) | 字段 | [`ListState.selection_mode`](src/domain/navigation.k) |
| [`ListState.offset`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L216) | 字段 | [`ListState.offset`](src/domain/navigation.k) |
| [`ListState.offset_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L230) | 字段 | [`ListState.offset`](src/domain/navigation.k) |
| [`ListState.selected`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L249) | 字段 | [`ListState.selected`](src/domain/navigation.k) |
| [`ListState.selected_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L271) | 字段 | [`ListState.selected`](src/domain/navigation.k) |
| [`ListState.select`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L290) | 接收者匹配 | [`select`](src/domain/navigation.k) |
| [`ListState.follow_last`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L320) | 接收者匹配 | [`follow_last`](src/domain/navigation.k) |
| [`ListState.with_follow_last`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L339) | 接收者匹配 | [`with_follow_last`](src/domain/navigation.k) |
| [`ListState.is_following_last`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L347) | 迁移入口 | [`ListState.following_last`](src/domain/navigation.k) |
| [`ListState.item_count_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L366) | 字段 | [`ListState.item_count`](src/domain/navigation.k) |
| [`ListState.item_count`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L374) | 接收者匹配 | [`with_item_count`](src/domain/navigation.k) |
| [`ListState.select_next`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L415) | 接收者匹配 | [`select_next`](src/domain/navigation.k) |
| [`ListState.select_previous`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L437) | 接收者匹配 | [`select_previous`](src/domain/navigation.k) |
| [`ListState.select_first`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L457) | 接收者匹配 | [`select_first`](src/domain/navigation.k) |
| [`ListState.select_last`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L475) | 接收者匹配 | [`select_last`](src/domain/navigation.k) |
| [`ListState.scroll_down_by`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L498) | 接收者匹配 | [`scroll_down_by`](src/domain/navigation.k) |
| [`ListState.scroll_up_by`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list/state.rs#L531) | 接收者匹配 | [`scroll_up_by`](src/domain/navigation.k) |
| [`List.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list.rs#L186) | 迁移入口 | [`list`](src/presentation/collections.k) |
| [`List.items`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list.rs#L217) | 字段 | [`List.items`](src/presentation/collections.k) |
| [`List.block`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list.rs#L242) | 迁移入口 | [`with_list_block`](src/presentation/collections.k) |
| [`List.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list.rs#L282) | 字段 | [`List.style`](src/presentation/collections.k) |
| [`List.highlight_symbol`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list.rs#L302) | 迁移入口 | [`with_highlight`](src/presentation/collections.k) |
| [`List.highlight_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list.rs#L330) | 迁移入口 | [`with_highlight`](src/presentation/collections.k) |
| [`List.repeat_highlight_symbol`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list.rs#L341) | 迁移入口 | [`with_repeat_highlight`](src/presentation/collections.k) |
| [`List.highlight_spacing`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list.rs#L373) | 接收者匹配 | [`with_highlight_spacing`](src/presentation/collections.k) |
| [`List.direction`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list.rs#L396) | 迁移入口 | [`with_list_direction`](src/presentation/collections.k) |
| [`List.scroll_padding`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list.rs#L416) | 接收者匹配 | [`with_scroll_padding`](src/presentation/collections.k) |
| [`List.len`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list.rs#L422) | 迁移入口 | [`List.items`](src/presentation/collections.k) |
| [`List.is_empty`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/list.rs#L427) | 迁移入口 | [`List.items`](src/presentation/collections.k) |
| [`RatatuiLogo.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/logo.rs#L98) | 结构构造 | [`RatatuiLogo`](src/presentation/branding.k) |
| [`RatatuiLogo.size`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/logo.rs#L112) | 字段 | [`RatatuiLogo.size`](src/presentation/branding.k) |
| [`RatatuiLogo.tiny`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/logo.rs#L126) | 迁移入口 | [`LogoSize`](src/presentation/branding.k) |
| [`RatatuiLogo.small`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/logo.rs#L139) | 迁移入口 | [`LogoSize`](src/presentation/branding.k) |
| [`RatatuiMascot.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/mascot.rs#L101) | 结构构造 | [`RatatuiMascot`](src/presentation/branding.k) |
| [`RatatuiMascot.set_eye`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/mascot.rs#L109) | 迁移入口 | [`RatatuiMascot.eye`](src/presentation/branding.k) |
| [`Paragraph.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/paragraph.rs#L170) | 迁移入口 | [`paragraph`](src/presentation/paragraph.k) |
| [`Paragraph.block`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/paragraph.rs#L197) | 迁移入口 | [`with_paragraph_block`](src/presentation/paragraph.k) |
| [`Paragraph.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/paragraph.rs#L223) | 字段 | [`Paragraph.style`](src/presentation/paragraph.k) |
| [`Paragraph.wrap`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/paragraph.rs#L240) | 接收者匹配 | [`with_wrap`](src/presentation/paragraph.k) |
| [`Paragraph.scroll`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/paragraph.rs#L270) | 接收者匹配 | [`with_scroll`](src/presentation/paragraph.k) |
| [`Paragraph.alignment`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/paragraph.rs#L290) | 迁移入口 | [`aligned_text`](src/domain/text.k) |
| [`Paragraph.left_aligned`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/paragraph.rs#L307) | 迁移入口 | [`aligned_text`](src/domain/text.k) |
| [`Paragraph.centered`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/paragraph.rs#L323) | 迁移入口 | [`aligned_text`](src/domain/text.k) |
| [`Paragraph.right_aligned`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/paragraph.rs#L339) | 迁移入口 | [`aligned_text`](src/domain/text.k) |
| [`Paragraph.line_count`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/paragraph.rs#L405) | 接收者匹配 | [`line_count`](src/presentation/paragraph.k) |
| [`Paragraph.line_width`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/paragraph.rs#L466) | 接收者匹配 | [`line_width`](src/presentation/paragraph.k) |
| [`WordWrapper.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/reflow.rs#L71) | 迁移入口 | [`word_wrapper`](src/domain/reflow.k) |
| [`LineTruncator.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/reflow.rs#L289) | 迁移入口 | [`line_truncator`](src/domain/reflow.k) |
| [`LineTruncator.set_horizontal_offset`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/reflow.rs#L299) | 迁移入口 | [`set_horizontal_offset`](src/domain/reflow.k) |
| [`Scrollbar.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L189) | 结构构造 | [`Scrollbar`](src/presentation/scrollbar.k) |
| [`Scrollbar.orientation`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L223) | 字段 | [`Scrollbar.orientation`](src/presentation/scrollbar.k) |
| [`Scrollbar.orientation_and_symbol`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L240) | 迁移入口 | [`with_scrollbar_symbols`](src/presentation/scrollbar.k) |
| [`Scrollbar.thumb_symbol`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L256) | 字段 | [`Scrollbar.thumb_symbol`](src/presentation/scrollbar.k) |
| [`Scrollbar.thumb_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L273) | 字段 | [`Scrollbar.thumb_style`](src/presentation/scrollbar.k) |
| [`Scrollbar.track_symbol`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L284) | 字段 | [`Scrollbar.track_symbol`](src/presentation/scrollbar.k) |
| [`Scrollbar.track_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L300) | 字段 | [`Scrollbar.track_style`](src/presentation/scrollbar.k) |
| [`Scrollbar.begin_symbol`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L311) | 字段 | [`Scrollbar.begin_symbol`](src/presentation/scrollbar.k) |
| [`Scrollbar.begin_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L327) | 字段 | [`Scrollbar.begin_style`](src/presentation/scrollbar.k) |
| [`Scrollbar.end_symbol`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L338) | 字段 | [`Scrollbar.end_symbol`](src/presentation/scrollbar.k) |
| [`Scrollbar.end_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L354) | 字段 | [`Scrollbar.end_style`](src/presentation/scrollbar.k) |
| [`Scrollbar.symbols`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L377) | 迁移入口 | [`with_scrollbar_symbols`](src/presentation/scrollbar.k) |
| [`Scrollbar.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L409) | 字段 | [`Scrollbar.style`](src/presentation/scrollbar.k) |
| [`ScrollbarState.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L425) | 迁移入口 | [`scrollbar_state`](src/domain/scrolling.k) |
| [`ScrollbarState.position`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L439) | 字段 | [`ScrollbarState.position`](src/domain/scrolling.k) |
| [`ScrollbarState.content_length`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L451) | 字段 | [`ScrollbarState.content_length`](src/domain/scrolling.k) |
| [`ScrollbarState.viewport_content_length`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L463) | 字段 | [`ScrollbarState.viewport_content_length`](src/domain/scrolling.k) |
| [`ScrollbarState.prev`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L469) | 迁移入口 | [`previous_scroll`](src/domain/scrolling.k) |
| [`ScrollbarState.next`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L476) | 迁移入口 | [`next_scroll`](src/domain/scrolling.k) |
| [`ScrollbarState.first`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L481) | 迁移入口 | [`first_scroll`](src/domain/scrolling.k) |
| [`ScrollbarState.last`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L488) | 迁移入口 | [`last_scroll`](src/domain/scrolling.k) |
| [`ScrollbarState.scroll`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L493) | 接收者匹配 | [`scroll`](src/domain/scrolling.k) |
| [`ScrollbarState.get_position`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L506) | 字段 | [`ScrollbarState.position`](src/domain/scrolling.k) |
| [`ScrollbarState.get_content_length`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L512) | 字段 | [`ScrollbarState.content_length`](src/domain/scrolling.k) |
| [`ScrollbarState.get_viewport_content_length`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L518) | 字段 | [`ScrollbarState.viewport_content_length`](src/domain/scrolling.k) |
| [`ScrollbarState.is_at_start`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L529) | 接收者匹配 | [`is_at_start`](src/domain/scrolling.k) |
| [`ScrollbarState.is_at_end`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L542) | 迁移入口 | [`is_at_scroll_end`](src/domain/scrolling.k) |
| [`ScrollbarOrientation.is_vertical`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L723) | 接收者匹配 | [`is_vertical`](src/presentation/scrollbar.k) |
| [`ScrollbarOrientation.is_horizontal`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/scrollbar.rs#L729) | 接收者匹配 | [`is_horizontal`](src/presentation/scrollbar.k) |
| [`Sparkline.block`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/sparkline.rs#L125) | 迁移入口 | [`with_sparkline_block`](src/presentation/indicators.k) |
| [`Sparkline.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/sparkline.rs#L139) | 字段 | [`Sparkline.style`](src/presentation/indicators.k) |
| [`Sparkline.absent_value_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/sparkline.rs#L155) | 字段 | [`Sparkline.absent_value_style`](src/presentation/indicators.k) |
| [`Sparkline.absent_value_symbol`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/sparkline.rs#L166) | 字段 | [`Sparkline.absent_value_symbol`](src/presentation/indicators.k) |
| [`Sparkline.data`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/sparkline.rs#L232) | 字段 | [`Sparkline.data`](src/presentation/indicators.k) |
| [`Sparkline.max`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/sparkline.rs#L246) | 迁移入口 | [`with_max`](src/presentation/indicators.k) |
| [`Sparkline.bar_set`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/sparkline.rs#L256) | 迁移入口 | [`with_sparkline_bar_set`](src/presentation/indicators.k) |
| [`Sparkline.direction`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/sparkline.rs#L265) | 迁移入口 | [`with_sparkline_direction`](src/presentation/indicators.k) |
| [`Sparkline.marker`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/sparkline.rs#L296) | 接收者匹配 | [`with_marker`](src/presentation/indicators.k) |
| [`SparklineBar.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/sparkline.rs#L332) | 迁移入口 | [`with_sparkline_bar_style`](src/presentation/indicators.k) |
| [`TableCell.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/cell.rs#L78) | 迁移入口 | [`table_cell`](src/presentation/collections.k) |
| [`TableCell.content`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/cell.rs#L111) | 字段 | [`TableCell.content`](src/presentation/collections.k) |
| [`TableCell.column_span`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/cell.rs#L134) | 接收者匹配 | [`with_column_span`](src/presentation/collections.k) |
| [`TableCell.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/cell.rs#L172) | 字段 | [`TableCell.style`](src/presentation/collections.k) |
| [`Row.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/row.rs#L101) | 迁移入口 | [`text_row`](src/presentation/collections.k) |
| [`Row.cells`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/row.rs#L133) | 字段 | [`Row.cells`](src/presentation/collections.k) |
| [`Row.height`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/row.rs#L159) | 字段 | [`Row.height`](src/presentation/collections.k) |
| [`Row.top_margin`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/row.rs#L179) | 字段 | [`Row.top_margin`](src/presentation/collections.k) |
| [`Row.bottom_margin`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/row.rs#L199) | 字段 | [`Row.bottom_margin`](src/presentation/collections.k) |
| [`Row.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/row.rs#L238) | 字段 | [`Row.style`](src/presentation/collections.k) |
| [`TableState.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L71) | 结构构造 | [`TableState`](src/domain/navigation.k) |
| [`TableState.with_offset`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L91) | 字段 | [`TableState.offset`](src/domain/navigation.k) |
| [`TableState.with_selected`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L108) | 字段 | [`TableState.selected`](src/domain/navigation.k) |
| [`TableState.with_selected_column`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L127) | 字段 | [`TableState.selected_column`](src/domain/navigation.k) |
| [`TableState.with_selected_cell`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L146) | 迁移入口 | [`select_cell`](src/domain/navigation.k) |
| [`TableState.offset`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L171) | 字段 | [`TableState.offset`](src/domain/navigation.k) |
| [`TableState.offset_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L185) | 字段 | [`TableState.offset`](src/domain/navigation.k) |
| [`TableState.selected`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L201) | 字段 | [`TableState.selected`](src/domain/navigation.k) |
| [`TableState.selected_column`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L216) | 字段 | [`TableState.selected_column`](src/domain/navigation.k) |
| [`TableState.selected_cell`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L231) | 接收者匹配 | [`selected_cell`](src/domain/navigation.k) |
| [`TableState.selected_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L250) | 字段 | [`TableState.selected`](src/domain/navigation.k) |
| [`TableState.selected_column_mut`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L265) | 字段 | [`TableState.selected_column`](src/domain/navigation.k) |
| [`TableState.select`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L281) | 接收者匹配 | [`select`](src/domain/navigation.k) |
| [`TableState.select_column`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L297) | 接收者匹配 | [`select_column`](src/domain/navigation.k) |
| [`TableState.select_cell`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L312) | 接收者匹配 | [`select_cell`](src/domain/navigation.k) |
| [`TableState.select_next`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L336) | 接收者匹配 | [`select_next`](src/domain/navigation.k) |
| [`TableState.select_next_column`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L353) | 接收者匹配 | [`select_next_column`](src/domain/navigation.k) |
| [`TableState.select_previous`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L371) | 接收者匹配 | [`select_previous`](src/domain/navigation.k) |
| [`TableState.select_previous_column`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L388) | 接收者匹配 | [`select_previous_column`](src/domain/navigation.k) |
| [`TableState.select_first`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L408) | 接收者匹配 | [`select_first`](src/domain/navigation.k) |
| [`TableState.select_first_column`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L424) | 接收者匹配 | [`select_first_column`](src/domain/navigation.k) |
| [`TableState.select_last`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L441) | 接收者匹配 | [`select_last`](src/domain/navigation.k) |
| [`TableState.select_last_column`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L457) | 接收者匹配 | [`select_last_column`](src/domain/navigation.k) |
| [`TableState.scroll_down_by`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L475) | 接收者匹配 | [`scroll_down_by`](src/domain/navigation.k) |
| [`TableState.scroll_up_by`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L494) | 接收者匹配 | [`scroll_up_by`](src/domain/navigation.k) |
| [`TableState.scroll_right_by`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L512) | 接收者匹配 | [`scroll_right_by`](src/domain/navigation.k) |
| [`TableState.scroll_left_by`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table/state.rs#L530) | 接收者匹配 | [`scroll_left_by`](src/domain/navigation.k) |
| [`Table.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs#L324) | 迁移入口 | [`table`](src/presentation/collections.k) |
| [`Table.rows`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs#L366) | 字段 | [`Table.rows`](src/presentation/collections.k) |
| [`Table.header`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs#L392) | 接收者匹配 | [`with_header`](src/presentation/collections.k) |
| [`Table.footer`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs#L415) | 接收者匹配 | [`with_footer`](src/presentation/collections.k) |
| [`Table.widths`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs#L445) | 字段 | [`Table.widths`](src/presentation/collections.k) |
| [`Table.column_spacing`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs#L471) | 字段 | [`Table.column_spacing`](src/presentation/collections.k) |
| [`Table.block`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs#L495) | 迁移入口 | [`with_table_block`](src/presentation/collections.k) |
| [`Table.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs#L538) | 字段 | [`Table.style`](src/presentation/collections.k) |
| [`Table.highlight_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs#L568) | 字段 | [`Table.highlight_style`](src/presentation/collections.k) |
| [`Table.row_highlight_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs#L592) | 迁移入口 | [`with_table_highlight`](src/presentation/collections.k) |
| [`Table.column_highlight_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs#L617) | 接收者匹配 | [`with_column_highlight_style`](src/presentation/collections.k) |
| [`Table.cell_highlight_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs#L642) | 接收者匹配 | [`with_cell_highlight_style`](src/presentation/collections.k) |
| [`Table.highlight_symbol`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs#L662) | 迁移入口 | [`with_table_highlight`](src/presentation/collections.k) |
| [`Table.highlight_spacing`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs#L696) | 迁移入口 | [`with_table_highlight_spacing`](src/presentation/collections.k) |
| [`Table.flex`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs#L725) | 接收者匹配 | [`with_flex`](src/presentation/collections.k) |
| [`Table.scroll_padding`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/table.rs#L746) | 接收者匹配 | [`with_scroll_padding`](src/presentation/collections.k) |
| [`Tabs.new`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/tabs.rs#L130) | 迁移入口 | [`tabs`](src/presentation/indicators.k) |
| [`Tabs.titles`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/tabs.rs#L175) | 字段 | [`Tabs.titles`](src/presentation/indicators.k) |
| [`Tabs.block`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/tabs.rs#L194) | 迁移入口 | [`with_tabs_block`](src/presentation/indicators.k) |
| [`Tabs.select`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/tabs.rs#L222) | 迁移入口 | [`select_tab`](src/presentation/indicators.k) |
| [`Tabs.style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/tabs.rs#L238) | 字段 | [`Tabs.style`](src/presentation/indicators.k) |
| [`Tabs.highlight_style`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/tabs.rs#L252) | 字段 | [`Tabs.highlight_style`](src/presentation/indicators.k) |
| [`Tabs.divider`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/tabs.rs#L277) | 迁移入口 | [`with_tabs_divider`](src/presentation/indicators.k) |
| [`Tabs.padding`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/tabs.rs#L304) | 迁移入口 | [`with_tabs_padding`](src/presentation/indicators.k) |
| [`Tabs.padding_left`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/tabs.rs#L327) | 迁移入口 | [`with_tabs_padding`](src/presentation/indicators.k) |
| [`Tabs.padding_right`](https://github.com/ratatui/ratatui/blob/f71117211185dc0116bbf69f1ae1fb3b2a6b0c0a/ratatui-widgets/src/tabs.rs#L348) | 迁移入口 | [`with_tabs_padding`](src/presentation/indicators.k) |
