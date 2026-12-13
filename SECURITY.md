# Security Policy

## Supported Versions

| Version | Supported |
| --- | --- |
| `1.x` | Yes |

## Reporting a Vulnerability

Please do not open a public GitHub issue for security vulnerabilities.

Instead, report vulnerabilities privately via [GitHub Security Advisories](https://github.com/kense-labs/ktui/security/advisories/new) on `kense-labs/ktui`. Include:

- Affected version and platform (macOS, Linux, or Windows)
- Minimal reproduction input or terminal sequence
- Observed impact (memory safety, crash, terminal state corruption, or resource exhaustion)

We aim to acknowledge reports within 3 business days and provide a fix or mitigation plan promptly.

## Security & Hardening Guarantees

- **Bounded Untrusted Terminal Input**: Bracketed paste input is strictly capped at 16 MiB (`POSIX_PASTE_LIMIT`) in pure K (`src/infrastructure/posix_input.k`) and formally proved in `tests/formal/terminal.py`.
- **Memory & Undefined-Behavior Safety**: Core parsing, layout, rendering, and input decoding run in pure K with bounds checks; the thin OS syscall adapter (`src/infrastructure/native.c`) compiles warning-free under `-Wall -Wextra -Werror` and is continuously verified under ASan + UBSan on macOS and Linux.
- **Terminal State Recovery**: POSIX builds register async-signal-safe emergency restoration for `SIGTERM`, `SIGHUP`, `SIGQUIT`, and `atexit`; Windows builds restore console mode on normal exit, Ctrl+C cancellation, and panic unwinding (verified via live ConPTY tests).
