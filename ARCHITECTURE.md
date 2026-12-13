# ktui 的领域模型和依赖边界

应用通过 `import ktui` 使用统一的 `ktui::` 接口。[包入口](ktui.k) 只组装模块。K 按命名空间解析符号，各层共用同一个命名空间。目录体现职责，独立构建测试检查依赖方向。内部文件路径不作为应用的导入接口。

## 依赖方向

箭头表示源码依赖。表现层与基础设施层可以分别构建。

```text
                  ktui.k
                 /      \
                v        v
          presentation  infrastructure
                 \      /
                  v    v
                application
                     |
                     v
                   domain
```

| 层 | 负责的决策 | 不应承担的职责 |
| --- | --- | --- |
| [领域](src/domain.k) | 约束分配、文本列宽、单元格差异、视口几何、日期、选择和滚动规则 | 读取系统时钟、终端协议、共享缓存、组件外观 |
| [应用](src/application.k) | 布局缓存、会话状态、提交与重试、通过时钟取得当天日期 | 读取控制台、拼接 ANSI、识别具体组件和后端 |
| [表现](src/presentation.k) | 组件、样式组合、内容测量、绘制到 Frame 或 Buffer | 控制终端模式、调用系统时钟、写标准输出 |
| [基础设施](src/infrastructure.k) | 原生终端、输入翻译、ANSI 编码、内存后端、系统日期、样式记录格式 | 决定约束优先级、选择规则和帧提交是否推进历史 |

`examples/` 是使用这些接口的应用。`compat/` 和 `interop/` 是可选外部适配项目，原生 K 包可以独立构建。

## 领域边界

- **布局**。给定 Layout 和 Rect，[solve_layout](src/domain/layout.k) 根据约束、间距和 Flex 计算分区。[领域求解器](src/domain/layout_solver.k) 在固定目标和下界可满足且分母在支持范围内时，用整数累计权重计算边界。固定目标的间隔分摊、越界判定与对齐临界值投影也由领域层负责。其他情况交给原有分配和冲突求解逻辑。`LayoutTies` 属于领域层。默认策略在六种非 Legacy 模式的固定比例布局和加权 SpaceBetween 的临界点考虑双精度投影，Rational 策略保留分数结果。应用层把策略纳入布局缓存的哈希和相等性判断。调用 [split](src/application/layout_cache.k) 可以复用同一输入的结果。关闭缓存不应改变布局。缓存拥有约束和矩形副本，不能保留调用方切片。领域层在选择求解器之前统一处理超出有符号范围的 Min 下界。该转换只作用于非 Legacy 求解过程，不修改调用方约束或应用层缓存键。 [临界点投影](src/domain/layout_between.k)只读取领域约束与矩形。固定目标与 SpaceBetween 加权布局共用换基算法。所有未取整窗格都能放入视口时，Start、End、Center 对内部间隔施加带符号的等式约束。Start 固定首端，End 固定末端，Center 约束两端留白相等。SpaceBetween 约束内部间隔相等，SpaceEvenly 约束全部间隔相等，SpaceAround 要求内部间隔为外侧间隔的两倍。三种模式分别对可增长的间隔设置下界。领域层先用整数余数识别临界点。固定目标可满足时，三种分布式间隔布局保留末尾零长度目标的分数取整位置。若存在需投影的成对临界点，领域层使用绝对坐标初始化矩阵，保留视口原点对双精度舍入的影响。其他零长度目标的两端都跟随起点。一个窗格的两端同时命中临界点意味着其长度为整格。此时仅接受两端相同的位移，避免改变目标长度。单端命中和加权布局沿用逐端点投影。求解矩阵按调用分配，最多处理 12 个窗格。坐标使用固定行，基变量占一行，非基变量占一列。换基时交换对应的符号编号，入基和出基仍按创建顺序打破平局。编号与存储位置分离，缩减矩阵后保留原换基预算，超限时保留分数结果。上游捕获、重放和 Z3 验证只存在于测试中。
- **可选边框**。表现层的 [Block](src/presentation/blocks.k) 统一处理标题位置、内边距和边框。11 个组件共享 render_container 与 inner_if_some，绘制和查询使用同一内容区域。领域层提供 Rect、Padding 和缓冲区，不依赖标题或组件。
- **逐行排版**。领域层的 [LineComposer](src/domain/reflow.k) 读取 Text，按逻辑行复用换行区间数组，用游标恢复后续视觉行。字素切片只在 next_line 的回调中借出。[表现层](src/presentation/paragraph.k) 将 WrappedLine 绘制到 Buffer 或 Frame。段落绘制共用换行算法，未换行段落仍可直接裁剪可见前缀。
- **纯文本转换**。[领域层](src/domain/text_display.k)处理片段、单行、逻辑行和掩码的纯文本表示。应用可以传入写入函数定义业务值的格式。临时字节由转换函数持有，回调可直接绘制借用视图，也可复制到 OwnedText。领域层无需依赖终端或组件。
- **文本所有权**。[OwnedText](src/domain/owned_text.k) 在领域层持有 UTF-8 字节、片段区间、行起点和样式。扩容后通过偏移量创建借用视图，视图仅在回调中使用。领域层的 with_text_window 负责裁剪逻辑行和换算片段下标。表现层按缓冲区可见高度请求视图，复用 Text 绘制路径。组件树借用文档本身，每次绘制重新读取内容。
- **文本与屏幕**。[Buffer](src/domain/buffer.k) 持有单元格和长字素尾部数据，负责跨缓冲区复制与差异计算。组件只通过缓冲区操作写入内容。宽字符的后续单元格、样式与尾部数据必须随同一字素更新。前后帧扫描位置对齐且越过旧字形覆盖范围时，领域层可直接比较单字节符号并提交可打印 ASCII 的变化。遇到宽字符、续格或特殊更新策略时切回通用扫描。领域层只合并行内连续变化、样式完全相同的可打印 ASCII 单元格，保留原有的更新顺序。
- **集合导航**。[ListState 和 TableState](src/domain/navigation.k) 管理选择、偏移和跟随末项。列表与表格从实际内容计算维度后调用 `reconcile`。领域中的 [measured_bounds](src/domain/scrolling.k) 通过测量回调获取内容高度和实际占用高度，无需了解行、边距或具体组件。表格的数据列数和布局列数可以不同，分别约束所选列与水平偏移。
- **日历**。[Date 与 CalendarEventStore](src/domain/calendar.k) 表达日期运算与事件样式。[add_today_with](src/application/calendar.k) 从传入的时钟取得日期，失败时保持事件集合不变。默认 [add_today](src/infrastructure/clock.k) 绑定本地时钟。[Monthly](src/presentation/calendar.k) 只使用传入的日期和事件。
- **终端会话**。[Terminal](src/application/terminal.k) 管理当前缓冲区、已提交缓冲区、待提交光标和帧编号。[Frame](src/domain/frame.k) 借用当前绘制数据。提交成功后才能推进已完成帧，后端拒绝时保留上次提交的内容和光标，下一次提交重绘。

## 输入捕获与会话边界

应用层的 [Terminal](src/application/terminal.k) 保存当前捕获选项，并用 `InputCapture` 记录外层会话设置。[原生终端](src/infrastructure/terminal.k) 成功写入控制序列后才发布新设置。内存终端仅更新自身状态。嵌套会话按后进先出顺序恢复鼠标、移动、焦点和括号粘贴模式，以及光标可见性和可见光标位置。只有切入备用屏幕的会话负责切回主屏幕。固定视口和行内视口也会传递当前屏幕状态。内层退出后，基础设施层在外层下次原生提交前将差量基线标记为无效，内存绘制和取消的绘制不会消耗该请求。

[输入适配器](src/infrastructure/input.k) 由单个标准输入读取者使用。每次轮询将当前捕获选项传给 [C 适配器](src/infrastructure/native.c)。POSIX 先解析完整报告，Windows 在组合 UTF-16 代理对之前过滤记录。两者都沿用本次轮询的截止时间。[领域事件](src/domain/event.k) 保持独立于终端协议。

POSIX 光标查询和事件轮询共用基础设施层的输入队列。查询只读取新到的数据，通过解码器状态和已排队的字节恢复括号粘贴边界。每次读取前先保留队列空间。只移除有效的光标回复，保留同一批次内的前后输入。队列从 1 KiB 开始，满时按逻辑顺序复制到两倍容量的存储中。读空或退出最外层原始模式时释放扩展存储。应用层和领域层无需管理这些字节。

## 帧提交与后端扩展

1. 应用在 [try_submit](src/application/submission.k) 中通过 `Measure` 获取屏幕尺寸，再将 Frame 交给绘制回调。绘制失败就结束本次尝试。
2. 应用层生成 FramePlan，确定视口、清理范围和光标可见性。编码回调 `Encode` 只取得输出缓冲区、计划值和只读差异切片。
3. `Present` 同步接收 BackendFrame。后端在回调返回前消耗借用数据，只有完整接收后才返回成功。已有公开接口保留 `BackendFrame.ansi` 字段，默认由 [ANSI 编码器](src/infrastructure/ansi.k) 填充。
4. 逐格后端通过 `draw_cells_to` 接收 FramePlan 和 CellStream。应用层通过 `try_each_update` 提供逐格更新，通过 `try_each_run` 提供只读连续切片和逐格回调。两者共用领域层的 `scan_changes`，任一回调失败就停止。应用层检查是否完整遍历一次，包含零差异帧。基础设施层的 ANSI 编码器每段只检查一次定位和样式，在同一遍历中生成输出，保留一次写出整帧字节的行为。`draw_to` 仍提供完整数组和 ANSI 字节。
5. `apply_with_cursor` 统一处理失败回滚。写入失败可能已经改变物理屏幕，因此旧帧内容仍可查询，但不再作为有效的差异基线。单独使用 `flush_with` 只提交输出，不交换缓冲区。使用 `apply_buffer_with` 或绘制接口才会推进帧编号。

逐格提交时，应用层为本次调用创建 `BufferEdits`。领域层扫描器在检查变化的同时，最多记录 128 个单元格位置。只有扫描完整结束且记录覆盖全部变化，才允许增量复制。样式重置等不改变终端输出的更新也必须进入已提交帧。需要通用字形扫描、长字素尾部、重绘或超过容量时改为复制整个缓冲区。应用层在后端接受后才复制内容并更新帧号。手动 `flush` 不保留记录，随后显式 `swap_buffers` 仍复制调用时的完整内容。

[应用层测试](tests/layer_application.k) 使用固定时钟、单字节编码器和第一次拒绝写入的接收器，无需终端。接入现有 ANSI 兼容设备可参照 [自定义后端示例](tests/custom_backend.k)。内存后端见 [memory.k](src/infrastructure/memory.k)。

## 修改与验证

新增模块时将其列入所属层的入口文件。叶模块只按需引用标准数学库。领域规则变化先添加不依赖外设的测试，再补充组件快照或真实终端交互。修改生成数据时同步检查 `tools/` 中的输出位置。

```sh
python3 tests/architecture.py
./tests/run.sh
python3 tests/native_pty.py
python3 tests/apps_pty.py
```

[架构检查](tests/architecture.py) 已接入 `tests/run.sh`。它检查模块归属、导入方向、原生接口位置、领域层全局可变状态及部分跨层符号引用，并按依赖闭包创建四个独立临时包。前三个包不复制 C 驱动，基础设施包不包含表现层。每个包编译并运行独立场景。直接调用检查基于源码扫描，无法穷举所有泛型实例或动态回调。完整行为对照和形式化验证见 [PARITY.md](PARITY.md)。
