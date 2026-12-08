# Project status

**Status: integrated starting-loop code and setup guidance are present; Android builds and devices still need end-to-end verification.** This is an experimental Odin rewrite. Do not describe APK generation or device behavior as verified unless those checks actually run.

## Implemented in the working tree

- Odin CLI command surface: `validate`, `generate`, `build`, `install`, `run`, `logcat`, `test`, `config`, and a SemVer-backed `--version`.
- JSON/JSON5 model for app/runtime/Android version and SDK metadata, screens/states/widgets, navigation, permissions, icon references, and model-relative assets. Java/XML defaults align to minSdk 26, targetSdk 34, compileSdk 36; Odin runtimes default to minSdk 29 and still enforce API 29 or higher.
- Validator rules V001–V013 and three sample runtime models; Odin Gradle generation defaults to Android Gradle Plugin 9.3.2.
- Template-backed manifest, XML layouts, Java base/Activity starters, JNI registration/bridge, Odin logic/NativeActivity starters, and Gradle project files.
- Project-level builder/variant/ABI/Gradle-argument configuration, user-level tool config, generated-file tracking, and user-owned file preservation logic.
- External Odin/Gradle/APK build orchestration plus adb install/launch/logcat and an integrated test command.
- Browser-only HTML/CSS/TypeScript model editor/preview with JSON5 import, standard JSON export, unknown-field preservation, shape-error recovery, and CLI command hints.
- pnpm 12.26.0 lockfile, exact TypeScript 7.0.2 dependency, version-consistency check, Windows 11 setup guide, release versioning guide, and GitHub Actions checks for Odin build/tests and the pnpm web build.
- C++/CMake source and C++-specific docs/vendors were removed after retaining the useful model → validate → generate/build workflow. Stale module/planning docs were replaced or removed.

## Checks run in the Linux workspace

- `npx --yes pnpm@12.26.0 install --frozen-lockfile` in `web/` — completed; pnpm's workspace allowlist permits the esbuild install script required by Vite.
- `npx --yes pnpm@12.26.0 check:version` — passed; CLI SemVer and web package version are both 0.1.0.
- `npx --yes pnpm@12.26.0 build` in `web/` — passed TypeScript 7.0.2 type-check and Vite 6.4.6 production build.
- A jsdom smoke test passed starter defaults (minSdk 26 / targetSdk 34 / compileSdk 36), automatic minSdk bump and UI floor when switching to Odin (API 29), NativeActivity bundler guidance, and screen creation.
- Earlier jsdom smoke checks passed JSON5 import, model editing/round-trip, unknown-field preservation, malformed-model recovery, preview, and clipboard fallback. These are not substitutes for a real-browser test.
- Vite preview is still available on port 5173 from the earlier session; previous curl checks returned the app page and starter model.
- `git diff --check` is to be run before commit. Odin CLI compilation/tests, Gradle/APK, Android SDK/NDK/JDK, adb install/launch/logcat, and emulator/device checks have not run in this Linux workspace.
- The GitHub Actions workflow was added but has not yet been observed running from the requested branch.

## User-supplied Windows setup reflected in defaults and guides

The project owner reports Windows 11, Gradle 9.9.3, JDK 21, Android API 34 target / API 36 compile, minSdk 26 for Java/XML, NDK 30, installed android-36/android-36.1 platforms, Build Tools 34–37, legacy NDK bundle 22, and Platform-Tools 37.0.0. The Windows guide uses the versioned NDK 30 rather than legacy NDK 22 and explicitly preserves Odin's API 29 minimum. The supplied machine's tool availability is separate from this Linux workspace.

## Known risks / unverified behavior

- Odin source edits have not passed the compiler locally. CI pins the official `dev-2026-12` compiler release and will run CLI build/tests, but that job result is pending.
- Generated Android Java/XML/JNI/Gradle/Odin projects have not been assembled or run. Verify the selected Android Gradle Plugin against the installed Gradle 9.9.3 and exercise each runtime on Windows before calling APK generation verified.
- JNI is a starter contract: Odin writes a small response file; generated Java currently logs the native status but does not consume/display the response.
- Upstream `odin bundle android` fixes APK minSdk to 29 and version metadata to `1`/`1.0`, and selects the newest installed platform as targetSdk. Use the Gradle builder when exact model SDK/version metadata is required.
- The browser smoke test used jsdom rather than a full browser. Manual visual, keyboard, responsive, download, and real file-picker checks remain outstanding.
- Release signing, broad AndroidX/Material dependencies, per-screen backend mixing, full preview parity, GUI↔CLI integration, XML/Java import, and round-trip editing remain deferred.
- Review the Odin project writer and generation manifest in integration tests, especially stale-file cleanup and edited user-owned starter preservation.

## Next checks

1. Observe the Odin and pnpm GitHub Actions jobs after push; fix any CI failures on this branch.
2. On Windows, build the CLI, validate/generate all three samples, assemble Java/XML and JNI APKs with Gradle 9.9.3/JDK 21/SDK 36/NDK 30, and record exact results.
3. Build/install/launch NativeActivity and JNI APKs on an emulator/device; inspect filtered `adb logcat`.
4. Check the browser preview in a real browser and validate keyboard, responsive, download, and file-picker behavior.
