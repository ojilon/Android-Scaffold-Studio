# Terminal presentation package

`src/term/` is the CLI's terminal presentation layer. It owns:

- capability detection (`core:terminal`), width/height, plain/color policy;
- width-aware text layout (fit, pad, truncate, wrap, rules, columns, boxes);
- semantic styles (`ok`, `warn`, `fail`, `muted`, `accent`) mapped to ANSI or empty strings;
- the run/stage report model and its plain/color renderers;
- the first interactive shell/dashboard.

It must not import `src/app`, `src/parser`, `src/validator`, or `src/core` tool resolution. The app builds the data; `term` renders it. Tests can render into a `bytes.Buffer` and assert the plain form without a real terminal.

`src/ui/` remains reserved for the future Odin-owned desktop/window interface. `src/term/` is not that GUI.

See [`docs/15-cli-interface.md`](../../docs/15-cli-interface.md) for the contract, stage vocabulary, layout rules, first-PR scope, and references into `D:\Dev\Odin`.

## First implementation order

1. `layout.odin` + `tests/odin/term_layout_test.odin` (pure width helpers).
2. `console.odin` (writers, capabilities, plain/color).
3. `theme.odin` (semantic styles).
4. `flow.odin` (relationship arrows `-->`, flows, bars/stats).
5. `report.odin` + tests (run/stage model and rendering).
6. `input.odin` + `dashboard.odin` (line-oriented shell) — done.
7. Wire `src/app` help/version/validate/generate/config through `term`; remove debug prints — done.
8. Shell default behavior: TTY opens interactive workspace; non-TTY prints help — done.
9. CI plain-mode smoke checks and docs updates.

Keep the package compiling after each step. Do not add raw-mode input, graphs, JSON reports, or build/install/logcat instrumentation in the first slice.
