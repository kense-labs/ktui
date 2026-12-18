// Bind the ANSI encoder to the public synchronous backend API.
namespace ktui;

fn flush_with<F>(t: Terminal&) -> bool {
    return t.flush_encoded(encode_ansi) { plan, updates, bytes => F(updates, bytes) };
}

fn apply_buffer_with<F>(t: Terminal&) -> bool {
    return t.apply_encoded(encode_ansi) { plan, updates, bytes => F(updates, bytes) };
}

fn apply_buffer_to<B, Present>(t: Terminal&, b: B&) -> bool {
    return t.submit_frame(b, encode_ansi, Present);
}

fn try_draw_to<B, Measure, Present, F>(t: Terminal&, b: B&) -> bool {
    return t.try_submit(b, Measure, encode_ansi, Present, F);
}

fn draw_to<B, Measure, Present, F>(t: Terminal&, b: B&) -> bool {
    return t.try_draw_to(b, Measure, Present) { frame =>
        F(frame);
        true
    };
}
