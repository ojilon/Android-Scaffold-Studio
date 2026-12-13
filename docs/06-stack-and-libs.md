# Stack, tools, and package boundaries

## Local toolchain

- **Odin compiler** builds the CLI and Android shared libraries.
- **Android SDK** supplies platforms/build-tools for Gradle or Odin packaging.
- **Android NDK** is needed when an Odin shared library is built; Odin's Android target expects API level 29 or newer.
- **JDK** supplies Java/Gradle tools and is used by Odin's Android bundler.
- **Gradle** builds Java/XML and Java-led JNI APKs. The CLI can use a wrapper if the project provides one or a configured executable.
- **adb** installs, launches, selects devices, and streams/dumps logcat.
- **pnpm 12.26.0 / Vite / TypeScript 7.0.2** only build the browser preview scaffold. This toolchain does not call the Android CLI.

Tool paths can come from environment variables or the per-user `asstudio config` file. See `README.md` for keys and precedence.

## Upstream Odin Android packages

This project deliberately consumes the bindings in the Odin checkout rather than vendoring them:

- `core:sys/android`: NDK C APIs—JNI, NativeActivity/native app glue, input, looper, native windows, assets, logging, configuration, and other platform services.
- `vendor:android/java`: generated Java API wrappers, Java references/arrays/exceptions, proxy support, and `OdinActivity` integration.
- `vendor:android/aaudio`, `camera`, `binder`, `jnigraphics`, `media`, `neuralnetworks`, `openmaxal`, and others: domain-specific Android APIs. Import a package only when app behavior needs it; do not mirror it in Scaffold Studio.

The code generator emits only the minimal glue needed by the selected runtime. API additions should be justified by a project feature and documented with the correct upstream package. [`docs/11-reference-catalog-and-reuse-plan.md`](11-reference-catalog-and-reuse-plan.md) maps Odin Android, terminal, testing, language-tooling, Windows, raylib and Vulkan sources to possible Studio uses and explicitly separates references from implemented features.

## Build and adb boundaries

The CLI uses argument-vector process execution, not shell command interpolation. Gradle and Odin output is inherited by the terminal; adb serial selection is a host-side `-s <serial>` option. Custom Gradle task/arguments, adb path/arguments, ABI choices, output path, builder, and variant are explicit options/config fields.

The present generated release Gradle variant has no release keystore UI or credential store. The default Java/XML and JNI loop is debug; release signing must be configured by the project owner. `odin_bundle` currently supports a debug-signed APK loop only. Upstream `odin bundle android` fixes APK `minSdk` to 29, `versionCode`/`versionName` to `1`/`1.0`, and uses the newest installed platform as target SDK; the project validator blocks mismatched minSdk/custom version settings, but the bundler cannot honor exact target/compile SDK fields. Select the Gradle builder when those model fields must be exact.
