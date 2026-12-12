// Compile for Windows with the same klang.h used by the K package build.
// Inject console records without requiring an interactive console or changing it.
#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

static INPUT_RECORD records[64];
static unsigned front, back;
static DWORD test_wait(HANDLE handle, DWORD timeout) {
    (void)handle;
    assert(timeout == 0);
    return front < back ? WAIT_OBJECT_0 : WAIT_TIMEOUT;
}
static BOOL test_read(HANDLE handle, INPUT_RECORD *record, DWORD limit, DWORD *count) {
    (void)handle;
    assert(limit == 1 && front < back);
    *record = records[front++];
    *count = 1;
    return TRUE;
}
static BOOL screen_available;
static BOOL test_screen(HANDLE handle, CONSOLE_SCREEN_BUFFER_INFO *info) {
    (void)handle;
    if (!screen_available) return FALSE;
    *info = (CONSOLE_SCREEN_BUFFER_INFO){0};
    info->srWindow = (SMALL_RECT){5,10,84,33};
    info->dwCursorPosition = (COORD){12,13};
    return TRUE;
}
#define WaitForSingleObject test_wait
#define ReadConsoleInputW test_read
#define GetConsoleScreenBufferInfo test_screen
#include "../src/infrastructure/native.c"

static void push_key(WORD key, WCHAR ch, DWORD flags) {
    INPUT_RECORD *record = &records[back++];
    record->EventType = KEY_EVENT;
    KEY_EVENT_RECORD *k = &record->Event.KeyEvent;
    k->bKeyDown = TRUE;
    k->wRepeatCount = 1;
    k->wVirtualKeyCode = key;
    k->uChar.UnicodeChar = ch;
    k->dwControlKeyState = flags;
}
static void push_mouse(DWORD buttons, DWORD flags) {
    INPUT_RECORD *record = &records[back++];
    record->EventType = MOUSE_EVENT;
    record->Event.MouseEvent.dwButtonState = buttons;
    record->Event.MouseEvent.dwEventFlags = flags;
}
static int32_t kind;
static uint32_t code, value;
static uint8_t mods, detail;
static uint16_t x, y, width, height;
static int poll_record(void) {
    return ktui_native_read_event(&kind, &code, &value, &mods, &detail,
        &x, &y, &width, &height, (k_rref){0}, 0);
}
static int filtered(int mouse, int motion, int focus) {
    return ktui_native_read_captured(&kind,&code,&value,&mods,&detail,
        &x,&y,&width,&height,(k_rref){0},0,mouse,motion,focus);
}

static void capture_filters(void) {
    front = back = 0;
    push_key(0,0xD83D,0);
    records[back++].EventType = FOCUS_EVENT;
    push_mouse(RIGHTMOST_BUTTON_PRESSED,0);
    push_mouse(0,MOUSE_MOVED);
    assert(!filtered(0,0,0));
    push_key(0,0xDE00,0);
    assert(filtered(0,0,0) == 1 && kind == 0 && value == 0x1F600);
    push_mouse(0,MOUSE_MOVED);
    push_mouse(FROM_LEFT_1ST_BUTTON_PRESSED,MOUSE_MOVED);
    push_mouse(0,0);
    assert(filtered(1,0,0) == 1 && kind == 1 && detail == 2 && value == 0);
    assert(filtered(1,0,0) == 1 && kind == 1 && detail == 1 && value == 0);
    push_mouse(0,MOUSE_MOVED);
    assert(filtered(1,1,0) == 1 && kind == 1 && detail == 3);
    push_mouse((DWORD)WHEEL_DELTA << 16,MOUSE_WHEELED);
    records[back].EventType = FOCUS_EVENT;
    records[back++].Event.FocusEvent.bSetFocus = TRUE;
    assert(filtered(0,0,1) == 1 && kind == 3);
    push_mouse((DWORD)WHEEL_DELTA << 16,MOUSE_WHEELED);
    assert(filtered(1,0,0) == 1 && kind == 1 && detail == 5);
    assert(!filtered(1,1,1));
}

int main(void) {
    push_key('C', 3, LEFT_CTRL_PRESSED);
    assert(poll_record() && kind == 0 && code == 24 && value == 'c' && mods == 2);
    push_key('A', 'a', RIGHT_ALT_PRESSED);
    assert(poll_record() && code == 24 && value == 'a' && mods == 4);
    push_key(VK_TAB, 9, SHIFT_PRESSED);
    assert(poll_record() && code == 11 && mods == 1);
    push_key(0, 0xD83D, 0);
    assert(!poll_record());
    push_key(0, 0xDE00, 0);
    assert(poll_record() && code == 24 && value == 0x1F600);
    push_key(0, 0xD83D, 0);
    push_key(VK_LEFT, 0, 0);
    assert(poll_record() && code == 24 && value == 0xFFFD);
    assert(poll_record() && code == 2);
    push_key(0, 0xDE00, 0);
    assert(poll_record() && value == 0xFFFD);
    push_mouse(RIGHTMOST_BUTTON_PRESSED, 0);
    push_mouse(RIGHTMOST_BUTTON_PRESSED, MOUSE_MOVED);
    push_mouse(0, 0);
    assert(poll_record() && kind == 1 && value == 1 && detail == 0);
    assert(poll_record() && kind == 1 && value == 1 && detail == 2);
    assert(poll_record() && kind == 1 && value == 1 && detail == 1);
    assert(!poll_record());
    screen_available = TRUE;
    int32_t column, row;
    assert(ktui_native_cursor_position(&column,&row) && column == 7 && row == 3);
    push_mouse(0,MOUSE_MOVED);
    records[back-1].Event.MouseEvent.dwMousePosition = (COORD){12,13};
    assert(poll_record() == 1 && kind == 1 && x == 7 && y == 3 && detail == 3);
    push_mouse(0,MOUSE_MOVED);
    assert(poll_record() == 1 && x == 0 && y == 0);
    push_mouse((DWORD)WHEEL_DELTA << 16,MOUSE_WHEELED);
    assert(poll_record() == 1 && detail == 5);
    push_mouse((DWORD)(WORD)-WHEEL_DELTA << 16,MOUSE_HWHEELED);
    assert(poll_record() == 1 && detail == 6);
    records[back++].EventType = WINDOW_BUFFER_SIZE_EVENT;
    assert(poll_record() == 1 && kind == 2 && width == 80 && height == 24);
    records[back].EventType = FOCUS_EVENT;
    records[back++].Event.FocusEvent.bSetFocus = TRUE;
    assert(poll_record() == 1 && kind == 3);
    records[back++].EventType = FOCUS_EVENT;
    assert(poll_record() == 1 && kind == 4);
    push_key('Q','q',0);
    records[back-1].Event.KeyEvent.wRepeatCount = 2;
    assert(poll_record() == 1 && code == 24 && value == 'q' && detail == 1);
    assert(poll_record() == 1 && code == 24 && value == 'q' && detail == 1);
    push_key('Q','q',0);
    records[back-1].Event.KeyEvent.bKeyDown = FALSE;
    assert(poll_record() == 1 && code == 24 && value == 'q' && detail == 2);
    // Ignore menu notifications even when they precede a queued key.
    records[back++].EventType = MENU_EVENT;
    push_key(VK_F12,0,SHIFT_PRESSED | LEFT_ALT_PRESSED);
    records[back-1].Event.KeyEvent.wRepeatCount = 65535;
    push_key('Z','z',0);
    unsigned pending = back-1;
    for (unsigned i = 0; i < 65535; i++) {
        assert(poll_record() == 1 && kind == 0 && code == 14 && value == 12);
        assert(detail == 1 && mods == 5 && front == pending);
    }
    assert(poll_record() == 1 && value == 'z' && detail == 0 && mods == 0);
    push_key(0,0xD83D,SHIFT_PRESSED);
    records[back-1].Event.KeyEvent.wRepeatCount = 3;
    push_key(0,0xDE00,SHIFT_PRESSED);
    records[back-1].Event.KeyEvent.wRepeatCount = 3;
    for (int i = 0; i < 3; i++) {
        assert(poll_record() == 1 && value == 0x1F600 && detail == 1 && mods == 1);
    }
    push_key(0,0xD83D,LEFT_ALT_PRESSED);
    push_key(0,0xDE00,0);
    records[back-1].Event.KeyEvent.bKeyDown = FALSE;
    assert(poll_record() == 1 && value == 0xFFFD && mods == 4 && detail == 0);
    assert(poll_record() == 1 && value == 0xFFFD && mods == 0 && detail == 2);
    assert(!poll_record());
    push_key(VK_NUMPAD4,'4',NUMLOCK_ON|CAPSLOCK_ON);
    records[back-1].Event.KeyEvent.wRepeatCount = 3;
    for (int i=0; i<3; i++) {
        assert(poll_record() == 1 && code == 24 && value == '4' && mods == 0);
        assert(detail == (1|KEY_PAD|KEY_NUM|KEY_CAPS));
    }
    push_key(VK_RETURN,13,ENHANCED_KEY);
    assert(poll_record() == 1 && code == 1 && detail == KEY_PAD);
    push_key(VK_LEFT,0,ENHANCED_KEY);
    assert(poll_record() == 1 && code == 2 && !detail);
    push_key(VK_LEFT,0,0);
    assert(poll_record() == 1 && code == 2 && detail == KEY_PAD);
    push_key(VK_VOLUME_UP,0,0);
    assert(poll_record() == 1 && code == 25 && value == 11 && !detail);
    push_key(VK_MEDIA_PLAY_PAUSE,0,0);
    assert(poll_record() == 1 && code == 25 && value == 2);
    push_key(VK_CONTROL,0,ENHANCED_KEY);
    records[back-1].Event.KeyEvent.bKeyDown = FALSE;
    assert(poll_record() == 1 && code == 26 && value == 7 && mods == 2 && detail == 2);
    push_key(VK_MENU,0x00e9,0);
    records[back-1].Event.KeyEvent.bKeyDown = FALSE;
    assert(poll_record() == 1 && code == 24 && value == 0x00e9 && detail == 2);
    push_key(VK_SHIFT,0,0);
    records[back-1].Event.KeyEvent.wVirtualScanCode = 0x36;
    assert(poll_record() == 1 && code == 26 && value == 6 && mods == 1 && !detail);
    assert(!poll_record());
    capture_filters();
    puts("Windows console record tests passed");
    return 0;
}
