# Project status

**Status (2026-12-15):** Phase 0 CLI-interface slice complete. The CLI now renders all user-facing output through `src/term` (console, layout, theme, report primitives), supports global flags (`--plain`, `--no-color`, `--width`, `--height`, `--trace`), and opens a line-oriented interactive shell when run with no arguments on a TTY. All debug `main:`/`run_cli:`/`TRACE`/`DGF:` prints have been removed from user-facing command output. 46 Odin tests + 15 new term tests = 61 tests passing. CI includes a plain-mode smoke-check job (`--version`, `--help`, `validate`, `generate`) requiring no Android toolchain or device. Phase 0 remains open for adb transport revalidation, NativeActivity Gradle visual check, and the integrated `test` loop. GUI/import/report/release work remains planned.

## Current implemented surface

- Odin CLI commands: `validate`, `generate`, `build`, `install`, `run`, `logcat`, `test`, `config`, `--version`, `--help`.
- Interactive line-oriented shell (`asstudio` on a TTY): `help`, `version`, `validate`, `generate`, `config show|set`, `exit`/`quit`; prompts with `asstudio> ` and dispatches to the same report renderers as command mode.
- All user-facing command output rendered by `src/term`: run/stage reports with `ok`/`warn`/`fail`/`running`/`skip` statuses, durations, exit codes, DETAILS values, and width-aware ASCII layout.
- Global flags: `--plain`, `--no-color`, `--width`, `--height`, `--trace`, parsed anywhere before `--`.
- JSON/JSON5 app model and V001–V013 validator for the three current runtimes: `java_xml`, `java_xml_odin_jni`, and `odin_native_activity`.
- Template-backed Android manifest, layouts, Java screen base and Activity starters, JNI registration/bridge, Odin logic/NativeActivity starter and Gradle app files.
- Generated/user-owned file tracking, project/user tool configuration, model-relative asset copy, Gradle/Odin build, APK output under the project `dist/` folder, and adb install/launch/logcat orchestration. Gradle is offline by default; `--online` and `--refresh-dependencies` explicitly permit downloads.
- `tools/warm-gradle-cache.ps1` plus a dependency-only fixture for AGP/plugins and pinned AndroidX/Material/test/Firebase/editor dependencies identified from the reference projects.
- Browser-only HTML/CSS/TypeScript model editor/preview. It does not call the CLI or Android tools and is not the planned HTML/CSS-to-XML authoring loop.
- Added source/template catalog, test explanation, staged lifecycle, CI/CD/release plan and roadmap links; see docs 11–14.

## Windows checks run in this workspace

Toolchain observed:

| Tool | Observed value |
|---|---|
| OS | Windows 11 x64 |
| Odin | `dev-2026-12`, local checkout commit `709b1cf51` |
| Gradle | 9.9.3 |
| JDK | 21.0.13.1 |
| Android SDK | `D:\Dev\AndroidCLI\sdk`, platform 36.1 selected; compileSdk 36 in the generated models |
| Android Build Tools | 37.0.0 selected |
| Android NDK | 30.0.16248370 |
| Android Gradle Plugin | 9.2.1, available in the local Gradle cache and verified with Gradle 9.9.3 |

Checks actually performed:

- `odin build src/app -out:build/asstudio -collection:src=src` — passed.
- `odin check src/term -collection:src=src -no-entry-point` — passed.
- `odin check src/app -collection:src=src` — passed.
- `odin test tests/odin -collection:src=src` — 61 tests passed (46 pre-existing + 15 new `src/term` tests); no memory leak or bad-free warnings.
- `build\asstudio.exe --version` — prints `Android Scaffold Studio 0.1.0`.
- `build\asstudio.exe --help` — prints the full width-aware help screen.
- 2026-12-15 CLI-interface baseline probe (same pinned toolchain): rebuilt the CLI, reran the 61 Odin tests (all successful), validated `samples/hello.json` (full stage report rendered), generated `generated/phase0_cli_probe`, and built it offline with Gradle (`BUILD SUCCESSFUL`). The APK is `generated/phase0_cli_probe/dist/hello-debug.apk`, 876,799 bytes, SHA-256 `1677A3A439D931FF0C5FFAB569F307627A4AEC4D08621F07DDF1AC3156BC73CB`. `adb devices` reported no attached device, so this probe did not test install/launch/logcat.
- CLI validation passed for `samples/hello.json`, `samples/odin-jni.json`, and `samples/native-activity.json`.
- Generation completed for each runtime. The `generate` argument parser was tested with builder/plugin options before and after `-o`; missing option values are tested.
- `asstudio build <project> --offline` with local Gradle 9.9.3 built the Java/XML, Java/XML+Odin JNI, and NativeActivity Gradle projects. JNI and NativeActivity shared libraries were compiled for `arm64-v8a` with NDK 30.
- Default NativeActivity `odin_bundle` path built the Odin shared library and APK with `odin bundle android`.
- A plain `asstudio build <project>` invocation (no `--offline`) succeeded and printed Gradle's `--offline` flag, confirming offline-by-default behavior. `--refresh-dependencies --offline` exits with a clear conflict diagnostic.
- Online `tools/warm-gradle-cache.ps1` completed, resolving 217 artifacts in the Android runtime classpath and 74 in the separate Wayer/WayDirect compatibility configuration (counts can overlap). `tools/warm-gradle-cache.ps1 -Offline` then completed successfully. These versions are based on Cooda's version catalog and explicit Wayer/WayDirect pins; no source code was copied. The configured `D:\Dev\.gradle` module cache currently contains 1,061 files / 502.2 MB, with 12.4 GB free on D:.
- Phone: TECNO KD7, Android 10 / API 29, arm64-v8a, 720x1600. Java/XML installed and resumed `HomeActivity`; the UI hierarchy showed the `content` state and a runnable action. JNI installed/launched; tapping “Run Odin” wrote `{"status":0,"message":"handled by Odin"}` to the app cache and the process remained alive. NativeActivity via `odin bundle` launched `org.odin_lang.OdinActivity`, logged its startup message, rendered the expected center pixel (RGB 24,32,40), remained alive after touch, and exited after Back. No `FATAL EXCEPTION`/AndroidRuntime crash was found in the captured app logs.
- The NativeActivity Gradle APK installed and launch was requested, but the adb transport stalled during the subsequent screenshot capture; its visual/runtime confirmation is pending. The Java/JNI/NativeActivity bundled artifacts were installed only for these tests; the NativeActivity Gradle and bundle APKs share the same debug signing certificate.

- 2026-12-15 new-app device verification (same pinned toolchain, device `0603937134005578`): three new app ideas validated, generated, built, installed, and launched on the device — all running (confirmed via `ps`):
  - `Tip Calculator` (`com.example.tipcalc`, `java_xml` + Gradle): `generated/new_apps/tipcalc/dist/dist/tipcalc-debug.apk`, SHA-256 `501630E885FF11DE215FBC909E546A85421889F79AF66AC84EF9C58778F632CE`. Installed and launched; process confirmed running.
  - `File Hasher` (`com.example.filehasher`, `java_xml_odin_jni` + Gradle + Odin JNI arm64-v8a): `generated/new_apps/filehasher/dist/dist/filehasher-debug.apk`, SHA-256 `C1CB61439FE39573D4A652A004CDDB3A0CA078C686EE606A1A41A306FBB24817`. Odin shared library compiled and packaged; installed and launched; process confirmed running.
  - `Sketch Pad` (`com.example.sketchpad`, `odin_native_activity` + `odin bundle`): `generated/new_apps/sketchpad/dist/dist/sketchpad-debug.apk`, SHA-256 `6E9C7753D5FB969FA607A337262E7547AACFF896A81F569DD836077570437044`. NativeActivity APK via `odin bundle android`; installed and launched; process confirmed running.
- Android package metadata was inspected with `aapt`; SHA-256 values for the rebuilt debug APKs are below. All artifacts live under ignored `build/phase0-build/` and are not committed.

| Runtime/build | APK path (relative to repo) | SHA-256 |
|---|---|---|
| Java/XML + Gradle | `build/phase0-build/java-xml/dist/hello-debug.apk` | `B58207441FAD7E450AF147CBBD354B87B3F274DE21A012E8BE1B2FAF8B54CD94` |
| Java/XML + Odin JNI + Gradle | `build/phase0-build/java-xml-odin-jni/dist/actions-debug.apk` | `07602464A94A4A94EF1504485B9D9EC92CBF64C8129433454443CE1A8952B797` |
| Odin NativeActivity + Gradle | `build/phase0-build/odin-native-activity/dist/window-debug.apk` | `EACC87E044BB764FBDFD5C0D4E0FE3DD317F1E4603ED741A9765ED21F021F770` |
| Odin NativeActivity + `odin bundle` | `build/phase0-build/odin-native-bundle/dist/window-debug.apk` | `174083CDB649B4A7862624274559C28F9B85F0B8CD99C0F5996233FC5DA3C3F9` |

The generated default was changed from AGP 9.3.2 to 9.2.1 because 9.3.2 was not present in the configured local cache; an offline build with 9.3.2 correctly failed before compilation. AGP 9.2.1 is the cached version that was actually verified. This is separate from the Gradle executable version.

## Important defects found and fixed during Phase 0

- Generated `asstudio.project.json` returned a view into a destroyed Odin string builder; this caused heap corruption/crashes. The output is now copied into owned memory before the builder is destroyed.
- Project config replacement deleted dynamic arrays without resetting the fields, leaving stale ABI entries; missing `apkName` also returned a static empty sentinel that must not be freed. Config loading now resets replaced slices and has valid-config coverage.
- The CLI discarded `run_cli`'s return code, and `generate` option parsing could not reliably handle valued options around `-o`. Exit codes and a testable argument parser were corrected; the logcat parser now advances the real index.
- Odin `fmt` interpreted literal Java braces in generated `Activity`/state methods as format placeholders. Those blocks now assemble literal text safely, with regression checks against `%!(...)` markers.
- Gradle packaged model assets twice (mapped app assets plus the preserved source folder); the Android source set now packages only mapped `app/src/main/assets` files.
- The Java-led JNI callback had no Odin runtime context when called by Java; the generated JNI entry now initializes the default context and clears its temporary allocator after dispatch.
- Generated screens with declared states initially selected the first state (`loading`) and remained stuck there. Codegen now starts in `content`; a generated-Java regression assertion covers this.
- `install`, `run`, and `logcat` freed resolved package/APK strings at the end of an inner conditional before the adb call. Their lifetimes now extend through the operation; default APK install and package-filtered logcat were exercised on-device.
- Gradle asset source sets duplicated model assets by packaging both preserved source copies and mapped Android copies; only mapped assets are now packaged.
- Generated-code and validator temporary-string ownership was corrected so the current Odin tests complete without memory tracking warnings.

## Not yet verified / known limitations

- Device runtime verification is partial. Java/XML and JNI interaction plus NativeActivity `odin bundle` drawing/input/back were checked on the TECNO KD7/API 29. The NativeActivity Gradle variant's screenshot/visual run and the integrated `asstudio test` loop are still pending after the adb transport stalled; reconnect/authorize adb and rerun those checks.
- The JNI result file is still not consumed/displayed by Java; this remains a starter bridge rather than a complete asynchronous result contract.
- APK build success is established only for the recorded toolchain, sample models, AGP 9.2.1 and `arm64-v8a`; other ABIs and API/device combinations are untested.
- The current `asstudio test` command is build/install/launch/logcat orchestration, not a UX scenario or visual assertion framework.
- App/config code still has verbose ad-hoc `TRACE` output in some internal paths. User-facing CLI output no longer emits `main:`/`run_cli:`/`TRACE`/`DGF:` debug residue; `load_project_config` parse errors and `project_config` trace preview helpers were removed, and validation/generate/config show now render through `term` report stages. Build/install/run/logcat commands are not yet instrumented through `src/term` reports; they still print via `fmt`. That instrumentation is a second CLI slice.
- GUI-to-CLI integration, HTML/CSS screen authoring and XML conversion, Android XML/Java import, code editing/round-trip regeneration, HTML reports/local report serving, automated release publishing, broad AndroidX/Material recipes and release signing UI remain unimplemented.
- Odin and pnpm GitHub Actions workflows exist. The `cli-smoke` job runs plain-mode CLI checks on every push/PR without an Android toolchain or device. Windows APK/device CI and automated release-note drafting are planned in `docs/14-ci-cd-and-release-plan.md`.
- Browser checks documented from the earlier Linux workspace used jsdom; real-browser visual, keyboard, accessibility and responsive checks remain outstanding.

## Previous Linux workspace checks (historical)

- pnpm 12.26.0 frozen install, `pnpm check:version`, and web production build passed there.
- jsdom smoke checks covered browser model import/edit/export and approximate preview behavior; they are not Android/device verification.
- The Linux workspace did not have the Windows Android toolchain/device. Those historical limitations are superseded only for the Windows compile/APK packaging checks listed above, not for device runtime checks.

## Phase 0 next gate

1. Device adb transport confirmed working (`0603937134005578`, TECNO KD7, API 29, arm64-v8a). Three new apps installed, launched, and confirmed running via `ps`.
2. NativeActivity via `odin bundle` verified drawing on device (`Sketch Pad`, center pixel rendered, touch handled, Back exits). The NativeActivity **Gradle** variant's visual run is still pending (stalled previously; the `odin bundle` path is the verified one).
3. Run `asstudio test` with `--no-build` or a selected builder, capture bounded filtered logs, and confirm the CLI's default APK path/install behavior against all three package IDs (`com.example.tipcalc`, `com.example.filehasher`, `com.example.sketchpad`).
4. APK hashes and runtime observations recorded above; pause for owner approval before beginning Phase 1.
