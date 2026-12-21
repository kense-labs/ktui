// Public, read-only first page used by the async-github example.
namespace pulls;

import std;
import os;
import json;

let ENDPOINT = "https://api.github.com/repos/ratatui/ratatui/pulls?sort=updated&direction=desc&per_page=30";
let SAMPLE = "[{\"number\":102,\"title\":\"Fix clipping on narrow displays\",\"html_url\":\"https://github.com/ratatui/ratatui/pull/102\"},{\"number\":103,\"title\":\"Add a scrolling table\",\"html_url\":\"https://github.com/ratatui/ratatui/pull/103\"}]";

// Use offsets so growing the backing buffer never invalidates recorded rows.
struct Entry { start: i64, title: i64, link: i64, end: i64 }
root struct Page {
    entries: Entry[>..] = [],
    text:    u8[>..]    = [],
}
fn clear(page: Page&) {
    page.text.clear();
    page.entries.clear();
}

fn append_field(text: u8[>..]&, field: const u8[:]) {
    for b in field {
        if b < 32 || b == 127 { text.push(' '); }
        else { text.push(b); }
    }
}

fn parse_page(page: Page&, body: const u8[:]) -> bool {
    page.clear();
    var reader = json::reader(body);
    var scratch: u8[>..] = [];
    var title:   u8[>..] = [];
    var url:     u8[>..] = [];
    json::each_element(reader) {
        var number = 0;
        title.clear();
        url.clear();
        scratch.clear();
        json::each_member(reader) { key =>
            if key == "number" { number = json::read_int(reader); }
            else if key == "title" && json::peek(reader) == '"' {
                title.clear();
                append_field(title, json::read_string(reader, scratch));
            } else if key == "html_url" && json::peek(reader) == '"' {
                url.clear();
                append_field(url, json::read_string(reader, scratch));
            } else { json::skip(reader); }
        };
        if number > 0 && title.len > 0 && url.len > 0 {
            let start = page.text.len;
            format(page.text, number);
            let at = page.text.len;
            page.text.append(title);
            let link = page.text.len;
            page.text.append(url);
            page.entries.push(Entry { start, at, link, page.text.len });
        }
    };
    if !json::finish(reader) { page.clear(); return false; }
    return true;
}

enum Result { Pending, Loaded, Failed }
root struct Request {
    pid:      i64     = -1,
    deadline: i64     = 0,
    body:     u8[>..] = [],
    errors:   u8[>..] = [],
}

fn cancel(request: Request&) {
    if request.pid < 0 { return; }
    proc_kill(request.pid, 9);
    proc_wait(request.pid);
    proc_close(request.pid);
    request.pid = -1;
}

fn start(request: Request&) -> bool {
    if request.pid >= 0 { return false; }
    request.body.clear();
    request.errors.clear();
    var argv: u8[>..] = [];
    for arg in ["curl", "--disable", "--silent", "--fail", "--max-time", "15", "--max-filesize", "8388608",
                "--user-agent", "ktui-async-github", "--header", "Accept: application/vnd.github+json", ENDPOINT] {
        argv.append(arg);
        argv.push(0);
    }
    argv.push(0);
    request.deadline = clock_ns() + 17000000000;
    request.pid = proc_spawn_ex(argv, "", "", true, "", true, true);
    return request.pid >= 0;
}

fn poll(request: Request&, page: Page&) -> Result {
    if request.pid < 0 { return Result.Failed; }
    let mask = proc_poll(request.pid, 0);
    if mask < 0 || clock_ns() >= request.deadline {
        request.cancel();
        return Result.Failed;
    }
    // Bound work per tick so keyboard input stays responsive during a fetch.
    let exited = (mask & 4) != 0;
    if (mask & 2) != 0 {
        request.errors.clear();
        proc_read_err(request.pid, request.errors, 4096);
    }
    if (mask & 1) != 0 || exited {
        for i in 16 {
            let n = proc_read_out(request.pid, request.body, 65536);
            if request.body.len > 8388608 || n == -1 {
                request.cancel();
                return Result.Failed;
            }
            if n == -2 { break; }
            if n == 0 {
                if !exited { break; }
                let status = proc_wait(request.pid);
                proc_close(request.pid);
                request.pid = -1;
                if status == 0 && page.parse_page(request.body) { return Result.Loaded; }
                return Result.Failed;
            }
        }
    }
    return Result.Pending;
}
