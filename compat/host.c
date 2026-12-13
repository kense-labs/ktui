#include "ktui.h"

// Keep the K runtime initialized on the dedicated worker thread owned by
// compat/src/lib.rs::with_runtime, avoiding repeated mmap/sigaction churn.
static int ktui_k_ready = 0;

static void ktui_ensure_init(void) {
    if (!ktui_k_ready) {
        char name[] = "ktui";
        char *argv[] = {name, 0};
        k_init(1, argv);
        ktui_k_ready = 1;
    }
}

// Use the compiler's packed slice declarations on both sides of the call.
int64_t ktui_split(int64_t *data, int64_t len, uint16_t *out, int64_t count) {
    sl_i64 request = {data, len};
    sl_u16 response = {out, count};
    ktui_ensure_init();
    return ktui_layout(request, response);
}

int64_t ktui_text(const uint8_t *data, int64_t len, int64_t *ends, int64_t capacity) {
    // K's generated slice types erase const. ktui_measure borrows read-only.
    sl_u8 text = {(uint8_t *)data, len};
    sl_i64 output = {ends, capacity};
    ktui_ensure_init();
    return ktui_measure(text, output);
}

int64_t ktui_changes(int64_t width, int64_t height, const uint8_t *prev, int64_t plen,
                      const uint8_t *next, int64_t nlen, int64_t *out, int64_t capacity) {
    sl_u8 a = {(uint8_t *)prev, plen};
    sl_u8 b = {(uint8_t *)next, nlen};
    sl_i64 indices = {out, capacity};
    ktui_ensure_init();
    return ktui_frame_diff(width, height, a, b, indices);
}

int64_t ktui_merge_table(uint8_t *out, int64_t capacity) {
    sl_u8 table = {out, capacity};
    ktui_ensure_init();
    return ktui_box_merges(table);
}

int64_t ktui_wrap(int64_t width, int64_t trim, const int64_t *tokens, int64_t len,
                  int64_t *out, int64_t capacity) {
    sl_i64 input = {(int64_t *)tokens, len};
    sl_i64 output = {out, capacity};
    ktui_ensure_init();
    return ktui_wrap_ranges(width, trim, input, output);
}
