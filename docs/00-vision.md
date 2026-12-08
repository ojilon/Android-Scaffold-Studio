# Vision and scope

Android Scaffold Studio aims to make the first Android project loop explicit and repeatable: describe an app, validate it, generate its reusable Android structure, build an APK, install it, launch it, and inspect filtered logs.

## Current delivery boundary

The active deliverable is an Odin CLI with a versioned JSON/JSON5 model, validation, template-backed Java/XML/Gradle/Odin/JNI generation, project configuration, build orchestration, and adb commands. A small HTML/CSS/TypeScript UI demonstrates model editing and XML-style preview, but it is not connected to the CLI or Android toolchain.

The three selectable approaches are:

1. **Java + XML** (`java_xml`): Gradle Android application, generated Activity/base/layout structure, user-authored Java logic.
2. **Java + XML + Odin JNI** (`java_xml_odin_jni`): Java-led UI, XML layouts, generated JNI registration/bridge, user-authored Odin action logic, and a shared Odin library packaged by Gradle.
3. **Odin NativeActivity** (`odin_native_activity`): Odin owns the native window/lifecycle through Odin's `core:sys/android/native_app_glue`; XML screens are not generated. The Odin bundler is the default packager.

## Design principles

- JSON remains a portable fallback, a reviewable contract, and the CLI's input.
- Generated structure and handwritten app behavior are different ownership classes. Regeneration must preserve existing user-owned files.
- Build/device operations are explicit external tools with visible output and custom options. No hidden Android SDK download or long-running service is implied.
- Odin Android APIs are sourced from the upstream Odin repository, not re-created here. Separate NDK bindings in `core:sys/android`, Java wrappers/proxies in `vendor:android/java`, and domain-specific vendor packages.
- The preview should represent what the generator can produce and identify its limitations; it must not imply that it ran Android rendering.

## Deferred vision

A richer browser GUI, local CLI/API bridge, round-trip editing, Android XML/Java import, visual drag-and-drop, plugin system, release signing UI, and an Odin-owned desktop window are future work. These are documented in `docs/07-ui-plan.md` and `docs/08-roadmap.md`; they are not hidden prerequisites for using the CLI.
