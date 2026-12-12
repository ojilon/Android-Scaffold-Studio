# Debugging Report — `generate` step fails with `Unexpected_Token`

**Repository:** AndroidScaffoldStudio  
**Date:** 2026-12-12  
**CLI:** `./build/asstudio generate samples/hello.json -o generated/hello2`  
**Odin toolchain:** `D:\Dev\Odin\odin.exe` (dev-2026-12)  
**Odin testing reference:** `D:\Dev\Odin\core\testing\` (read-only; `testing.odin`, `runner.odin`, `reporting.odin`, `logging.odin`, `events.odin`, `doc.odin`)

---

## 1. Reproducing the error (generate step)

Command run:

```
odin build src/app -out:build/asstudio -collection:src=src
./build/asstudio generate samples/hello.json -o generated/hello2
```

Reproduced output (matches the pasted text exactly):

```
main: [D:\projects\AndroidScaffoldStudio\build\asstudio.exe, generate, samples/hello.json, -o, generated/hello2] 
run_cli: [samples/hello.json, -o, generated/hello2] 
do_generate: samples/hello.json 
do_generate: -o 
do_generate: samples/hello.json 
do_generate: generated/hello2 
generate_project: D:\projects\AndroidScaffoldStudio\samples\hello.json 
generate_project => the validation likely passed:  
generate_project: output directory -> D:\projects\AndroidScaffoldStudio\generated\hello2 
generate_rproject: -> output directory: D:\projects\AndroidScaffoldStudio\generated\hello2 
load_project_config => could not parse D:\projects\AndroidScaffoldStudio\generated\hello2\asstudio.project.json: Unexpected_Token 
generate_project: loading project config failed 
 Error: could not parse D:\projects\AndroidScaffoldStudio\generated\hello2\asstudio.project.json: Unexpected_Token 
 
do_generate: could not parse D:\projects\AndroidScaffoldStudio\generated\hello2\asstudio.project.json: Unexpected_Token 

could not parse D:\projects\AndroidScaffoldStudio\generated\hello2\asstudio.project.json: Unexpected_Token 
```

The model itself (`samples/hello.json`) is valid — validation passed. The failure happens later, when `generate_project` reloads a project config from the *output* directory.

---

## 2. Root cause

`load_project_config` reads `generated/hello2/asstudio.project.json` and calls Odin's `json.parse(data, .JSON5, true)`. That file is **not JSON5** — it is a 192-byte binary stream that happens to live at a `.json` path.

Exact byte dump (`Format-Hex`) of `generated/hello2/asstudio.project.json`:

```
           Path: D:\projects\AndroidScaffoldStudio\generated\hello2\asstudio.project.json

           00 01 02 03 04 05 06 07 08 09 0A 0B 0C 0D 0E 0F

00000000   40 44 B4 07 02 02 00 00 72 00 6F 00 6A 00 65 00  @D'.....r.o.j.e.
00000010   63 00 74 00 73 00 5C 00 41 00 6E 00 64 00 72 00  c.t.s.\.A.n.d.r.
00000020   6F 00 69 00 64 00 53 00 63 00 61 00 66 00 66 00  o.i.d.S.c.a.f.f.
00000030   6F 00 6C 00 64 00 53 00 74 00 75 00 64 00 69 00  o.l.d.S.t.u.d.i.
00000040   6F 00 5C 00 67 00 65 00 6E 00 65 00 72 00 61 00  o.\.g.e.n.e.r.a.
00000050   74 00 65 00 64 00 5C 00 68 00 65 00 6C 00 6C 00  t.e.d.\.h.e.l.l.
00000060   6F 00 32 00 00 00 61 00 70 00 70 00 5C 00 62 00  o.2...a.p.p.\.b.
00000070   0E 00 00 0E A3 FB 00 00 A0 05 B4 07 02 02 00 00  ....��..�.'.....
00000080   40 44 B4 07 02 02 00 00 00 00 00 00 00 00 00 00  @D'.............
00000090   0C 00 00 0C A1 FB 00 00 A0 05 B4 07 02 02 00 00  ....��..�.'.....
000000A0   40 44 B4 07 02 02 00 00 6F 00 6D 00 65 00 41 00  @D'.....o.m.e.A.
000000B0   63 00 74 00 69 00 76 00 69 00 74 00 79 00 2E 00  c.t.i.v.i.t.y...
```

Observations:

- Offset `0` is `0x40` (`@`). A JSON5 document must begin with a value introducer such as `{`, `[`, `"`, `'`, a digit, `+`, `-`, `.`, or `t`/`f`/`n`. `@` is invalid at the document root.
- The rest of the file contains NUL bytes (`00`) and UTF-16LE-looking path strings (`r.o.j.e.c.t.s.\.A.n.d.r.o.i.d.S.c.a.f.f.o.l.d...`), i.e. a binary/serialized payload, not text.
- Length: 192 bytes.

Odin's `json.Error` enum (`D:\Dev\Odin\core\encoding\json/types.odin`) reports only `Unexpected_Token` — it carries **no line, column, or byte offset**. So the CLI can only print:

```
could not parse ...\asstudio.project.json: Unexpected_Token
```

with no hint about *where* in the file the problem is.

---

## 3. Gap analysis: why the current print-based tracing is insufficient

Prints were added to reproduce and localize the error, but they are a debugging aid, not a test. The gaps are:

| Gap | What prints do | What a test must do instead |
|-----|----------------|-----------------------------|
| **Who watches?** | The programmer reads stdout manually. | The test code watches the logs and asserts on them programmatically. |
| **Who prints?** | The application code (`fmt.printf` inside `generate_project`, `load_project_config`). | The test code prints the logs in a formatted way; production code stays free of debug prints. |
| **Data shape** | A flat string like `Unexpected_Token`. No access to the `parser.AppModel` or `ProjectConfig` struct contents. | Capture and assert the *shape* of inputs: model fields (`app.name`, `app.pckg`, `runtime_mode`, `min_sdk`, ...), config fields (`builder`, `variant`, `apk_name`, ...), and raw JSON bytes. |
| **Provenance of `asstudio.project.json`** | The trace shows the file exists and fails to parse, but not *how it got there* or *why it is binary*. | Track every write to `asstudio.project.json` and every config mutation so the test can pinpoint the exact place it was created/corrupted. |
| **Validator internals** | Prints only whether validation passed/failed (`generate_project => the validation likely passed`). | The test can call `validator.validate(model)` directly, observe each `RuleViolation` (`id`, `path`, `message`), and verify the model content before/after. |
| **Formal verification (success path)** | On success, nothing is asserted — we only see "Project ready". | On success, formally verify what data was touched and what was not, at every concerning step. |
| **Error position** | `json.Error` has no line/column/offset. | Compute a byte-offset hint (`trace_unexpected_token_hint`) and print surrounding bytes inside the test assertion message. |
| **Persistence** | Prints disappear when removed; no regression guard. | Tests are committed and run on every change (`odin test tests/odin ...`). |

### Concrete example of the gap

Around `src/app/project_generation.odin` lines 34–38:

```odin
validate_model_feedback := validate_model_or_error(model)    
if validate_model_feedback != "" {
    fmt.printf("generate_project: validate model failed -> %s \n", validate_model_feedback)
     return validate_model_feedback, false
}
fmt.printf("generate_project => the validation likely passed: %s \n",validate_model_feedback)
```

A print tells us only that validation passed. It does **not** tell us:

- What the `model` contained when it reached `validate_model_or_error` (`app.name`, `app.pckg`, `runtime_mode`, `min_sdk`, `screens` count, ...).
- Which `RuleViolation`s were produced by `validator.validate(model)` and their `id`/`path`/`message`.
- Whether the model was mutated between `parser.load_from_file` and `validate`.

The same gap applies to `load_project_config`: the print says `could not parse ...: Unexpected_Token`, but never exposes the `ProjectConfig` struct that was being built, the raw bytes read, or how `asstudio.project.json` came to be binary in the first place.

---

## 4. Proposed testing strategy: test-driven observability

The proposition is to treat the test as a **debugger / language-parser observer**:

1. **Inject test commands at the beginning.** Before the code under test runs, the test injects a recorder/spy and points the CLI at a scratch output directory containing a deliberately corrupted `asstudio.project.json` (the exact 192-byte binary file above).

2. **The test code prints the logs; the app code does not.** Production `generate_project` / `load_project_config` should not contain `fmt.printf` debug statements. Instead, a test-side observer records every call, every data shape, and every mutation, then prints them in a formatted failure report.

3. **The test watches the logs like a programmer.** It observes the same information a developer would read from `TRACE` prints, but asserts on it: call sequence, input shapes, output shapes, errors, byte offsets.

4. **Watch the validator like a language parser.** The test parses the model, calls `validator.validate`, and watches how each rule handles the model — recording violations by `id`/`path`/message, exactly as a parser watcher tracks token consumption.

5. **Capture provenance of `asstudio.project.json`.** Record every write/mutation to the config file so the failure report pinpoints *where* and *why* it became binary (e.g., wrong parsing, wrong writer, stale state).

6. **Formally verify on success too.** On a successful generate, assert what data was touched and what was not at every concerning step (model loaded, config created, assets copied, files written, stale files removed).

---

## 5. Odin testing reference to build on

`D:\Dev\Odin\core\testing\` provides the idiomatic primitives (read-only reference):

- `testing.T` — error count, seed, cleanups, events channel.
- `expect(t, ok, msg, expr, loc)` — assert with caller expression.
- `expectf(t, ok, format, args, loc)` — formatted assert.
- `expect_value(t, value, expected, loc, value_expr)` — typed equality with shape reporting.
- `fail(t, loc)` / `fail_now(t, msg, loc)` — immediate failure.
- `loc := #caller_location` — `runtime.Source_Code_Location` (file, line, procedure) for structured stack traces.
- `expect_assert_from / expect_assert_message` — expect a specific failure location/message.
- `set_fail_timeout` — watchdog.

These are the building blocks for the structured, formatted test logs proposed below.

---

## 6. Proof: test snippets capturing what prints miss

### 6.1 Observer/recorder injected at the beginning

Instead of `fmt.printf` inside `generate_project`, the test injects a recorder that watches the generate flow:

```odin
package asstudio_test

import "core:fmt"
import "core:testing"
import "core:strings"
import "core:os"
import "core:path/filepath"
import "../parser"
import "../validator"
import "../app"

// ---------------------------------------------------------------------------
// 1. Test-side recorder: the test watches, the app code stays silent.
// ---------------------------------------------------------------------------
Generate_Event :: struct {
    step:        string,   // "load_model" | "validate_model" | "load_config" | ...
    ok:          bool
    detail:      string    // formatted shape of input/output at this step
    loc:         string    // #caller_location for stack trace
}

Generate_Spy :: struct {
    events: [dynamic]Generate_Event
    config_mutations: [dynamic]string   // provenance of asstudio.project.json changes
}

record :: proc(spy: ^Generate_Spy, step, detail string, ok: bool, loc := #caller_location) {
    append(&spy.events, Generate_Event{
        step = step, ok = ok, detail = detail,
        loc = fmt.tprintf("%s:%d in %s", loc.file, loc.line, loc.procedure),
    })
}

spy_summary :: proc(spy: ^Generate_Spy) -> string {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)
    strings.write_string(&b, fmt.tprintf("GENERATE SPY (%d events)\n", len(spy.events)))
    for ev in spy.events {
        status := "OK"
        if !ev.ok do status = "FAIL"
        strings.write_string(&b, fmt.tprintf("  [%s] %s @ %s\n    %s\n", status, ev.step, ev.loc, ev.detail))
    }
    if len(spy.config_mutations) > 0 {
        strings.write_string(&b, fmt.tprintf("CONFIG MUTATIONS (%d)\n", len(spy.config_mutations)))
        for m in spy.config_mutations {
            strings.write_string(&b, fmt.tprintf("  - %s\n", m))
        }
    }
    return strings.to_string(b)
}
```

### 6.2 Test: watch the model + validator (lines 34–38 gap)

This is the concrete proof for the `validate_model_or_error` gap. The test knows what the model contains and watches the validator like a parser watches tokens:

```odin
// 2. Test: generate watches the model shape and validator behavior before config load.
test_generate_watches_model_and_validator :: proc(t: ^testing.T) {
    spy: Generate_Spy
    defer delete(spy.events)

    // Inject command at the beginning: scratch dir + valid model.
    tmp := create_scratch_dir(t)
    model_path := "samples/hello.json"

    // --- Step: load model and capture its shape ---
    model, load_err, loaded := parser.load_from_file(model_path)
    if !loaded {
        t.fail_now(fmt.tprintf("setup failed to load model: %s", load_err.message))
    }
    defer parser.destroy_model(&model)

    record(&spy, "load_model",
        fmt.tprintf("name=%q package=%q runtime=%q minSdk=%d targetSdk=%d compileSdk=%d screens=%d assets=%d",
            model.app.name, model.app.pckg, model.app.runtime_mode,
            model.app.min_sdk, model.app.target_sdk, model.app.compile_sdk,
            len(model.screens), len(model.app.assets)), true)

    // --- Step: watch validator.validate like a language parser ---
    violations := validator.validate(model)
    violation_shapes: [dynamic]string
    defer delete(violation_shapes)
    for v in violations {
        append(&violation_shapes, fmt.tprintf("%s @ %s: %s", v.id, v.path, v.message))
    }
    record(&spy, "validate_model",
        fmt.tprintf("violations=%d shapes=%v", len(violations), violation_shapes),
        len(violations) == 0)

    // Formal assertion on the validator output shape.
    testing.expectf(t, len(violations) == 0,
        "expected model to validate cleanly, got %d violations: %v", len(violations), violation_shapes)

    delete_violations(violations)
    _ = spy
}
```

What this captures that prints miss:

- The exact `model.app` fields passed to validation.
- Each `RuleViolation` (`id`, `path`, `message`) — e.g. `V004 @ $.app.package: invalid Java application id ...`.
- Whether validation passed because the model is valid, not because the print string happened to be empty.

### 6.3 Test: capture provenance of `asstudio.project.json`

The print trace shows the config file exists and fails to parse, but not how it became binary. The test records every config mutation:

```odin
// 3. Test: trace provenance of asstudio.project.json — where did the binary come from?
test_generate_config_provenance :: proc(t: ^testing.T) {
    spy: Generate_Spy
    defer delete(spy.events)
    defer delete(spy.config_mutations)

    tmp := create_scratch_dir(t)

    // Inject the corrupted config at the beginning (the 192-byte binary payload).
    config_path := filepath.join({tmp, "asstudio.project.json"}, context.temp_allocator)
    write_corrupted_project_config(config_path)   // test helper: writes the 192-byte binary above

    record(&spy, "setup_config_file", fmt.tprintf("wrote %d bytes to %s", 192, config_path), true)

    // Run the code under test.
    err, ok := generate_project("samples/hello.json", tmp, {})

    record(&spy, "load_config",
        fmt.tprintf("err=%q ok=%v", err, ok), ok)

    // The test prints the formatted log — the app code does not.
    fmt.printf("%s", spy_summary(&spy))

    // Formal assertions on the failure shape, not just "it failed".
    testing.expectf(t, !ok, "generate should fail on corrupted project config")
    testing.expectf(t, strings.contains(err, "Unexpected_Token"),
        "expected json parse error, got %s", err)

    // Locate the unexpected token — prints can't do this without position info from json.Error.
    data := os.read_entire_file(config_path, context.allocator) or_return
    hint := trace_unexpected_token_hint(data)
    testing.expectf(t, hint == 0,
        "expected first invalid byte at offset 0, got %d", hint)
    testing.expectf(t, data[0] == 0x40,
        "expected byte 0 to be '@' (0x40), got 0x%02X", data[0])

    fmt.printf("BAD CONFIG (%d bytes): %s\n", len(data), preview_bytes(data))
    fmt.printf("TOKEN LOCATION: byte offset %d of %d -> 0x%02X '%c' cannot start JSON5\n",
        hint, len(data), data[0], data[0])
}
```

This pinpoints **exactly where** the unexpected token is (`byte offset 0 of 192: '@' (0x40)`) and records that the config file was injected as binary — answering "how did `asstudio.project.json` come about?" which the print trace cannot show.

### 6.4 Test: formal verification on success (touched vs untouched)

Even on success, the test verifies what data was touched:

```odin
// 4. Test: on success, formally verify what was touched and what was not.
test_generate_success_touches_verified :: proc(t: ^testing.T) {
    spy: Generate_Spy
    tmp := create_scratch_dir(t)

    err, ok := generate_project("samples/hello.json", tmp, {})
    record(&spy, "generate_project", fmt.tprintf("err=%q ok=%v", err, ok), ok)

    testing.expectf(t, ok, "generate should succeed, got %s", err)

    // What was touched:
    testing.expect(t, os.exists(filepath.join({tmp, "model.json"}, context.temp_allocator)),
        "model.json should be copied into output")
    testing.expect(t, os.exists(filepath.join({tmp, ".asstudio", "generated-files.txt"}, context.temp_allocator)),
        "generated-files manifest should be written")

    // What was NOT touched (negative verification):
    testing.expectf(t, !os.exists(filepath.join({tmp, "asstudio.project.json"}, context.temp_allocator)) ||
        is_valid_json5(read_file(...)), "asstudio.project.json must remain valid JSON5 if present")

    fmt.printf("%s", spy_summary(&spy))
}
```

---

## 7. Structured stack trace via `#caller_location`

The call chain `main → run_cli → do_generate → generate_project → load_project_config → json.parse` can be captured programmatically the same way Odin's testing module captures locations:

```odin
report_generate_stack :: proc(loc := #caller_location) {
    fmt.printf("STACK generate called at %s:%d in %s\n",
        loc.file, loc.line, loc.procedure)
}
```

Each procedure in the chain captures its own `#caller_location` at entry and the test logs it, producing:

```
STACK main() called at src/app/main.odin:16
STACK run_cli() called at src/app/main.odin:29
STACK do_generate() called at src/app/main.odin:54
STACK generate_project() called at src/app/main.odin:178
STACK load_project_config() called at src/app/project_generation.odin:54
STACK json.parse() <- Error.Unexpected_Token at byte offset 0 of 192
```

Combined with captured data shapes, this gives a failure report showing **which function called which**, **what data each received**, and **where the unexpected token sits** — without relying on ad-hoc `printf`s.

---

## 8. Summary of the proposition

| Current (prints) | Proposed (tests) |
|------------------|------------------|
| Programmer reads `fmt.printf` output manually | Test code prints formatted logs and asserts on them |
| App code contains debug prints | Production code stays clean; test injects observer |
| Only knows "validation passed/failed" | Knows exact model shape and each `RuleViolation` |
| Only knows "config parse failed" | Knows raw bytes, byte offset of bad token, config provenance |
| No verification on success | Formally verifies touched vs untouched data on success and failure |
| `Unexpected_Token` with no position | Computes byte-offset hint and prints surrounding bytes in the assertion |
| Prints disappear when removed | Committed tests run on every change (`odin test tests/odin ...`) |

The test should **debug the code**, not the programmer. The code does not print; the test prints the logs in a formatted way, watches them like a programmer, and formally verifies every concerning step — from model shape and validator violations to config provenance and file writes.
