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
#include <fcntl.h>
#include <signal.h>
#include <stdlib.h>
#include <poll.h>
#include <sys/ioctl.h>
#include <termios.h>
#include <unistd.h>
#endif

typedef struct { const uint8_t *data; int64_t len; } ktui_u8_slice;
typedef struct { uint8_t *data; int64_t len; } ktui_u8_mut_slice;

int32_t ktui_native_uses_vt_input(void) {
#ifdef _WIN32
    return 0;
#else
    return 1;
#endif
}

#ifndef _WIN32
static struct termios ktui_saved_termios;
static int ktui_raw_depth;
static volatile sig_atomic_t ktui_have_saved_termios;
static volatile sig_atomic_t ktui_in_alt_screen;
static int64_t ktui_raw_gen;
static int32_t ktui_raw_width = -1;
static int32_t ktui_raw_height = -1;
static int ktui_winch_pipe[2] = {-1, -1};
static int ktui_signals_installed;
static int ktui_atexit_installed;
static struct sigaction ktui_prev_winch, ktui_prev_term, ktui_prev_hup, ktui_prev_quit;

static void ktui_write_async_safe(const char *s, size_t n) {
    size_t at = 0;
    while (at < n) {
        ssize_t w = write(STDOUT_FILENO, s + at, n - at);
        if (w > 0) { at += (size_t)w; continue; }
        if (w < 0 && errno == EINTR) continue;
        break;
    }
}

static void ktui_emergency_restore(void) {
    if (!ktui_have_saved_termios) return;
    ktui_have_saved_termios = 0;
    static const char reset_seq[] =
        "\x1b[<1u\x1b[?1004l\x1b[?2004l\x1b[?1003l\x1b[?1006l\x1b[?1002l\x1b[?1000l\x1b[0m\x1b[?25h";
    ktui_write_async_safe(reset_seq, sizeof reset_seq - 1);
    if (ktui_in_alt_screen) {
        ktui_in_alt_screen = 0;
        static const char leave_alt[] = "\x1b[?1049l";
        ktui_write_async_safe(leave_alt, sizeof leave_alt - 1);
    }
    tcsetattr(STDIN_FILENO, TCSAFLUSH, &ktui_saved_termios);
}

static void ktui_winch_handler(int sig) {
    (void)sig;
    int saved_errno = errno;
    if (ktui_winch_pipe[1] >= 0) {
        uint8_t byte = 'W';
        ssize_t ignored = write(ktui_winch_pipe[1], &byte, 1);
        (void)ignored;
    }
    errno = saved_errno;
}

static void ktui_term_signal_handler(int sig) {
    ktui_emergency_restore();
    struct sigaction sa;
    memset(&sa, 0, sizeof sa);
    sa.sa_handler = SIG_DFL;
    sigemptyset(&sa.sa_mask);
    sigaction(sig, &sa, NULL);
    raise(sig);
}

static void ktui_close_winch_pipe(void) {
    if (ktui_winch_pipe[0] >= 0) { close(ktui_winch_pipe[0]); ktui_winch_pipe[0] = -1; }
    if (ktui_winch_pipe[1] >= 0) { close(ktui_winch_pipe[1]); ktui_winch_pipe[1] = -1; }
}

static void ktui_install_signals(void) {
    if (!ktui_atexit_installed) {
        atexit(ktui_emergency_restore);
        ktui_atexit_installed = 1;
    }
    if (ktui_signals_installed) return;
    if (pipe(ktui_winch_pipe) == 0) {
        for (int i = 0; i < 2; i++) {
            int flags = fcntl(ktui_winch_pipe[i], F_GETFD);
            if (flags >= 0) fcntl(ktui_winch_pipe[i], F_SETFD, flags | FD_CLOEXEC);
            int sfl = fcntl(ktui_winch_pipe[i], F_GETFL);
            if (sfl >= 0) fcntl(ktui_winch_pipe[i], F_SETFL, sfl | O_NONBLOCK);
        }
    }
    struct sigaction sa;
    memset(&sa, 0, sizeof sa);
    sigemptyset(&sa.sa_mask);
    sa.sa_handler = ktui_winch_handler;
    sigaction(SIGWINCH, &sa, &ktui_prev_winch);
    sa.sa_handler = ktui_term_signal_handler;
    sigaction(SIGTERM, &sa, &ktui_prev_term);
    sigaction(SIGHUP, &sa, &ktui_prev_hup);
    sigaction(SIGQUIT, &sa, &ktui_prev_quit);
    ktui_signals_installed = 1;
}

static void ktui_uninstall_signals(void) {
    if (!ktui_signals_installed) return;
    sigaction(SIGWINCH, &ktui_prev_winch, NULL);
    sigaction(SIGTERM, &ktui_prev_term, NULL);
    sigaction(SIGHUP, &ktui_prev_hup, NULL);
    sigaction(SIGQUIT, &ktui_prev_quit, NULL);
    ktui_close_winch_pipe();
    ktui_signals_installed = 0;
}

void ktui_native_set_alt_screen(int32_t active) { ktui_in_alt_screen = active ? 1 : 0; }
int64_t ktui_native_raw_generation(void) { return ktui_raw_gen; }
void ktui_native_raw_size(int32_t *width, int32_t *height) {
    *width = ktui_raw_width;
    *height = ktui_raw_height;
}

int64_t ktui_native_monotonic_ms(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return 0;
    return (int64_t)ts.tv_sec * 1000 + (int64_t)(ts.tv_nsec / 1000000);
}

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
    ktui_raw_width = ktui_raw_height = -1;
    ktui_native_size(&ktui_raw_width, &ktui_raw_height);
    ktui_raw_gen++;
    ktui_have_saved_termios = 1;
    ktui_install_signals();
    ktui_raw_depth = 1;
    return 1;
}

int32_t ktui_native_disable_raw(void) {
    if (ktui_raw_depth == 0) return 1;
    ktui_raw_depth--;
    if (ktui_raw_depth > 0) return 1;
    if (!ktui_have_saved_termios) return 0;
    ktui_have_saved_termios = 0;
    ktui_in_alt_screen = 0;
    ktui_uninstall_signals();
    ktui_raw_width = ktui_raw_height = -1;
    ktui_raw_gen++;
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

int32_t ktui_native_read_raw(ktui_u8_mut_slice out, int32_t timeout_ms) {
    if (out.len <= 0) return 0;
    int64_t deadline = timeout_ms > 0 ? ktui_native_monotonic_ms() + timeout_ms : 0;
    struct pollfd fds[2];
    for (;;) {
        fds[0].fd = STDIN_FILENO;
        fds[0].events = POLLIN;
        fds[0].revents = 0;
        nfds_t nfds = 1;
        if (ktui_winch_pipe[0] >= 0) {
            fds[1].fd = ktui_winch_pipe[0];
            fds[1].events = POLLIN;
            fds[1].revents = 0;
            nfds = 2;
        }
        int wait = timeout_ms;
        if (deadline) {
            int64_t left = deadline - ktui_native_monotonic_ms();
            if (left <= 0) return 0;
            wait = (int)left;
        }
        int ready = poll(fds, nfds, wait);
        if (ready == 0) return 0;
        if (ready < 0) {
            if (errno == EINTR) continue;
            return -1;
        }
        if (nfds == 2 && (fds[1].revents & POLLIN)) {
            uint8_t drain[32];
            while (read(ktui_winch_pipe[0], drain, sizeof drain) > 0) {}
            return 0;
        }
        if (fds[0].revents & (POLLERR | POLLNVAL)) return -1;
        if (fds[0].revents & (POLLIN | POLLHUP)) {
            ssize_t count = read(STDIN_FILENO, out.data, (size_t)out.len);
            if (count > 0) return (int32_t)count;
            if (count == 0) return -1;
            if (errno == EINTR) continue;
            return -1;
        }
    }
}

// POSIX input decoding and cursor queries run in pure K (src/infrastructure/posix_input.k).
int32_t ktui_native_cursor_position(int32_t *x, int32_t *y) { (void)x; (void)y; return 0; }
int32_t ktui_native_read_win_record(int32_t *event_type, int32_t *a, int32_t *b, int32_t *c, int32_t *d,
    uint32_t *e, uint32_t *f, int32_t *win_left, int32_t *win_top, int32_t timeout_ms) {
    (void)event_type; (void)a; (void)b; (void)c; (void)d;
    (void)e; (void)f; (void)win_left; (void)win_top; (void)timeout_ms;
    return -1;
}
#else
static HANDLE ktui_input;
static HANDLE ktui_output;
static DWORD ktui_saved_input_mode;
static DWORD ktui_saved_output_mode;
static int ktui_raw_depth;
static int ktui_have_saved_modes;
static UINT ktui_saved_output_cp;
static int64_t ktui_raw_gen;
static int32_t ktui_raw_width = -1;
static int32_t ktui_raw_height = -1;

void ktui_native_set_alt_screen(int32_t active) { (void)active; }
int64_t ktui_native_raw_generation(void) { return ktui_raw_gen; }
void ktui_native_raw_size(int32_t *width, int32_t *height) {
    *width = ktui_raw_width;
    *height = ktui_raw_height;
}
int64_t ktui_native_monotonic_ms(void) { return (int64_t)GetTickCount64(); }
int32_t ktui_native_read_raw(ktui_u8_mut_slice out, int32_t timeout_ms) {
    (void)out; (void)timeout_ms; return -1;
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
    ktui_raw_width = ktui_raw_height = -1;
    ktui_native_size(&ktui_raw_width, &ktui_raw_height);
    ktui_raw_gen++;
    ktui_have_saved_modes = 1;
    ktui_raw_depth = 1;
    return 1;
}

int32_t ktui_native_disable_raw(void) {
    if (ktui_raw_depth == 0) return 1;
    if (--ktui_raw_depth > 0) return 1;
    if (!ktui_have_saved_modes) return 0;
    ktui_have_saved_modes = 0;
    ktui_raw_width = ktui_raw_height = -1;
    ktui_raw_gen++;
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

// Thin raw Win32 record reader; all Windows input decoding runs in pure K (src/infrastructure/windows_input.k).
int32_t ktui_native_read_win_record(int32_t *event_type, int32_t *a, int32_t *b, int32_t *c, int32_t *d,
    uint32_t *e, uint32_t *f, int32_t *win_left, int32_t *win_top, int32_t timeout_ms) {
    *event_type = 0; *a = 0; *b = 0; *c = 0; *d = 0; *e = 0; *f = 0; *win_left = 0; *win_top = 0;
    HANDLE input = GetStdHandle(STD_INPUT_HANDLE);
    DWORD timeout = timeout_ms < 0 ? INFINITE : (DWORD)timeout_ms;
    DWORD wait = WaitForSingleObject(input, timeout);
    if (wait == WAIT_TIMEOUT) return 0;
    if (wait != WAIT_OBJECT_0) return -1;
    INPUT_RECORD record;
    DWORD count = 0;
    if (!ReadConsoleInputW(input, &record, 1, &count) || count == 0) return -1;
    *event_type = (int32_t)record.EventType;
    if (record.EventType == KEY_EVENT) {
        *a = record.Event.KeyEvent.bKeyDown ? 1 : 0;
        *b = (int32_t)record.Event.KeyEvent.wRepeatCount;
        *c = (int32_t)record.Event.KeyEvent.wVirtualKeyCode;
        *d = (int32_t)record.Event.KeyEvent.wVirtualScanCode;
        *e = (uint32_t)record.Event.KeyEvent.uChar.UnicodeChar;
        *f = (uint32_t)record.Event.KeyEvent.dwControlKeyState;
    } else if (record.EventType == MOUSE_EVENT) {
        *a = (int32_t)record.Event.MouseEvent.dwMousePosition.X;
        *b = (int32_t)record.Event.MouseEvent.dwMousePosition.Y;
        *c = (int32_t)record.Event.MouseEvent.dwEventFlags;
        *e = (uint32_t)record.Event.MouseEvent.dwButtonState;
        *f = (uint32_t)record.Event.MouseEvent.dwControlKeyState;
        CONSOLE_SCREEN_BUFFER_INFO info;
        if (GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), &info)) {
            *win_left = (int32_t)info.srWindow.Left;
            *win_top = (int32_t)info.srWindow.Top;
        }
    } else if (record.EventType == WINDOW_BUFFER_SIZE_EVENT) {
        *a = (int32_t)record.Event.WindowBufferSizeEvent.dwSize.X;
        *b = (int32_t)record.Event.WindowBufferSizeEvent.dwSize.Y;
    } else if (record.EventType == FOCUS_EVENT) {
        *a = record.Event.FocusEvent.bSetFocus ? 1 : 0;
    }
    return 1;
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
