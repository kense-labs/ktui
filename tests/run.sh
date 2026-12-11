#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
k run "$ROOT/tests/core.k" --color never
k run "$ROOT/tests/widgets.k" --color never
k run "$ROOT/tests/backend.k" --color never
k run "$ROOT/tests/calendar.k" --color never
k run "$ROOT/tests/symbols.k" --color never
k check "$ROOT/examples/hello.k" --color never
k check "$ROOT/examples/dashboard.k" --color never
k check "$ROOT/examples/inline.k" --color never
k check "$ROOT/examples/calendar.k" --color never
k check "$ROOT/tests/native_events.k" --color never
