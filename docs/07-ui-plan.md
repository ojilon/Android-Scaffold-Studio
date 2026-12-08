# UI and preview plan

## Browser scaffold now

`web/` is a static Vite + TypeScript prototype, previewable in a browser. It provides a compact workspace with app identity/runtime fields, a screen tree, a device-shaped XML/state preview, widget property inputs, asset summary, JSON5 import/editor, standard JSON export, and CLI command snippets.

Its boundaries are intentional:

- It is not connected to a local service or the Odin CLI.
- It does not invoke Gradle, Odin, Android SDK/NDK, adb, or device logs.
- The preview draws supported model nodes approximately in HTML/CSS; it is not an Android renderer and does not promise pixel parity.
- It is not a project-file round-tripper and should not overwrite user-owned logic.
- JSON is the fallback workflow and canonical input contract.

Run it with `cd web && pnpm install --frozen-lockfile && pnpm dev`. The Vite server binds to `0.0.0.0` and permits the proxied preview host.

## Next browser milestone

A future local companion service can expose narrow operations—load/validate model, generate scaffold, build, enumerate adb devices, install/launch, and stream filtered logcat—without moving Android toolchain state into the browser. The frontend should display exact CLI diagnostics and retain import/export if the service is absent. Use relative same-origin endpoints when a local web proxy is involved; browser code must not depend on a developer's `localhost` service address.

Before adding visual editing, define selection identity, nested tree operations, source locations, undo/redo, and what survives regeneration. Keep templates/generated files, app logic, and build configuration in separate panels/files.

## Odin-owned window/UI

A later desktop interface may be implemented in Odin after the CLI loop and model stabilize. The current `src/ui`, `src/designer`, and `src/rendering` folders are placeholders, not implemented modules. Evaluate a light native window/rendering stack separately; do not make the CLI depend on a future GUI. Android's `core:sys/android/native_app_glue` is for an Android NativeActivity target, not the desktop editor window.
