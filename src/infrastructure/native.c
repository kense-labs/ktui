/* ktui native TTY adapter. No rendering or widget logic lives here. */
#include <klang.h>
#include <stdint.h>
#include <stddef.h>
#include <time.h>
#include <string.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <io.h>
#include <stdio.h>
#else
#include <errno.h>
#include <stdlib.h>
#include <poll.h>
#include <sys/ioctl.h>
#include <termios.h>
#include <unistd.h>
#endif

typedef struct { const uint8_t *data; int64_t len; } ktui_u8_slice;

// Key detail carries the event kind in bits 0..1, then KeyEvent.state.
// Mouse detail has its own encoding and never goes through this path.
enum { KEY_PAD = 4, KEY_CAPS = 8, KEY_NUM = 16 };

int32_t ktui_native_uses_vt_input(void) {
#ifdef _WIN32
    return 0;
#else
    return 1;
#endif
}

static int ktui_last_width = -1;
static int ktui_last_height = -1;

#ifndef _WIN32
static struct termios ktui_saved_termios;
static int ktui_raw_depth;
static int ktui_have_saved_termios;
static uint8_t ktui_inline_input[1024];
static uint8_t *ktui_pending = ktui_inline_input;
static size_t ktui_pending_capacity = sizeof ktui_inline_input;
static size_t ktui_pending_head, ktui_pending_len;

static void ktui_clear_pending(void) {
    if (ktui_pending != ktui_inline_input) free(ktui_pending);
    ktui_pending = ktui_inline_input;
    ktui_pending_capacity = sizeof ktui_inline_input;
    ktui_pending_head = ktui_pending_len = 0;
}

// Reserve space before reading from the descriptor. A failed allocation
// leaves the old ring and the unread stream untouched.
static int ktui_pending_room(void) {
    if (ktui_pending_len < ktui_pending_capacity) return 1;
    if (ktui_pending_capacity > SIZE_MAX / 2) return 0;
    uint8_t *larger = malloc(2 * ktui_pending_capacity);
    if (!larger) return 0;
    size_t first = ktui_pending_capacity - ktui_pending_head;
    memcpy(larger, ktui_pending + ktui_pending_head, first);
    memcpy(larger + first, ktui_pending, ktui_pending_head);
    if (ktui_pending != ktui_inline_input) free(ktui_pending);
    ktui_pending = larger;
    ktui_pending_capacity *= 2;
    ktui_pending_head = 0;
    return 1;
}

// The caller's poll deadline can fall anywhere in an input sequence.
// Keep only owned data across calls, never a pointer into a K event.
static struct {
    enum { INPUT_IDLE, INPUT_ESC, INPUT_SS3, INPUT_CSI, INPUT_X10, INPUT_UTF8, INPUT_PASTE } state;
    int64_t ambiguous_until;
    uint8_t params[64], first, mods;
    int len, remaining;
    uint32_t scalar;
    uint8_t *paste;
    size_t used, capacity;
} ktui_decoder;

static void ktui_reset_decoder(void) {
    free(ktui_decoder.paste);
    memset(&ktui_decoder, 0, sizeof ktui_decoder);
}

static int64_t ktui_monotonic_ms(void);


int32_t ktui_native_size(int32_t *width, int32_t *height) {
    struct winsize size;
    if (ioctl(STDOUT_FILENO, TIOCGWINSZ, &size) != 0 && ioctl(STDIN_FILENO, TIOCGWINSZ, &size) != 0) return 0;
    if (size.ws_col == 0 || size.ws_row == 0) return 0;
    *width = size.ws_col;
    *height = size.ws_row;
    return 1;
}

int32_t ktui_native_enable_raw(void) {
    if (ktui_raw_depth > 0) { ktui_raw_depth++; return 1; }
    if (tcgetattr(STDIN_FILENO, &ktui_saved_termios) != 0) return 0;
    struct termios raw = ktui_saved_termios;
    raw.c_iflag &= (tcflag_t)~(BRKINT | ICRNL | INPCK | ISTRIP | IXON);
    raw.c_oflag &= (tcflag_t)~(OPOST);
    raw.c_cflag |= CS8;
    raw.c_lflag &= (tcflag_t)~(ECHO | ICANON | IEXTEN | ISIG);
    raw.c_cc[VMIN] = 0;
    raw.c_cc[VTIME] = 0;
    if (tcsetattr(STDIN_FILENO, TCSAFLUSH, &raw) != 0) return 0;
    ktui_reset_decoder();
    ktui_clear_pending();
    ktui_last_width = ktui_last_height = -1;
    ktui_native_size(&ktui_last_width, &ktui_last_height);
    ktui_have_saved_termios = 1;
    ktui_raw_depth = 1;
    return 1;
}

int32_t ktui_native_disable_raw(void) {
    if (ktui_raw_depth == 0) return 1;
    ktui_raw_depth--;
    if (ktui_raw_depth > 0) return 1;
    if (!ktui_have_saved_termios) return 0;
    ktui_have_saved_termios = 0;
    ktui_reset_decoder();
    ktui_clear_pending();
    return tcsetattr(STDIN_FILENO, TCSAFLUSH, &ktui_saved_termios) == 0;
}

int32_t ktui_native_is_tty(void) { return isatty(STDIN_FILENO) && isatty(STDOUT_FILENO); }

int32_t ktui_native_write(ktui_u8_slice bytes) {
    int64_t at = 0;
    while (at < bytes.len) {
        ssize_t written = write(STDOUT_FILENO, bytes.data + at, (size_t)(bytes.len - at));
        if (written > 0) { at += written; continue; }
        if (written < 0 && errno == EINTR) continue;
        return 0;
    }
    return 1;
}

static int ktui_read_raw(uint8_t *out, size_t capacity, int timeout_ms) {
    int64_t deadline = timeout_ms > 0 ? ktui_monotonic_ms()+timeout_ms : 0;
    struct pollfd fd;
    fd.fd = STDIN_FILENO;
    fd.events = POLLIN;
    fd.revents = 0;
    for (;;) {
        int wait = timeout_ms;
        if (deadline) {
            int64_t left = deadline - ktui_monotonic_ms();
            if (left <= 0) return 0;
            wait = (int)left;
        }
        int ready = poll(&fd, 1, wait);
        if (ready == 0) return 0;
        if (ready < 0) {
            if (errno == EINTR) continue;
            return -1;
        }
        if (fd.revents & (POLLERR | POLLNVAL)) return -1;
        if (fd.revents & (POLLIN | POLLHUP)) {
            ssize_t count = read(STDIN_FILENO, out, capacity);
            if (count > 0) return (int)count;
            if (count == 0) return -1;
            if (errno == EINTR) continue;
            return -1;
        }
    }
}

static int ktui_read_byte(uint8_t *out, int timeout_ms) {
    if (!ktui_pending_len) {
        if (ktui_decoder.state != INPUT_PASTE) return ktui_read_raw(out, 1, timeout_ms);
        // Read paste bursts in blocks. Bytes after the closing marker
        // stay in order for later keyboard, mouse and paste events.
        int n = ktui_read_raw(ktui_pending, sizeof ktui_inline_input, timeout_ms);
        if (n <= 0) return n;
        ktui_pending_head = 0;
        ktui_pending_len = (size_t)n;
    }
    *out = ktui_pending[ktui_pending_head];
    if (++ktui_pending_head == ktui_pending_capacity) ktui_pending_head = 0;
    if (!--ktui_pending_len && ktui_pending != ktui_inline_input) ktui_clear_pending();
    return 1;
}

static int ktui_pending_append(const uint8_t *bytes, size_t len) {
    if (len > ktui_pending_capacity - ktui_pending_len) return 0;
    size_t tail = (ktui_pending_head + ktui_pending_len) % ktui_pending_capacity;
    size_t first = ktui_pending_capacity - tail;
    if (first > len) first = len;
    memcpy(ktui_pending + tail, bytes, first);
    if (len > first) memcpy(ktui_pending, bytes + first, len - first);
    ktui_pending_len += len;
    return 1;
}

static int ktui_pending_prepend(uint8_t byte) {
    if (ktui_pending_len >= ktui_pending_capacity) return 0;
    ktui_pending_head = ktui_pending_head ? ktui_pending_head-1 : ktui_pending_capacity-1;
    ktui_pending[ktui_pending_head] = byte;
    ktui_pending_len++;
    return 1;
}

// Follow paste delimiters without advancing the event decoder. A delimiter
// can span a previous poll, buffered input and the new cursor query.
typedef struct { int pasting; size_t matched; } ktui_paste_scan;

static void ktui_scan_marker(ktui_paste_scan *scan, uint8_t byte) {
    const char *marker = scan->pasting ? "\033[201~" : "\033[200~";
    if (byte != marker[scan->matched]) scan->matched = byte == 0x1b;
    else if (++scan->matched == 6) {
        scan->pasting = !scan->pasting;
        scan->matched = 0;
    }
}

static ktui_paste_scan ktui_buffered_paste(void) {
    ktui_paste_scan scan = {0};
    if (ktui_decoder.state == INPUT_PASTE) {
        scan.pasting = 1;
        size_t n = ktui_decoder.used;
        for (size_t i = n > 5 ? n-5 : 0; i < n; i++)
            ktui_scan_marker(&scan, ktui_decoder.paste[i]);
    } else if (ktui_decoder.state == INPUT_ESC) scan.matched = 1;
    else if (ktui_decoder.state == INPUT_CSI && ktui_decoder.len <= 3 &&
             !memcmp(ktui_decoder.params, "200", ktui_decoder.len))
        scan.matched = 2 + ktui_decoder.len;
    for (size_t i = 0; i < ktui_pending_len; i++)
        ktui_scan_marker(&scan, ktui_pending[(ktui_pending_head+i) % ktui_pending_capacity]);
    return scan;
}

typedef struct {
    ktui_paste_scan paste;
    size_t len;
    int row, part;
} ktui_cursor_scan;

// Return the length of a complete one-based report, including the R.
// The public Position uses zero-based u16 coordinates.
static size_t ktui_scan_cursor(ktui_cursor_scan *scan, uint8_t byte) {
    ktui_scan_marker(&scan->paste, byte);
    if (scan->paste.pasting) scan->len = 0;
    else if (byte == 0x1b) {
        scan->len = 1;
        scan->row = scan->part = 0;
    } else if (scan->len == 1 && byte == '[') scan->len++;
    else if (scan->len >= 2 && byte == 'R' && scan->row && scan->part)
        return scan->len + 1;
    else if (scan->len >= 2 && scan->len < 66 && byte == ';' && !scan->row && scan->part) {
        scan->row = scan->part;
        scan->part = 0;
        scan->len++;
    } else if (scan->len >= 2 && scan->len < 66 && byte >= '0' && byte <= '9') {
        scan->part = scan->part * 10 + byte - '0';
        scan->len = scan->part <= 65536 ? scan->len + 1 : 0;
    } else scan->len = 0;
    return 0;
}

int32_t ktui_native_cursor_position(int32_t *x, int32_t *y) {
    static const uint8_t query[] = { 0x1B, '[', '6', 'n' };
    if (!ktui_pending_room()) return 0;
    if (!ktui_native_write((ktui_u8_slice){query, 4})) return 0;
    int64_t deadline = ktui_monotonic_ms() + 500;
    ktui_cursor_scan scan = {0};
    scan.paste = ktui_buffered_paste();
    uint8_t block[sizeof ktui_inline_input];
    for (;;) {
        if (!ktui_pending_room()) return 0;
        size_t room = ktui_pending_capacity - ktui_pending_len;
        int64_t left = deadline - ktui_monotonic_ms();
        if (left <= 0) return 0;
        int n = ktui_read_raw(block, room < sizeof block ? room : sizeof block, (int)left);
        if (n <= 0) return 0;
        for (int i = 0; i < n; i++) {
            size_t report = ktui_scan_cursor(&scan, block[i]);
            if (!report) continue;
            // Only the report is removed. It may start in an earlier
            // block, and this read may already contain the next event.
            if (!ktui_pending_append(block, i+1)) return 0;
            ktui_pending_len -= report;
            if (!ktui_pending_append(block+i+1, n-i-1)) return 0;
            if (!ktui_pending_len) ktui_clear_pending();
            *x = scan.part - 1;
            *y = scan.row - 1;
            return 1;
        }
        if (!ktui_pending_append(block, n)) return 0;
    }
}

static uint8_t ktui_modifiers_from_csi(int parameter) {
    int encoded = parameter > 0 ? parameter - 1 : 0;
    uint8_t result = 0;
    if (encoded & 1) result |= 1;
    if (encoded & 2) result |= 4;
    if (encoded & 4) result |= 2;
    if (encoded & 8) result |= 8;
    if (encoded & 16) result |= 16;
    if (encoded & 32) result |= 32;
    return result;
}

static int ktui_parse_decimal(const uint8_t *s, int len, int *at, int fallback) {
    int value = 0;
    int found = 0;
    while (*at < len && s[*at] >= '0' && s[*at] <= '9') {
        found = 1;
        if (value < 10000000) value = value * 10 + (s[*at] - '0');
        (*at)++;
    }
    return found ? value : fallback;
}

static void ktui_emit_key(uint32_t code, uint32_t value, uint8_t modifiers, uint8_t detail,
    int32_t *kind, uint32_t *out_code, uint32_t *out_value, uint8_t *out_modifiers, uint8_t *out_detail) {
    *kind = 0;
    *out_code = code;
    *out_value = value;
    *out_modifiers = modifiers;
    *out_detail = detail;
}

static uint32_t ktui_xterm_button(int button) {
    if (button == 0) return 0u;
    if (button == 1) return 2u;
    if (button == 2) return 1u;
    return 255u;
}

static int ktui_emit_mouse(int buttons, int px, int py, int pressed,
    int32_t *kind, uint32_t *value, uint8_t *modifiers, uint8_t *detail, uint16_t *x, uint16_t *y) {
    if (buttons & 128) return 0;
    *kind = 1;
    int cx = px > 0 ? px - 1 : 0;
    int cy = py > 0 ? py - 1 : 0;
    if (cx > 65535) cx = 65535;
    if (cy > 65535) cy = 65535;
    *x = (uint16_t)cx;
    *y = (uint16_t)cy;
    *modifiers = 0;
    if (buttons & 4) *modifiers |= 1;
    if (buttons & 8) *modifiers |= 4;
    if (buttons & 16) *modifiers |= 2;
    int button = buttons & 3;
    if (buttons & 64) {
        *detail = button == 0 ? 5 : button == 1 ? 4 : button == 2 ? 6 : 7;
        *value = 255u;
    } else if (buttons & 32) {
        *detail = button == 3 ? 3 : 2;
        *value = ktui_xterm_button(button);
    } else {
        *detail = (!pressed || button == 3) ? 1 : 0;
        *value = ktui_xterm_button(button);
    }
    return 1;
}

static uint32_t ktui_functional_key(int key, uint32_t *value) {
    *value = 0;
    switch (key) {
        case 13: return 1;
        case 9: return 10;
        case 27: return 16;
        case 127: return 0;
        case 57348: return 13;
        case 57349: return 12;
        case 57350: return 2;
        case 57351: return 3;
        case 57352: return 4;
        case 57353: return 5;
        case 57354: return 8;
        case 57355: return 9;
        case 57356: return 6;
        case 57357: return 7;
        case 57358: return 17;
        case 57359: return 18;
        case 57360: return 19;
        case 57361: return 20;
        case 57362: return 21;
        case 57363: return 22;
        case 57414: return 1;
        case 57427: return 23;
        default: break;
    }
    if (key >= 57364 && key <= 57398) { *value = (uint32_t)(key - 57363); return 14; }
    if (key >= 57399 && key <= 57416) {
        static const char keypad[] = "0123456789./*-+\r=,";
        *value = (uint32_t)keypad[key - 57399];
        return 24;
    }
    if (key >= 57417 && key <= 57426) {
        static const uint8_t navigation[] = {2,3,4,5,8,9,6,7,13,12};
        return navigation[key - 57417];
    }
    if (key >= 57428 && key <= 57440) { *value = (uint32_t)(key - 57428); return 25; }
    if (key >= 57441 && key <= 57454) { *value = (uint32_t)(key - 57441); return 26; }
    *value = (uint32_t)key;
    return 24;
}

static uint8_t ktui_modifier_key_mask(uint32_t modifier) {
    return modifier < 12 ? (uint8_t)(1u << (modifier % 6)) : 0;
}

static int ktui_scalar(int key) {
    return key >= 0 && key <= 0x10ffff && !(key >= 0xd800 && key <= 0xdfff);
}

static uint8_t ktui_key_state(int parameter) {
    int mask = parameter > 0 ? parameter - 1 : 0;
    return (mask & 64 ? KEY_CAPS : 0) | (mask & 128 ? KEY_NUM : 0);
}

static int ktui_parse_csi(uint8_t final, const uint8_t *params, int len,
    int32_t *kind, uint32_t *code, uint32_t *value, uint8_t *modifiers, uint8_t *detail,
    uint16_t *x, uint16_t *y) {
    if (len == 0 && final == 'I') { *kind = 3; return 1; }
    if (len == 0 && final == 'O') { *kind = 4; return 1; }
    if (len >= 1 && params[0] == '<' && (final == 'M' || final == 'm')) {
        int at = 1;
        int buttons = ktui_parse_decimal(params, len, &at, 0);
        if (at < len && params[at] == ';') at++;
        int px = ktui_parse_decimal(params, len, &at, 1);
        if (at < len && params[at] == ';') at++;
        int py = ktui_parse_decimal(params, len, &at, 1);
        return ktui_emit_mouse(buttons, px, py, final == 'M', kind, value, modifiers, detail, x, y);
    }
    int at = 0;
    int first = ktui_parse_decimal(params, len, &at, 1);
    // Private CSI replies (including the keyboard mode report) are not keys.
    if (final == 'u' && !at) return 0;
    int second = 1;
    int second_start = -1;
    int second_end = len;
    for (int i = 0; i < len; i++) {
        if (params[i] == ';') {
            if (second_start < 0) {
                second_start = i + 1;
                at = second_start;
                second = ktui_parse_decimal(params, len, &at, 1);
            } else {
                second_end = i;
                break;
            }
        }
    }
    uint8_t mods = ktui_modifiers_from_csi(second);
    uint8_t key_detail = 0;
    if (second_start >= 0) {
        for (int i = second_start; i + 1 < second_end; i++) {
            if (params[i] == ':') {
                if (params[i + 1] == '2') key_detail = 1;
                if (params[i + 1] == '3') key_detail = 2;
                break;
            }
        }
    }
    key_detail |= ktui_key_state(second);
    uint32_t mapped = 15;
    uint32_t key_value = 0;
    if (final == 'u' || (final == '~' && first == 27)) {
        if (final == '~') {
            at = 0;
            int part = 0;
            for (int i = 0; i < len; i++) {
                if (params[i] == ';') {
                    part++;
                    if (part == 2) {
                        at = i + 1;
                        first = ktui_parse_decimal(params, len, &at, -1);
                        break;
                    }
                }
            }
            if (part < 2) return 0;
        }
        if (!ktui_scalar(first)) return 0;
        if (final == '~' && first >= 32 && first != 127) {
            // modifyOtherKeys carries a character, including private-use text.
            mapped = 24;
            key_value = (uint32_t)first;
        } else {
            mapped = ktui_functional_key(first, &key_value);
            if (first >= 57399 && first <= 57427) key_detail |= KEY_PAD;
            if (mapped == 26) mods |= ktui_modifier_key_mask(key_value);
            if (mapped == 10 && (mods & 1)) mapped = 11;
        }
        ktui_emit_key(mapped, key_value, mods, key_detail, kind, code, value, modifiers, detail);
        return 1;
    }
    switch (final) {
        case 'A': mapped = 4; break;
        case 'B': mapped = 5; break;
        case 'C': mapped = 3; break;
        case 'D': mapped = 2; break;
        case 'H': mapped = 6; break;
        case 'F': mapped = 7; break;
        case 'Z': mapped = 11; mods |= 1; break;
        case 'E': mapped = 23; key_detail |= KEY_PAD; break;
        case 'P': mapped = 14; key_value = 1; break;
        case 'Q': mapped = 14; key_value = 2; break;
        case 'R':
            if (len > 0 && first != 1) return 0;
            mapped = 14;
            key_value = 3;
            break;
        case 'S': mapped = 14; key_value = 4; break;
        case '~':
            switch (first) {
                case 1: case 7: mapped = 6; break;
                case 2: mapped = 13; break;
                case 3: mapped = 12; break;
                case 4: case 8: mapped = 7; break;
                case 5: mapped = 8; break;
                case 6: mapped = 9; break;
                default:
                    if (first >= 11 && first <= 15) { mapped = 14; key_value = (uint32_t)(first - 10); }
                    else if (first >= 17 && first <= 21) { mapped = 14; key_value = (uint32_t)(first - 11); }
                    else if (first >= 23 && first <= 24) { mapped = 14; key_value = (uint32_t)(first - 12); }
                    break;
            }
            if (mapped == 15) return 0;
            break;
        default: return 0;
    }
    ktui_emit_key(mapped, key_value, mods, key_detail, kind, code, value, modifiers, detail);
    return 1;
}

static void ktui_emit_plain_byte(uint8_t byte, uint8_t extra_mods,
    int32_t *kind, uint32_t *code, uint32_t *value, uint8_t *modifiers, uint8_t *detail) {
    if (byte == '\r' || byte == '\n') ktui_emit_key(1, 0, extra_mods, 0, kind, code, value, modifiers, detail);
    else if (byte == 0x7F || byte == 8) ktui_emit_key(0, 0, extra_mods, 0, kind, code, value, modifiers, detail);
    else if (byte == '\t') ktui_emit_key(10, 0, extra_mods, 0, kind, code, value, modifiers, detail);
    else if (byte == 0x1B) ktui_emit_key(16, 0, extra_mods, 0, kind, code, value, modifiers, detail);
    else if (byte == 0) ktui_emit_key(24, (uint32_t)' ', (uint8_t)(2 | extra_mods), 0, kind, code, value, modifiers, detail);
    else if (byte >= 1 && byte <= 26) ktui_emit_key(24, (uint32_t)('a' + byte - 1), (uint8_t)(2 | extra_mods), 0, kind, code, value, modifiers, detail);
    else if (byte >= 0x1C && byte <= 0x1F) {
        static const uint32_t ctrl_syms[4] = { '\\', ']', '^', '_' };
        ktui_emit_key(24, ctrl_syms[byte - 0x1C], (uint8_t)(2 | extra_mods), 0, kind, code, value, modifiers, detail);
    } else {
        ktui_emit_key(24, byte < 0x80 ? byte : 0xFFFD, extra_mods, 0, kind, code, value, modifiers, detail);
    }
}

static int ktui_feed_paste(uint8_t byte, int32_t *kind, k_rref text) {
    static const uint8_t end[] = { 0x1B, '[', '2', '0', '1', '~' };
    if (ktui_decoder.used == ktui_decoder.capacity) {
        if (ktui_decoder.capacity > SIZE_MAX / 2) return -1;
        size_t size = ktui_decoder.capacity ? 2 * ktui_decoder.capacity : 256;
        uint8_t *data = realloc(ktui_decoder.paste, size);
        if (!data) return -1;
        ktui_decoder.paste = data;
        ktui_decoder.capacity = size;
    }
    ktui_decoder.paste[ktui_decoder.used++] = byte;
    if (byte != '~' || ktui_decoder.used < sizeof end) return 0;
    size_t len = ktui_decoder.used - sizeof end;
    if (memcmp(ktui_decoder.paste + len, end, sizeof end)) return 0;
    if (len) k_bld_append(text, (const char *)ktui_decoder.paste, len);
    ktui_reset_decoder();
    *kind = 5;
    return 1;
}

static int ktui_feed_byte(uint8_t byte, int32_t *kind, uint32_t *code, uint32_t *value,
    uint8_t *modifiers, uint8_t *detail, uint16_t *x, uint16_t *y, k_rref text) {
    uint8_t mods = 0;
    switch (ktui_decoder.state) {
    case INPUT_PASTE:
        return ktui_feed_paste(byte, kind, text);
    case INPUT_UTF8: {
        uint8_t first = ktui_decoder.first;
        int invalid = (byte & 0xC0) != 0x80 || (first == 0xE0 && byte < 0xA0) ||
            (first == 0xED && byte > 0x9F) || (first == 0xF0 && byte < 0x90) ||
            (first == 0xF4 && byte > 0x8F);
        if (invalid) {
            if (!ktui_pending_prepend(byte)) return -1;
            ktui_decoder.scalar = 0xFFFD;
        } else {
            ktui_decoder.first = 0;
            ktui_decoder.scalar = (ktui_decoder.scalar << 6) | (byte & 0x3F);
            if (--ktui_decoder.remaining) return 0;
        }
        ktui_decoder.state = INPUT_IDLE;
        ktui_emit_key(24,ktui_decoder.scalar,ktui_decoder.mods,0,kind,code,value,modifiers,detail);
        return 1;
    }
    case INPUT_X10: {
        uint8_t *p = ktui_decoder.params;
        p[ktui_decoder.len++] = byte;
        if (ktui_decoder.len < 3) return 0;
        ktui_decoder.state = INPUT_IDLE;
        if (p[0] < 32) return 0;
        return ktui_emit_mouse(p[0]-32,p[1]-32,p[2]-32,1,kind,value,modifiers,detail,x,y);
    }
    case INPUT_CSI:
    case INPUT_SS3: {
        int ss3 = ktui_decoder.state == INPUT_SS3;
        int len = ktui_decoder.len;
        if (byte == 0x1B) {
            ktui_decoder.state = INPUT_ESC;
            ktui_decoder.ambiguous_until = ktui_monotonic_ms()+30;
            if (len) return 0;
            ktui_emit_key(24,ss3 ? 'O' : '[',4,0,kind,code,value,modifiers,detail);
            return 1;
        }
        if (!ss3 && (byte < 0x40 || byte > 0x7E)) {
            if (len < (int)sizeof ktui_decoder.params) ktui_decoder.params[len] = byte;
            if (len <= (int)sizeof ktui_decoder.params) ktui_decoder.len++;
            ktui_decoder.ambiguous_until = 0;
            return 0;
        }
        ktui_decoder.state = INPUT_IDLE;
        ktui_decoder.ambiguous_until = 0;
        if (len > (int)sizeof ktui_decoder.params) return 0;
        if (ss3 && !((byte >= 'P' && byte <= 'S') || (byte >= 'A' && byte <= 'D') ||
                     byte == 'H' || byte == 'F')) return 0;
        if (byte == 'M' && !len) {
            ktui_decoder.state = INPUT_X10;
            return 0;
        }
        if (byte == '~' && len == 3 && !memcmp(ktui_decoder.params,"200",3)) {
            ktui_decoder.state = INPUT_PASTE;
            return 0;
        }
        return ktui_parse_csi(byte,ktui_decoder.params,len,kind,code,value,modifiers,detail,x,y);
    }
    case INPUT_ESC:
        if (byte == '[' || byte == 'O') {
            ktui_decoder.state = byte == '[' ? INPUT_CSI : INPUT_SS3;
            ktui_decoder.len = 0;
            ktui_decoder.ambiguous_until = ktui_monotonic_ms()+30;
            return 0;
        }
        ktui_decoder.state = INPUT_IDLE;
        ktui_decoder.ambiguous_until = 0;
        mods = 4;
        break;
    case INPUT_IDLE:
        if (byte == 0x1B) {
            ktui_decoder.state = INPUT_ESC;
            ktui_decoder.ambiguous_until = ktui_monotonic_ms()+30;
            return 0;
        }
        break;
    }
    if (byte >= 0xC2 && byte <= 0xF4) {
        ktui_decoder.state = INPUT_UTF8;
        ktui_decoder.mods = mods;
        ktui_decoder.first = byte;
        ktui_decoder.remaining = byte < 0xE0 ? 1 : byte < 0xF0 ? 2 : 3;
        ktui_decoder.scalar = byte & (0x3F >> ktui_decoder.remaining);
        return 0;
    }
    ktui_emit_plain_byte(byte,mods,kind,code,value,modifiers,detail);
    return 1;
}

static int64_t ktui_monotonic_ms(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return 0;
    return (int64_t)ts.tv_sec * 1000 + (int64_t)(ts.tv_nsec / 1000000);
}
#else
static HANDLE ktui_input;
static HANDLE ktui_output;
static DWORD ktui_saved_input_mode;
static DWORD ktui_saved_output_mode;
static int ktui_raw_depth;
static int ktui_have_saved_modes;
static UINT ktui_saved_output_cp;
static KEY_EVENT_RECORD ktui_high_surrogate;
// Store the decoded key, not a UTF-16 unit. Draining a batch must not
// consume any more console records or require an allocation per repeat.
static struct {
    WORD remaining;
    uint32_t code, value;
    uint8_t modifiers, detail;
} ktui_repeat;
static DWORD ktui_mouse_buttons;
static INPUT_RECORD ktui_pending_record;
static int ktui_has_record;

static void ktui_reset_console_input(void) {
    ktui_high_surrogate.uChar.UnicodeChar = 0;
    ktui_repeat.remaining = 0;
    ktui_has_record = 0;
    ktui_mouse_buttons = 0;
}

int32_t ktui_native_size(int32_t *width, int32_t *height) {
    CONSOLE_SCREEN_BUFFER_INFO info;
    if (!GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), &info)) return 0;
    *width = info.srWindow.Right - info.srWindow.Left + 1;
    *height = info.srWindow.Bottom - info.srWindow.Top + 1;
    return *width > 0 && *height > 0;
}

int32_t ktui_native_enable_raw(void) {
    if (ktui_raw_depth > 0) { ktui_raw_depth++; return 1; }
    ktui_input = GetStdHandle(STD_INPUT_HANDLE);
    ktui_output = GetStdHandle(STD_OUTPUT_HANDLE);
    if (!GetConsoleMode(ktui_input, &ktui_saved_input_mode) || !GetConsoleMode(ktui_output, &ktui_saved_output_mode)) return 0;
    DWORD input_mode = (ktui_saved_input_mode | ENABLE_WINDOW_INPUT | ENABLE_MOUSE_INPUT | ENABLE_EXTENDED_FLAGS) &
        ~(ENABLE_ECHO_INPUT | ENABLE_LINE_INPUT | ENABLE_PROCESSED_INPUT | ENABLE_QUICK_EDIT_MODE);
    DWORD output_mode = ktui_saved_output_mode | ENABLE_PROCESSED_OUTPUT | ENABLE_VIRTUAL_TERMINAL_PROCESSING;
    if (!SetConsoleMode(ktui_input, input_mode)) return 0;
    if (!SetConsoleMode(ktui_output, output_mode)) {
        SetConsoleMode(ktui_input, ktui_saved_input_mode);
        return 0;
    }
    ktui_saved_output_cp = GetConsoleOutputCP();
    if (!ktui_saved_output_cp || !SetConsoleOutputCP(CP_UTF8)) {
        SetConsoleMode(ktui_output, ktui_saved_output_mode);
        SetConsoleMode(ktui_input, ktui_saved_input_mode);
        return 0;
    }
    ktui_reset_console_input();
    ktui_last_width = ktui_last_height = -1;
    ktui_native_size(&ktui_last_width, &ktui_last_height);
    ktui_have_saved_modes = 1;
    ktui_raw_depth = 1;
    return 1;
}

int32_t ktui_native_disable_raw(void) {
    if (ktui_raw_depth == 0) return 1;
    if (--ktui_raw_depth > 0) return 1;
    if (!ktui_have_saved_modes) return 0;
    ktui_have_saved_modes = 0;
    ktui_reset_console_input();
    BOOL input_ok = SetConsoleMode(ktui_input, ktui_saved_input_mode);
    BOOL output_ok = SetConsoleMode(ktui_output, ktui_saved_output_mode);
    BOOL cp_ok = SetConsoleOutputCP(ktui_saved_output_cp);
    return input_ok && output_ok && cp_ok;
}

int32_t ktui_native_is_tty(void) { return _isatty(_fileno(stdin)) && _isatty(_fileno(stdout)); }
int32_t ktui_native_write(ktui_u8_slice bytes) {
    // A CRT text descriptor can still convert bytes through its locale
    // after SetConsoleOutputCP(CP_UTF8). Use the wide console API for a
    // console handle. Redirected byte streams keep the original encoding.
    HANDLE output = GetStdHandle(STD_OUTPUT_HANDLE);
    DWORD mode;
    if (GetConsoleMode(output, &mode)) {
        WCHAR wide[4096];
        int64_t start = 0;
        while (start < bytes.len) {
            int chunk = bytes.len-start > 4096 ? 4096 : (int)(bytes.len-start);
            // Leave any UTF-8 scalar straddling the cut for the next call.
            if (start + chunk < bytes.len) {
                int end = chunk;
                while (end > chunk-4 && (bytes.data[start+end] & 0xC0) == 0x80) end--;
                if (end > chunk-4) chunk = end;
            }
            int n = MultiByteToWideChar(CP_UTF8, 0, (const char *)bytes.data+start,
                                        chunk, wide, 4096);
            if (n <= 0) return 0;
            for (DWORD offset = 0; offset < (DWORD)n; ) {
                DWORD wrote = 0;
                if (!WriteConsoleW(output,wide+offset,(DWORD)n-offset,&wrote,NULL) || !wrote) return 0;
                offset += wrote;
            }
            start += chunk;
        }
        return 1;
    }
    int64_t at = 0;
    while (at < bytes.len) {
        int chunk = bytes.len - at > 1048576 ? 1048576 : (int)(bytes.len - at);
        int written = _write(_fileno(stdout), bytes.data + at, (unsigned int)chunk);
        if (written <= 0) return 0;
        at += written;
    }
    return 1;
}

int32_t ktui_native_cursor_position(int32_t *x, int32_t *y) {
    CONSOLE_SCREEN_BUFFER_INFO info;
    if (!GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), &info)) return 0;
    *x = info.dwCursorPosition.X - info.srWindow.Left;
    *y = info.dwCursorPosition.Y - info.srWindow.Top;
    return *x >= 0 && *y >= 0;
}

static uint8_t ktui_windows_modifiers(DWORD state) {
    uint8_t result = 0;
    if (state & (LEFT_CTRL_PRESSED | RIGHT_CTRL_PRESSED)) result |= 2;
    if (state & (LEFT_ALT_PRESSED | RIGHT_ALT_PRESSED)) result |= 4;
    if (state & SHIFT_PRESSED) result |= 1;
    return result;
}

static uint32_t ktui_windows_key(WORD key, uint32_t *value) {
    *value = 0;
    switch (key) {
        case VK_BACK: return 0;
        case VK_RETURN: return 1;
        case VK_LEFT: return 2;
        case VK_RIGHT: return 3;
        case VK_UP: return 4;
        case VK_DOWN: return 5;
        case VK_HOME: return 6;
        case VK_END: return 7;
        case VK_PRIOR: return 8;
        case VK_NEXT: return 9;
        case VK_TAB: return 10;
        case VK_DELETE: return 12;
        case VK_INSERT: return 13;
        case VK_ESCAPE: return 16;
        case VK_CAPITAL: return 17;
        case VK_SCROLL: return 18;
        case VK_NUMLOCK: return 19;
        case VK_SNAPSHOT: return 20;
        case VK_PAUSE: return 21;
        case VK_APPS: return 22;
        case VK_CLEAR: return 23;
        case VK_MEDIA_PLAY_PAUSE: *value = 2; return 25;
        case VK_MEDIA_STOP: *value = 4; return 25;
        case VK_MEDIA_NEXT_TRACK: *value = 7; return 25;
        case VK_MEDIA_PREV_TRACK: *value = 8; return 25;
        case VK_VOLUME_DOWN: *value = 10; return 25;
        case VK_VOLUME_UP: *value = 11; return 25;
        case VK_VOLUME_MUTE: *value = 12; return 25;
        case VK_LSHIFT: *value = 0; return 26;
        case VK_LCONTROL: *value = 1; return 26;
        case VK_LMENU: *value = 2; return 26;
        case VK_LWIN: *value = 3; return 26;
        case VK_RSHIFT: *value = 6; return 26;
        case VK_RCONTROL: *value = 7; return 26;
        case VK_RMENU: *value = 8; return 26;
        case VK_RWIN: *value = 9; return 26;
        default:
            if (key >= VK_F1 && key <= VK_F24) { *value = key - VK_F1 + 1; return 14; }
            return 15;
    }
}
#endif

// Some console hosts forward VT cursor commands to a terminal but do not
// update the screen buffer position returned by the Win32 cursor query.
int32_t ktui_native_write_cursor(ktui_u8_slice bytes, int32_t x, int32_t y) {
    if (!ktui_native_write(bytes)) return 0;
#ifdef _WIN32
    HANDLE output = GetStdHandle(STD_OUTPUT_HANDLE);
    CONSOLE_SCREEN_BUFFER_INFO info;
    if (!GetConsoleScreenBufferInfo(output, &info)) return 0;
    if (x < 0 || y < 0 || x > info.srWindow.Right-info.srWindow.Left ||
        y > info.srWindow.Bottom-info.srWindow.Top) return 0;
    COORD target = {(SHORT)(info.srWindow.Left+x),(SHORT)(info.srWindow.Top+y)};
    if (target.X != info.dwCursorPosition.X || target.Y != info.dwCursorPosition.Y) {
        return SetConsoleCursorPosition(output,target) != 0;
    }
#else
    (void)x;
    (void)y;
#endif
    return 1;
}

int32_t ktui_native_pixels(int32_t *width, int32_t *height) {
#ifndef _WIN32
    struct winsize ws;
    if (ioctl(STDOUT_FILENO, TIOCGWINSZ, &ws) && ioctl(STDIN_FILENO, TIOCGWINSZ, &ws)) return 0;
    *width = ws.ws_xpixel;
    *height = ws.ws_ypixel;
#else
    CONSOLE_FONT_INFO font;
    int32_t columns, rows;
    if (!ktui_native_size(&columns, &rows) ||
        !GetCurrentConsoleFont(GetStdHandle(STD_OUTPUT_HANDLE), FALSE, &font)) return 0;
    *width = columns * font.dwFontSize.X;
    *height = rows * font.dwFontSize.Y;
#endif
    return 1;
}

static int ktui_check_resize(int32_t *kind, uint16_t *width, uint16_t *height) {
    int32_t columns = 0, rows = 0;
    if (ktui_native_size(&columns, &rows)) {
        if (ktui_last_width >= 0 && (columns != ktui_last_width || rows != ktui_last_height)) {
            *kind = 2;
            *width = (uint16_t)columns;
            *height = (uint16_t)rows;
        }
        ktui_last_width = columns;
        ktui_last_height = rows;
        if (*kind == 2) return 1;
    }
    return 0;
}

int32_t ktui_native_read_captured(int32_t *kind, uint32_t *code, uint32_t *value, uint8_t *modifiers,
    uint8_t *detail, uint16_t *x, uint16_t *y, uint16_t *width, uint16_t *height,
    k_rref text, int32_t timeout_ms,
    int32_t mouse_enabled, int32_t motion_enabled, int32_t focus_enabled) {
    *kind = 0; *code = 0; *value = 0; *modifiers = 0; *detail = 0;
    *x = 0; *y = 0; *width = 0; *height = 0;
#ifdef _WIN32
    if (ktui_repeat.remaining) {
        ktui_repeat.remaining--;
        *code = ktui_repeat.code;
        *value = ktui_repeat.value;
        *modifiers = ktui_repeat.modifiers;
        *detail = ktui_repeat.detail;
        return 1;
    }
#endif
    if (ktui_check_resize(kind, width, height)) return 1;
#ifndef _WIN32
    int64_t deadline = timeout_ms > 0 ? ktui_monotonic_ms() + timeout_ms : 0;
    for (;;) {
        int64_t now = ktui_monotonic_ms();
        if (deadline && now >= deadline) return 0;
        // Check for resize during a blocking read. Incomplete UTF-8,
        // CSI parameters, X10 and paste survive both resize and timeout.
        int slice = timeout_ms == 0 ? 0 : 50;
        if (deadline && deadline-now < slice) slice = (int)(deadline-now);
        int64_t ambiguity = ktui_decoder.ambiguous_until;
        if (ambiguity && ambiguity-now < slice) slice = ambiguity > now ? (int)(ambiguity-now) : 0;
        uint8_t byte;
        int status = ktui_read_byte(&byte, slice);
        if (status == 0) {
            if (ambiguity && ktui_monotonic_ms() >= ambiguity) {
                int esc = ktui_decoder.state == INPUT_ESC;
                uint32_t alt = ktui_decoder.state == INPUT_SS3 ? 'O' : '[';
                ktui_decoder.state = INPUT_IDLE;
                ktui_decoder.ambiguous_until = 0;
                ktui_emit_key(esc ? 16 : 24,esc ? 0 : alt,esc ? 0 : 4,0,kind,code,value,modifiers,detail);
                return 1;
            }
            if (ktui_check_resize(kind,width,height)) return 1;
            if (timeout_ms == 0) return 0;
            continue;
        }
        if (status > 0) status = ktui_feed_byte(byte,kind,code,value,modifiers,detail,x,y,text);
        // Reports queued before a mode change can still arrive. Consume
        // whole reports under the original deadline, including poll(0).
        if (status > 0 && ((*kind == 1 && (!mouse_enabled || (*detail == 3 && !motion_enabled))) ||
                           ((*kind == 3 || *kind == 4) && !focus_enabled))) {
            *kind = 0; *value = 0; *modifiers = 0; *detail = 0; *x = 0; *y = 0;
            continue;
        }
        if (status < 0) ktui_reset_decoder();
        if (status != 0) return status;
    }
#else
    HANDLE input = GetStdHandle(STD_INPUT_HANDLE);
    ULONGLONG started = GetTickCount64();
    INPUT_RECORD record;
    for (;;) {
        if (ktui_has_record) {
            record = ktui_pending_record;
            ktui_has_record = 0;
        } else {
            DWORD timeout = INFINITE;
            if (timeout_ms >= 0) {
                ULONGLONG elapsed = GetTickCount64() - started;
                timeout = elapsed >= (DWORD)timeout_ms ? 0 : (DWORD)timeout_ms - (DWORD)elapsed;
            }
            DWORD wait = WaitForSingleObject(input, timeout);
            if (wait == WAIT_TIMEOUT) return 0;
            if (wait != WAIT_OBJECT_0) return -1;
            DWORD count = 0;
            if (!ReadConsoleInputW(input, &record, 1, &count) || count == 0) return -1;
        }
        // Filter before pairing UTF-16 units. Ignored records must not
        // split a surrogate pair or interrupt a nonblocking queue drain.
        if (record.EventType == FOCUS_EVENT && !focus_enabled) record.EventType = 0;
        if (record.EventType == MOUSE_EVENT) {
            MOUSE_EVENT_RECORD m = record.Event.MouseEvent;
            if (!mouse_enabled || (!motion_enabled && m.dwEventFlags == MOUSE_MOVED &&
                                   !LOWORD(m.dwButtonState))) {
                ktui_mouse_buttons = 0;
                record.EventType = 0;
            }
        }
        // Menu and other internal notifications are not a poll timeout.
        if (record.EventType != KEY_EVENT && record.EventType != MOUSE_EVENT &&
            record.EventType != FOCUS_EVENT && record.EventType != WINDOW_BUFFER_SIZE_EVENT) {
            if (timeout_ms > 0 && GetTickCount64() - started >= (DWORD)timeout_ms) return 0;
            continue;
        }
        // A high surrogate may be the last available record. Preserve it across
        // polls without reading past the deadline or discarding unrelated input.
        WCHAR ch = record.EventType == KEY_EVENT ? record.Event.KeyEvent.uChar.UnicodeChar : 0;
        WCHAR high = ktui_high_surrogate.uChar.UnicodeChar;
        if (high) {
            ktui_high_surrogate.uChar.UnicodeChar = 0;
            if (ch < 0xDC00 || ch > 0xDFFF ||
                !!record.Event.KeyEvent.bKeyDown != !!ktui_high_surrogate.bKeyDown) {
                ktui_pending_record = record;
                ktui_has_record = 1;
                record.EventType = KEY_EVENT;
                record.Event.KeyEvent = ktui_high_surrogate;
                record.Event.KeyEvent.uChar.UnicodeChar = 0xFFFD;
                break;
            }
            *value = 0x10000u + (((uint32_t)high - 0xD800u) << 10) + (ch - 0xDC00u);
        } else if (ch >= 0xD800 && ch <= 0xDBFF) {
            ktui_high_surrogate = record.Event.KeyEvent;
            continue;
        }
        break;
    }
    if (record.EventType == KEY_EVENT) {
        KEY_EVENT_RECORD key_event = record.Event.KeyEvent;
        *modifiers = ktui_windows_modifiers(key_event.dwControlKeyState);
        *detail = key_event.bKeyDown ? (key_event.wRepeatCount > 1 ? 1 : 0) : 2;
        WCHAR ch = key_event.uChar.UnicodeChar;
        if (ch >= 0xDC00 && ch <= 0xDFFF) {
            *code = 24;
            if (!*value) *value = 0xFFFD;
        } else if ((*modifiers & 2) && key_event.wVirtualKeyCode >= 'A' &&
                   key_event.wVirtualKeyCode <= 'Z' && ch < 32) {
            *code = 24;
            *value = key_event.wVirtualKeyCode + ((*modifiers & 1) ? 0 : 'a' - 'A');
        } else if (ch >= 32 && ch != 127) {
            *code = 24;
            *value = ch;
        } else if (key_event.wVirtualKeyCode == VK_TAB && (*modifiers & 1)) {
            *code = 11;
        } else {
            *code = ktui_windows_key(key_event.wVirtualKeyCode, value);
        }
        DWORD flags = key_event.dwControlKeyState;
        WORD vk = key_event.wVirtualKeyCode;
        if (flags & CAPSLOCK_ON) *detail |= KEY_CAPS;
        if (flags & NUMLOCK_ON) *detail |= KEY_NUM;
        if ((vk >= VK_NUMPAD0 && vk <= VK_DIVIDE) || vk == VK_CLEAR ||
            (vk == VK_RETURN && (flags & ENHANCED_KEY)) ||
            (!(flags & ENHANCED_KEY) && ((vk >= VK_PRIOR && vk <= VK_DOWN) ||
                                        vk == VK_INSERT || vk == VK_DELETE))) *detail |= KEY_PAD;
        // An Alt-numpad entry can carry its completed character on Alt-up.
        if (*code == 15 && (vk == VK_SHIFT || vk == VK_MENU || vk == VK_CONTROL)) {
            int right = vk == VK_SHIFT ? key_event.wVirtualScanCode == 0x36 : !!(flags & ENHANCED_KEY);
            *code = 26;
            *value = (right ? 6 : 0) + (vk == VK_SHIFT ? 0 : vk == VK_CONTROL ? 1 : 2);
        }
        if (*code == 26) *modifiers |= (uint8_t)(1u << (*value % 6));
        if ((*detail & 3) == 1) {
            ktui_repeat.remaining = key_event.wRepeatCount - 1;
            ktui_repeat.code = *code;
            ktui_repeat.value = *value;
            ktui_repeat.modifiers = *modifiers;
            ktui_repeat.detail = *detail;
        }
        return 1;
    }
    if (record.EventType == WINDOW_BUFFER_SIZE_EVENT) {
        *kind = 2;
        int32_t columns, rows;
        if (ktui_native_size(&columns, &rows)) {
            *width = (uint16_t)(ktui_last_width = columns);
            *height = (uint16_t)(ktui_last_height = rows);
            return 1;
        }
        *width = (uint16_t)record.Event.WindowBufferSizeEvent.dwSize.X;
        *height = (uint16_t)record.Event.WindowBufferSizeEvent.dwSize.Y;
        return 1;
    }
    if (record.EventType == FOCUS_EVENT) { *kind = record.Event.FocusEvent.bSetFocus ? 3 : 4; return 1; }
    if (record.EventType == MOUSE_EVENT) {
        MOUSE_EVENT_RECORD mouse = record.Event.MouseEvent;
        *kind = 1;
        // Win32 sends buffer coordinates, while cursor queries and widgets
        // address the visible window. A scrollback offset can be nonzero.
        int column = mouse.dwMousePosition.X;
        int row = mouse.dwMousePosition.Y;
        CONSOLE_SCREEN_BUFFER_INFO info;
        if (GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), &info)) {
            column -= info.srWindow.Left;
            row -= info.srWindow.Top;
        }
        *x = column < 0 ? 0 : (uint16_t)column;
        *y = row < 0 ? 0 : (uint16_t)row;
        *modifiers = ktui_windows_modifiers(mouse.dwControlKeyState);
        DWORD buttons = LOWORD(mouse.dwButtonState);
        DWORD changed = ktui_mouse_buttons ^ buttons;
        DWORD button = mouse.dwEventFlags == 0 && changed ? changed : buttons;
        ktui_mouse_buttons = buttons;
        *value = (button & FROM_LEFT_1ST_BUTTON_PRESSED) ? 0 :
            (button & RIGHTMOST_BUTTON_PRESSED) ? 1 :
            (button & FROM_LEFT_2ND_BUTTON_PRESSED) ? 2 : 255;
        if (mouse.dwEventFlags == MOUSE_MOVED) *detail = buttons ? 2 : 3;
        else if (mouse.dwEventFlags == MOUSE_WHEELED) *detail = (short)HIWORD(mouse.dwButtonState) > 0 ? 5 : 4;
        else if (mouse.dwEventFlags == MOUSE_HWHEELED) *detail = (short)HIWORD(mouse.dwButtonState) > 0 ? 7 : 6;
        else *detail = (buttons & button) ? 0 : 1;
        return 1;
    }
    return 0;
#endif
}

// Preserve the raw adapter ABI for callers without a managed session.
int32_t ktui_native_read_event(int32_t *kind, uint32_t *code, uint32_t *value, uint8_t *modifiers,
    uint8_t *detail, uint16_t *x, uint16_t *y, uint16_t *width, uint16_t *height,
    k_rref text, int32_t timeout_ms) {
    return ktui_native_read_captured(kind,code,value,modifiers,detail,x,y,width,height,
                                     text,timeout_ms,1,1,1);
}

int32_t ktui_native_local_date(int32_t *year, int32_t *month, int32_t *day) {
    time_t now = time(NULL);
    struct tm parts;
    if (now == (time_t)-1) return 0;
#ifdef _WIN32
    if (localtime_s(&parts, &now) != 0) return 0;
#else
    if (!localtime_r(&now, &parts)) return 0;
#endif
    *year = parts.tm_year + 1900;
    *month = parts.tm_mon + 1;
    *day = parts.tm_mday;
    return 1;
}
