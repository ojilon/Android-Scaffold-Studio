# Odin Android binding reference

**Reference source:** `https://github.com/odin-lang/Odin.git`, inspected from upstream commit `9f903a923be07c2439f9d44baa8a9da82c21289a` (2026-12-07). Re-check upstream when upgrading Odin; this file records architecture and representative APIs, not a copied binding inventory.

## `core:sys/android` — Android NDK/C API surface

Source: [`core/sys/android`](https://github.com/odin-lang/Odin/tree/9f903a923be07c2439f9d44baa8a9da82c21289a/core/sys/android).

This package is the right layer for Android NDK and JNI calls:

- `jni.odin` and `jni_env.odin`: `JNIEnv`/`JavaVM` declarations and environment helpers. `jni_set_vm` stores the process VM; `jni_env` gets or attaches the current thread's environment. A standalone JNI library can set the VM from `JNI_OnLoad`; NativeActivity glue initializes it from the activity.
- `native_activity.odin`, `native_window.odin`, `input.odin`, `looper.odin`: `ANativeActivity`, `ANativeWindow_*`, `AInputEvent_*`, and `ALooper_*` operations.
- `asset_manager.odin` and `assets.odin`: NDK `AAssetManager` bindings plus helpers for app asset access. NativeActivity glue maps APK assets under `/android_asset` for `core:os` and exposes activity asset manager setup.
- `log.odin` and `stdio_logcat.odin`: Android log calls and stdout/stderr redirection to logcat.
- Additional files cover configuration, sensors, choreographer, shared memory, hardware buffers, display, tracing, and other NDK APIs.

### `core:sys/android/native_app_glue`

Source: [`native_app_glue.odin`](https://github.com/odin-lang/Odin/blob/9f903a923be07c2439f9d44baa8a9da82c21289a/core/sys/android/native_app_glue/native_app_glue.odin).

Importing this package exports `ANativeActivity_onCreate`. It starts Odin `main` on a glue thread with an `ALooper`; `app()` returns an `android_app` state object with `onAppCmd`, `onInputEvent`, `window`, `inputQueue`, saved state, and `destroyRequested`. The usual loop calls `ALooper_pollOnce` and processes commands/input. The package redirects stdout/stderr to logcat by default, prepares private app directories/environment, and maps APK assets for `core:os`.

This is the basis for `odin_native_activity`. It is not a replacement for Java/XML Activities and does not inflate the model's XML screens.

## `vendor:android/java` — generated Java wrappers/proxies

Source: [`vendor/android/java`](https://github.com/odin-lang/Odin/tree/9f903a923be07c2439f9d44baa8a9da82c21289a/vendor/android/java).

This package wraps Android Java classes (Activity, Context, Intent, View, widgets, resources, etc.) using the upstream Java/JNI layer. Much of it is generated from an SDK platform's `android.jar`; handwritten `java.odin` provides common Java object/string/array/reference helpers, and `proxy.odin` implements Java interfaces using Odin procedures.

Representative APIs include:

- `proxy_new`: create an object implementing Java interfaces through an Odin handler.
- `odin_activity_add_listener`: attach an Odin callback to upstream `org.odin_lang.OdinActivity` for activity results, permission results, and new intents.
- Java wrapper procedures such as `Activity_*`, `Context_*`, `Intent_*`, `View_*`, and widget methods, paired with exception results.

The associated `classes.dex` embeds `NativeProxy`. `odin bundle android` also adds `OdinActivity`, a `NativeActivity` subclass that forwards Java-only lifecycle results. A manifest using that wrapper names `org.odin_lang.OdinActivity` instead of `android.app.NativeActivity`.

Use this package when Odin needs Java API wrappers or Java interface callbacks. The generated Java-led JNI starter currently uses a smaller hand-generated registration surface; it does not need `vendor:android/java` just to call a single native method.

## Other `vendor:android/*` packages

`vendor/android` includes specialized packages such as `aaudio`, `camera`, `binder`, `jnigraphics`, `media`, `neuralnetworks`, `openmaxal`, and `sync`. These belong with features that need those platform services. Keep domain-specific APIs in the matching upstream package instead of adding them to the Studio model or copying them into `core:sys/android`.

## Upstream build path and environment

The upstream [`examples/android/README.md`](https://github.com/odin-lang/Odin/blob/9f903a923be07c2439f9d44baa8a9da82c21289a/examples/android/README.md) documents the reference build:

```sh
odin build examples/android -target:linux_arm64 -subtarget:android \
  -minimum-os-version:29 -build-mode:shared \
  -out:examples/android/app/lib/arm64-v8a/libexample.so
odin bundle android examples/android/app -minimum-os-version:29 \
  -out:examples/android/example.apk
```

Build the shared library separately for each ABI before bundling. The app directory contains `AndroidManifest.xml`, `res/`, `assets/`, and `lib/<abi>/*.so`. The example states Odin's Android NDK bindings come from NDK r30 and requires `ODIN_ANDROID_NDK`, `ODIN_ANDROID_SDK`, a JDK through `JAVA_HOME` or `PATH`, Android build-tools/platforms, and a signing key (normally the user's debug keystore). API 29 is the minimum supported Odin Android OS version. Use the same `-minimum-os-version` for the library and bundle.

At the referenced upstream commit, `odin bundle android` chooses the newest installed SDK platform as `targetSdk`, sets APK `minSdk` to 29, and passes `--version-code 1 --version-name 1.0` to `aapt2`. It exposes no options for overriding those APK metadata values. The Studio's `odin_bundle` path validates the fixed minSdk/version settings and selects Gradle when exact `targetSdk`, `compileSdk`, version, or a higher minSdk is required.

## How this project uses the reference

- Java/XML and JNI generation lives in Studio templates and calls the Odin compiler; it does not copy upstream JNI implementation code.
- `odin_native_activity` uses `core:sys/android/native_app_glue` and the upstream bundler. The generated manifest selects the upstream `OdinActivity` when using `odin_bundle` and system `android.app.NativeActivity` when using Gradle.
- Higher-level app logic stays in generated-project `native/logic.odin` or `native/main.odin`, both user-owned starter files.
- New Android APIs must be traced to the source package above, documented with an upstream link, and verified against the Odin version/target actually used.
