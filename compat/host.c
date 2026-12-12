#include "ktui.h"

// Use the compiler's packed slice declarations on both sides of the call.
int64_t ktui_split(int64_t *data, int64_t len, uint16_t *out, int64_t count) {
    char name[] = "ktui";
    char *argv[] = {name, 0};
    sl_i64 request = {data, len};
    sl_u16 response = {out, count};
    k_init(1, argv);
    int64_t status = ktui_layout(request, response);
    k_exit();
    return status;
}

int64_t ktui_text(const uint8_t *data, int64_t len, int64_t *ends, int64_t capacity) {
    char name[] = "ktui";
    char *argv[] = {name, 0};
    // K's generated slice types erase const. ktui_measure borrows read-only.
    sl_u8 text = {(uint8_t *)data, len};
    sl_i64 output = {ends, capacity};
    k_init(1, argv);
    int64_t result = ktui_measure(text, output);
    k_exit();
    return result;
}

int64_t ktui_changes(int64_t width, int64_t height, const uint8_t *prev, int64_t plen,
                      const uint8_t *next, int64_t nlen, int64_t *out, int64_t capacity) {
    char name[] = "ktui";
    char *argv[] = {name, 0};
    sl_u8 a = {(uint8_t *)prev, plen};
    sl_u8 b = {(uint8_t *)next, nlen};
    sl_i64 indices = {out, capacity};
    k_init(1, argv);
    int64_t count = ktui_frame_diff(width, height, a, b, indices);
    k_exit();
    return count;
}

int64_t ktui_merge_table(uint8_t *out, int64_t capacity) {
    char name[] = "ktui";
    char *argv[] = {name, 0};
    sl_u8 table = {out, capacity};
    k_init(1, argv);
    int64_t status = ktui_box_merges(table);
    k_exit();
    return status;
}

int64_t ktui_wrap(int64_t width, int64_t trim, const int64_t *tokens, int64_t len,
                  int64_t *out, int64_t capacity) {
    char name[] = "ktui";
    char *argv[] = {name, 0};
    sl_i64 input = {(int64_t *)tokens, len};
    sl_i64 output = {out, capacity};
    k_init(1, argv);
    int64_t result = ktui_wrap_ranges(width, trim, input, output);
    k_exit();
    return result;
}
