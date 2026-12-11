/* ktui native TTY adapter. No rendering or widget logic lives here. */
#include <klang.h>
#include <stdint.h>
#include <stddef.h>
#include <string.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <io.h>
#include <stdio.h>
#else
#include <errno.h>
#include <poll.h>
#include <sys/ioctl.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>
#endif

typedef struct { const uint8_t *data; int64_t len; } ktui_u8_slice;

static int ktui_last_width = -1;
static int ktui_last_height = -1;

#ifndef _WIN32
static struct termios ktui_saved_termios;
static int ktui_raw_depth;
static int ktui_have_saved_termios;
static uint8_t ktui_pending[1024];
static size_t ktui_pending_len;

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

static int ktui_read_raw_byte(uint8_t *out, int timeout_ms) {
    struct pollfd fd;
    fd.fd = STDIN_FILENO;
    fd.events = POLLIN;
    fd.revents = 0;
    for (;;) {
        int ready = poll(&fd, 1, timeout_ms);
        if (ready == 0) return 0;
        if (ready < 0) {
            if (errno == EINTR) continue;
            return -1;
        }
        if (fd.revents & (POLLERR | POLLNVAL)) return -1;
        if (fd.revents & (POLLIN | POLLHUP)) {
            ssize_t count = read(STDIN_FILENO, out, 1);
            if (count == 1) return 1;
            if (count == 0) return -1;
            if (errno == EINTR) continue;
            return -1;
        }
    }
}

static int ktui_read_byte(uint8_t *out, int timeout_ms) {
    if (ktui_pending_len > 0) {
        *out = ktui_pending[0];
        ktui_pending_len--;
        memmove(ktui_pending, ktui_pending + 1, ktui_pending_len);
        return 1;
    }
    return ktui_read_raw_byte(out, timeout_ms);
}

static int ktui_pending_append(const uint8_t *bytes, size_t len) {
    if (len > sizeof(ktui_pending) - ktui_pending_len) return 0;
    memcpy(ktui_pending + ktui_pending_len, bytes, len);
    ktui_pending_len += len;
    return 1;
}

static int ktui_pending_prepend(uint8_t byte) {
    if (ktui_pending_len >= sizeof(ktui_pending)) return 0;
    if (ktui_pending_len > 0) memmove(ktui_pending + 1, ktui_pending, ktui_pending_len);
    ktui_pending[0] = byte;
    ktui_pending_len++;
    return 1;
}

int32_t ktui_native_cursor_position(int32_t *x, int32_t *y) {
    static const uint8_t query[] = { 0x1B, '[', '6', 'n' };
    ktui_u8_slice output = { query, 4 };
    if (!ktui_native_write(output)) return 0;
    uint8_t response[64];
    int len = 0;
    int escape = 0;
    int started = 0;
    for (int attempts = 0; attempts < 4096; attempts++) {
        uint8_t byte;
        if (ktui_read_raw_byte(&byte, attempts == 0 ? 500 : 100) != 1) return 0;
        if (!started) {
            if (escape) {
                if (byte == '[') { started = 1; len = 0; escape = 0; continue; }
                uint8_t prefix = 0x1B;
                if (!ktui_pending_append(&prefix, 1)) return 0;
                escape = 0;
            }
            if (byte == 0x1B) { escape = 1; continue; }
            if (!ktui_pending_append(&byte, 1)) return 0;
            continue;
        }
        if (byte == 'R') {
            int row = 0, column = 0, part = 0, parts = 0;
            int valid = 1;
            for (int i = 0; i < len; i++) {
                if (response[i] == ';') {
                    if (parts++ != 0) { valid = 0; break; }
                    row = part;
                    part = 0;
                } else if (response[i] >= '0' && response[i] <= '9') {
                    if (part > 1000000) { valid = 0; break; }
                    part = part * 10 + response[i] - '0';
                } else {
                    valid = 0;
                    break;
                }
            }
            column = part;
            if (valid && parts == 1 && row > 0 && column > 0) {
                *x = column - 1;
                *y = row - 1;
                return 1;
            }
            static const uint8_t csi[2] = { 0x1B, '[' };
            if (!ktui_pending_append(csi, 2)) return 0;
            if (len > 0 && !ktui_pending_append(response, (size_t)len)) return 0;
            if (!ktui_pending_append(&byte, 1)) return 0;
            started = 0;
            continue;
        }
        if (byte == 0x1B) {
            static const uint8_t csi[2] = { 0x1B, '[' };
            if (!ktui_pending_append(csi, 2)) return 0;
            if (len > 0 && !ktui_pending_append(response, (size_t)len)) return 0;
            started = 0;
            escape = 1;
            continue;
        }
        if (byte >= 0x40 && byte <= 0x7E) {
            static const uint8_t csi[2] = { 0x1B, '[' };
            if (!ktui_pending_append(csi, 2)) return 0;
            if (len > 0 && !ktui_pending_append(response, (size_t)len)) return 0;
            if (!ktui_pending_append(&byte, 1)) return 0;
            started = 0;
            continue;
        }
        if (len >= (int)sizeof(response)) return 0;
        response[len++] = byte;
    }
    return 0;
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

static int ktui_decode_utf8(uint8_t first, uint32_t *codepoint) {
    if (first < 0x80) { *codepoint = first; return 1; }
    int count;
    uint32_t cp;
    if (first >= 0xC2 && first <= 0xDF) { count = 1; cp = first & 0x1F; }
    else if (first >= 0xE0 && first <= 0xEF) { count = 2; cp = first & 0x0F; }
    else if (first >= 0xF0 && first <= 0xF4) { count = 3; cp = first & 7; }
    else { *codepoint = 0xFFFD; return 1; }
    for (int i = 0; i < count; i++) {
        uint8_t next;
        if (ktui_read_byte(&next, 30) != 1) { *codepoint = 0xFFFD; return 1; }
        int invalid_second = i == 0 && ((first == 0xE0 && next < 0xA0) ||
            (first == 0xED && next > 0x9F) || (first == 0xF0 && next < 0x90) ||
            (first == 0xF4 && next > 0x8F));
        if ((next & 0xC0) != 0x80 || invalid_second) {
            ktui_pending_prepend(next);
            *codepoint = 0xFFFD;
            return 1;
        }
        cp = (cp << 6) | (next & 0x3F);
    }
    *codepoint = cp;
    return 1;
}

static int ktui_read_paste(k_rref text) {
    static const uint8_t terminator[6] = { 0x1B, '[', '2', '0', '1', '~' };
    int matched = 0;
    for (;;) {
        uint8_t byte;
        int status = ktui_read_byte(&byte, 1000);
        if (status != 1) {
            if (status == 0 && matched > 0) k_bld_append(text, (const char *)terminator, matched);
            return status < 0 ? -1 : 1;
        }
        if (byte == terminator[matched]) {
            matched++;
            if (matched == 6) return 1;
            continue;
        }
        if (matched > 0) {
            k_bld_append(text, (const char *)terminator, matched);
            matched = 0;
        }
        if (byte == terminator[0]) matched = 1;
        else k_bld_append(text, (const char *)&byte, 1);
    }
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
        case 57427: return 23;
        default:
            if (key >= 57364 && key <= 57387) { *value = (uint32_t)(key - 57363); return 14; }
            if (key > 0 && key <= 0x10FFFF) { *value = (uint32_t)key; return 24; }
            return 15;
    }
}

static int ktui_parse_csi(uint8_t final, const uint8_t *params, int len,
    int32_t *kind, uint32_t *code, uint32_t *value, uint8_t *modifiers, uint8_t *detail,
    uint16_t *x, uint16_t *y, k_rref text) {
    if (len == 0 && final == 'I') { *kind = 3; return 1; }
    if (len == 0 && final == 'O') { *kind = 4; return 1; }
    if (len == 3 && final == '~' && memcmp(params, "200", 3) == 0) {
        *kind = 5;
        return ktui_read_paste(text);
    }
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
                        first = ktui_parse_decimal(params, len, &at, 0);
                        break;
                    }
                }
            }
            if (part < 2) return 0;
        }
        mapped = ktui_functional_key(first, &key_value);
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
        case 'E': mapped = 23; break;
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
        uint32_t cp;
        ktui_decode_utf8(byte, &cp);
        ktui_emit_key(24, cp, extra_mods, 0, kind, code, value, modifiers, detail);
    }
}

static int ktui_read_escape(int32_t *kind, uint32_t *code, uint32_t *value, uint8_t *modifiers,
    uint8_t *detail, uint16_t *x, uint16_t *y, k_rref text) {
    uint8_t byte;
    int status = ktui_read_byte(&byte, 30);
    if (status == 0) {
        ktui_emit_key(16, 0, 0, 0, kind, code, value, modifiers, detail);
        return 1;
    }
    if (status < 0) return -1;
    if (byte != '[' && byte != 'O') {
        ktui_emit_plain_byte(byte, 4, kind, code, value, modifiers, detail);
        return 1;
    }
    if (byte == 'O') {
        int s2 = ktui_read_byte(&byte, 30);
        if (s2 == 0) {
            ktui_emit_key(24, (uint32_t)'O', 4, 0, kind, code, value, modifiers, detail);
            return 1;
        }
        if (s2 < 0) return -1;
        if (byte == 0x1B) {
            ktui_pending_prepend(byte);
            ktui_emit_key(24, (uint32_t)'O', 4, 0, kind, code, value, modifiers, detail);
            return 1;
        }
        if (byte >= 'P' && byte <= 'S') {
            ktui_emit_key(14, (uint32_t)(byte - 'P' + 1), 0, 0, kind, code, value, modifiers, detail);
            return 1;
        }
        if (byte == 'A' || byte == 'B' || byte == 'C' || byte == 'D') {
            uint32_t mapped = byte == 'A' ? 4 : byte == 'B' ? 5 : byte == 'C' ? 3 : 2;
            ktui_emit_key(mapped, 0, 0, 0, kind, code, value, modifiers, detail);
            return 1;
        }
        if (byte == 'H' || byte == 'F') {
            ktui_emit_key(byte == 'H' ? 6 : 7, 0, 0, 0, kind, code, value, modifiers, detail);
            return 1;
        }
        return 0;
    }
    uint8_t params[64];
    int len = 0;
    for (;;) {
        int s2 = ktui_read_byte(&byte, 30);
        if (s2 < 0) return -1;
        if (s2 == 0) {
            if (len == 0) {
                ktui_emit_key(24, (uint32_t)'[', 4, 0, kind, code, value, modifiers, detail);
                return 1;
            }
            return 0;
        }
        if (byte == 0x1B) {
            ktui_pending_prepend(byte);
            if (len == 0) {
                ktui_emit_key(24, (uint32_t)'[', 4, 0, kind, code, value, modifiers, detail);
                return 1;
            }
            return 0;
        }
        if (byte >= 0x40 && byte <= 0x7E) {
            if (byte == 'M' && len == 0) {
                uint8_t legacy[3];
                for (int i = 0; i < 3; i++) if (ktui_read_byte(&legacy[i], 100) != 1) return 0;
                if (legacy[0] < 32) return 0;
                return ktui_emit_mouse(legacy[0] - 32, legacy[1] - 32, legacy[2] - 32, 1,
                    kind, value, modifiers, detail, x, y);
            }
            return ktui_parse_csi(byte, params, len, kind, code, value, modifiers, detail, x, y, text);
        }
        if (len < (int)sizeof(params)) params[len++] = byte;
    }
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
    if (!SetConsoleMode(ktui_input, input_mode) || !SetConsoleMode(ktui_output, output_mode)) return 0;
    ktui_have_saved_modes = 1;
    ktui_raw_depth = 1;
    return 1;
}

int32_t ktui_native_disable_raw(void) {
    if (ktui_raw_depth == 0) return 1;
    if (--ktui_raw_depth > 0) return 1;
    if (!ktui_have_saved_modes) return 0;
    ktui_have_saved_modes = 0;
    return SetConsoleMode(ktui_input, ktui_saved_input_mode) && SetConsoleMode(ktui_output, ktui_saved_output_mode);
}

int32_t ktui_native_is_tty(void) { return _isatty(_fileno(stdin)) && _isatty(_fileno(stdout)); }
int32_t ktui_native_write(ktui_u8_slice bytes) {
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
        default:
            if (key >= VK_F1 && key <= VK_F24) { *value = key - VK_F1 + 1; return 14; }
            return 15;
    }
}
#endif

int32_t ktui_native_read_event(int32_t *kind, uint32_t *code, uint32_t *value, uint8_t *modifiers,
    uint8_t *detail, uint16_t *x, uint16_t *y, uint16_t *width, uint16_t *height,
    k_rref text, int32_t timeout_ms) {
    *kind = 0; *code = 0; *value = 0; *modifiers = 0; *detail = 0;
    *x = 0; *y = 0; *width = 0; *height = 0;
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
#ifndef _WIN32
    int64_t deadline = timeout_ms > 0 ? ktui_monotonic_ms() + (int64_t)timeout_ms : 0;
    for (;;) {
        int wait_ms = timeout_ms;
        if (timeout_ms > 0) {
            int64_t left = deadline - ktui_monotonic_ms();
            if (left <= 0) {
                if (ktui_pending_len == 0) return 0;
                wait_ms = 0;
            } else {
                wait_ms = left > 2147483647 ? 2147483647 : (int)left;
            }
        }
        uint8_t first;
        int status = ktui_read_byte(&first, wait_ms);
        if (status <= 0) return status;
        if (first == 0x1B) {
            int esc = ktui_read_escape(kind, code, value, modifiers, detail, x, y, text);
            if (esc != 0) return esc;
            continue;
        }
        ktui_emit_plain_byte(first, 0, kind, code, value, modifiers, detail);
        return 1;
    }
#else
    HANDLE input = GetStdHandle(STD_INPUT_HANDLE);
    DWORD wait = WaitForSingleObject(input, timeout_ms < 0 ? INFINITE : (DWORD)timeout_ms);
    if (wait == WAIT_TIMEOUT) return 0;
    if (wait != WAIT_OBJECT_0) return -1;
    INPUT_RECORD record;
    DWORD count = 0;
    if (!ReadConsoleInputW(input, &record, 1, &count) || count == 0) return -1;
    if (record.EventType == KEY_EVENT) {
        KEY_EVENT_RECORD key_event = record.Event.KeyEvent;
        *modifiers = ktui_windows_modifiers(key_event.dwControlKeyState);
        *detail = key_event.bKeyDown ? (key_event.wRepeatCount > 1 ? 1 : 0) : 2;
        WCHAR ch = key_event.uChar.UnicodeChar;
        if (ch >= 0xD800 && ch <= 0xDBFF) {
            INPUT_RECORD low;
            if (ReadConsoleInputW(input, &low, 1, &count) && count == 1 && low.EventType == KEY_EVENT) {
                WCHAR trail = low.Event.KeyEvent.uChar.UnicodeChar;
                if (trail >= 0xDC00 && trail <= 0xDFFF) *value = 0x10000u + (((uint32_t)ch - 0xD800u) << 10) + ((uint32_t)trail - 0xDC00u);
            }
            *code = 24;
        } else if (ch > 0 && ch != '\r' && ch != '\n' && ch != '\t' && ch != 8 && (*modifiers & 6) == 0) {
            *code = 24;
            *value = (uint32_t)ch;
        } else {
            *code = ktui_windows_key(key_event.wVirtualKeyCode, value);
        }
        return 1;
    }
    if (record.EventType == WINDOW_BUFFER_SIZE_EVENT) {
        *kind = 2;
        *width = (uint16_t)record.Event.WindowBufferSizeEvent.dwSize.X;
        *height = (uint16_t)record.Event.WindowBufferSizeEvent.dwSize.Y;
        return 1;
    }
    if (record.EventType == FOCUS_EVENT) { *kind = record.Event.FocusEvent.bSetFocus ? 3 : 4; return 1; }
    if (record.EventType == MOUSE_EVENT) {
        MOUSE_EVENT_RECORD mouse = record.Event.MouseEvent;
        *kind = 1;
        *x = (uint16_t)mouse.dwMousePosition.X;
        *y = (uint16_t)mouse.dwMousePosition.Y;
        *modifiers = ktui_windows_modifiers(mouse.dwControlKeyState);
        *value = (mouse.dwButtonState & FROM_LEFT_1ST_BUTTON_PRESSED) ? 0 :
            (mouse.dwButtonState & RIGHTMOST_BUTTON_PRESSED) ? 1 :
            (mouse.dwButtonState & FROM_LEFT_2ND_BUTTON_PRESSED) ? 2 : 255;
        if (mouse.dwEventFlags == MOUSE_MOVED) *detail = mouse.dwButtonState ? 2 : 3;
        else if (mouse.dwEventFlags == MOUSE_WHEELED) *detail = (short)HIWORD(mouse.dwButtonState) > 0 ? 5 : 4;
        else if (mouse.dwEventFlags == MOUSE_HWHEELED) *detail = (short)HIWORD(mouse.dwButtonState) > 0 ? 7 : 6;
        else *detail = mouse.dwButtonState ? 0 : 1;
        return 1;
    }
    return 0;
#endif
}
