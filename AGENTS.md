# Repository guide for agents and contributors

Android Scaffold Studio is an Odin CLI and Android scaffolding project. Read `README.md`, `docs/STATUS.md`, and the relevant model/codegen docs before making broad changes.

## Current contract

- The CLI and JSON/JSON5 app model are the product contract. Do not make the browser preview the source of truth.
- Supported approaches are `java_xml`, `java_xml_odin_jni`, and `odin_native_activity`.
- Reusable templates/generated structure must remain separate from user-authored Java/Odin logic. Existing user-owned files must survive regeneration.
- Validate the model before code generation/building. Fail clearly when toolchains or sources are missing.
- Use the current Odin GitHub repository as the Android-binding reference. Document and reuse `core/sys/android` and `vendor/android`; do not copy their implementation into this repository.
- Prefer a complete, honest starting workflow over partially implementing every future IDE/importer ambition.

## Build and checks

```sh
odin build src/app -out:build/asstudio -collection:src=src
odin test tests/odin -collection:src=src
cd web && pnpm install --frozen-lockfile && pnpm check:version && pnpm build
```

The Odin and Android commands require external toolchains. Never report compiler, APK, emulator, or device success unless the command actually ran. The browser scaffold uses pnpm 12.26.0 and TypeScript 7.0.2; it is separate from the Android build.

## Source structure

- `src/parser`: versioned model and JSON5 loader.
- `src/validator`: Android/model rules with stable IDs.
- `src/codegen`: template rendering and generated project files.
- `src/core/config.odin`: external tool paths and user config; `src/core/version.odin`: Studio SemVer.
- `src/app`: CLI, disk generation, Gradle/Odin build, adb install/run/logcat.
- `templates`: reusable generated structure, not handwritten app behavior.
- `web`: browser-only editor/preview scaffold, no build backend.
- `docs`: model, Odin binding reference, workflow, status, and deferred roadmap.

The `src/app` package currently coordinates project writing and external commands. Keep lower-level packages independent of the CLI and browser UI.

## Generated versus user-owned files

- Generated files are regenerated. Keep template placeholders explicit and ensure every generated path is registered.
- User-owned starter files are created only when absent and are never overwritten by generation.
- Do not remove a user-owned Java/Odin file as part of cleanup. When changing generated path behavior, test regeneration with an edited user-owned file and stale-generated-file cleanup.
- Model asset sources are project data. Their paths are relative to the model file and must not permit path traversal.

## Android reference

Read `docs/odin-android-reference.md` before changing JNI, NativeActivity, asset, window, logcat, or Odin bundling behavior. Upstream docs/source are canonical; this project docs must state which API belongs in `core:sys/android`, `vendor:android/java`, or another `vendor:android/*` package.
