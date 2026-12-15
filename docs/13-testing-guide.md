# Testing guide: what the current Odin tests do

This guide explains the existing `tests/odin` suite and the levels of confidence different checks provide. The test files are part of the project and should be understood/maintained like production code; an `odin test` pass does not prove that an Android APK builds or behaves correctly on a device.

## Run the current suite

From the repository root, with the supported Odin compiler available:

```sh
odin test tests/odin -collection:src=src
```

The command compiles the Odin test package, discovers procedures marked `@(test)`, runs them through Odin's `core:testing` runner, and returns a failing process result when assertions fail. `core:testing` is the test framework; local helper procedures in these files are conveniences for this repository, not required framework syntax.

Do not report this command as passed unless it actually ran with a recorded compiler version. The current workspace status is maintained in [`STATUS.md`](STATUS.md).

## Existing test files

### `tests/odin/model_tests.odin`

This file covers small in-memory model fixtures:

- default Android SDK values for Java/XML and NativeActivity;
- JSON model loading, selected fields, and a valid-model validator result;
- NativeActivity's API 29 minimum rule;
- codegen emits expected manifest/layout/Java base/Gradle paths and marks the Activity starter user-owned;
- NativeActivity `odin_bundle` manifest uses the upstream Activity/package convention.

The generated-file test inspects selected paths/content; it does not compile Gradle, XML, Java, JNI or Odin app output. `destroy_test_files` and `destroy_test_violations` release dynamic results allocated by the code under test.

### `tests/odin/first_generate_config_test.odin`

This file exercises app-layer behavior with small filesystem fixtures:

- builds a scratch folder under `tests/.tmp/` and removes that specific test directory with a deferred cleanup;
- writes malformed/binary-looking project-config bytes and checks that the config loader returns a clear parse failure;
- checks a missing required generate argument returns the expected CLI status.

The local helper `first_bad_json5_offset` is a narrow test diagnostic for that fixture, not the production JSON5 parser. `format_string_fields` uses `core:reflect` to display string fields in a failure snapshot; reflect is diagnostic convenience here, not a serialization contract. Review test paths and cleanup scopes before adding filesystem tests so they cannot touch a real project.

### `tests/odin/trace_capture_test.odin`

This file defines a lightweight trace recorder used by the app/config tests. A `Trace_Entry` records a label, detail, pass/fail flag and caller source location; `rec_dump` renders the entries for diagnostics when an assertion fails. It is not a second assertion engine: assertions still go through `core:testing`. This file currently supplies helper code rather than an independent test case.

### Common Odin test syntax

- `@(test)` registers a test procedure taking `t: ^testing.T`.
- `testing.expect` checks a boolean and can attach a diagnostic message.
- `testing.expect_value` compares a value to an expected value.
- `testing.fail_now` stops the current test after a setup failure that makes later assertions unsafe.
- `defer` is used for model/scratch/allocation cleanup even when assertions return early.

For additional runner controls (test-name selection, memory tracking, JSON runner report), consult the `core:testing` docs/source for the pinned Odin compiler. Those facilities report tests of the Studio's Odin packages; they do not execute Android UI scenarios.

## Traceable white-box testing direction

A healthy Studio test should help explain *which stage and value failed*, not only say that `asstudio generate` returned non-zero. Grow tests around internal package boundaries and preserve a trace such as:

```text
run_id / test_id
  model.read       path, byte count, source hash
  model.parse      schema version, node/source locations
  validation.rule  stable rule ID, JSON path, result
  codegen.template template ID, output path, ownership class
  write.plan       create/update/preserve/conflict/remove decision
  build.command   executable + argument vector + working directory
  build.result    exit status, duration
  apk.located      absolute APK path, variant, package ID
  adb.install     exact device serial, result
  adb.launch       selected component, result
  logcat.capture   filters, bounded/redacted excerpt reference
```

This is a target event contract, not the current implementation. Sensitive values (tokens, signing secrets, personal paths where avoidable, large payloads) must be redacted. Tests should capture the same events the CLI/report presents and assert meaningful internal outputs. Keep normal output concise; make verbose tracing opt-in and easy to save.

Use the Odin libraries for the right purpose:

- `core:testing`: test registration/assertions, selection, memory tracking and runner/report output.
- `core:terminal`: readable progress, colors/capability handling, interactive test/log display, with a non-TTY/plain-text fallback.
- `core:odin`: Odin tokenizer/parser/AST/printer facilities for source-aware Odin tooling and tests of generated/edited Odin syntax. It is not a universal parser and does not replace direct tests of Studio parser/validator/codegen functions.

Some current app/config code contains unconditional `TRACE` prints and hand-written JSON error hints. Treat those as debugging residue to review, not the final trace design. Replace them gradually with a consistent opt-in trace interface and tests; do not remove useful error context until the replacement demonstrates equivalent or better diagnostics.

## Confidence levels

| Check | What it can establish | What it does not establish |
|---|---|---|
| Parser/model unit test | A fixture loads and fields/defaults match assertions. | That all user models are valid or that generated output builds. |
| Validator unit test | A specific rule accepts/rejects the tested input. | Android platform/runtime acceptance beyond modeled rules. |
| Codegen/golden test | Selected generated paths/content/ownership match expected results. | Java/Odin syntax correctness, Gradle resolution, AAPT resource validity or runtime behavior. |
| Disk generation integration test | Write ownership, preservation, path safety and stale generated cleanup work in a disposable project. | APK behavior or safe handling of every existing Gradle project. |
| Gradle/Odin build | The selected generated project compiled/packaged with the recorded toolchain. | Successful installation, launch, lifecycle, permission prompts or UX. |
| adb smoke test | The named APK installs/launches and the recorded device/log checks pass. | Broader device/API coverage or visual correctness beyond the specific checks. |
| UI/instrumentation test | The scripted interactions/assertions pass on a named device/API/configuration. | Untested devices, screen sizes, languages, accessibility settings or app states. |

## How to add a useful test

1. State the behavior and boundary being tested; use a test name that describes the outcome.
2. Prefer the narrowest layer: parser/validator/codegen unit test before disk integration, and disk integration before invoking an external Android build.
3. Keep fixtures minimal and deterministic. For filesystem tests, use a unique temporary directory below a test-owned root and clean only that exact path.
4. Assert both positive output and important negative/ownership properties (for example: a generated base exists, the user-owned Activity flag is true, and regeneration does not overwrite edited content).
5. Release owned dynamic allocations in a clear `defer` path. Do not retain references to temporary buffers after cleanup.
6. Use core assertions for test outcomes. Trace capture is optional and should add context, not duplicate assertion state.
7. Keep Android SDK/Gradle/adb-dependent tests in a separate integration tier with explicit prerequisites and no hidden network/device assumptions.
8. Record tool versions and real outcomes in `STATUS.md`; distinguish skipped/unavailable from passed.

## Missing test coverage to prioritize

Initial filesystem integration coverage now generates twice with a changed screen, preserves an edited user-owned Activity, and checks stale generated layout/base cleanup; valid project-config ABI replacement is also tested. Remaining gaps include edited Odin/config/README preservation, asset-copy refresh, path traversal and write failures, broader stale-path cases, and JNI result behavior. Next, build all runtime samples on the supported Windows toolchain, then exercise JNI response behavior and NativeActivity/Java UI on a named emulator/device. Add instrumentation/visual UX tests only after the app test harness and expected screen/state contract are defined.

The longer product test matrix, including HTML reports and imported-project fixtures, is in [`12-product-lifecycle.md`](12-product-lifecycle.md). Odin/Android/upstream source boundaries are in [`11-reference-catalog-and-reuse-plan.md`](11-reference-catalog-and-reuse-plan.md). The terminal report/plain-output contract and its first test files are specified in [`15-cli-interface.md`](15-cli-interface.md).
