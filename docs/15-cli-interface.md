# CLI interface: terminal application and report contract

**Status:** design for the Phase 0 CLI-interface slice. The current CLI still prints ad-hoc `fmt.printf` lines; this document defines the interface that replaces them. It borrows the event/report vocabulary planned for Phase 4 early, without claiming the whole Phase 4 reporting system.

The CLI is the product contract. The terminal interface must make a run readable at a glance, keep command output copyable, and degrade to deterministic plain text in CI. It is not a decorative color wrapper around top-to-bottom `printf` calls.

## Two modes, one renderer

| Mode | Entry | Purpose |
|---|---|---|
| Command mode | `asstudio <command> [options]` | Scriptable, CI-safe execution. Renders one run report. |
| Interactive mode | `asstudio` on a TTY, or `asstudio shell` | Full-screen terminal workspace: toolchain status, recent projects, command prompt, run reports. |
| Plain mode | non-TTY stdout, `--plain`, or `NO_COLOR` | Stable text with no cursor movement or ANSI styling. Used by CI and tests. |

Both modes use the same `src/term` package. Command mode is not a separate output implementation.

## Principles

1. **State first, render second.** A run is a small data model (`command`, `context`, `stages`, `tool output`, `result`). The renderer decides how to draw it at the current width.
2. **Use the terminal, not a fixed 80 columns.** Rules fill the width; detail columns right-align durations; long values wrap or truncate explicitly. Fall back to `80x24` when the size is unavailable.
3. **Status is semantic.** `ok`, `warn`, `fail`, `running`, `skipped`, `pending` are distinct states with stable text. Color is an enhancement, never the only signal.
4. **Stable stage IDs.** Use the vocabulary from `docs/13-testing-guide.md` and `docs/14-ci-cd-and-release-plan.md` (`model.read`, `validation.rule`, `codegen.template`, `write.plan`, `build.command`, `apk.located`, `adb.install`, ...). IDs are for tests and future JSON reports; labels are for humans.
5. **Plain output is a contract.** CI and tests assert the plain form. ANSI output must never be the only way to see a result.
6. **Tool output stays honest.** Gradle/Odin/adb output is shown as tool output, not rewritten into a Studio claim. A summary may say "Gradle exited 0"; it must not claim a device test passed unless adb actually ran.
7. **No secrets or unbounded dumps.** Redact tokens/keystores and bound log excerpts before they become report data.

## Command-mode layout

A successful `generate` run should read roughly like this (width-aware, ASCII fallback):

```text
Android Scaffold Studio 0.1.0 · run 20261215-063156
────────────────────────────────────────────────────────────────────────────
generate  samples/hello.json  ->  generated/hello

STAGES
  ok   model.read          samples/hello.json (1.4 KB)                0.00s
  ok   model.parse         schema v1 · 1 screen · 2 assets            0.01s
  ok   validation          no violations                             0.02s
  ok   codegen             19 files planned                          0.05s
  ok   write.plan          19 created · 2 preserved · 0 removed       0.08s
  ok   assets              2 copied                                  0.09s
  ok   project.ready       generated/hello                            0.09s

RESULT  success · 0.09s · exit 0
```

A failing build keeps the failed stage visible and separates tool output:

```text
STAGES
  ok   project.load        generated/hello
  ok   validation          no violations
  ok   generate.refresh    19 generated · 2 preserved
  run  build.command       gradle :app:assembleDebug --offline
  fail build.result        Gradle task failed (exit 1)                 1m 12s
  --   apk.located         not reached

TOOL OUTPUT  (last 40 lines; full log: build/.../gradle.log)
  | FAILURE: Build failed with an exception.
  | ...

RESULT  failed · 1m 12s · exit 1
```

Layout rules:

- Header: product, version, run ID. One rule line fills the width.
- Context: command, primary input, output/target. Paths are project-relative when possible; absolute paths are kept when they are the actual artifact.
- Stages: fixed status column, stable ID column, detail, right-aligned elapsed time.
- Tool output: indented, dimmed where supported, clearly bounded. Long output is saved and the path is printed.
- Result: status, elapsed, exit code. Never a bare "done".

## Interactive dashboard

`asstudio` with no arguments on a TTY opens the workspace. Non-TTY keeps the help text so CI never hangs.

```text
+ Android Scaffold Studio 0.1.0 --------------------------------------+
| workspace  D:\projects\AndroidScaffoldStudio                        |
|                                                                     |
| TOOLCHAIN                         COMMANDS                          |
|  Odin      dev-2026-12   ok        validate <model|project>          |
|  SDK       ...           ok        generate <model> -o <dir>         |
|  NDK       ...           ok        build <project> [--offline]       |
|  Gradle    ...           ok        install/run/logcat <project>      |
|  ADB       ...           no device config show | set <key> <path>    |
|                                                                     |
| RECENT PROJECTS                                                     |
|  generated/hello   java_xml   APK ready                             |
|                                                                     |
|---------------------------------------------------------------------|
| > _                                                                 |
+ type :help for commands, :quit to leave ----------------------------+
```

First slice: a line-oriented prompt (`bufio.Scanner` over stdin) that redraws the dashboard after each command. Raw-mode key handling, menus, and graphs come later. The dashboard must use the same report renderer for command results.

## Stage vocabulary for the first slice

| ID | Meaning |
|---|---|
| `model.read` | Model file opened and read. |
| `model.parse` | JSON5 parsed; schema/screen/asset counts. |
| `validation` | Model/rule validation result. |
| `codegen` | Template expansion and planned files. |
| `write.plan` | Created/updated/preserved/removed file counts. |
| `assets` | Model asset copies. |
| `project.ready` | Project directory is usable. |
| `project.load` | Build/install reloaded an existing project. |
| `build.command` | Exact Gradle/Odin argument vector. |
| `build.result` | External build exit status and duration. |
| `apk.located` | Exact APK path, size, checksum when available. |
| `adb.device` | Selected serial/device identity. |
| `adb.install` | Install result. |
| `adb.launch` | Launch result. |
| `logcat.capture` | Filters and bounded excerpt reference. |

Unknown/new stages are allowed; keep IDs stable once tests depend on them.

## Package layout

Create `src/term/` (package `term`). It is terminal presentation, not the future desktop GUI reserved in `src/ui/`.

```text
src/term/
  console.odin   capabilities, output/error writers, width, plain/color policy
  layout.odin    fit, pad, truncate, wrap, rule, columns, boxes
  theme.odin     semantic styles -> ANSI codes or empty strings
  report.odin    Run/Stage model and command-mode rendering
  dashboard.odin interactive full-screen view (first slice: line prompt)
  input.odin     stdin line reading, shell line splitting
```

Keep `src/app` responsible for commands, tool execution, and exit codes. It calls `term`; `term` never imports `src/app`, `src/parser`, or `src/validator`.

## API sketch (names may change before implementation)

```odin
Console :: struct {
    out:    io.Writer,
    err:    io.Writer,
    width:  int,
    height: int,
    plain:  bool,
    color:  bool,
}

console_init :: proc(c: ^Console, out, err: io.Writer, options := ConsoleOptions{}) -> bool
console_destroy :: proc(c: ^Console)

Stage_Status :: enum { Pending, Running, Ok, Warn, Fail, Skip }

Stage :: struct {
    id:       string,
    label:    string,
    status:   Stage_Status,
    detail:   string,
    duration: time.Duration,
}

Run :: struct {
    command:  string,
    run_id:   string,
    fields:   [dynamic]Field,
    stages:   [dynamic]Stage,
    result:   Run_Result,
}
```

The app should be able to write:

```odin
run := term.run_begin(&console, "generate", args)
defer term.run_destroy(&run)
term.run_field(&run, "model", model_path)
stage := term.stage_begin(&run, "model.read", "Read model")
term.stage_ok(&run, stage, "samples/hello.json (1.4 KB)")
term.run_finish(&console, &run, .Ok, exit_code)
```

Exact ownership matters: `Run` owns its dynamic arrays and cloned strings; destroy them in one place. Borrowed `os.args` strings are not freed by `term`.

## Testing

- `tests/odin/term_layout_test.odin`: width fitting, padding, truncation, wrapping, rules, columns. Edge cases: width 0/1, exact width, over-width.
- `tests/odin/term_report_test.odin`: plain report contains stable stage lines and no ANSI; color report contains ANSI only when enabled; status counts are correct.
- `tests/odin/term_args_test.odin`: global flags (`--plain`, `--no-color`, `--width`) before/after a command; unknown flags fail with exit 2.
- `tests/odin/term_input_test.odin`: line reading, EOF, empty lines, nil reader rejection.
- `tests/odin/term_dashboard_test.odin`: shell line parsing, `exit`/`quit`, prompt output, dispatch and nonzero exit reporting; no real terminal required.
- Existing app/config tests must keep passing.

Test output should be organized, not a wall of `TRACE`/`DGF` lines. Move debugging residue behind `--trace` or remove it when the report covers the same information.

## CI

The first CI slice needs no Android toolchain:

1. Build the CLI.
2. Run `odin test tests/odin -collection:src=src`.
3. Run plain-mode smoke checks: `--version`, `--help`, `validate samples/hello.json`, and `generate samples/hello.json -o <temp>`.
4. Assert the generated project contains `model.json` and the expected manifest.

Windows Android generation/build/device lanes and release notes/assets remain later work in `docs/14-ci-cd-and-release-plan.md`.

## First PR scope

In scope:

- `src/term` console, layout, theme, report primitives.
- `--plain`, `--no-color`, `--width`, `--height`, `--trace` global handling.
- `help`, `version`, `validate`, `generate`, `config show` through the report renderer.
- Interactive shell with `help`, `version`, `validate`, `generate`, `config show`, `exit`/`quit`.
- Remove unconditional `main:`/`run_cli:`/`DGF:` debug prints.
- Tests and CI smoke checks above.
- Documentation updates listed below.

Not in scope:

- Build/install/run/logcat report instrumentation (second slice).
- Raw-mode key navigation, mouse, menus, graphs.
- JSON/JSONL report files and HTML reports.
- Windows Android CI lane, release assets, signing.
- Replacing the browser preview or starting the desktop GUI.

## References

- `D:\Dev\Odin\core\terminal\terminal.odin`: `is_terminal`, `get_terminal_size`, `is_dumb`, `color_enabled`, `color_depth`.
- `D:\Dev\Odin\core\terminal\ansi\ansi.odin`: cursor movement, alternate screen, colors, SGR helpers.
- `D:\Dev\Odin\core\testing\runner.odin` and `reporting.odin`: an example of a serious width-aware Odin terminal report with plain/color fallbacks.
- `D:\Dev\Odin\core\flags\doc.odin`: typed flag parsing and usage output; consider it for a later argument-parser slice.
- `D:\Dev\Odin\core\bufio\scanner.odin`: line-oriented input for the first shell.
- `D:\Dev\Odin\core\bytes\buffer.odin`: in-memory output for tests.

## Documentation updates for the first PR

- `README.md`: terminal app entry, plain mode, first commands.
- `docs/STATUS.md`: verified checks and current interface limitations.
- `docs/08-roadmap.md` and `docs/12-product-lifecycle.md`: Phase 0 CLI-interface slice and the early Phase 4 borrow.
- `docs/13-testing-guide.md`: new `src/term` tests and plain-output assertions.
- `docs/14-ci-cd-and-release-plan.md`: CI smoke steps.
- `src/app/README.md` and `src/term/README.md`: package boundaries.
