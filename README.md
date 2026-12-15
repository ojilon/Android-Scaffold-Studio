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

## Command mode vs interactive shell

The CLI has two modes that share the same `src/term` report renderer:

### Command mode (`asstudio <command> [args]`)

One-shot execution for scripts and CI. Run a command, get a width-aware run report, exit:

```sh
./build/asstudio validate samples/hello.json
./build/asstudio generate samples/hello.json -o generated/hello
./build/asstudio config show
./build/asstudio --version
```

Non-TTY output is plain text with no ANSI styling (CI-safe). Use `--plain`, `--no-color`, `--width`, `--height`, or `--trace` as needed.

### Interactive shell mode (`asstudio` on a TTY, or `asstudio shell`)

Run `./build/asstudio` with no arguments on a real terminal (TTY), or `./build/asstudio shell` from anywhere, to open the line-oriented workspace:

```
Android Scaffold Studio — interactive terminal workspace
Type help for available commands, or exit to quit.

asstudio> _
```

At the `asstudio> ` prompt, type commands without the `./build/asstudio` prefix:

| Shell command | What it does |
|---------------|--------------|
| `help` | Show the full help screen. |
| `version` | Print the Studio version. |
| `validate <model.json\|project-dir>` | Validate a model. |
| `generate <model.json> -o <dir>` | Scaffold a project. |
| `config show` | Show resolved tool paths. |
| `config set <key> <path>` | Set a tool path. |
| `exit` / `quit` | Leave the shell. |

Relative paths in the shell resolve from your current working directory, same as command mode.

### Screenshot states for documentation

The following CLI states have been captured for documentation. Run from the repository root after `odin build src/app -out:build/asstudio -collection:src=src`:

| State | Command | Screenshot |
|-------|---------|------------|
| Opening the shell | `./build/asstudio shell` | ![shell opened](docs/screenshots/shell-opened.png) |
| Help | `./build/asstudio --help` | ![help](docs/screenshots/help.png) |
| Version | `./build/asstudio --version` | ![version](docs/screenshots/version.png) |
| Config show | `./build/asstudio config show` | ![config show](docs/screenshots/config-show.png) |
| Validate success | `./build/asstudio validate samples/hello.json` | ![validate success](docs/screenshots/validate-success.png) |
| Generate report | `./build/asstudio generate samples/hello.json -o generated/hello` | ![generate report](docs/screenshots/generate-report.png) |
| Build → install → run | `./build/asstudio build <project>` → `./build/asstudio install <project> --device <serial>` → `./build/asstudio run <project> --device <serial>` | ![build install run](docs/screenshots/build_install_run.png) |

In the interactive shell, run the same commands without the `./build/asstudio` prefix (for example, type `version` at the `asstudio> ` prompt). Both command mode and the shell render identical reports.

> **Note on paths in screenshots:** `config show` displays resolved local tool paths (SDK, NDK, JDK, Gradle, Odin, adb). These are environment-specific and are expected in documentation. Do not commit `.env` files or secrets.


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

### Writing a model.json

The model file (`model.json` or any JSON/JSON5 name you choose) is the project contract. It describes what app to build, what screens it has, and what assets to copy. The CLI reads it relative to your current working directory (relative paths like `samples/hello.json` work; absolute paths like `D:\apps\myapp\model.json` also work).

The top-level structure has three keys:

| Key | Purpose |
|-----|---------|
| `schemaVersion` | Model format version (currently `1`). Independent of Studio SemVer and Android `versionCode`. |
| `app` | App identity and build settings (package, runtime, SDK versions, permissions, assets). |
| `screens` | Array of screen definitions. Each entry is one Android screen/activity. |

#### The `app` object

| Field | Required? | Example | Meaning |
|-------|-----------|---------|---------|
| `name` | yes | `"Tip Calculator"` | Human-readable app name. |
| `package` | yes | `"com.example.tipcalc"` | Android package/applicationId (reverse-DNS format). |
| `runtime` | yes | `"java_xml"` | Build approach: `java_xml`, `java_xml_odin_jni`, or `odin_native_activity`. |
| `versionCode` | yes | `1` | Android versionCode (integer). |
| `versionName` | yes | `"1.0.0"` | Android versionName (string). Note: `odin_bundle` hardcodes `1.0`/`1`; use `builder: "gradle"` for custom values. |
| `minSdk` | yes | `26` | Minimum SDK. |
| `targetSdk` | yes | `34` | Target SDK. |
| `compileSdk` | yes | `36` | Compile SDK. |
| `orientation` | no | `"portrait"` | `"portrait"`, `"landscape"`, `"unspecified"`, etc. |
| `permissions` | no | `[]` | Android permission strings (must contain a dot, e.g. `"android.permission.READ_EXTERNAL_STORAGE"`). |
| `iconSource` | no | `"assets/icon.png"` | Path to an app icon asset (relative to the model file). |
| `assets` | no | `[{ "kind": "asset", "source": "assets/welcome.txt" }]` | Asset files to copy into the generated project. Each entry has `kind` (`"asset"`) and `source` (path relative to the model file). |

#### The `screens` array (what indicates a screen)

Each element of `screens` is one screen. A screen is identified by:

| Field | Required? | Example | Meaning |
|-------|-----------|---------|---------|
| `id` | yes | `"home"` | Stable screen ID. Must match `[a-z][a-z0-9_]*` (lowercase, digits, underscores, starting with a letter). |
| `states` | yes | `["loading", "content", "error"]` | UI states the screen can be in. Must include `"content"`. |
| `layout` | yes | `{ "type": "column", ... }` | Layout tree. Root widget type (`column`, `row`, `text`, `button`, `input`, `image`, `spacer`) plus `children` for containers. |

Each widget in `layout.children` needs:
- `type`: widget kind (`text`, `button`, `input`, `image`, `spacer`, `column`, `row`)
- `id`: widget ID (same `[a-z][a-z0-9_]*` rule)
- `text`: label text (for `text`, `button`)
- `onClick`: action name (for `button`, wired to generated Java/Odin logic)

#### Where model.json is written

You author `model.json` yourself — the CLI does not create it for you. It lives wherever you put it (commonly at your project root or in `samples/`). When you run `generate`, the CLI:

1. Reads `model.json` from the path you give it.
2. Validates it against the rules in `docs/03-validator-rules.md`.
3. Copies `model.json` into the output project directory (e.g. `generated/hello/model.json`).
4. Generates Android scaffold files around it (manifest, layouts, Java/Odin starters, Gradle files).
5. Copies any declared `assets` from their source paths (relative to `model.json`) into the generated project.

Generated files are tracked in `<output>/.asstudio/generated-files.txt` so stale files can be removed on regeneration. User-owned files (`*Activity.java`, `native/logic.odin`, `native/main.odin`, `README.md`, `asstudio.project.json`) are preserved and never overwritten.

### Example: three new apps

Three new app ideas were added under `generated/new_apps/` (gitignored, not committed):

| App | Model | Runtime | Purpose | Device screenshot |
|-----|-------|---------|---------|-------------------|
| Tip Calculator | `generated/new_apps/tipcalc/model.json` | `java_xml` | Bill + tip percentage calculator. | ![tipcalc](docs/screenshots/tipcalc-device.png) |
| File Hasher | `generated/new_apps/filehasher/model.json` | `java_xml_odin_jni` | SHA-256 file hashing via Odin JNI. | ![filehasher](docs/screenshots/filehasher-device.png) |
| Sketch Pad | `generated/new_apps/sketchpad/model.json` | `odin_native_activity` | NativeActivity drawing window. | ![sketchpad](docs/screenshots/sketchpad-device.png) |

Add your phone screenshots to `docs/screenshots/` with these exact filenames:
- `tipcalc-device.png` — Tip Calculator running on the device
- `filehasher-device.png` — File Hasher running on the device
- `sketchpad-device.png` — Sketch Pad running on the device

All three were validated, generated, built, installed, and launched on a physical device (TECNO KD7, API 29) during this branch's testing — see `docs/STATUS.md` for APK hashes and device notes.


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
