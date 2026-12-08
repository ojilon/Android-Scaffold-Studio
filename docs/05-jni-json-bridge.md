# Java-led Odin JNI starter

This document covers the `java_xml_odin_jni` runtime. Java remains responsible for Activities, Android XML, and view interaction. Odin is compiled as a shared library and reached through a generated JNI surface. This is not the NativeActivity runtime.

## Generated path

1. `NativeBridge.java` loads `libasstudio.so` and declares `dispatch(String action, String requestJson, String outputPath)`.
2. `native/bridge.odin` exports `JNI_OnLoad`, stores the VM with upstream `core:sys/android.jni_set_vm`, finds the Java bridge class, and registers `dispatch` with `RegisterNatives`.
3. The JNI procedure converts small Java strings to Odin strings and calls `handle_action` in `native/logic.odin`.
4. The starter Odin handler writes a small JSON response to the caller-provided output path and returns a status code.
5. The generated user-owned Activity starter logs a non-zero status. It does not yet read/parse/display the response file; result consumption, callbacks, lifecycle ownership, and large payload policy are future work.

Example project source layout:

```text
app/src/main/java/<package>/NativeBridge.java   generated JNI declaration
native/bridge.odin                               generated JNI_OnLoad/registration
native/logic.odin                                user-owned action logic
app/src/main/lib/arm64-v8a/libasstudio.so        compiled for each configured ABI
```

The shared library is built using Odin Android target flags and packaged by Gradle's `jniLibs` source set. Set `minSdk` to 29 or newer and configure `ODIN_ANDROID_NDK` or `asstudio config set ndk <path>`.

## Keep the JNI edge small

Treat action names, compact request data, and status codes as the initial bridge. For larger results, prefer a documented file/asset/private-storage contract over copying arbitrary-sized strings across JNI. Define ownership, threading, exception behavior, app-private paths, and cancellation before expanding the ABI.

## Upstream package choices

- `core:sys/android` contains JNI C/NDK bindings, VM/environment helpers, Android logging, and native window/activity/input APIs.
- `vendor:android/java` wraps the Android Java APIs and provides Java interface proxies; it is useful when Odin needs Java-side callbacks beyond the small generated JNI bridge.
- The Odin bundler injects `org.odin_lang.OdinActivity` for NativeActivity apps. That class is not required for the Java-led JNI Activity path.

See `docs/odin-android-reference.md` for APIs and links to the upstream implementation. Keep raw JNI binding work there; keep app actions in user-owned logic.
