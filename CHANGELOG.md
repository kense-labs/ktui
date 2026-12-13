# Changelog

All notable changes to `ktui` are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-12-13

First Enterprise GA release of `ktui` — a pure-K terminal UI library with Ratatui-compatible layout, rendering, widgets, and dual-platform terminal I/O.

### Added
- **Pure-K Dual-Platform Input Engines**:
  - `src/infrastructure/posix_input.k`: complete pure-K POSIX VT/CSI/SS3/Kitty/SGR-mouse/UTF-8/bracketed-paste decoder with a hard 16 MiB paste cap (`tests/posix_input.k`).
  - `src/infrastructure/windows_input.k`: complete pure-K Win32 console record decoder covering UTF-16 surrogate pairs, 65,535 repeat batching, mouse/wheel, capture filters, and nested `raw_gen` synchronization (`tests/windows_input.k`).
- **100.00% End-to-End Source Coverage Gate**:
  - `tests/coverage.py`: CFG-accurate `gcov` line coverage harness across all 49 `src/**/*.k` files and all 4 DDD layers (`27,636/27,636` total, `8,895/8,895` logic-only excluding data tables, 0 missed lines) covering all 20 K regressions, 16 snapshots, and 73 live PTY scenarios.
  - `tests/edge_paths.k`: deterministic edge-case and error-path test suite across domain, application, presentation, and infrastructure layers.
- **Enterprise Reliability, Formal Proofs & Packaging**:
  - Async-signal-safe POSIX emergency terminal restoration on `SIGTERM`, `SIGHUP`, `SIGQUIT`, and `atexit`, plus `SIGWINCH` self-pipe wakeup in `src/infrastructure/native.c` (reduced to 464 lines of thin OS syscall shims).
  - Persistent `"ktui-runtime"` worker thread in `compat` (`compat/src/lib.rs`, `compat/host.c`) for full `Terminal`/`Frame`/`Viewport`/`TestBackend`/`BarChart`/`Canvas`/`Chart`/`Branding` Rust compatibility (33,310/33,310 first-run parity matches).
  - 529 Z3 formal model obligations across 10 suites (including bounded paste, idempotent emergency restore, Win32 UTF-16 surrogate bijection, and `raw_gen` sync).
  - Package metadata and licensing (`k.kcl`, `k.lock`, `LICENSE` MIT, `SECURITY.md`) and automated 3-platform GitHub Actions CI (`.github/workflows/ci.yml`) and Release (`.github/workflows/release.yml`) workflows.

### Verified Platforms
- **macOS ARM64**: 4 DDD isolated builds, 20 K regressions, 5 compile checks, 16 snapshots, 13 lifetime checks, 73 PTY tests, Clang ASan+UBSan, 100.00% `gcov` coverage, 529 Z3 proofs, 328,995-input Ratatui parity (0 unresolved), Cargo `compat` & `interop`.
- **Windows 11 x64 (`10.0.22631.4890`)**: Clang 22 `native.c -Wall -Wextra -Werror` (0 warnings), 4 DDD builds, 20 K regressions, 5 checks, 16 snapshots, 13 lifetimes, 8/8 real Win32 Console & ConPTY probes (incl. 4-thread inline downloads, Ctrl+C cancel, panic recovery), Cargo `compat` (36+4 / 31) & `interop` (6/6).
- **Linux ARM64 & x64**: GCC `-Wall -Wextra -Werror` on `native.c`, GCC ASan+UBSan, K regressions, snapshots, live PTY tests, and Cargo `interop`.
