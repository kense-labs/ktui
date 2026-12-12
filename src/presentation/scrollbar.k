// Scrollbar appearance and cell rendering.
namespace ktui;

enum ScrollbarOrientation { VerticalRight, VerticalLeft, HorizontalBottom, HorizontalTop }
struct Scrollbar {
    orientation:     ScrollbarOrientation = ScrollbarOrientation.VerticalRight,
    position:        u64                  = 0,
    content_length:  u64                  = 0,
    viewport_length: u64                  = 0,
    style:           Style                = Style { .. },
    thumb_style:     Style                = Style { .. },
    track_style:     Style                = Style { .. },
    begin_style:     Style                = Style { .. },
    has_begin_style: bool                 = false,
    end_style:       Style                = Style { .. },
    has_end_style:   bool                 = false,
    thumb_symbol:    const u8[:]          = "█",
    track_symbol:    const u8[:]          = "",
    begin_symbol:    const u8[:]          = "",
    end_symbol:      const u8[:]          = "",
    arrows:          bool                 = true,
    show_begin:      bool                 = true,
    show_end:        bool                 = true,
    show_track:      bool                 = true,
}

fn with_scrollbar_symbols(s: Scrollbar, set: const ScrollbarSymbolSet&) -> Scrollbar {
    var out = s;
    out.track_symbol = set.track;
    out.thumb_symbol = set.thumb;
    out.begin_symbol = set.begin;
    out.end_symbol = set.end;
    return out;
}
fn with_scrollbar_styles(s: Scrollbar, thumb_style: Style, track_style: Style) -> Scrollbar {
    var out = s;
    out.thumb_style = thumb_style;
    out.track_style = track_style;
    return out;
}
fn with_scrollbar_arrow_styles(s: Scrollbar, begin_style: Style, end_style: Style) -> Scrollbar {
    var out = s;
    out.begin_style = begin_style;
    out.has_begin_style = true;
    out.end_style = end_style;
    out.has_end_style = true;
    return out;
}

fn render_scrollbar(buf: Buffer&, target: Rect, s: Scrollbar) {
    let area = target.intersection(buf.area);
    if area.is_empty() || s.content_length == 0 { return; }
    let vertical_scrollbar = s.orientation == ScrollbarOrientation.VerticalRight || s.orientation == ScrollbarOrientation.VerticalLeft;
    var track_area = area;
    if vertical_scrollbar {
        track_area.width = 1;
        track_area.x = if s.orientation == ScrollbarOrientation.VerticalLeft { area.x } else { area.right() - 1 };
    } else {
        track_area.height = 1;
        track_area.y = if s.orientation == ScrollbarOrientation.HorizontalTop { area.y } else { area.bottom() - 1 };
    }
    let track_length = if vertical_scrollbar { track_area.height as i64 } else { track_area.width as i64 };
    let begin_cells = if s.arrows && s.show_begin { 1 } else { 0 };
    let end_cells = if s.arrows && s.show_end { 1 } else { 0 };
    let usable = track_length - begin_cells - end_cells;
    if usable <= 0 { return; }
    let viewport = if s.viewport_length > 0 { s.viewport_length } else { track_length as u64 };
    let last = s.content_length - 1;
    let position = if s.position > last { last } else { s.position };
    let calculated = scroll_ratio(viewport, usable, last, viewport);
    let thumb_length = if calculated < 1 { 1 } else { calculated };
    let travel = usable - thumb_length;
    var thumb_start = 0;
    if s.content_length > viewport {
        let end = s.content_length - viewport;
        thumb_start = scroll_ratio(if position > end { end } else { position }, travel, end, 0);
    } else {
        thumb_start = scroll_ratio(position, usable, last, viewport);
        if thumb_start > travel { thumb_start = travel; }
    }
    for i in track_length {
        let x = if vertical_scrollbar { track_area.x as i64 } else { track_area.x + i };
        let y = if vertical_scrollbar { track_area.y + i } else { track_area.y as i64 };
        if begin_cells > 0 && i == 0 {
            let symbol = if s.begin_symbol.len > 0 { s.begin_symbol } else { if vertical_scrollbar { "▲" } else { "◄" } };
            let arrow_style = if s.has_begin_style { s.begin_style } else { s.track_style };
            buf.set_string(x, y, symbol, s.style.patch(arrow_style));
            continue;
        }
        if end_cells > 0 && i == track_length - 1 {
            let symbol = if s.end_symbol.len > 0 { s.end_symbol } else { if vertical_scrollbar { "▼" } else { "►" } };
            let arrow_style = if s.has_end_style { s.end_style } else { s.track_style };
            buf.set_string(x, y, symbol, s.style.patch(arrow_style));
            continue;
        }
        let in_thumb = i >= begin_cells + thumb_start && i < begin_cells + thumb_start + thumb_length;
        if !in_thumb && !s.show_track { continue; }
        let track_symbol = if s.track_symbol.len > 0 { s.track_symbol } else if vertical_scrollbar { "║" } else { "═" };
        let symbol = if in_thumb { s.thumb_symbol } else { track_symbol };
        buf.set_string(x, y, symbol, s.style.patch(if in_thumb { s.thumb_style } else { s.track_style }));
    }
}

fn render_scrollbar_state(buf: Buffer&, target: Rect, scrollbar: Scrollbar, state: ScrollbarState&) {
    var configured = scrollbar;
    configured.position = state.position;
    configured.content_length = state.content_length;
    configured.viewport_length = state.viewport_content_length;
    render_scrollbar(buf, target, configured);
}

fn render_widget(frame: Frame&, s: Scrollbar) { render_scrollbar(frame.buffer, frame.buffer.area, s); }
fn render_widget(frame: Frame&, s: Scrollbar, area: Rect) { render_scrollbar(frame.buffer, area, s); }
fn render_stateful_widget(frame: Frame&, s: Scrollbar, state: ScrollbarState&) {
    render_scrollbar_state(frame.buffer, frame.buffer.area, s, state);
}
fn render_stateful_widget(frame: Frame&, s: Scrollbar, state: ScrollbarState&, area: Rect) {
    render_scrollbar_state(frame.buffer, area, s, state);
}

fn is_vertical(o: ScrollbarOrientation) -> bool {
    o == ScrollbarOrientation.VerticalRight || o == ScrollbarOrientation.VerticalLeft
}
fn is_horizontal(o: ScrollbarOrientation) -> bool { !o.is_vertical() }
