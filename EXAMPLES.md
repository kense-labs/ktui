# Ratatui 示例迁移

基线见 [PARITY.md](PARITY.md)。每行给出一项上游应用的运行参数。使用 `k run examples/plot.k -- canvas` 运行带参数的条目，多线程示例需先编译，例如 `k build examples/inline.k -o /tmp/ktui-inline`，然后运行 `/tmp/ktui-inline`。分组程序共用事件循环和构建产物。

`tests/run.sh` 运行内存渲染并断言选定的内容、状态或单元格。所有条目都在 [原生回放](tests/native_pty.py) 或 [应用回放](tests/apps_pty.py) 中启动，检查输出、退出及终端恢复。部分静态示例只检查初始输出和退出。[画面对照](tests/parity.py) 额外调用固定版本的 Rust 示例绘制函数，比较 33 个应用共 4,922 帧，详见[套件和输入](PARITY.md)。每帧逐格比较符号、前景色、背景色和修饰符。天气和 PR 列表使用相同的固定输入。

| 上游应用 | K 文件 | 参数 | 回放或改编范围 |
| --- | --- | --- | --- |
| `advanced-widget-impl` | examples/gallery.k | advanced-widget-impl | 定时器与彩色方块，核对窄屏叠绘和位置 |
| `async-github` | examples/lists.k | async-github | 默认取 GitHub 最新更新的 30 条开放 PR，支持加载中退出、失败重试和 `--offline` |
| `canvas` | examples/plot.k | canvas | 地图、移动图形、九种标记，216 帧对照 |
| `chart` | examples/plot.k | chart | 双信号、固定数据、柱形与折线、暂停，56 帧对照 |
| `color-explorer` | examples/gallery.k | color-explorer | 十组命名色、256 种索引色和灰阶，逐格对照上游示例 |
| `colors-rgb` | examples/gallery.k | colors-rgb | Okhsv 半格动画、尺寸缓存、帧率采样，44 帧对照 |
| `constraint-explorer` | examples/explorer.k | constraint-explorer | 循环选择、增删和编辑约束、间距和重叠、七种 Flex，108 帧对照 |
| `constraints` | examples/constraints.k | 无 | 六类约束、真彩与索引色、标尺和滚动，324 帧对照 |
| `custom-widget` | examples/custom_widget.k | 无 | 三色按钮支持方向键、h/l、空格、悬停与左键，另有 `--counter` 借用状态示例 |
| `demo` | examples/plot.k | demo | 三页仪表盘、实时信号、任务与日志、地图、色板，支持切换图形模式 |
| `demo2` | examples/demo2.k | 无 | 五页、天气、路线、配方与按 d 触发的销毁动画 |
| `flex` | examples/explorer.k | flex | 七种模式、双色板、动态间距、逐行滚动与局部裁剪 |
| `gauge` | examples/explorer.k | gauge | Enter 或空格启动，逐列进度、百分比、浮点比率与 Unicode 分数格，支持两套配色 |
| `hello-world` | examples/gallery.k | hello-world | 单行文本 |
| `hyperlink` | examples/gallery.k | hyperlink | 以两个 ASCII 字符为一组写入 OSC 8，窄屏末尾按剩余宽度裁剪 |
| `inline` | examples/inline.k | 无 | 四个 K 工作线程模拟十次下载，独立接收任务，共享进度通道。完成记录与取消摘要插入上方。支持 `--quick`、q 和 Ctrl+C |
| `inline-resizable` | examples/inline_resizable.k | 无 | 调高、调低、插入、复位，固定计时对照消息与高度进度条 |
| `input-form` | examples/input.k | --form | Tab 切换字段，年龄限制 0 到 130，Enter 输出 JSON，Esc 输出 Canceled |
| `minimal` | examples/gallery.k | minimal | 最小应用 |
| `modifiers` | examples/gallery.k | modifiers | Tab 和方向键切换五种背景，展示 14 行修饰符样本 |
| `mouse-drawing` | examples/plot.k | mouse-drawing | 颜色切换、SGR 按下和拖动、线段插值，150 帧对照 |
| `panic` | examples/errors.k | panic | 两种钩子状态逐格对照。p 在恢复终端后触发 K 运行时中止，h 后按 p 通过异常展开，e 返回普通错误，q 正常退出 |
| `popup` | examples/gallery.k | popup | 打开浮层 |
| `release-header` | examples/gallery.k | release-header | 固定 68×16 视口，分字母渐变标志、版本与边框合并菜单 |
| `scrollbar` | examples/lists.k | scrollbar | 双轴滚动、四种轨道配置、自定义符号和遮罩文本 |
| `table` | examples/lists.k | table | 20 名随机组合的联系人、跨列单元格、行列选择、四色主题。`--offline` 固定数据，`--scroll-columns` 开启横向跟随，按 h 和 l 切换列 |
| `table-detail-tea` | examples/lists.k | table-detail-tea | 按时钟加载、14 种茶及冲泡详情、空列表、失败与重试 |
| `todo-list` | examples/lists.k | todo-list | 选择、详情换行、完成状态、循环模式与索引色回退 |
| `tracing` | examples/errors.k | tracing | 最近十条事件按时间倒序显示，逐格对照。可加 `--log` 追加日志，未接入 Rust tracing |
| `user-input` | examples/input.k | 无 | 编辑模式、插入和删除、中文输入、提交和光标。保留按字素移动和窄屏横向滚动 |
| `volatility-surface` | examples/plot.k | volatility-surface | 25×20 随机噪声曲面、透视旋转、缩放、暂停、六种配色、帧率与重置 |
| `weather` | examples/gallery.k | weather | 每次运行生成 24 个 50 到 89 度的温度值，检查整柱裁剪、温度标签与渐变色 |
| `widget-ref-container` | examples/widget_ref_container.k | 无 | 借用边框、字符串和段落，嵌套叠绘与纵向布局，逐格对照上游示例 |

## 状态管理

运行 `k run examples/state.k -- stateful-widget`，将最后的参数替换为下列任意名字。每个名称都有独立 PTY 场景，检查初始计数、按 n 后的变化和退出。借用和可变性遵循 K 规则，RefCell 场景使用显式引用。

- `immutable-function`、`immutable-consuming`、`immutable-shared-ref`
- `mutable-function`、`mutable-widget`、`nested-mutable-widget`
- `stateful-widget`、`nested-stateful-widget`、`component-trait`
- `widget-with-mutable-ref`、`refcell`
