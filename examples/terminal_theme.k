namespace terminal_theme;

fn true_color(program: const u8[:], version: const u8[:]) -> bool {
    if program != "Apple_Terminal" { return true; }
    var build = 0;
    for c in version {
        if c == '.' { break; }
        if c < '0' || c > '9' { return false; }
        build = build * 10 + c - '0';
        if build > 4294967295 { return false; }
    }
    return build >= 465;
}
