# Rust 与 K 之间的终端样式转换

`ktui-style` 用于在迁移过程中保留 Rust 应用已有的终端样式。它独立于 Ratatui 和 K 运行时。K 应用使用 `ktui::style_record` 和 `ktui::style_from_record`，不需要启用 Cargo。转换库只处理样式，Rust 的组件、终端对象和事件循环仍需移植。

在 Rust 应用的 Cargo.toml 中添加本地依赖，按项目目录修改路径。

```toml
[dependencies]
ktui-style = { path = "../ktui/interop", features = ["crossterm"] }
crossterm = "0.29"
```

从 Crossterm 获取一条样式并编码。

```rust
use crossterm::style::{Color, ContentStyle};
use ktui_style::{FromCrossterm, IntoCrossterm, Style};

let native = ContentStyle {
    foreground_color: Some(Color::DarkRed),
    ..Default::default()
};
let bytes = Style::from_crossterm(native).to_bytes();
let restored: ContentStyle = Style::from_bytes(&bytes).unwrap().into_crossterm();
assert_eq!(native, restored);
```

K 端解码后可直接用于控件。下面的函数接收一条完整记录。

```k
import ktui from "..";

fn label(frame: ktui::Frame&, bytes: const u8[:]) -> bool {
    let style,ok = ktui::style_from_record(bytes);
    if !ok { return false; }
    frame.render_widget(ktui::styled_span("Connected",style));
    return true;
}
```

| Cargo feature | Rust 类型或行为 |
| --- | --- |
| anstyle | 支持 AnsiColor、Ansi256Color、RgbColor、Color、Effects 和 Style。按具体颜色类型转换时，类型不匹配返回 TryFromColorError |
| crossterm、crossterm-0-28 | 0.29 或 0.28 的 Color、ContentStyle、Attribute 和 Attributes。移除下划线时处理五种线型 |
| termion | Unix 上 Termion 4 的具名色、AnsiValue、Rgb、Fg、Bg 和 Reset。输出使用 `Fg<ktui_style::Color>` 或 `Bg<ktui_style::Color>` |
| termina | Termina 0.4 的 ColorSpec、SgrAttributes 输出、Intensity、Underline 和 Blink 输入。索引 0 至 15 读回时转换为具名色 |
| termwiz | Termwiz 0.23 的 CellAttributes、ColorAttribute、ColorSpec、AnsiColor、RGB 系列和修饰符输入。ColorAttribute 输出中的具名色按索引读回 |

`anstyle` 无法表达显式重置颜色。输入可能包含重置时，请用 `Color::to_anstyle()` 或 `Style::to_anstyle()` 检查返回的 Option。直接调用 `anstyle::Color::from` 或 `anstyle::Style::from` 遇到重置会和上游一样 panic。转换到 anstyle 时忽略移除修饰符的掩码，快闪和慢闪都变成 BLINK。

记录固定为 16 字节。前景、背景、下划线颜色各占四字节。每个通道的首字节表示种类，0 表示沿用，1 表示显式重置，2 至 17 对应 ANSI 顺序的 16 个具名色，18 后跟索引，19 后跟 R、G、B。未用的字节填零。最后四字节依次是添加与移除的修饰符掩码，各为小端 u16，位定义见 [style.k](../src/domain/style.k)。两端均拒绝长度错误、未知标签、非零保留字节和未知修饰符。后端转换时可能合并同类属性，例如 Crossterm 的 NormalIntensity 同时清除粗体和暗淡。

在 ktui 根目录执行以下命令检查库和跨语言往返。第二条命令需要 POSIX 系统和 [PARITY.md](../PARITY.md) 指定的上游版本。

```sh
cargo test --manifest-path interop/Cargo.toml --all-features
python3 tests/interop.py ../ratatui-reference
```
