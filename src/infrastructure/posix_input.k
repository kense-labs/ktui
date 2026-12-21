// Pure-K POSIX terminal input ring buffer, cursor-reply scanner and VT/CSI/Kitty/UTF-8/paste decoder.
namespace ktui;

extern fn native_monotonic_ms() -> i64 = "ktui_native_monotonic_ms";
extern fn native_raw_generation() -> i64 = "ktui_native_raw_generation";
extern fn native_raw_size(width: i32&, height: i32&) = "ktui_native_raw_size";
extern fn native_read_raw(out: u8[:], timeout_ms: i32) -> i32 = "ktui_native_read_raw";

let POSIX_RING_INLINE:       i64 = 1024;
let POSIX_RING_DEFAULT_MAX:  i64 = 67108864;
let POSIX_PASTE_DEFAULT_MAX: i64 = 16777216;
let POSIX_KEY_PAD:           u8  = 4;
let POSIX_KEY_CAPS:          u8  = 8;
let POSIX_KEY_NUM:           u8  = 16;

enum PosixState { Idle, Esc, Ss3, Csi, X10, Utf8, Paste }
enum PosixStep { NeedMore, Emitted, Error }

struct PosixOutcome {
    status:    PosixStep = PosixStep.NeedMore,
    kind:      i32       = 0,
    code:      u32       = 0,
    value:     u32       = 0,
    modifiers: u8        = 0,
    detail:    u8        = 0,
    x:         u16       = 0,
    y:         u16       = 0,
}

struct PasteScan {
    pasting: bool = false,
    matched: i64  = 0,
}

struct CursorScan {
    paste: PasteScan = PasteScan { .. },
    len:   i64       = 0,
    row:   i64       = 0,
    part:  i64       = 0,
}

// Owns all POSIX input state across poll/query boundaries without C heap allocations.
// Never shrinks dynamic builders in place so callers holding borrowed slices satisfy K §5.1.
root struct PosixInput {
    ring_buf:        u8[>..]    = [],
    ring_cap:        i64        = 0,
    ring_head:       i64        = 0,
    ring_len:        i64        = 0,
    ring_limit:      i64        = 0,
    state:           PosixState = PosixState.Idle,
    ambiguous_until: i64        = 0,
    params:          u8[64]     = [0; 64],
    param_len:       i64        = 0,
    first:           u8         = 0,
    mods:            u8         = 0,
    remaining:       i64        = 0,
    scalar:          u32        = 0,
    paste:           u8[>..]    = [],
    paste_len:       i64        = 0,
    paste_limit:     i64        = 0,
    last_width:      i64        = -1,
    last_height:     i64        = -1,
    last_raw_gen:    i64        = 0,
}

var posix_input = PosixInput { .. };

fn posix_monotonic_ms() -> i64 { native_monotonic_ms() }

fn posix_ring_ensure(s: PosixInput&) {
    if s.ring_cap == 0 { s.ring_cap = POSIX_RING_INLINE; }
    while s.ring_buf.len < s.ring_cap { s.ring_buf.push(0); }
}

fn posix_ring_clear(s: PosixInput&) {
    s.ring_cap = POSIX_RING_INLINE;
    s.ring_head = 0;
    s.ring_len = 0;
    posix_ring_ensure(s);
}

fn posix_reset_decoder(s: PosixInput&) {
    s.state = PosixState.Idle;
    s.ambiguous_until = 0;
    s.param_len = 0;
    s.first = 0;
    s.mods = 0;
    s.remaining = 0;
    s.scalar = 0;
    s.paste_len = 0;
}

fn posix_reset_all(s: PosixInput&) {
    posix_reset_decoder(s);
    posix_ring_clear(s);
    s.last_width = -1;
    s.last_height = -1;
}

fn posix_sync_raw(s: PosixInput&) {
    let gen = native_raw_generation();
    if gen != s.last_raw_gen {
        s.last_raw_gen = gen;
        posix_reset_all(s);
        var w: i32 = -1;
        var h: i32 = -1;
        native_raw_size(w, h);
        s.last_width = w;
        s.last_height = h;
    }
}

// Reserve space before reading from the descriptor. A failed growth leaves
// the existing ring contents and unread stream untouched.
fn posix_ring_room(s: PosixInput&) -> bool {
    posix_ring_ensure(s);
    let cap = s.ring_cap;
    if s.ring_len < cap { return true; }
    let limit = if s.ring_limit > 0 { s.ring_limit } else { POSIX_RING_DEFAULT_MAX };
    if cap > limit / 2 { return false; }
    let next_cap = cap * 2;
    var linear: u8[>..] = [];
    linear.resize(cap, 0);
    let first = cap - s.ring_head;
    for i in first { linear[i] = s.ring_buf[s.ring_head + i]; }
    for i in s.ring_head { linear[first + i] = s.ring_buf[i]; }
    while s.ring_buf.len < next_cap { s.ring_buf.push(0); }
    for i in cap { s.ring_buf[i] = linear[i]; }
    s.ring_cap = next_cap;
    s.ring_head = 0;
    return true;
}

fn posix_ring_append(s: PosixInput&, bytes: const u8[:]) -> bool {
    posix_ring_ensure(s);
    let cap = s.ring_cap;
    if bytes.len > cap - s.ring_len { return false; }
    if bytes.len == 0 { return true; }
    let tail = (s.ring_head + s.ring_len) % cap;
    let first = if cap - tail < bytes.len { cap - tail } else { bytes.len };
    for i in first { s.ring_buf[tail + i] = bytes[i]; }
    for i in first..bytes.len { s.ring_buf[i - first] = bytes[i]; }
    s.ring_len += bytes.len;
    return true;
}

fn posix_ring_prepend(s: PosixInput&, byte: u8) -> bool {
    posix_ring_ensure(s);
    let cap = s.ring_cap;
    if s.ring_len >= cap { return false; }
    s.ring_head = if s.ring_head > 0 { s.ring_head - 1 } else { cap - 1 };
    s.ring_buf[s.ring_head] = byte;
    s.ring_len++;
    return true;
}

fn posix_ring_pop(s: PosixInput&) -> u8, bool {
    if s.ring_len == 0 { return 0, false; }
    let cap = s.ring_cap;
    let byte = s.ring_buf[s.ring_head];
    s.ring_head++;
    if s.ring_head == cap { s.ring_head = 0; }
    s.ring_len--;
    if s.ring_len == 0 && cap > POSIX_RING_INLINE { posix_ring_clear(s); }
    return byte, true;
}

// Follow paste delimiters without advancing the event decoder. A delimiter
// can span a previous poll, buffered input and the new cursor query.
fn posix_scan_marker(scan: PasteScan&, byte: u8) {
    let marker = if scan.pasting { "\x1b[201~" } else { "\x1b[200~" };
    if byte != marker[scan.matched] {
        scan.matched = if byte == 0x1B { 1 } else { 0 };
    } else {
        scan.matched++;
        if scan.matched == 6 {
            scan.pasting = !scan.pasting;
            scan.matched = 0;
        }
    }
}

fn posix_buffered_paste(s: const PosixInput&) -> PasteScan {
    var scan = PasteScan { .. };
    match s.state {
        Paste => {
            scan.pasting = true;
            let n = s.paste_len;
            let start = if n > 5 { n - 5 } else { 0 };
            for i in start..n { posix_scan_marker(scan, s.paste[i]); }
        },
        Esc => { scan.matched = 1; },
        Csi => {
            if s.param_len <= 3 {
                let prefix = "200";
                var same = true;
                for i in s.param_len {
                    if s.params[i] != prefix[i] { same = false; break; }
                }
                if same { scan.matched = 2 + s.param_len; }
            }
        },
        _ => {},
    }
    let cap = s.ring_cap;
    if cap > 0 {
        for i in s.ring_len {
            posix_scan_marker(scan, s.ring_buf[(s.ring_head + i) % cap]);
        }
    }
    return scan;
}

// Return the length of a complete one-based report, including the final 'R'.
// The public Position uses zero-based u16 coordinates.
fn posix_scan_cursor(scan: CursorScan&, byte: u8) -> i64 {
    posix_scan_marker(scan.paste, byte);
    if scan.paste.pasting {
        scan.len = 0;
    } else if byte == 0x1B {
        scan.len = 1;
        scan.row = 0;
        scan.part = 0;
    } else if scan.len == 1 && byte == '[' {
        scan.len++;
    } else if scan.len >= 2 && byte == 'R' && scan.row > 0 && scan.part > 0 {
        return scan.len + 1;
    } else if scan.len >= 2 && scan.len < 66 && byte == ';' && scan.row == 0 && scan.part > 0 {
        scan.row = scan.part;
        scan.part = 0;
        scan.len++;
    } else if scan.len >= 2 && scan.len < 66 && byte >= '0' && byte <= '9' {
        scan.part = scan.part * 10 + (byte - '0');
        scan.len = if scan.part <= 65536 { scan.len + 1 } else { 0 };
    } else {
        scan.len = 0;
    }
    return 0;
}

fn posix_cursor_position_with<Write, Read, Now>(s: PosixInput&) -> Position, bool {
    if !posix_ring_room(s) { return Position { .. }, false; }
    if !Write("\x1b[6n") { return Position { .. }, false; }
    let deadline = Now() + 500;
    var scan = CursorScan { paste: posix_buffered_paste(s), .. };
    var chunk: u8[1024] = [0; 1024];
    loop {
        if !posix_ring_room(s) { return Position { .. }, false; }
        let room = s.ring_cap - s.ring_len;
        let left = deadline - Now();
        if left <= 0 { return Position { .. }, false; }
        let want = if room < POSIX_RING_INLINE { room } else { POSIX_RING_INLINE };
        let timeout: i32 = if left > 2147483647 { 2147483647 } else { left as i32 };
        let n = Read(chunk[..want], timeout);
        if n <= 0 { return Position { .. }, false; }
        for i in n {
            let report = posix_scan_cursor(scan, chunk[i]);
            if report == 0 { continue; }
            // Only the report is removed. It may start in an earlier block,
            // and this read may already contain the next event.
            if !posix_ring_append(s, chunk[..(i + 1)]) { return Position { .. }, false; }
            s.ring_len -= report;
            if !posix_ring_append(s, chunk[(i + 1)..n]) { return Position { .. }, false; }
            if s.ring_len == 0 { posix_ring_clear(s); }
            return Position { x: (scan.part - 1) as u16, y: (scan.row - 1) as u16 }, true;
        }
        if !posix_ring_append(s, chunk[..n]) { return Position { .. }, false; }
    }
}

fn posix_modifiers_from_csi(parameter: i64) -> u8 {
    let encoded = if parameter > 0 { parameter - 1 } else { 0 };
    var result: u8 = 0;
    if (encoded & 1) != 0 { result |= 1; }
    if (encoded & 2) != 0 { result |= 4; }
    if (encoded & 4) != 0 { result |= 2; }
    if (encoded & 8) != 0 { result |= 8; }
    if (encoded & 16) != 0 { result |= 16; }
    if (encoded & 32) != 0 { result |= 32; }
    return result;
}

fn posix_key_state(parameter: i64) -> u8 {
    let mask = if parameter > 0 { parameter - 1 } else { 0 };
    var state: u8 = 0;
    if (mask & 64) != 0 { state |= POSIX_KEY_CAPS; }
    if (mask & 128) != 0 { state |= POSIX_KEY_NUM; }
    return state;
}

fn posix_parse_decimal(params: const u8[:], at: i64&, fallback: i64) -> i64 {
    var value = 0;
    var found = false;
    while at < params.len && params[at] >= '0' && params[at] <= '9' {
        found = true;
        if value < 10000000 { value = value * 10 + (params[at] - '0'); }
        at++;
    }
    return if found { value } else { fallback };
}

fn posix_emit_key(code: u32, value: u32, modifiers: u8, detail: u8) -> PosixOutcome {
    PosixOutcome {
        status:    PosixStep.Emitted, kind: 0, code: code, value: value,
        modifiers: modifiers, detail: detail, ..
    }
}

fn posix_xterm_button(button: i64) -> u32 {
    if button == 0 { return 0; }
    if button == 1 { return 2; }
    if button == 2 { return 1; }
    return 255;
}

fn posix_emit_mouse(buttons: i64, px: i64, py: i64, pressed: bool) -> PosixOutcome {
    if (buttons & 128) != 0 { return PosixOutcome { .. }; }
    var cx = if px > 0 { px - 1 } else { 0 };
    var cy = if py > 0 { py - 1 } else { 0 };
    if cx > 65535 { cx = 65535; }
    if cy > 65535 { cy = 65535; }
    var mods: u8 = 0;
    if (buttons & 4) != 0 { mods |= 1; }
    if (buttons & 8) != 0 { mods |= 4; }
    if (buttons & 16) != 0 { mods |= 2; }
    let button = buttons & 3;
    var detail: u8  = 0;
    var value:  u32 = 255;
    if (buttons & 64) != 0 {
        detail = if button == 0 { 5 } else if button == 1 { 4 } else if button == 2 { 6 } else { 7 };
    } else if (buttons & 32) != 0 {
        detail = if button == 3 { 3 } else { 2 };
        value = posix_xterm_button(button);
    } else {
        detail = if !pressed || button == 3 { 1 } else { 0 };
        value = posix_xterm_button(button);
    }
    return PosixOutcome {
        status: PosixStep.Emitted, kind: 1, value: value, modifiers: mods,
        detail: detail, x: cx as u16, y: cy as u16, ..
    };
}

fn posix_functional_key(key: i64) -> u32, u32 {
    match key {
        13 => { return 1, 0; },
        9 => { return 10, 0; },
        27 => { return 16, 0; },
        127 => { return 0, 0; },
        57348 => { return 13, 0; },
        57349 => { return 12, 0; },
        57350 => { return 2, 0; },
        57351 => { return 3, 0; },
        57352 => { return 4, 0; },
        57353 => { return 5, 0; },
        57354 => { return 8, 0; },
        57355 => { return 9, 0; },
        57356 => { return 6, 0; },
        57357 => { return 7, 0; },
        57358 => { return 17, 0; },
        57359 => { return 18, 0; },
        57360 => { return 19, 0; },
        57361 => { return 20, 0; },
        57362 => { return 21, 0; },
        57363 => { return 22, 0; },
        57414 => { return 1, 0; },
        57427 => { return 23, 0; },
        _ => {},
    }
    if key >= 57364 && key <= 57398 { return 14, (key - 57363) as u32; }
    if key >= 57399 && key <= 57416 {
        let keypad = "0123456789./*-+\r=,";
        return 24, keypad[key - 57399];
    }
    if key >= 57417 && key <= 57426 {
        let nav = [2, 3, 4, 5, 8, 9, 6, 7, 13, 12];
        return nav[key - 57417] as u32, 0;
    }
    if key >= 57428 && key <= 57440 { return 25, (key - 57428) as u32; }
    if key >= 57441 && key <= 57454 { return 26, (key - 57441) as u32; }
    return 24, key as u32;
}

fn posix_modifier_key_mask(modifier: u32) -> u8 {
    if modifier < 12 { return (1 << (modifier % 6)) as u8; }
    return 0;
}

fn posix_is_scalar(key: i64) -> bool {
    key >= 0 && key <= 0x10FFFF && !(key >= 0xD800 && key <= 0xDFFF)
}

fn posix_parse_csi(final: u8, params: const u8[:]) -> PosixOutcome {
    let len = params.len;
    if len == 0 && final == 'I' { return PosixOutcome { status: PosixStep.Emitted, kind: 3, .. }; }
    if len == 0 && final == 'O' { return PosixOutcome { status: PosixStep.Emitted, kind: 4, .. }; }
    if len >= 1 && params[0] == '<' && (final == 'M' || final == 'm') {
        var at = 1;
        let buttons = posix_parse_decimal(params, at, 0);
        if at < len && params[at] == ';' { at++; }
        let px = posix_parse_decimal(params, at, 1);
        if at < len && params[at] == ';' { at++; }
        let py = posix_parse_decimal(params, at, 1);
        return posix_emit_mouse(buttons, px, py, final == 'M');
    }
    var at = 0;
    var first = posix_parse_decimal(params, at, 1);
    // Private CSI replies (including the keyboard mode report) are not keys.
    if final == 'u' && at == 0 { return PosixOutcome { .. }; }
    var second = 1;
    var second_start = -1;
    var second_end = len;
    for i in len {
        if params[i] == ';' {
            if second_start < 0 {
                second_start = i + 1;
                at = second_start;
                second = posix_parse_decimal(params, at, 1);
            } else {
                second_end = i;
                break;
            }
        }
    }
    var mods = posix_modifiers_from_csi(second);
    var key_detail: u8 = 0;
    if second_start >= 0 {
        for i in second_start..(second_end - 1) {
            if params[i] == ':' {
                if params[i + 1] == '2' { key_detail = 1; }
                if params[i + 1] == '3' { key_detail = 2; }
                break;
            }
        }
    }
    key_detail |= posix_key_state(second);
    var mapped:    u32 = 15;
    var key_value: u32 = 0;
    if final == 'u' || (final == '~' && first == 27) {
        if final == '~' {
            var part = 0;
            for i in len {
                if params[i] == ';' {
                    part++;
                    if part == 2 {
                        at = i + 1;
                        first = posix_parse_decimal(params, at, -1);
                        break;
                    }
                }
            }
            if part < 2 { return PosixOutcome { .. }; }
        }
        if !posix_is_scalar(first) { return PosixOutcome { .. }; }
        if final == '~' && first >= 32 && first != 127 {
            // modifyOtherKeys carries a character, including private-use text.
            mapped = 24;
            key_value = first as u32;
        } else {
            let m, v = posix_functional_key(first);
            mapped = m;
            key_value = v;
            if first >= 57399 && first <= 57427 { key_detail |= POSIX_KEY_PAD; }
            if mapped == 26 { mods |= posix_modifier_key_mask(key_value); }
            if mapped == 10 && (mods & 1) != 0 { mapped = 11; }
        }
        return posix_emit_key(mapped, key_value, mods, key_detail);
    }
    match final {
        'A' => { mapped = 4; },
        'B' => { mapped = 5; },
        'C' => { mapped = 3; },
        'D' => { mapped = 2; },
        'H' => { mapped = 6; },
        'F' => { mapped = 7; },
        'Z' => { mapped = 11; mods |= 1; },
        'E' => { mapped = 23; key_detail |= POSIX_KEY_PAD; },
        'P' => { mapped = 14; key_value = 1; },
        'Q' => { mapped = 14; key_value = 2; },
        'R' => {
            if len > 0 && first != 1 { return PosixOutcome { .. }; }
            mapped = 14;
            key_value = 3;
        },
        'S' => { mapped = 14; key_value = 4; },
        '~' => {
            match first {
                1 => { mapped = 6; },
                7 => { mapped = 6; },
                2 => { mapped = 13; },
                3 => { mapped = 12; },
                4 => { mapped = 7; },
                8 => { mapped = 7; },
                5 => { mapped = 8; },
                6 => { mapped = 9; },
                _ => {
                    if first >= 11 && first <= 15 { mapped = 14; key_value = (first - 10) as u32; }
                    else if first >= 17 && first <= 21 { mapped = 14; key_value = (first - 11) as u32; }
                    else if first >= 23 && first <= 24 { mapped = 14; key_value = (first - 12) as u32; }
                },
            }
            if mapped == 15 { return PosixOutcome { .. }; }
        },
        _ => { return PosixOutcome { .. }; },
    }
    return posix_emit_key(mapped, key_value, mods, key_detail);
}

fn posix_emit_plain_byte(byte: u8, extra_mods: u8) -> PosixOutcome {
    if byte == '\r' || byte == '\n' { return posix_emit_key(1, 0, extra_mods, 0); }
    if byte == 0x7F || byte == 8 { return posix_emit_key(0, 0, extra_mods, 0); }
    if byte == '\t' { return posix_emit_key(10, 0, extra_mods, 0); }
    if byte == 0x1B { return posix_emit_key(16, 0, extra_mods, 0); }
    if byte == 0 { return posix_emit_key(24, ' ', 2 | extra_mods, 0); }
    if byte >= 1 && byte <= 26 { return posix_emit_key(24, ('a' as u32) + byte - 1, 2 | extra_mods, 0); }
    if byte >= 0x1C && byte <= 0x1F {
        let ctrl_syms: u32[4] = ['\\', ']', '^', '_'];
        return posix_emit_key(24, ctrl_syms[byte - 0x1C], 2 | extra_mods, 0);
    }
    let ch: u32 = if byte < 0x80 { byte } else { 0xFFFD };
    return posix_emit_key(24, ch, extra_mods, 0);
}

fn posix_feed_paste(s: PosixInput&, byte: u8, paste_out: u8[>..]&) -> PosixOutcome {
    let limit = if s.paste_limit > 0 { s.paste_limit } else { POSIX_PASTE_DEFAULT_MAX };
    if s.paste_len >= limit + 6 { return PosixOutcome { status: PosixStep.Error, .. }; }
    if s.paste_len < s.paste.len { s.paste[s.paste_len] = byte; }
    else { s.paste.push(byte); }
    s.paste_len++;
    let end = "\x1b[201~";
    if byte != '~' || s.paste_len < 6 { return PosixOutcome { .. }; }
    let len = s.paste_len - 6;
    for i in 6 {
        if s.paste[len + i] != end[i] { return PosixOutcome { .. }; }
    }
    if len > 0 { paste_out.append(s.paste[..len]); }
    posix_reset_decoder(s);
    return PosixOutcome { status: PosixStep.Emitted, kind: 5, .. };
}

fn posix_feed_byte(s: PosixInput&, byte: u8, now_ms: i64, paste_out: u8[>..]&) -> PosixOutcome {
    var mods: u8 = 0;
    match s.state {
        Paste => { return posix_feed_paste(s, byte, paste_out); },
        Utf8 => {
            let first = s.first;
            let invalid = (byte & 0xC0) != 0x80 || (first == 0xE0 && byte < 0xA0) ||
                (first == 0xED && byte > 0x9F) || (first == 0xF0 && byte < 0x90) ||
                (first == 0xF4 && byte > 0x8F);
            if invalid {
                if !posix_ring_prepend(s, byte) {
                    return PosixOutcome { status: PosixStep.Error, .. };
                }
                s.scalar = 0xFFFD;
            } else {
                s.first = 0;
                s.scalar = (s.scalar << 6) | (byte & 0x3F);
                s.remaining--;
                if s.remaining > 0 { return PosixOutcome { .. }; }
            }
            s.state = PosixState.Idle;
            return posix_emit_key(24, s.scalar, s.mods, 0);
        },
        X10 => {
            s.params[s.param_len] = byte;
            s.param_len++;
            if s.param_len < 3 { return PosixOutcome { .. }; }
            s.state = PosixState.Idle;
            if s.params[0] < 32 { return PosixOutcome { .. }; }
            return posix_emit_mouse((s.params[0] as i64) - 32, (s.params[1] as i64) - 32,
                (s.params[2] as i64) - 32, true);
        },
        Csi => {
            let len = s.param_len;
            if byte == 0x1B {
                s.state = PosixState.Esc;
                s.ambiguous_until = now_ms + 30;
                if len > 0 { return PosixOutcome { .. }; }
                return posix_emit_key(24, '[', 4, 0);
            }
            if byte < 0x40 || byte > 0x7E {
                if len < 64 { s.params[len] = byte; }
                if len <= 64 { s.param_len++; }
                s.ambiguous_until = 0;
                return PosixOutcome { .. };
            }
            s.state = PosixState.Idle;
            s.ambiguous_until = 0;
            if len > 64 { return PosixOutcome { .. }; }
            if byte == 'M' && len == 0 {
                s.state = PosixState.X10;
                s.param_len = 0;
                return PosixOutcome { .. };
            }
            if byte == '~' && len == 3 && s.params[0] == '2' && s.params[1] == '0' && s.params[2] == '0' {
                s.state = PosixState.Paste;
                return PosixOutcome { .. };
            }
            return posix_parse_csi(byte, s.params[..len]);
        },
        Ss3 => {
            let len = s.param_len;
            if byte == 0x1B {
                s.state = PosixState.Esc;
                s.ambiguous_until = now_ms + 30;
                if len > 0 { return PosixOutcome { .. }; }
                return posix_emit_key(24, 'O', 4, 0);
            }
            s.state = PosixState.Idle;
            s.ambiguous_until = 0;
            if len > 64 { return PosixOutcome { .. }; }
            if !((byte >= 'P' && byte <= 'S') || (byte >= 'A' && byte <= 'D') ||
                 byte == 'H' || byte == 'F') {
                return PosixOutcome { .. };
            }
            return posix_parse_csi(byte, s.params[..len]);
        },
        Esc => {
            if byte == '[' || byte == 'O' {
                s.state = if byte == '[' { PosixState.Csi } else { PosixState.Ss3 };
                s.param_len = 0;
                s.ambiguous_until = now_ms + 30;
                return PosixOutcome { .. };
            }
            s.state = PosixState.Idle;
            s.ambiguous_until = 0;
            mods = 4;
        },
        Idle => {
            if byte == 0x1B {
                s.state = PosixState.Esc;
                s.ambiguous_until = now_ms + 30;
                return PosixOutcome { .. };
            }
        },
    }
    if byte >= 0xC2 && byte <= 0xF4 {
        s.state = PosixState.Utf8;
        s.mods = mods;
        s.first = byte;
        s.remaining = if byte < 0xE0 { 1 } else if byte < 0xF0 { 2 } else { 3 };
        s.scalar = byte & ((0x3F >> s.remaining) as u8);
        return PosixOutcome { .. };
    }
    return posix_emit_plain_byte(byte, mods);
}

fn posix_read_byte_with<Read>(s: PosixInput&, timeout_ms: i32) -> u8, i32 {
    if s.ring_len == 0 {
        let pasting = match s.state { Paste => true, _ => false };
        if !pasting {
            var one: u8[1] = [0];
            let n = Read(one[..], timeout_ms);
            if n <= 0 { return 0, n; }
            return one[0], 1;
        }
        // Read paste bursts in blocks. Bytes after the closing marker stay in
        // order for later keyboard, mouse and paste events.
        posix_ring_ensure(s);
        var chunk: u8[1024] = [0; 1024];
        let n = Read(chunk[..], timeout_ms);
        if n <= 0 { return 0, n; }
        for i in n { s.ring_buf[i] = chunk[i]; }
        s.ring_head = 0;
        s.ring_len = n;
    }
    let byte, _ = posix_ring_pop(s);
    return byte, 1;
}

fn posix_check_resize_with<Size>(s: PosixInput&) -> u16, u16, bool {
    let size, ok = Size();
    if ok {
        let w = size.width as i64;
        let h = size.height as i64;
        let changed = s.last_width >= 0 && (w != s.last_width || h != s.last_height);
        s.last_width = w;
        s.last_height = h;
        if changed { return size.width, size.height, true; }
    }
    return 0, 0, false;
}

fn posix_poll_raw_with<Read, Size, Now>(s: PosixInput&, timeout_ms: i64,
    mouse_enabled: bool, motion_enabled: bool, focus_enabled: bool,
    paste_out: u8[>..]&) -> PosixOutcome, u16, u16, ReadStatus {
    let rw, rh, resized = posix_check_resize_with(s, Size);
    if resized {
        return PosixOutcome { status: PosixStep.Emitted, kind: 2, .. }, rw, rh, ReadStatus.Received;
    }
    let deadline = if timeout_ms > 0 { Now() + timeout_ms } else { 0 };
    loop {
        let now = Now();
        if deadline > 0 && now >= deadline {
            return PosixOutcome { .. }, 0, 0, ReadStatus.Timeout;
        }
        // SIGWINCH wakes poll immediately on real controlling TTYs; keep a
        // 200ms fallback slice for harnesses that resize without SIGWINCH.
        var slice: i64 = if timeout_ms == 0 { 0 } else { 200 };
        if deadline > 0 && deadline - now < slice { slice = deadline - now; }
        let ambiguity = s.ambiguous_until;
        if ambiguity > 0 && ambiguity - now < slice {
            slice = if ambiguity > now { ambiguity - now } else { 0 };
        }
        let byte, status = posix_read_byte_with(s, slice as i32, Read);
        if status == 0 {
            if ambiguity > 0 && Now() >= ambiguity {
                let is_esc = match s.state { Esc => true, _ => false };
                let is_ss3 = match s.state { Ss3 => true, _ => false };
                let alt: u32 = if is_ss3 { 'O' as u32 } else { '[' as u32 };
                s.state = PosixState.Idle;
                s.ambiguous_until = 0;
                let out = posix_emit_key(if is_esc { 16 } else { 24 },
                    if is_esc { 0 } else { alt }, if is_esc { 0 } else { 4 }, 0);
                return out, 0, 0, ReadStatus.Received;
            }
            let rw2, rh2, resized2 = posix_check_resize_with(s, Size);
            if resized2 {
                return PosixOutcome { status: PosixStep.Emitted, kind: 2, .. }, rw2, rh2, ReadStatus.Received;
            }
            if timeout_ms == 0 { return PosixOutcome { .. }, 0, 0, ReadStatus.Timeout; }
            continue;
        }
        if status < 0 {
            posix_reset_decoder(s);
            return PosixOutcome { .. }, 0, 0, ReadStatus.InputError;
        }
        let outcome = posix_feed_byte(s, byte, Now(), paste_out);
        match outcome.status {
            NeedMore => { continue; },
            Error => {
                posix_reset_decoder(s);
                return PosixOutcome { .. }, 0, 0, ReadStatus.InputError;
            },
            Emitted => {
                // Reports queued before a mode change can still arrive. Consume
                // whole reports under the original deadline, including poll(0).
                if (outcome.kind == 1 && (!mouse_enabled || (outcome.detail == 3 && !motion_enabled))) ||
                   ((outcome.kind == 3 || outcome.kind == 4) && !focus_enabled) {
                    continue;
                }
                return outcome, 0, 0, ReadStatus.Received;
            },
        }
    }
}

fn posix_write_bytes(bytes: const u8[:]) -> bool { native_write(bytes) == 1 }

fn posix_cursor_position() -> Position, bool {
    posix_sync_raw(posix_input);
    return posix_cursor_position_with(posix_input, posix_write_bytes, native_read_raw, posix_monotonic_ms);
}
