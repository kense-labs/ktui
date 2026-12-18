// Pure-K Windows Console input record decoder (UTF-16 surrogates, repeats, capture filters, mouse & resize).
namespace ktui;

extern fn native_read_win_record(event_type: i32&, a: i32&, b: i32&, c: i32&, d: i32&,
    e: u32&, f: u32&, win_left: i32&, win_top: i32&, timeout_ms: i32) -> i32 = "ktui_native_read_win_record";

let WIN_KEY_EVENT:                i32 = 1;
let WIN_MOUSE_EVENT:              i32 = 2;
let WIN_WINDOW_BUFFER_SIZE_EVENT: i32 = 4;
let WIN_FOCUS_EVENT:              i32 = 16;

let WIN_RIGHT_ALT_PRESSED:  u32 = 0x0001;
let WIN_LEFT_ALT_PRESSED:   u32 = 0x0002;
let WIN_RIGHT_CTRL_PRESSED: u32 = 0x0004;
let WIN_LEFT_CTRL_PRESSED:  u32 = 0x0008;
let WIN_SHIFT_PRESSED:      u32 = 0x0010;
let WIN_NUMLOCK_ON:         u32 = 0x0020;
let WIN_CAPSLOCK_ON:        u32 = 0x0080;
let WIN_ENHANCED_KEY:       u32 = 0x0100;

let WIN_BTN_LEFT:       u32 = 0x0001;
let WIN_BTN_RIGHT:      u32 = 0x0002;
let WIN_BTN_MIDDLE:     u32 = 0x0004;
let WIN_MOUSE_MOVED:    i32 = 0x0001;
let WIN_MOUSE_WHEELED:  i32 = 0x0004;
let WIN_MOUSE_HWHEELED: i32 = 0x0008;

let WIN_KEY_PAD:  u8 = 4;
let WIN_KEY_CAPS: u8 = 8;
let WIN_KEY_NUM:  u8 = 16;

struct WinRawRecord {
    event_type: i32 = 0,
    a:          i32 = 0,
    b:          i32 = 0,
    c:          i32 = 0,
    d:          i32 = 0,
    e:          u32 = 0,
    f:          u32 = 0,
    win_left:   i32 = 0,
    win_top:    i32 = 0,
}

struct WinInput {
    last_width:       i64          = -1,
    last_height:      i64          = -1,
    last_raw_gen:     i64          = 0,
    high_surrogate:   WinRawRecord = WinRawRecord { .. },
    has_high:         bool         = false,
    pending:          WinRawRecord = WinRawRecord { .. },
    has_pending:      bool         = false,
    repeat_remaining: i32          = 0,
    repeat_code:      u32          = 0,
    repeat_value:     u32          = 0,
    repeat_modifiers: u8           = 0,
    repeat_detail:    u8           = 0,
    mouse_buttons:    u32          = 0,
}

var win_input = WinInput { .. };

fn win_reset_state(s: WinInput&) {
    s.high_surrogate = WinRawRecord { .. };
    s.has_high = false;
    s.pending = WinRawRecord { .. };
    s.has_pending = false;
    s.repeat_remaining = 0;
    s.mouse_buttons = 0;
}

fn win_sync_raw(s: WinInput&) {
    let gen = native_raw_generation();
    if gen == s.last_raw_gen { return; }
    win_reset_state(s);
    s.last_raw_gen = gen;
    var w: i32 = -1;
    var h: i32 = -1;
    native_raw_size(w, h);
    s.last_width = w;
    s.last_height = h;
}

fn win_modifiers(state: u32) -> u8 {
    var result: u8 = 0;
    if (state & (WIN_LEFT_CTRL_PRESSED | WIN_RIGHT_CTRL_PRESSED)) != 0 { result |= 2; }
    if (state & (WIN_LEFT_ALT_PRESSED | WIN_RIGHT_ALT_PRESSED)) != 0 { result |= 4; }
    if (state & WIN_SHIFT_PRESSED) != 0 { result |= 1; }
    return result;
}

fn win_key_code(vk: i32) -> u32, u32 {
    match vk {
        0x08 => { return 0, 0; },
        0x0D => { return 1, 0; },
        0x25 => { return 2, 0; },
        0x27 => { return 3, 0; },
        0x26 => { return 4, 0; },
        0x28 => { return 5, 0; },
        0x24 => { return 6, 0; },
        0x23 => { return 7, 0; },
        0x21 => { return 8, 0; },
        0x22 => { return 9, 0; },
        0x09 => { return 10, 0; },
        0x2E => { return 12, 0; },
        0x2D => { return 13, 0; },
        0x1B => { return 16, 0; },
        0x14 => { return 17, 0; },
        0x91 => { return 18, 0; },
        0x90 => { return 19, 0; },
        0x2C => { return 20, 0; },
        0x13 => { return 21, 0; },
        0x5D => { return 22, 0; },
        0x0C => { return 23, 0; },
        0xB3 => { return 25, 2; },
        0xB2 => { return 25, 4; },
        0xB0 => { return 25, 7; },
        0xB1 => { return 25, 8; },
        0xAE => { return 25, 10; },
        0xAF => { return 25, 11; },
        0xAD => { return 25, 12; },
        0xA0 => { return 26, 0; },
        0xA2 => { return 26, 1; },
        0xA4 => { return 26, 2; },
        0x5B => { return 26, 3; },
        0xA1 => { return 26, 6; },
        0xA3 => { return 26, 7; },
        0xA5 => { return 26, 8; },
        0x5C => { return 26, 9; },
        _ => {
            if vk >= 0x70 && vk <= 0x87 { return 14, (vk - 0x70 + 1) as u32; }
            return 15, 0;
        },
    }
}

fn win_native_read_record(rec: WinRawRecord&, timeout_ms: i32) -> i32 {
    return native_read_win_record(rec.event_type, rec.a, rec.b, rec.c, rec.d,
        rec.e, rec.f, rec.win_left, rec.win_top, timeout_ms);
}

fn win_poll_raw_with<ReadRec, GetSize, NowMs>(s: WinInput&, timeout_ms: i64, mouse_enabled: bool,
    motion_enabled: bool, focus_enabled: bool) -> PosixOutcome, u16, u16, ReadStatus {
    var out = PosixOutcome { status: PosixStep.Emitted };
    if s.repeat_remaining > 0 {
        s.repeat_remaining--;
        out.kind = 0;
        out.code = s.repeat_code;
        out.value = s.repeat_value;
        out.modifiers = s.repeat_modifiers;
        out.detail = s.repeat_detail;
        return out, 0, 0, ReadStatus.Received;
    }
    let sz, sz_ok = GetSize();
    if sz_ok {
        let changed = s.last_width >= 0 && (sz.width as i64 != s.last_width || sz.height as i64 != s.last_height);
        s.last_width = sz.width as i64;
        s.last_height = sz.height as i64;
        if changed {
            out.kind = 2;
            return out, sz.width, sz.height, ReadStatus.Received;
        }
    }
    let started = NowMs();
    var rec = WinRawRecord { .. };
    var paired_value: u32 = 0;
    loop {
        if s.has_pending {
            rec = s.pending;
            s.has_pending = false;
        } else {
            var wait: i32 = -1;
            if timeout_ms >= 0 {
                let elapsed = NowMs() - started;
                let left = if elapsed >= timeout_ms { 0 } else { timeout_ms - elapsed };
                wait = if left > 2147483647 { 2147483647 } else { left as i32 };
            }
            rec = WinRawRecord { .. };
            let r = ReadRec(rec, wait);
            if r == 0 { return PosixOutcome { .. }, 0, 0, ReadStatus.Timeout; }
            if r < 0 { return PosixOutcome { .. }, 0, 0, ReadStatus.InputError; }
        }
        // Filter before pairing UTF-16 units so ignored records never split a surrogate pair.
        if rec.event_type == WIN_FOCUS_EVENT && !focus_enabled { rec.event_type = 0; }
        if rec.event_type == WIN_MOUSE_EVENT {
            let btns = rec.e & 0xFFFF;
            if !mouse_enabled || (!motion_enabled && rec.c == WIN_MOUSE_MOVED && btns == 0) {
                s.mouse_buttons = 0;
                rec.event_type = 0;
            }
        }
        if rec.event_type != WIN_KEY_EVENT && rec.event_type != WIN_MOUSE_EVENT &&
           rec.event_type != WIN_FOCUS_EVENT && rec.event_type != WIN_WINDOW_BUFFER_SIZE_EVENT {
            if timeout_ms > 0 && NowMs() - started >= timeout_ms {
                return PosixOutcome { .. }, 0, 0, ReadStatus.Timeout;
            }
            continue;
        }
        let ch: u32 = if rec.event_type == WIN_KEY_EVENT { rec.e & 0xFFFF } else { 0 };
        if s.has_high {
            let high = s.high_surrogate.e & 0xFFFF;
            let high_down = s.high_surrogate.a != 0;
            s.has_high = false;
            if rec.event_type != WIN_KEY_EVENT || ch < 0xDC00 || ch > 0xDFFF || (rec.a != 0) != high_down {
                s.pending = rec;
                s.has_pending = true;
                rec = s.high_surrogate;
                rec.event_type = WIN_KEY_EVENT;
                rec.e = 0xFFFD;
                break;
            }
            paired_value = 0x10000 + ((high - 0xD800) << 10) + (ch - 0xDC00);
        } else if ch >= 0xD800 && ch <= 0xDBFF {
            s.high_surrogate = rec;
            s.has_high = true;
            continue;
        }
        break;
    }
    if rec.event_type == WIN_KEY_EVENT {
        let key_down = rec.a != 0;
        let repeat_count = rec.b;
        let vk = rec.c;
        let scan = rec.d;
        let ch = rec.e & 0xFFFF;
        let flags = rec.f;
        let mods = win_modifiers(flags);
        var detail: u8  = if key_down { if repeat_count > 1 { 1 } else { 0 } } else { 2 };
        var code:   u32 = 0;
        var val:    u32 = paired_value;
        if ch >= 0xDC00 && ch <= 0xDFFF {
            code = 24;
            if val == 0 { val = 0xFFFD; }
        } else if (mods & 2) != 0 && vk >= 0x41 && vk <= 0x5A && ch < 32 {
            code = 24;
            val = (vk + (if (mods & 1) != 0 { 0 } else { 32 })) as u32;
        } else if ch >= 32 && ch != 127 {
            code = 24;
            val = ch;
        } else if vk == 0x09 && (mods & 1) != 0 {
            code = 11;
        } else {
            let kc, kv = win_key_code(vk);
            code = kc;
            val = kv;
        }
        if (flags & WIN_CAPSLOCK_ON) != 0 { detail |= WIN_KEY_CAPS; }
        if (flags & WIN_NUMLOCK_ON) != 0 { detail |= WIN_KEY_NUM; }
        let enhanced = (flags & WIN_ENHANCED_KEY) != 0;
        if (vk >= 0x60 && vk <= 0x6F) || vk == 0x0C || (vk == 0x0D && enhanced) ||
           (!enhanced && ((vk >= 0x21 && vk <= 0x28) || vk == 0x2D || vk == 0x2E)) {
            detail |= WIN_KEY_PAD;
        }
        var final_mods = mods;
        // Alt-numpad entry can carry its completed character on Alt-up.
        if code == 15 && (vk == 0x10 || vk == 0x11 || vk == 0x12) {
            let right = if vk == 0x10 { scan == 0x36 } else { enhanced };
            code = 26;
            val = (if right { 6 } else { 0 }) + (if vk == 0x10 { 0 } else if vk == 0x11 { 1 } else { 2 });
        }
        if code == 26 { final_mods |= (1 as u8) << ((val % 6) as u8); }
        if (detail & 3) == 1 && repeat_count > 1 {
            s.repeat_remaining = repeat_count - 1;
            s.repeat_code = code;
            s.repeat_value = val;
            s.repeat_modifiers = final_mods;
            s.repeat_detail = detail;
        }
        out.kind = 0;
        out.code = code;
        out.value = val;
        out.modifiers = final_mods;
        out.detail = detail;
        return out, 0, 0, ReadStatus.Received;
    }
    if rec.event_type == WIN_WINDOW_BUFFER_SIZE_EVENT {
        out.kind = 2;
        let cur, ok = GetSize();
        if ok {
            s.last_width = cur.width as i64;
            s.last_height = cur.height as i64;
            return out, cur.width, cur.height, ReadStatus.Received;
        }
        let rw: u16 = if rec.a < 0 { 0 } else if rec.a > 65535 { 65535 } else { rec.a as u16 };
        let rh: u16 = if rec.b < 0 { 0 } else if rec.b > 65535 { 65535 } else { rec.b as u16 };
        return out, rw, rh, ReadStatus.Received;
    }
    if rec.event_type == WIN_FOCUS_EVENT {
        out.kind = if rec.a != 0 { 3 } else { 4 };
        return out, 0, 0, ReadStatus.Received;
    }
    out.kind = 1;
    let col = rec.a - rec.win_left;
    let row = rec.b - rec.win_top;
    out.x = if col < 0 { 0 } else if col > 65535 { 65535 } else { col as u16 };
    out.y = if row < 0 { 0 } else if row > 65535 { 65535 } else { row as u16 };
    out.modifiers = win_modifiers(rec.f);
    let buttons = rec.e & 0xFFFF;
    let changed = s.mouse_buttons ^ buttons;
    let button = if rec.c == 0 && changed != 0 { changed } else { buttons };
    s.mouse_buttons = buttons;
    out.value = if (button & WIN_BTN_LEFT) != 0 { 0 }
        else if (button & WIN_BTN_RIGHT) != 0 { 1 }
        else if (button & WIN_BTN_MIDDLE) != 0 { 2 }
        else { 255 };
    let wheel_hi = (rec.e >> 16) & 0xFFFF;
    let wheel_pos = wheel_hi > 0 && wheel_hi < 0x8000;
    if rec.c == WIN_MOUSE_MOVED { out.detail = if buttons != 0 { 2 } else { 3 }; }
    else if rec.c == WIN_MOUSE_WHEELED { out.detail = if wheel_pos { 5 } else { 4 }; }
    else if rec.c == WIN_MOUSE_HWHEELED { out.detail = if wheel_pos { 7 } else { 6 }; }
    else { out.detail = if (buttons & button) != 0 { 0 } else { 1 }; }
    return out, 0, 0, ReadStatus.Received;
}
