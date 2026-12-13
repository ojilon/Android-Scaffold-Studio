# Project status

**Status (2026-12-14):** the CLI and all four practical APK packaging checks (Java/XML Gradle, JNI Gradle, NativeActivity Gradle, and NativeActivity `odin bundle`) completed on the supplied Windows toolchain. APKs were not installed or launched: `adb devices` reported no connected device. The GUI/import/report/release phases remain planned, not implemented.

## Current implemented surface

- Odin CLI commands: `validate`, `generate`, `build`, `install`, `run`, `logcat`, `test`, `config`, and `--version`.
- JSON/JSON5 app model and V001–V013 validator for the three current runtimes: `java_xml`, `java_xml_odin_jni`, and `odin_native_activity`.
- Template-backed Android manifest, layouts, Java screen base and Activity starters, JNI registration/bridge, Odin logic/NativeActivity starter and Gradle app files.
- Generated/user-owned file tracking, project/user tool configuration, model-relative asset copy, Gradle/Odin build, APK output under the project `dist/` folder, and adb install/launch/logcat orchestration.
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
- `odin test tests/odin -collection:src=src` — 11 tests passed; the runner reported no memory leak or bad-free warnings. New coverage checks valid project-config slice replacement and regenerating a changed screen while preserving an edited user-owned Activity and removing stale generated layout/base files.
- CLI validation passed for `samples/hello.json`, `samples/odin-jni.json`, and `samples/native-activity.json`.
- Generation completed for each runtime. The `generate` argument parser was tested with builder/plugin options before and after `-o`; missing option values are tested.
- `asstudio build <project> --offline` with local Gradle 9.9.3 built the Java/XML, Java/XML+Odin JNI, and NativeActivity Gradle projects. JNI and NativeActivity shared libraries were compiled for `arm64-v8a` with NDK 30.
- Default NativeActivity `odin_bundle` path built the Odin shared library and APK with `odin bundle android`.
- Android package metadata was inspected with `aapt`; SHA-256 values for the generated debug APKs are below. All artifacts live under ignored `build/phase0-build/` and are not committed.

| Runtime/build | APK path (relative to repo) | SHA-256 |
|---|---|---|
| Java/XML + Gradle | `build/phase0-build/java-xml/dist/hello-debug.apk` | `201FF65E3DC6510B54A6B0E029ED97E9266C99B160CA03AE18A6910D9F8CC711` |
| Java/XML + Odin JNI + Gradle | `build/phase0-build/java-xml-odin-jni/dist/actions-debug.apk` | `CCCD0B55BFD37F2716D7220E5236652CCD375DEA3B2043E620E5A5EB34382D0C` |
| Odin NativeActivity + Gradle | `build/phase0-build/odin-native-activity/dist/window-debug.apk` | `0F89756A32817C7E64535D589DB2DB5ABEDCA5344F6382990E0853C10655F116` |
| Odin NativeActivity + `odin bundle` | `build/phase0-build/odin-native-bundle/dist/window-debug.apk` | `4E0C02A7036C190A2EF73CE9C607456D4F19C11873FB258A6A096D89CBAA1DA6` |

The generated default was changed from AGP 9.3.2 to 9.2.1 because 9.3.2 was not present in the configured local cache; an offline build with 9.3.2 correctly failed before compilation. AGP 9.2.1 is the cached version that was actually verified. This is separate from the Gradle executable version.

## Important defects found and fixed during Phase 0

- Generated `asstudio.project.json` returned a view into a destroyed Odin string builder; this caused heap corruption/crashes. The output is now copied into owned memory before the builder is destroyed.
- Project config replacement deleted dynamic arrays without resetting the fields, leaving stale ABI entries; missing `apkName` also returned a static empty sentinel that must not be freed. Config loading now resets replaced slices and has valid-config coverage.
- The CLI discarded `run_cli`'s return code, and `generate` option parsing could not reliably handle valued options around `-o`. Exit codes and a testable argument parser were corrected; the logcat parser now advances the real index.
- Odin `fmt` interpreted literal Java braces in generated `Activity`/state methods as format placeholders. Those blocks now assemble literal text safely, with regression checks against `%!(...)` markers.
- Gradle packaged model assets twice (mapped app assets plus the preserved source folder); the Android source set now packages only mapped `app/src/main/assets` files.
- The Java-led JNI callback had no Odin runtime context when called by Java; the generated JNI entry now initializes the default context and clears its temporary allocator after dispatch.
- Generated-code and validator temporary-string ownership was corrected so the current Odin tests complete without memory tracking warnings.

## Not yet verified / known limitations

- **No device/emulator is connected.** Install, launch, JNI action invocation, NativeActivity rendering/input, runtime permissions, logcat behavior and real-device UI remain unverified. Connect a device and authorize adb before this gate can close.
- The JNI result file is still not consumed/displayed by Java; this remains a starter bridge rather than a complete asynchronous result contract.
- APK build success is established only for the recorded toolchain, sample models, AGP 9.2.1 and `arm64-v8a`; other ABIs and API/device combinations are untested.
- The current `asstudio test` command is build/install/launch/logcat orchestration, not a UX scenario or visual assertion framework.
- App/config code still has verbose ad-hoc `TRACE` output. Phase 4 will replace it with opt-in structured stage events and a readable terminal/test report; current trace lines must not be mistaken for the final report contract.
- GUI-to-CLI integration, HTML/CSS screen authoring and XML conversion, Android XML/Java import, code editing/round-trip regeneration, HTML reports/local report serving, automated release publishing, broad AndroidX/Material recipes and release signing UI remain unimplemented.
- Odin and pnpm GitHub Actions workflows exist, but this workspace did not observe a GitHub Actions run. Windows APK/device CI and automated release-note drafting are planned in `docs/14-ci-cd-and-release-plan.md`.
- Browser checks documented from the earlier Linux workspace used jsdom; real-browser visual, keyboard, accessibility and responsive checks remain outstanding.

## Previous Linux workspace checks (historical)

- pnpm 12.26.0 frozen install, `pnpm check:version`, and web production build passed there.
- jsdom smoke checks covered browser model import/edit/export and approximate preview behavior; they are not Android/device verification.
- The Linux workspace did not have the Windows Android toolchain/device. Those historical limitations are superseded only for the Windows compile/APK packaging checks listed above, not for device runtime checks.

## Phase 0 next gate

1. Connect and authorize an Android device or emulator; record `adb devices -l`, Android API, ABI and model.
2. Install each of the three runtime APK paths (the NativeActivity Gradle and bundle outputs can be treated as one runtime comparison), launch, exercise the generated screen/action/window, and capture filtered logcat.
3. Test the default `asstudio test` flow with exact APK/device selection; record build/install/launch/log outcomes and any JNI/NativeActivity runtime issues.
4. Review the current CLI diagnostics and then pause for owner approval before beginning Phase 1.
