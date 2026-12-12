// Isolated ConPTY host. The K child must acknowledge input and the resized
// viewport through the VT output stream before it receives the quit key.
#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0A00
#endif
#ifndef NTDDI_VERSION
#define NTDDI_VERSION 0x0A000006
#endif
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include <string.h>
#include <wchar.h>

static HANDLE output, stages[3];
static const char *markers[] = {"READY","INPUT-OK","RESIZED"};
static unsigned stage_count = 3;
static char transcript[65536];
static DWORD WINAPI drain(LPVOID unused) {
    (void)unused;
    DWORD n;
    size_t used = 0, cursor = 0;
    unsigned stage = 0;
    char block[4096];
    while (ReadFile(output,block,sizeof block,&n,NULL) && n) {
        // Keep a sliding suffix for markers crossing pipe reads.
        if (used+n >= sizeof transcript) {
            memmove(transcript,transcript+used-64,64);
            cursor = cursor > used-64 ? cursor-(used-64) : 0;
            used = 64;
        }
        memcpy(transcript+used,block,n);
        used += n;
        transcript[used] = 0;
        while (stage < stage_count) {
            char *marker = strstr(transcript+cursor, markers[stage]);
            if (!marker) break;
            cursor = (size_t)(marker-transcript)+strlen(markers[stage]);
            SetEvent(stages[stage++]);
        }
    }
    return 0;
}

#define REQUIRE(expr) do { if (!(expr)) { \
    fprintf(report,"ConPTY %s failed at line %d, Win32 %lu, HRESULT %#lx\n", \
            #expr,__LINE__,GetLastError(),(unsigned long)hr); goto cleanup; \
} } while(0)

// ConPTY can translate an alternate-buffer switch into an ordinary
// repaint. Check the original screen and modes inside the console.
static int panic_child(void) {
    HANDLE in = GetStdHandle(STD_INPUT_HANDLE), out = GetStdHandle(STD_OUTPUT_HANDLE);
    DWORD input, output_mode, actual, written, code;
    UINT cp = GetConsoleOutputCP();
    CONSOLE_CURSOR_INFO cursor;
    COORD origin = {0,0};
    WCHAR screen[7], child[32768], command[] = L"errors.exe panic";
    DWORD len = GetModuleFileNameW(NULL,child,32768);
    if (!len || len >= 32768) return 2;
    WCHAR *name = wcsrchr(child,L'\\');
    if (!name || name-child >= 32768-32) return 2;
    wcscpy(name+1,L"errors.exe");
    if (!GetConsoleMode(in,&input) || !GetConsoleMode(out,&output_mode) || !cp ||
        !SetConsoleCursorPosition(out,origin) ||
        !WriteConsoleW(out,L"PRIMARY\r\n",9,&written,NULL) || written != 9) return 3;
    PROCESS_INFORMATION process = {0};
    STARTUPINFOW startup = {0};
    startup.cb = sizeof startup;
    if (!CreateProcessW(child,command,NULL,NULL,FALSE,0,NULL,NULL,&startup,&process)) return 4;
    CloseHandle(process.hThread);
    BOOL success = WaitForSingleObject(process.hProcess,12000) == WAIT_OBJECT_0;
    if (!success) TerminateProcess(process.hProcess,2);
    success = success && GetExitCodeProcess(process.hProcess,&code) && code == 1;
    CloseHandle(process.hProcess);
    if (!success) return 5;
    if (!GetConsoleMode(in,&actual) || actual != input) return 6;
    if (!GetConsoleMode(out,&actual) || actual != output_mode || GetConsoleOutputCP() != cp) return 7;
    if (!GetConsoleCursorInfo(out,&cursor) || !cursor.bVisible) return 8;
    if (!ReadConsoleOutputCharacterW(out,screen,7,origin,&written) || written != 7 ||
        wmemcmp(screen,L"PRIMARY",7)) return 9;
    return 0;
}

int main(int argc, char **argv) {
    if (argc == 2 && !strcmp(argv[1],"--panic-child")) return panic_child();
    FILE *report = stderr;
    BOOL panic = argc > 1 && !strcmp(argv[1],"--panic");
    BOOL cancel = argc > 1 && !strcmp(argv[1],"--cancel");
    BOOL downloads = cancel || (argc > 1 && !strcmp(argv[1],"--downloads"));
    if (panic) {
        markers[0] = "Panic Handler Demo";
        markers[1] = "\x1b[?2004l";
        markers[2] = "intentional demo panic";
    } else if (downloads) {
        markers[0] = "worker 3";
        markers[1] = cancel ? "Cancelled" : "finished";
        markers[2] = "Done!";
        stage_count = cancel ? 2 : 3;
    }
    if (argc > 1 && !strcmp(argv[argc-1],"--report")) {
        report = fopen("conpty.log","wx");
        if (!report) return 2;
    }
    HRESULT hr = S_OK;
    HANDLE read_in = NULL, write_in = NULL, write_out = NULL, reader = NULL;
    HPCON console = NULL;
    STARTUPINFOEXW startup = {0};
    PROCESS_INFORMATION process = {0};
    SIZE_T length = 0;
    BOOL initialized = FALSE;
    DWORD exit_code = 1;
    int result = 1;
    WCHAR child[32768];
    DWORD len = GetModuleFileNameW(NULL,child,32768);
    REQUIRE(len && len < 32768);
    WCHAR *name = wcsrchr(child,L'\\');
    REQUIRE(name && name-child < 32768-32);
    if (!panic) wcscpy(name+1,downloads ? L"inline.exe" : L"windows_terminal.exe");
    WCHAR command[64];
    wcscpy(command,panic ? L"windows_conpty.exe --panic-child" : downloads ? L"inline.exe --quick" : L"windows_terminal.exe --conpty");
    REQUIRE(CreatePipe(&read_in,&write_in,NULL,0));
    REQUIRE(CreatePipe(&output,&write_out,NULL,0));
    for (int i=0;i<3;i++) {
        stages[i] = CreateEventW(NULL,TRUE,FALSE,NULL);
        REQUIRE(stages[i]);
    }
    reader = CreateThread(NULL,0,drain,NULL,0,NULL);
    REQUIRE(reader);
    COORD initial = {60,16}, resized = {37,9};
    hr = CreatePseudoConsole(initial,read_in,write_out,0,&console);
    REQUIRE(SUCCEEDED(hr));
    CloseHandle(read_in); read_in = NULL;
    CloseHandle(write_out); write_out = NULL;

    startup.StartupInfo.cb = sizeof startup;
    InitializeProcThreadAttributeList(NULL,1,0,&length);
    REQUIRE(length > 0);
    startup.lpAttributeList = HeapAlloc(GetProcessHeap(),0,length);
    REQUIRE(startup.lpAttributeList);
    initialized = InitializeProcThreadAttributeList(startup.lpAttributeList,1,0,&length);
    REQUIRE(initialized);
    REQUIRE(UpdateProcThreadAttribute(startup.lpAttributeList,0,
            PROC_THREAD_ATTRIBUTE_PSEUDOCONSOLE,console,sizeof console,NULL,NULL));
    REQUIRE(CreateProcessW(child,command,NULL,NULL,FALSE,EXTENDED_STARTUPINFO_PRESENT,
                           NULL,NULL,&startup.StartupInfo,&process));
    // The process can exit while ConPTY still has output queued.
    // Only wait here for prompts that need a response from the host.
    unsigned prompts = panic || downloads ? 1 : stage_count;
    for (unsigned i=0;i<prompts;i++) {
        HANDLE wait[] = {stages[i],process.hProcess};
        if (WaitForMultipleObjects(2,wait,FALSE,15000) != WAIT_OBJECT_0) {
            fprintf(report,"ConPTY missing %s\n",markers[i]);
            goto cleanup;
        }
        fprintf(report,"ConPTY acknowledged %s\n",markers[i]);
        fflush(report);
        if (panic || downloads) {
            if ((panic || cancel) && i == 0) {
                DWORD wrote;
                REQUIRE(WriteFile(write_in,panic ? "p" : "q",1,&wrote,NULL) && wrote == 1);
            }
        } else if (i == 1) {
            hr = ResizePseudoConsole(console,resized);
            if (hr == E_NOTIMPL) fprintf(report,"ResizePseudoConsole is not implemented by this host\n");
            REQUIRE(SUCCEEDED(hr));
        } else {
            DWORD wrote;
            REQUIRE(WriteFile(write_in,i == 0 ? "k" : "q",1,&wrote,NULL) && wrote == 1);
        }
    }
    REQUIRE(WaitForSingleObject(process.hProcess,5000) == WAIT_OBJECT_0);
    REQUIRE(GetExitCodeProcess(process.hProcess,&exit_code));
    if (exit_code) fprintf(report,"ConPTY child exit %lu\n",exit_code);
    REQUIRE(exit_code == 0);
    result = 0;
cleanup:
    if (process.hProcess) {
        if (WaitForSingleObject(process.hProcess,0) == WAIT_TIMEOUT) {
            TerminateProcess(process.hProcess,1);
            WaitForSingleObject(process.hProcess,3000);
        }
        CloseHandle(process.hProcess);
        CloseHandle(process.hThread);
    }
    if (initialized) DeleteProcThreadAttributeList(startup.lpAttributeList);
    if (startup.lpAttributeList) HeapFree(GetProcessHeap(),0,startup.lpAttributeList);
    if (write_in) CloseHandle(write_in);
    if (read_in) CloseHandle(read_in);
    if (write_out) CloseHandle(write_out);
    if (console) ClosePseudoConsole(console);
    if (reader) {
        if (WaitForSingleObject(reader,5000) != WAIT_OBJECT_0) {
            fprintf(report,"ConPTY output did not close\n");
            return 1;
        }
        CloseHandle(reader);
        if (result) fprintf(report,"ConPTY output bytes %zu\n",strlen(transcript));
    }
    if (!result) {
        for (unsigned i=prompts;i<stage_count;i++) {
            if (WaitForSingleObject(stages[i],0) != WAIT_OBJECT_0) {
                fprintf(report,"ConPTY missing %s after drain\n",markers[i]);
                result = 1;
                break;
            }
            fprintf(report,"ConPTY acknowledged %s\n",markers[i]);
        }
    }
    if (output) CloseHandle(output);
    for (int i=0;i<3;i++) if (stages[i]) CloseHandle(stages[i]);
    if (!result) fputs(panic ? "ConPTY panic cleanup and original console verified\n" : downloads ? "ConPTY inline workers and shutdown passed\n"
                                 : "ConPTY input, resize and shutdown passed\n",report);
    if (report != stderr) fclose(report);
    return result;
}
