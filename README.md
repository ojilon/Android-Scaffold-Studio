# Android Scaffold Studio

Android Scaffold Studio is an **Odin-first, CLI-first** project generator for Android apps. It turns a versioned JSON/JSON5 description into a reusable Android project structure, then connects validation, generated code, Gradle or Odin packaging, adb install/launch, and logcat.

The project is an experimental starting loop, not a finished visual IDE. The browser preview scaffold edits the model and previews XML layouts; it does not build APKs or call a backend. The CLI and JSON model remain the contract.

## Three app approaches

Set `app.runtime` in the model:

| Runtime | Generated/build shape | Best for |
|---|---|---|
| `java_xml` | Java Activities + Android XML + Gradle | Standard Android screens and Java logic |
| `java_xml_odin_jni` | Java/XML Activities, generated JNI registration and NativeBridge, Odin shared library, Gradle APK | Java-led UI with Odin-owned native actions |
| `odin_native_activity` | Odin `core:sys/android/native_app_glue` starter and NativeActivity manifest; APK via `odin bundle android` by default | Odin-owned native window/UI, without XML screens |

Odin Android targets require API 29 or newer and an Android NDK. The Java/XML starter defaults to minSdk 26, targetSdk 34, and compileSdk 36; Odin JNI/NativeActivity default to minSdk 29 while keeping targetSdk 34 and compileSdk 36. See [the Odin Android reference notes](docs/odin-android-reference.md) for upstream bindings and package boundaries.

The Studio CLI release uses SemVer (`asstudio --version`, initially `0.1.0`), independently from Android app `versionCode`/`versionName` and model `schemaVersion`. See the [Windows 11 toolchain guide](docs/09-windows-setup.md) and [versioning/release guide](docs/10-versioning-and-releases.md) for the supplied Gradle 9.9.3, JDK 21, Android SDK/NDK, pnpm, and TypeScript setup.

## Quick start

Requires a compatible Odin compiler. Gradle-based APKs also need a JDK, Android SDK, and the configured local Gradle 9.9.3 installation. Odin runtimes additionally need Android NDK 30 (API 29+). Gradle builds use the local dependency cache in offline mode by default; pass `--online` or `--refresh-dependencies` to explicitly allow downloads. To prewarm the pinned local Gradle cache from the reference projects, run `tools\warm-gradle-cache.ps1` while online; see [the cache and release plan](docs/14-ci-cd-and-release-plan.md). The CLI does not download SDK components.

```sh
# Build the CLI from the repository root
odin build src/app -out:build/asstudio -collection:src=src

# Validate and generate a project from the Java/XML sample
./build/asstudio validate samples/hello.json
./build/asstudio generate samples/hello.json -o generated/hello

# Build, install, launch, and follow filtered device logs
./build/asstudio build generated/hello
./build/asstudio install generated/hello --device <adb-serial>
./build/asstudio run generated/hello --device <adb-serial>
./build/asstudio logcat generated/hello --device <adb-serial> --filter AndroidRuntime:E

# Or run the integrated build → install → launch → logcat loop
./build/asstudio test generated/hello --device <adb-serial> --clear-logcat
```

`asstudio test` follows logcat until Ctrl+C. Add `--no-logcat` for a non-streaming test step; `--no-build`, `--no-install`, and `--no-launch` let you reuse intermediate results. For models with declared assets, source paths resolve relative to the JSON file and are copied into the generated project.

The Windows build command is `tools\build-cli.bat`; on macOS/Linux use `tools/build-cli.sh`.

## Configuration

Tool configuration is optional when environment variables are set. Environment paths take precedence over the user config file:

```sh
./build/asstudio config show
./build/asstudio config set sdk /path/to/Android/Sdk
./build/asstudio config set ndk /path/to/Android/Sdk/ndk/<version>
./build/asstudio config set java_home /path/to/jdk
./build/asstudio config set gradle /path/to/gradle
./build/asstudio config set adb /path/to/platform-tools/adb
./build/asstudio config set templates /path/to/Android-Scaffold-Studio/templates
```

The config file is `~/.config/asstudio/config.json` (Windows: `%APPDATA%/asstudio/config.json`; `XDG_CONFIG_HOME` is respected). Odin also recognizes `ODIN_ANDROID_SDK` and `ODIN_ANDROID_NDK`; Android tools recognize `ANDROID_HOME`, `ANDROID_SDK_ROOT`, and `JAVA_HOME`.

Each generated project has an optional `asstudio.project.json` controlling `builder`, `variant`, optional `apkName`, `androidGradlePluginVersion` (default 9.2.1, verified with Gradle 9.9.3), `gradleTask`, `gradleArgs`, `nativeAbis`, and `odinMinimumOSVersion`. The file is user-owned and is not overwritten. `odin_bundle` is available only for `odin_native_activity`; its current upstream implementation fixes APK `minSdk` at 29 and version metadata at `1`/`1.0`, and targets the newest installed Android platform. Use `builder: "gradle"` for exact model SDK/version metadata or any other minSdk.

## Model and generated/user-owned split

A minimal model looks like this:

```json
{
  "schemaVersion": 1,
  "app": {
    "name": "Hello",
    "package": "com.example.hello",
    "runtime": "java_xml",
    "versionCode": 1,
    "versionName": "1.0",
    "minSdk": 26,
    "targetSdk": 34,
    "compileSdk": 36
  },
  "screens": [{
    "id": "home",
    "states": ["loading", "content", "error"],
    "layout": { "type": "column", "children": [
      { "type": "text", "id": "title", "text": "Hello" },
      { "type": "button", "id": "retry", "text": "Retry", "onClick": "retry" }
    ] }
  }]
}
```

The complete schema, asset mapping, defaults, and validation rules are in [docs/02-model-schema.md](docs/02-model-schema.md) and [docs/03-validator-rules.md](docs/03-validator-rules.md).

The generator separates reusable scaffold structure from handwritten logic:

- Generated manifest, Gradle files, layouts, `*ScreenBase.java`, JNI registration, and configuration templates are refreshed on generation/build.
- Existing user-owned `*Activity.java`, `native/logic.odin`, `native/main.odin`, `README.md`, and `asstudio.project.json` are preserved.
- Keep app behavior in user-owned files or new files alongside them; do not hand-edit generated base files.

Generation tracks generated paths in `.asstudio/generated-files.txt` to remove stale generated structure when a model changes. Asset source files remain project data; model-declared resource copies are refreshed from their source paths.

## Browser preview scaffold

A lightweight HTML/CSS/TypeScript preview lives in `web/`. It includes JSON5 model import, standard JSON export, basic app/screen/widget editing, XML-style state preview, a CLI command panel, and a JSON5 editor. It does **not** invoke Odin, Gradle, the Android SDK, or adb.

```sh
cd web
pnpm install --frozen-lockfile
pnpm dev
```

To check the frontend bundle: `pnpm build`; `pnpm check:version` verifies the CLI and web-package SemVer values match. The CI workflow checks the Odin build/tests and this pnpm-based web build. Future work can connect the UI to a local CLI/API while keeping the CLI as the source of truth. The future Odin-owned desktop/window UI is documented in [docs/07-ui-plan.md](docs/07-ui-plan.md).

## Development and status

```sh
odin build src/app -out:build/asstudio -collection:src=src
odin test tests/odin -collection:src=src
```

Read [docs/STATUS.md](docs/STATUS.md) for commands actually verified in this workspace, outstanding Android toolchain requirements, and known limitations. The terminal-interface contract for the Phase 0 CLI slice is in [docs/15-cli-interface.md](docs/15-cli-interface.md). The staged plan for reusable techniques, visual design, code editing, testing/reports, safe project import, games, and a future desktop shell is in [docs/12-product-lifecycle.md](docs/12-product-lifecycle.md). Reference provenance and template boundaries are in [docs/11-reference-catalog-and-reuse-plan.md](docs/11-reference-catalog-and-reuse-plan.md). The short roadmap is [docs/08-roadmap.md](docs/08-roadmap.md), [docs/13-testing-guide.md](docs/13-testing-guide.md) explains what the current Odin tests cover, and [docs/14-ci-cd-and-release-plan.md](docs/14-ci-cd-and-release-plan.md) describes the planned CI, APK artifacts, versioning, and automated release-note workflow.
