// Run only in a dedicated console. This test uses actual console handles,
// screen contents and input queues. See tests/windows.py for isolation.
#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include "../src/infrastructure/native.c"

static int read_key(int32_t *vk, uint32_t *ch, int32_t *repeats) {
    int32_t event_type, a, b, c, d, wl, wt;
    uint32_t e, f;
    for (int i=0; i<16; i++) {
        int result = ktui_native_read_win_record(&event_type,&a,&b,&c,&d,&e,&f,&wl,&wt,1000);
        if (result != 1) return 0;
        if (event_type != KEY_EVENT) continue;
        *vk = c; *ch = e; *repeats = b;
        return 1;
    }
    return 0;
}

// Change the viewport while retaining the screen buffer. Size queries
// must expose the visible columns and rows, including after restoration.
static void check_window(HANDLE output, SMALL_RECT rect) {
    assert(SetConsoleWindowInfo(output,TRUE,&rect));
    int32_t width = 0, height = 0;
    assert(ktui_native_size(&width,&height));
    assert(width == rect.Right-rect.Left+1 && height == rect.Bottom-rect.Top+1);
}

int main(int argc, char **argv) {
    if (argc != 2 || strcmp(argv[1],"--isolated-console")) return 2;
    HANDLE input = GetStdHandle(STD_INPUT_HANDLE);
    HANDLE output = GetStdHandle(STD_OUTPUT_HANDLE);
    DWORD original_in, original_out, current;
    UINT cp = GetConsoleOutputCP();
    assert(cp && GetConsoleMode(input,&original_in) && GetConsoleMode(output,&original_out));
    int32_t w,h;
    assert(ktui_native_size(&w,&h) && w >= 12 && h >= 3);
    assert(ktui_native_enable_raw() && ktui_native_enable_raw());
    assert(GetConsoleOutputCP() == CP_UTF8);
    assert(GetConsoleMode(input,&current));
    assert(!(current & (ENABLE_ECHO_INPUT|ENABLE_LINE_INPUT|ENABLE_PROCESSED_INPUT|ENABLE_QUICK_EDIT_MODE)));
    assert((current & ENABLE_MOUSE_INPUT) && (current & ENABLE_WINDOW_INPUT));
    assert(GetConsoleMode(output,&current) && (current & ENABLE_VIRTUAL_TERMINAL_PROCESSING));
    assert(ktui_native_disable_raw() && GetConsoleOutputCP() == CP_UTF8);

    CONSOLE_SCREEN_BUFFER_INFO info;
    assert(GetConsoleScreenBufferInfo(output,&info));
    COORD at = {info.srWindow.Left+1,info.srWindow.Top+1};
    assert(SetConsoleCursorPosition(output,at));
    int32_t x,y;
    assert(ktui_native_cursor_position(&x,&y) && x == 1 && y == 1);
    static const uint8_t utf8[] = "ktui \xe7\x95\x8c";
    assert(ktui_native_write((ktui_u8_slice){utf8,sizeof utf8-1}));
    WCHAR line[8] = {0};
    DWORD count;
    assert(ReadConsoleOutputCharacterW(output,line,8,at,&count) && count >= 6);
    assert(!memcmp(line,L"ktui \x754c",6*sizeof(WCHAR)));

    // Cross the UTF-8 conversion boundary with both continuation lengths.
    // Carriage returns keep the test on the same row even on a small console.
    uint8_t boundary[4098];
    memset(boundary,'\r',sizeof boundary);
    for (int start=4094; start<=4095; start++) {
        memset(boundary+4094,'\r',4);
        memcpy(boundary+start,"\xe7\x95\x8c",3);
        assert(ktui_native_write((ktui_u8_slice){boundary,start+3}));
        assert(ReadConsoleOutputCharacterW(output,line,2,(COORD){0,at.Y},&count));
        assert(count >= 1 && line[0] == 0x754c);
    }

    SMALL_RECT smaller = info.srWindow;
    smaller.Right--;
    smaller.Bottom--;
    check_window(output,smaller);
    check_window(output,info.srWindow);

    INPUT_RECORD batch[6] = {0};
    for (int i=0; i<4; i++) {
        batch[i].EventType = KEY_EVENT;
        batch[i].Event.KeyEvent.bKeyDown = TRUE;
        batch[i].Event.KeyEvent.wRepeatCount = 1;
    }
    batch[0].Event.KeyEvent.uChar.UnicodeChar = 0x754c;
    batch[1].Event.KeyEvent.uChar.UnicodeChar = 0xd83d;
    batch[2].Event.KeyEvent.uChar.UnicodeChar = 0xde00;
    batch[3].Event.KeyEvent.wVirtualKeyCode = VK_LEFT;
    // Queue the entire sequence atomically so host input cannot interleave.
    batch[4] = batch[0];
    batch[4].Event.KeyEvent.wRepeatCount = 3;
    batch[5] = batch[3];
    assert(WriteConsoleInputW(input,batch,6,&count) && count == 6);
    assert(ktui_native_cursor_position(&x,&y));
    int32_t vk = 0, repeats = 0;
    uint32_t ch = 0;
    assert(read_key(&vk,&ch,&repeats) && ch == 0x754c && repeats == 1);
    assert(read_key(&vk,&ch,&repeats) && ch == 0xd83d && repeats == 1);
    assert(read_key(&vk,&ch,&repeats) && ch == 0xde00 && repeats == 1);
    assert(read_key(&vk,&ch,&repeats) && vk == VK_LEFT && repeats == 1);
    // Nested raw mode preserves ktui_raw_gen; only the outermost restore advances it.
    int64_t gen = ktui_native_raw_generation();
    assert(ktui_native_enable_raw() && ktui_native_raw_generation() == gen);
    assert(ktui_native_disable_raw() && ktui_native_raw_generation() == gen);
    assert(read_key(&vk,&ch,&repeats) && ch == 0x754c && repeats == 3);
    assert(ktui_native_disable_raw() && ktui_native_raw_generation() == gen + 1);
    assert(read_key(&vk,&ch,&repeats) && vk == VK_LEFT && repeats == 1);
    assert(ktui_native_enable_raw());
    assert(ktui_native_disable_raw());
    assert(GetConsoleMode(input,&current) && current == original_in);
    assert(GetConsoleMode(output,&current) && current == original_out);
    assert(GetConsoleOutputCP() == cp);
    puts("Windows console UTF-8, records, cursor, resize and modes passed");
    return 0;
}
