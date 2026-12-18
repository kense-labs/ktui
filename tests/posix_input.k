// Pure-K exhaustive POSIX input decoder, ring buffer, cursor-reply and poll boundary tests.
import ktui from "..";

fn feed_seq(s: ktui::PosixInput&, bytes: const u8[:], paste: u8[>..]&) -> ktui::PosixOutcome {
    assert(bytes.len > 0);
    for i in (bytes.len - 1) {
        let r = ktui::posix_feed_byte(s, bytes[i], 1000, paste);
        match r.status { NeedMore => {}, _ => { assert(false); } }
    }
    return ktui::posix_feed_byte(s, bytes[bytes.len - 1], 1000, paste);
}

fn extended_keys() {
    var s = ktui::PosixInput { .. };
    var paste: u8[>..] = [];
    // Every Kitty modifier mask, press/repeat/release and keypad identity.
    for mask in 256 {
        for action in 1..4 {
            var seq: u8[>..] = [];
            format(seq, "\x1b[57403;", mask + 1, ":", action, "u");
            let r = feed_seq(s, seq, paste);
            assert(r.status == ktui::PosixStep.Emitted);
            assert(r.kind == 0 && r.code == 24 && r.value == '4');
            let expected = ((mask & 57) | ((mask & 2) << 1) | ((mask & 4) >> 1)) as u8;
            let want_detail = ((action - 1) | 4 | ((mask >> 6) << 3)) as u8;
            assert(r.modifiers == expected && r.detail == want_detail);
        }
    }
    let keypad = "0123456789./*-+\r=,";
    let nav = [2, 3, 4, 5, 8, 9, 6, 7, 13, 12, 23];
    for i in 57364..57455 {
        var seq: u8[>..] = [];
        format(seq, "\x1b[", i, "u");
        let r = feed_seq(s, seq, paste);
        assert(r.status == ktui::PosixStep.Emitted && r.kind == 0);
        if i <= 57398 {
            assert(r.code == 14 && r.value == ((i - 57363) as u32));
        } else if i <= 57427 {
            assert(r.detail == 4);
            if i == 57414 { assert(r.code == 1); }
            else if i <= 57416 { assert(r.code == 24 && r.value == keypad[i - 57399]); }
            else { assert(r.code == (nav[i - 57417] as u32)); }
        } else if i <= 57440 {
            assert(r.code == 25 && r.value == ((i - 57428) as u32) && r.detail == 0);
        } else {
            assert(r.code == 26 && r.value == ((i - 57441) as u32) && r.detail == 0);
            let expected_mod: u8 = if i < 57453 { (1 << ((i - 57441) % 6)) as u8 } else { 0 };
            assert(r.modifiers == expected_mod);
        }
    }
    assert(feed_seq(s, "\x1b[?11u", paste).status == ktui::PosixStep.NeedMore);
    assert(feed_seq(s, "\x1b[u", paste).status == ktui::PosixStep.NeedMore);
    assert(feed_seq(s, "\x1b[55296u", paste).status == ktui::PosixStep.NeedMore);
    assert(feed_seq(s, "\x1b[57343u", paste).status == ktui::PosixStep.NeedMore);
    assert(feed_seq(s, "\x1b[1114112u", paste).status == ktui::PosixStep.NeedMore);
    let r_bt = feed_seq(s, "\x1b[9;2u", paste);
    assert(r_bt.status == ktui::PosixStep.Emitted && r_bt.code == 11 && r_bt.modifiers == 1);
    let r_mok = feed_seq(s, "\x1b[27;5;57403~", paste);
    assert(r_mok.status == ktui::PosixStep.Emitted && r_mok.code == 24 &&
        r_mok.value == 57403 && r_mok.detail == 0 && r_mok.modifiers == 2);
    let r_lock = feed_seq(s, "\x1b[1;193:3A", paste);
    assert(r_lock.status == ktui::PosixStep.Emitted && r_lock.code == 4 &&
        r_lock.modifiers == 0 && r_lock.detail == 26);
}

fn check_scalar(s: ktui::PosixInput&, cp: u32, paste: u8[>..]&) {
    var bytes: u8[4] = [0; 4];
    let len = if cp < 0x800 { 2 } else if cp < 0x10000 { 3 } else { 4 };
    var rest = cp;
    var j = len - 1;
    while j > 0 {
        bytes[j] = (0x80 | (rest & 63)) as u8;
        rest >>= 6;
        j--;
    }
    let lead: u32 = if len == 2 { 0xC0 } else if len == 3 { 0xE0 } else { 0xF0 };
    bytes[0] = (lead | rest) as u8;
    for i in len {
        let r = ktui::posix_feed_byte(s, bytes[i], 1000, paste);
        if i + 1 < len {
            assert(r.status == ktui::PosixStep.NeedMore);
        } else {
            assert(r.status == ktui::PosixStep.Emitted);
            assert(r.kind == 0 && r.code == 24 && r.value == cp && r.modifiers == 0 && r.detail == 0);
        }
    }
}

fn check_invalid(s: ktui::PosixInput&, lead: u8, next: u8, paste: u8[>..]&) {
    let r1 = ktui::posix_feed_byte(s, lead, 1000, paste);
    assert(r1.status == ktui::PosixStep.NeedMore);
    let r2 = ktui::posix_feed_byte(s, next, 1000, paste);
    assert(r2.status == ktui::PosixStep.Emitted && r2.value == 0xFFFD);
    let saved, ok = ktui::posix_ring_pop(s);
    assert(ok && saved == next && s.ring_len == 0);
    let r3 = ktui::posix_feed_byte(s, saved, 1000, paste);
    let want: u32 = if next < 128 { next } else { 0xFFFD };
    assert(r3.status == ktui::PosixStep.Emitted && r3.value == want);
}

fn check_paste_boundary(s: ktui::PosixInput&, length: i64) {
    var out: u8[>..] = [];
    let begin = "\x1b[200~";
    let end = "\x1b[201~";
    for i in 6 {
        let r = ktui::posix_feed_byte(s, begin[i], 1000, out);
        assert(r.status == ktui::PosixStep.NeedMore);
    }
    for i in length {
        let r = ktui::posix_feed_byte(s, (i & 255) as u8, 1000, out);
        assert(r.status == ktui::PosixStep.NeedMore);
    }
    for i in 6 {
        let r = ktui::posix_feed_byte(s, end[i], 1000, out);
        if i < 5 {
            assert(r.status == ktui::PosixStep.NeedMore);
        } else {
            assert(r.status == ktui::PosixStep.Emitted && r.kind == 5);
        }
    }
    assert(out.len == length);
    for i in length { assert(out[i] == ((i & 255) as u8)); }
    assert(s.paste_len == 0 && s.state == ktui::PosixState.Idle);
}

fn query_boundaries() {
    var s = ktui::PosixInput { .. };
    var fd_in:  u8[>..] = [];
    var fd_pos: i64     = 0;
    var fd_eof = false;
    var fd_out:   u8[>..] = [];
    var clock_ms: i64     = 1000;
    var paste:    u8[>..] = [];

    fn mock_write(bytes: const u8[:]) -> bool {
        fd_out.append(bytes);
        return true;
    }
    fn mock_read(out: u8[:], timeout_ms: i32) -> i32 {
        if fd_pos < fd_in.len {
            var n = fd_in.len - fd_pos;
            if n > out.len { n = out.len; }
            for i in n { out[i] = fd_in[fd_pos + i]; }
            fd_pos += n;
            return n as i32;
        }
        if fd_eof { return -1; }
        if timeout_ms > 0 { clock_ms += timeout_ms; }
        return 0;
    }
    fn mock_now() -> i64 { clock_ms }
    fn mock_size() -> ktui::Size, bool { return ktui::Size { width: 80, height: 24 }, true; }
    fn push_in(bytes: const u8[:]) { fd_in.append(bytes); }

    // 1. Partial cursor reply times out and stays in ring.
    push_in("\x1b[12;");
    let _, ok1 = ktui::posix_cursor_position_with(s, mock_write, mock_read, mock_now);
    assert(!ok1 && s.ring_len == 5);
    let partial = "\x1b[12;";
    for i in 5 {
        let b, got = ktui::posix_ring_pop(s);
        assert(got && b == partial[i]);
    }

    // 2. Paste delimiter split across decoder, wrapped ring and fd, followed by
    //    false report, malformed report, real report and trailing key.
    assert(ktui::posix_feed_byte(s, 27, mock_now(), paste).status == ktui::PosixStep.NeedMore);
    assert(ktui::posix_feed_byte(s, '[', mock_now(), paste).status == ktui::PosixStep.NeedMore);
    assert(ktui::posix_feed_byte(s, '2', mock_now(), paste).status == ktui::PosixStep.NeedMore);
    ktui::posix_ring_ensure(s);
    s.ring_head = ktui::POSIX_RING_INLINE - 4;
    assert(ktui::posix_ring_append(s, "00"));
    push_in("~\x1b[1;2R\x1b[201~\x1b[0;4R\x1b[7;9Rz");
    let pos2, ok2 = ktui::posix_cursor_position_with(s, mock_write, mock_read, mock_now);
    assert(ok2 && pos2.x == 8 && pos2.y == 6);
    paste.clear();
    let ev2, _, _, st2 = ktui::posix_poll_raw_with(s, 0, true, true, true, paste, mock_read, mock_size, mock_now);
    assert(st2 == ktui::ReadStatus.Received && ev2.kind == 5 && paste == "\x1b[1;2R");
    assert(s.ring_len == 7);
    let rem2 = "\x1b[0;4Rz";
    for i in 7 {
        let b, got = ktui::posix_ring_pop(s);
        assert(got && b == rem2[i]);
    }

    // 3. Previous poll stopped inside the closing delimiter.
    paste.clear();
    let split_s = "\x1b[200~x\x1b[20";
    for i in split_s.len {
        assert(ktui::posix_feed_byte(s, split_s[i], mock_now(), paste).status == ktui::PosixStep.NeedMore);
    }
    push_in("1~\x1b[3;4R");
    let pos3, ok3 = ktui::posix_cursor_position_with(s, mock_write, mock_read, mock_now);
    assert(ok3 && pos3.x == 3 && pos3.y == 2);
    let ev3, _, _, st3 = ktui::posix_poll_raw_with(s, 0, true, true, true, paste, mock_read, mock_size, mock_now);
    assert(st3 == ktui::ReadStatus.Received && ev3.kind == 5 && paste == "x");

    // 4. Report exactly fills the ring; next reply grows ring to 2048 then shrinks back.
    var fill: u8[>..] = [];
    fill.resize(ktui::POSIX_RING_INLINE - 6, 'f');
    assert(ktui::posix_ring_append(s, fill));
    push_in("\x1b[1;1Rabcdefg");
    let pos4, ok4 = ktui::posix_cursor_position_with(s, mock_write, mock_read, mock_now);
    assert(ok4 && pos4.x == 0 && pos4.y == 0);
    assert(s.ring_len == fill.len);
    push_in("\x1b[12;34Rh");
    let pos5, ok5 = ktui::posix_cursor_position_with(s, mock_write, mock_read, mock_now);
    assert(ok5 && pos5.x == 33 && pos5.y == 11);
    assert(s.ring_cap == 2 * ktui::POSIX_RING_INLINE);
    for i in fill.len {
        let b, got = ktui::posix_ring_pop(s);
        assert(got && b == 'f');
    }
    let alpha = "abcdefgh";
    for i in 8 {
        let b, got = ktui::posix_ring_pop(s);
        assert(got && b == alpha[i]);
    }
    assert(s.ring_cap == ktui::POSIX_RING_INLINE && s.ring_len == 0);

    // 5. Out-of-range u16 coordinate bounds reach decoder unchanged; max 65536 accepted.
    let bounds = "\x1b[65537;1R\x1b[1;65537R\x1b[65536;65536R!";
    push_in(bounds);
    let pos6, ok6 = ktui::posix_cursor_position_with(s, mock_write, mock_read, mock_now);
    assert(ok6 && pos6.x == 65535 && pos6.y == 65535);
    for i in 20 {
        let b, got = ktui::posix_ring_pop(s);
        assert(got && b == bounds[i]);
    }
    let bang, got_bang = ktui::posix_ring_pop(s);
    assert(got_bang && bang == '!');

    // 6. Fail growth just after reading first 3 bytes of a reply; no second query sent.
    assert(ktui::posix_ring_append(s, fill));
    push_in("xyz\x1b[1;1R");
    s.ring_limit = ktui::POSIX_RING_INLINE;
    let _, ok7a = ktui::posix_cursor_position_with(s, mock_write, mock_read, mock_now);
    let _, ok7b = ktui::posix_cursor_position_with(s, mock_write, mock_read, mock_now);
    assert(!ok7a && !ok7b && s.ring_len == ktui::POSIX_RING_INLINE);
    s.ring_limit = 0;
    for i in fill.len {
        let b, got = ktui::posix_ring_pop(s);
        assert(got && b == 'f');
    }
    let tail7 = "xyz\x1b[1;1R";
    for i in 9 {
        let b, st7 = ktui::posix_read_byte_with(s, 0, mock_read);
        assert(st7 == 1 && b == tail7[i]);
    }

    // 7. Query times out after growing during paste; next query skips apparent reply inside paste.
    var many: u8[>..] = [];
    many.resize(2048, 'p');
    let p_open = "\x1b[200~";
    for i in 6 { many[i] = p_open[i]; }
    push_in(many);
    let _, ok8 = ktui::posix_cursor_position_with(s, mock_write, mock_read, mock_now);
    assert(!ok8 && s.ring_len == 2048);
    let next8 = "\x1b[8;9R\x1b[201~\x1b[2;3Rk";
    push_in(next8);
    let pos9, ok9 = ktui::posix_cursor_position_with(s, mock_write, mock_read, mock_now);
    assert(ok9 && pos9.x == 2 && pos9.y == 1);
    paste.clear();
    let ev9, _, _, st9 = ktui::posix_poll_raw_with(s, 0, true, true, true, paste, mock_read, mock_size, mock_now);
    assert(st9 == ktui::ReadStatus.Received && ev9.kind == 5 && paste.len == 2048);
    for i in (2048 - 6) { assert(paste[i] == 'p'); }
    let inner9 = "\x1b[8;9R";
    for i in 6 { assert(paste[2048 - 6 + i] == inner9[i]); }
    let ev10, _, _, st10 = ktui::posix_poll_raw_with(s, 0, true, true, true, paste, mock_read, mock_size, mock_now);
    assert(st10 == ktui::ReadStatus.Received && ev10.value == 'k' &&
        s.ring_cap == ktui::POSIX_RING_INLINE);

    // 8. Split longest accepted 67-byte reply at every byte boundary across ring wrap + growth.
    var prefix: u8[>..] = [];
    prefix.resize(ktui::POSIX_RING_INLINE, 'x');
    var report: u8[>..] = [];
    report.resize(68, '0');
    report[0] = 0x1B;
    report[1] = '[';
    let suffix = "9;1Rq";
    for i in 5 { report[63 + i] = suffix[i]; }
    for split_at in 1..67 {
        s.ring_head = 111;
        let before = ktui::POSIX_RING_INLINE - split_at;
        assert(ktui::posix_ring_append(s, prefix[..before]));
        push_in(report);
        let pos_s, ok_s = ktui::posix_cursor_position_with(s, mock_write, mock_read, mock_now);
        assert(ok_s && pos_s.x == 0 && pos_s.y == 8);
        assert(s.ring_cap == 2 * ktui::POSIX_RING_INLINE);
        assert(s.ring_len == before + 1);
        for i in before {
            let b, got = ktui::posix_ring_pop(s);
            assert(got && b == 'x');
        }
        let q, got_q = ktui::posix_ring_pop(s);
        assert(got_q && q == 'q');
        assert(s.ring_len == 0 && s.ring_cap == ktui::POSIX_RING_INLINE);
    }

    // Verify exact number of "\x1b[6n" queries emitted (9 earlier + 66 splits).
    let expected_queries = 4 * (9 + 66);
    assert(fd_out.len == expected_queries);
    let qstr = "\x1b[6n";
    var qi = 0;
    while qi < fd_out.len {
        for j in 4 { assert(fd_out[qi + j] == qstr[j]); }
        qi += 4;
    }
}

fn poll_boundaries() {
    var s = ktui::PosixInput { .. };
    var fd_in:  u8[>..] = [];
    var fd_pos: i64     = 0;
    var fd_eof = false;
    var clock_ms: i64     = 1000;
    var paste:    u8[>..] = [];

    fn mock_read(out: u8[:], timeout_ms: i32) -> i32 {
        if fd_pos < fd_in.len {
            var n = fd_in.len - fd_pos;
            if n > out.len { n = out.len; }
            for i in n { out[i] = fd_in[fd_pos + i]; }
            fd_pos += n;
            return n as i32;
        }
        if fd_eof { return -1; }
        return 0;
    }
    fn mock_now() -> i64 { clock_ms }
    fn mock_size() -> ktui::Size, bool { return ktui::Size { width: 80, height: 24 }, true; }

    // 1. Filtered mouse/motion/focus reports across all 1024 ring start positions.
    let burst = "\x1b[<28;7;9M\x1b[<35;1;1M\x1b[I\x1b[Oq";
    ktui::posix_ring_ensure(s);
    for start in ktui::POSIX_RING_INLINE {
        s.ring_head = start;
        assert(ktui::posix_ring_append(s, burst));
        let ev, _, _, st = ktui::posix_poll_raw_with(s, 0, false, false, false, paste, mock_read, mock_size, mock_now);
        assert(st == ktui::ReadStatus.Received && ev.kind == 0 && ev.code == 24 &&
            ev.value == 'q' && ev.modifiers == 0 && ev.detail == 0 && ev.x == 0 && ev.y == 0);
        assert(s.ring_len == 0);
    }

    // 2. Disambiguation deadlines for ESC, CSI, SS3.
    let prefixes = ["\x1b", "\x1b[", "\x1bO"];
    for idx in 3 {
        let p = prefixes[idx];
        for j in p.len {
            assert(ktui::posix_feed_byte(s, p[j], clock_ms, paste).status == ktui::PosixStep.NeedMore);
        }
        s.ambiguous_until = 9000000000000000;
        let _, _, _, st_wait = ktui::posix_poll_raw_with(s, 0, true, true, true, paste, mock_read, mock_size, mock_now);
        assert(st_wait == ktui::ReadStatus.Timeout);
        s.ambiguous_until = 1;
        let ev, _, _, st_fire = ktui::posix_poll_raw_with(s, 0, true, true, true, paste, mock_read, mock_size, mock_now);
        assert(st_fire == ktui::ReadStatus.Received && ev.kind == 0);
        if idx == 0 { assert(ev.code == 16 && ev.modifiers == 0); }
        else { assert(ev.code == 24 && ev.value == p[1] && ev.modifiers == 4); }
        let _, _, _, st_empty = ktui::posix_poll_raw_with(s, 0, true, true, true, paste, mock_read, mock_size, mock_now);
        assert(st_empty == ktui::ReadStatus.Timeout);
    }

    // 3. Oversized CSI (> 64 bytes) rejected cleanly; following key delivered.
    assert(ktui::posix_feed_byte(s, 27, clock_ms, paste).status == ktui::PosixStep.NeedMore);
    assert(ktui::posix_feed_byte(s, '[', clock_ms, paste).status == ktui::PosixStep.NeedMore);
    for i in 1024 {
        assert(ktui::posix_feed_byte(s, '1', clock_ms, paste).status == ktui::PosixStep.NeedMore);
    }
    assert(ktui::posix_feed_byte(s, 'A', clock_ms, paste).status == ktui::PosixStep.NeedMore);
    let rq = ktui::posix_feed_byte(s, 'q', clock_ms, paste);
    assert(rq.status == ktui::PosixStep.Emitted && rq.value == 'q');

    // 4. EOF during a paste returns InputError and resets decoder, never truncated Paste.
    fd_in.append("\x1b[200~unfinished");
    let _, _, _, st_part = ktui::posix_poll_raw_with(s, 0, true, true, true, paste, mock_read, mock_size, mock_now);
    assert(st_part == ktui::ReadStatus.Timeout && s.paste_len == 10);
    fd_eof = true;
    let _, _, _, st_eof = ktui::posix_poll_raw_with(s, 0, true, true, true, paste, mock_read, mock_size, mock_now);
    assert(st_eof == ktui::ReadStatus.InputError && s.paste_len == 0 &&
        s.state == ktui::PosixState.Idle);

    // 5. Paste exceeding paste_limit returns InputError and resets decoder.
    fd_eof = false;
    s.paste_limit = 64;
    var exact_paste: u8[>..] = [];
    exact_paste.append("\x1b[200~");
    for i in 64 { exact_paste.push('a'); }
    exact_paste.append("\x1b[201~");
    fd_in.append(exact_paste);
    paste.clear();
    let ev_ok, _, _, st_ok = ktui::posix_poll_raw_with(s, 0, true, true, true, paste, mock_read, mock_size, mock_now);
    assert(st_ok == ktui::ReadStatus.Received && ev_ok.kind == 5 && paste.len == 64);
    var over_paste: u8[>..] = [];
    over_paste.append("\x1b[200~");
    for i in 65 { over_paste.push('b'); }
    over_paste.append("\x1b[201~");
    fd_in.append(over_paste);
    let _, _, _, st_over = ktui::posix_poll_raw_with(s, 0, true, true, true, paste, mock_read, mock_size, mock_now);
    assert(st_over == ktui::ReadStatus.InputError && s.paste_len == 0 &&
        s.state == ktui::PosixState.Idle);
    s.paste_limit = 0;

    // 6. SS3 valid (ESC O P -> F1) and unknown (ESC O Z -> ignored) sequences.
    fd_in.clear();
    fd_pos = 0;
    fd_eof = false;
    fd_in.append("\x1bOP\x1bOZx");
    let ev_f1, _, _, st_f1 = ktui::posix_poll_raw_with(s, 0, true, true, true, paste, mock_read, mock_size, mock_now);
    assert(st_f1 == ktui::ReadStatus.Received && ev_f1.kind == 0 && ev_f1.code == 14 && ev_f1.value == 1);
    let ev_x, _, _, st_x = ktui::posix_poll_raw_with(s, 0, true, true, true, paste, mock_read, mock_size, mock_now);
    assert(st_x == ktui::ReadStatus.Received && ev_x.kind == 0 && ev_x.code == 24 && ev_x.value == 'x');
}

fn main() {
    var s = ktui::PosixInput { .. };
    var paste: u8[>..] = [];
    for cp in 128..0x110000 {
        if cp < 0xD800 || cp > 0xDFFF { check_scalar(s, cp as u32, paste); }
    }
    check_invalid(s, 0xC2, 'z', paste);
    check_invalid(s, 0xE0, 0x9F, paste);
    check_invalid(s, 0xED, 0xA0, paste);
    check_invalid(s, 0xF0, 0x8F, paste);
    check_invalid(s, 0xF4, 0x90, paste);
    for n in 0..4097 { check_paste_boundary(s, n); }
    var bytes: u8[>..] = [];
    bytes.resize(ktui::POSIX_RING_INLINE, 0);
    for i in ktui::POSIX_RING_INLINE { bytes[i] = (i & 255) as u8; }
    for start in ktui::POSIX_RING_INLINE {
        ktui::posix_ring_ensure(s);
        s.ring_head = start;
        assert(ktui::posix_ring_append(s, bytes));
        assert(!ktui::posix_ring_prepend(s, 42) && !ktui::posix_ring_append(s, bytes[..1]));
        let first_b, ok_pop = ktui::posix_ring_pop(s);
        assert(ok_pop && ktui::posix_ring_prepend(s, first_b));
        for i in ktui::POSIX_RING_INLINE {
            let b, ok = ktui::posix_ring_pop(s);
            assert(ok && b == bytes[i]);
        }
        assert(s.ring_len == 0 && s.ring_head == start);
        // Growing any wrapped, full ring linearizes its unread sequence.
        assert(ktui::posix_ring_append(s, bytes));
        assert(ktui::posix_ring_room(s) && s.ring_head == 0);
        assert(s.ring_cap == 2 * ktui::POSIX_RING_INLINE);
        assert(s.ring_len == ktui::POSIX_RING_INLINE);
        for i in ktui::POSIX_RING_INLINE { assert(s.ring_buf[i] == bytes[i]); }
        ktui::posix_ring_clear(s);
    }
    extended_keys();
    query_boundaries();
    poll_boundaries();
    print("POSIX decoder passed all non-ASCII scalars, paste lengths 0..4096, 1024 ring positions, 66 cursor report splits and query/poll boundaries");
}
