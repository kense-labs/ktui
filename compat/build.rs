use std::{env, fs, path::PathBuf, process::Command};

fn main() {
    for path in ["bridge.k", "host.c", "../ktui.build", "../src"] {
        println!("cargo:rerun-if-changed={path}");
    }
    for item in fs::read_dir("..").unwrap() {
        let path = item.unwrap().path();
        if path.extension().is_some_and(|s| s == "k") {
            println!("cargo:rerun-if-changed={}", path.display());
        }
    }
    for name in ["K_COMPILER", "K_STDLIB"] {
        println!("cargo:rerun-if-env-changed={name}");
    }
    let out = PathBuf::from(env::var_os("OUT_DIR").unwrap());
    palettes(&out);
    pixels(&out);
    let source = out.join("ktui.c");
    let compiler = env::var_os("K_COMPILER").unwrap_or_else(|| "k".into());
    let status = Command::new(compiler)
        .args(["--standalone", "--header"])
        .arg(out.join("ktui.h"))
        .arg("-o")
        .arg(&source)
        .arg("bridge.k")
        .status()
        .expect("K compiler required to build ktui");
    assert!(status.success(), "K compilation failed");
    cc::Build::new()
        .include(out)
        .file(source)
        .file("host.c")
        .define("k_init", "ktui_runtime_init")
        .define("k_exit", "ktui_runtime_exit")
        .warnings(false)
        .compile("ktui");
}

// palette.k is the single source of RGB values for both language APIs.
// Emit constants at compile time so clients can use them in const styles.
fn palettes(out: &std::path::Path) {
    use std::fmt::Write;
    let source = fs::read_to_string("../src/domain/palette.k").unwrap();
    let mut rust = String::new();
    for family in ["tailwind", "material"] {
        writeln!(rust, "pub mod {family} {{ use crate::style::Color;").unwrap();
        for section in source.split("\nstruct ").skip(1) {
            let (kind, rest) = section.split_once(" {").unwrap();
            if (kind == "Palette") != (family == "tailwind") {
                continue;
            }
            let fields: Vec<_> = rest
                .split_once('}')
                .unwrap()
                .0
                .lines()
                .filter_map(|l| l.trim().strip_suffix(": Color,"))
                .collect();
            writeln!(rust,"#[derive(Clone,Copy,Debug,PartialEq,Eq,Hash)] #[cfg_attr(feature=\"serde\",derive(serde::Serialize,serde::Deserialize))] pub struct {kind} {{").unwrap();
            for field in &fields {
                writeln!(rust, "pub {field}:Color,").unwrap()
            }
            rust.push_str("}\n");
            if family == "material" {
                writeln!(
                    rust,
                    "impl {kind} {{pub const fn from_variants(v:[u32;{}])->Self{{Self{{",
                    fields.len()
                )
                .unwrap();
                for (i, field) in fields.iter().enumerate() {
                    writeln!(rust, "{field}:Color::from_u32(v[{i}]),").unwrap()
                }
                rust.push_str("}}}\n");
            }
        }
        let prefix = format!("\nlet {}_", family.to_uppercase());
        for section in source.split(&prefix).skip(1) {
            let (name, expr) = section
                .split_once(';')
                .unwrap()
                .0
                .split_once(" = ")
                .unwrap();
            let kind = if name.ends_with(": Color") {
                String::new()
            } else {
                format!(": {}", expr.split_whitespace().next().unwrap())
            };
            let expr = expr
                .replace("Color.Rgb { r: ", "Color::Rgb(")
                .replace(", g: ", ",")
                .replace(", b: ", ",")
                .replace(" }", ")");
            writeln!(rust, "pub const {name}{kind} = {expr};").unwrap();
        }
        rust.push_str("}\n");
    }
    fs::write(out.join("palette.rs"), rust).unwrap();
}

// Keep the Rust and K pixel tables sourced from the same codepoints.
fn pixels(out: &std::path::Path) {
    let source = fs::read_to_string("../src/domain/pixels.k").unwrap();
    let mut generated = String::new();
    for (name, len) in [("QUADRANTS", 16), ("SEXTANTS", 64), ("OCTANTS", 256)] {
        let (_, body) = source
            .split_once(&format!("let {name}: u32[{len}] = ["))
            .unwrap();
        let values: Vec<_> = body
            .split_once(']')
            .unwrap()
            .0
            .split(',')
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(|s| {
                char::from_u32(u32::from_str_radix(s.trim_start_matches("0x"), 16).unwrap())
                    .unwrap()
            })
            .collect();
        assert_eq!(values.len(), len);
        generated.push_str(&format!("pub const {name}:[char;{len}]={values:?};\n"));
    }
    fs::write(out.join("pixels.rs"), generated).unwrap();
}
