// Native terminal I/O bindings and checked size and position queries.
namespace ktui;

extern fn native_size(width: i32&, height: i32&) -> i32 = "ktui_native_size";
extern fn native_uses_vt_input() -> i32 = "ktui_native_uses_vt_input";
extern fn native_enable_raw() -> i32 = "ktui_native_enable_raw";
extern fn native_disable_raw() -> i32 = "ktui_native_disable_raw";
extern fn native_is_tty() -> i32 = "ktui_native_is_tty";
extern fn native_write(bytes: const u8[:]) -> i32 = "ktui_native_write";
extern fn native_write_cursor(bytes: const u8[:], x: i32, y: i32) -> i32 = "ktui_native_write_cursor";
extern fn native_cursor_position(x: i32&, y: i32&) -> i32 = "ktui_native_cursor_position";
extern fn native_set_alt_screen(active: i32) = "ktui_native_set_alt_screen";

fn cursor_position_with<ReadPos>(uses_vt: bool) -> Position, bool {
    if uses_vt { return posix_cursor_position(); }
    var x: i32 = 0;
    var y: i32 = 0;
    if ReadPos(x, y) != 1 || x < 0 || y < 0 || x > 65535 || y > 65535 {
        return Position { .. }, false;
    }
    return Position { x: x as u16, y: y as u16 }, true;
}

fn cursor_position() -> Position, bool {
    return cursor_position_with(native_uses_vt_input() != 0, native_cursor_position);
}

fn terminal_size_with<ReadSize>() -> Size, bool {
    var width:  i32 = 0;
    var height: i32 = 0;
    if ReadSize(width, height) != 1 || width <= 0 || height <= 0 || width > 65535 || height > 65535 {
        return Size { .. }, false;
    }
    return Size { width: width as u16, height: height as u16 }, true;
}

fn terminal_size() -> Size, bool { return terminal_size_with(native_size); }

extern fn native_pixels(width: i32&, height: i32&) -> i32 = "ktui_native_pixels";

fn window_size_with<ReadSize, ReadPixels>() -> WindowSize, bool {
    let size, ok = terminal_size_with(ReadSize);
    var w: i32 = 0;
    var h: i32 = 0;
    if ReadPixels(w, h) != 1 || w < 0 || w > 65535 || h < 0 || h > 65535 {
        w = 0;
        h = 0;
    }
    return WindowSize { columns_rows: size, pixels: Size { width: w as u16, height: h as u16 } }, ok;
}

fn window_size() -> WindowSize, bool { return window_size_with(native_size, native_pixels); }
