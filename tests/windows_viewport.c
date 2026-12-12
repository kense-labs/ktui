// Run in a dedicated Windows console. Exercise the same K child protocol as
// the ConPTY probe using a real viewport, input queue and frame trace.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include <string.h>
#include <wchar.h>

// The child mirrors each successfully submitted frame on stderr. Wine can
// forward VT output without reflecting those glyphs in its screen buffer.
static BOOL wait_for_frame(HANDLE process, HANDLE trace, const char *marker) {
    char bytes[32768];
    DWORD used = 0;
    for (int i = 0; i < 800; i++) {
        DWORD available = 0, count = 0;
        if (!PeekNamedPipe(trace,NULL,0,NULL,&available,NULL)) return FALSE;
        if (available) {
            if (available >= sizeof bytes-used) return FALSE;
            if (!ReadFile(trace,bytes+used,available,&count,NULL) || !count) return FALSE;
            used += count;
            bytes[used] = 0;
            if (strstr(bytes,marker)) return TRUE;
        }
        if (WaitForSingleObject(process,10) != WAIT_TIMEOUT) break;
    }
    fwrite(bytes,1,used,stderr);
    return FALSE;
}

static BOOL send_key(WCHAR ch, WORD repeats, BOOL down) {
    INPUT_RECORD record = {0};
    record.EventType = KEY_EVENT;
    record.Event.KeyEvent.bKeyDown = down;
    record.Event.KeyEvent.wRepeatCount = repeats;
    if (ch == L'k') record.Event.KeyEvent.dwControlKeyState = NUMLOCK_ON | CAPSLOCK_ON;
    record.Event.KeyEvent.uChar.UnicodeChar = ch;
    record.Event.KeyEvent.wVirtualKeyCode = ch - L'a' + L'A';
    DWORD count = 0;
    return WriteConsoleInputW(GetStdHandle(STD_INPUT_HANDLE), &record, 1, &count) && count == 1;
}

static BOOL send_capture_reports(void) {
    INPUT_RECORD records[2] = {0};
    records[0].EventType = FOCUS_EVENT;
    records[0].Event.FocusEvent.bSetFocus = TRUE;
    records[1].EventType = MOUSE_EVENT;
    records[1].Event.MouseEvent.dwMousePosition = (COORD){3,4};
    records[1].Event.MouseEvent.dwEventFlags = MOUSE_MOVED;
    DWORD count = 0;
    return WriteConsoleInputW(GetStdHandle(STD_INPUT_HANDLE),records,2,&count) && count == 2;
}

static BOOL resize_view(SHORT w, SHORT h) {
    HANDLE out = CreateFileW(L"CONOUT$", GENERIC_READ | GENERIC_WRITE,
                             FILE_SHARE_READ | FILE_SHARE_WRITE, NULL, OPEN_EXISTING, 0, NULL);
    if (out == INVALID_HANDLE_VALUE) return FALSE;
    SMALL_RECT view = {0,0,w-1,h-1};
    BOOL ok = SetConsoleWindowInfo(out, TRUE, &view);
    CloseHandle(out);
    return ok;
}

#define CHECK(expr) do { if (!(expr)) { \
    fprintf(stderr,"viewport check failed at %d: %s, Win32 %lu\n", __LINE__, #expr, GetLastError()); \
    goto cleanup; \
} } while (0)

int main(int argc, char **argv) {
    if (argc != 2 || strcmp(argv[1], "--isolated-console")) return 2;
    int result = 1;
    STARTUPINFOW startup = {0};
    PROCESS_INFORMATION process = {0};
    HANDLE trace = NULL, writer = NULL;
    SECURITY_ATTRIBUTES sa = {sizeof sa,NULL,TRUE};
    startup.cb = sizeof startup;
    startup.dwFlags = STARTF_USESTDHANDLES;
    startup.hStdInput = GetStdHandle(STD_INPUT_HANDLE);
    startup.hStdOutput = GetStdHandle(STD_OUTPUT_HANDLE);
    CHECK(SetHandleInformation(startup.hStdInput,HANDLE_FLAG_INHERIT,HANDLE_FLAG_INHERIT));
    CHECK(SetHandleInformation(startup.hStdOutput,HANDLE_FLAG_INHERIT,HANDLE_FLAG_INHERIT));
    CHECK(CreatePipe(&trace,&writer,&sa,0));
    CHECK(SetHandleInformation(trace,HANDLE_FLAG_INHERIT,0));
    startup.hStdError = writer;
    WCHAR child[32768], command[] = L"windows_terminal.exe --viewport";
    DWORD len = GetModuleFileNameW(NULL, child, 32768), status;
    CHECK(len && len < 32768);
    WCHAR *name = wcsrchr(child, L'\\');
    CHECK(name && name-child < 32768-32);
    wcscpy(name+1, L"windows_terminal.exe");
    CHECK(resize_view(60,16));
    CHECK(CreateProcessW(child,command,NULL,NULL,TRUE,0,NULL,NULL,&startup,&process));
    CHECK(wait_for_frame(process.hProcess,trace,"READY"));
    CHECK(send_capture_reports());
    CHECK(send_key(L'k',3,TRUE));
    CHECK(send_key(L'k',1,FALSE));
    CHECK(send_capture_reports());
    CHECK(wait_for_frame(process.hProcess,trace,"INPUT-OK"));
    CHECK(resize_view(37,9));
    CHECK(wait_for_frame(process.hProcess,trace,"RESIZED"));
    CHECK(send_key(L'q',1,TRUE));
    CHECK(WaitForSingleObject(process.hProcess,5000) == WAIT_OBJECT_0);
    CHECK(GetExitCodeProcess(process.hProcess,&status) && status == 0);
    result = 0;
cleanup:
    if (process.hProcess) {
        if (WaitForSingleObject(process.hProcess,0) == WAIT_TIMEOUT) {
            TerminateProcess(process.hProcess,1);
            WaitForSingleObject(process.hProcess,2000);
        }
        CloseHandle(process.hProcess);
        CloseHandle(process.hThread);
    }
    if (writer) CloseHandle(writer);
    if (trace) CloseHandle(trace);
    if (!result) puts("Windows viewport redraw passed");
    return result;
}
