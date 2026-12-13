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
    branding(&out);
    world(&out);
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
    let source = fs::read_to_string("../src/domain/palette.k")
        .expect("missing ../src/domain/palette.k");
    let mut rust = String::new();
    for family in ["tailwind", "material"] {
        writeln!(rust, "pub mod {family} {{ use crate::style::Color;").unwrap();
        for section in source.split("\nstruct ").skip(1) {
            let (kind, rest) = section
                .split_once(" {")
                .expect("palette.k struct header format changed");
            if (kind == "Palette") != (family == "tailwind") {
                continue;
            }
            let fields: Vec<_> = rest
                .split_once('}')
                .expect("palette.k struct missing closing brace")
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
                .expect("palette.k constant missing semicolon")
                .0
                .split_once(" = ")
                .expect("palette.k constant missing ' = '");
            let kind = if name.ends_with(": Color") {
                String::new()
            } else {
                format!(
                    ": {}",
                    expr.split_whitespace()
                        .next()
                        .expect("palette.k constant missing struct name")
                )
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
    fs::write(out.join("palette.rs"), rust).expect("failed to write palette.rs");
}

// Keep the Rust and K pixel tables sourced from the same codepoints.
fn pixels(out: &std::path::Path) {
    let source = fs::read_to_string("../src/domain/pixels.k")
        .expect("missing ../src/domain/pixels.k");
    let mut generated = String::new();
    for (name, len) in [("QUADRANTS", 16), ("SEXTANTS", 64), ("OCTANTS", 256)] {
        let (_, body) = source
            .split_once(&format!("let {name}: u32[{len}] = ["))
            .unwrap_or_else(|| panic!("pixels.k missing table {name}[{len}]"));
        let values: Vec<_> = body
            .split_once(']')
            .expect("pixels.k table missing closing bracket")
            .0
            .split(',')
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(|s| {
                let code = u32::from_str_radix(s.trim_start_matches("0x"), 16)
                    .unwrap_or_else(|e| panic!("pixels.k invalid hex {s}: {e}"));
                char::from_u32(code)
                    .unwrap_or_else(|| panic!("pixels.k invalid Unicode scalar {s}"))
            })
            .collect();
        assert_eq!(values.len(), len, "pixels.k {name} length mismatch");
        generated.push_str(&format!("pub const {name}:[char;{len}]={values:?};\n"));
    }
    fs::write(out.join("pixels.rs"), generated).expect("failed to write pixels.rs");
}

// Share the logo and mascot artwork with K's presentation data.
fn branding(out: &std::path::Path) {
    let source = fs::read_to_string("../src/presentation/branding_data.k")
        .expect("missing ../src/presentation/branding_data.k");
    let extract = |name: &str| {
        let (_, rest) = source
            .split_once(&format!("let {name} = \""))
            .unwrap_or_else(|| panic!("branding_data.k missing string {name}"));
        rest.split_once("\";")
            .unwrap_or_else(|| panic!("branding_data.k unterminated string {name}"))
            .0
    };
    let tiny = extract("TINY_LOGO").replace("\\n", "\n");
    let small = extract("SMALL_LOGO").replace("\\n", "\n");
    let (_, rows_body) = source
        .split_once("let MASCOT_ROWS: const u8[:][32] = [")
        .expect("branding_data.k missing MASCOT_ROWS[32]");
    let rows: Vec<_> = rows_body
        .split_once(']')
        .expect("branding_data.k MASCOT_ROWS missing closing bracket")
        .0
        .lines()
        .filter_map(|line| {
            let trimmed = line.trim().trim_end_matches(',');
            trimmed.strip_prefix('"')?.strip_suffix('"')
        })
        .collect();
    assert_eq!(rows.len(), 32, "branding_data.k MASCOT_ROWS count mismatch");
    let generated = format!(
        "const TINY_LOGO: &str = {tiny:?};\nconst SMALL_LOGO: &str = {small:?};\nconst MASCOT_ROWS: [&str; 32] = {rows:?};\n"
    );
    fs::write(out.join("branding.rs"), generated).expect("failed to write branding.rs");
}

// Share the world map coastline coordinates with K's presentation data.
fn world(out: &std::path::Path) {
    use std::fmt::Write;
    let source = fs::read_to_string("../src/presentation/world_data.k")
        .expect("missing ../src/presentation/world_data.k");
    let mut generated = String::new();
    for (name, len) in [("WORLD_HIGH_RESOLUTION", 5125), ("WORLD_LOW_RESOLUTION", 1166)] {
        let (_, rest) = source
            .split_once(&format!("let {name}: DataPoint[{len}] = ["))
            .unwrap_or_else(|| panic!("world_data.k missing table {name}[{len}]"));
        let body = rest
            .split_once("];")
            .unwrap_or_else(|| panic!("world_data.k {name} missing closing bracket"))
            .0;
        let mut count = 0usize;
        writeln!(generated, "const {name}: [(f64, f64); {len}] = [").unwrap();
        for line in body.lines() {
            let trimmed = line.trim();
            if let Some(inner) = trimmed
                .strip_prefix("DataPoint { ")
                .and_then(|s| s.strip_suffix(" },").or_else(|| s.strip_suffix(" }")))
            {
                writeln!(generated, "    ({inner}),").unwrap();
                count += 1;
            }
        }
        assert_eq!(count, len, "world_data.k {name} length mismatch");
        writeln!(generated, "];").unwrap();
    }
    fs::write(out.join("world.rs"), generated).expect("failed to write world.rs");
}
