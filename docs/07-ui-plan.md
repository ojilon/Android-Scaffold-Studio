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

## Product direction and safe milestones

The full phases and acceptance gates are in [`docs/12-product-lifecycle.md`](12-product-lifecycle.md). In brief: improve the model editor/preview first, then expose CLI operations through a narrow local companion service, then add code editing and safe project import as separately tested capabilities.

A future local companion service can expose typed operations—load/validate model, generate scaffold, build, enumerate adb devices, install/launch, and stream filtered logcat—without moving Android toolchain state into the browser. It must not be a generic shell proxy. Bind to loopback by default, constrain filesystem roots, validate all paths/options, require explicit consent for process/filesystem work, and display exact CLI diagnostics. Retain import/export and CLI usability if the service is absent. Use relative same-origin endpoints when a local web proxy is involved; do not hardcode a developer's `localhost` address in browser code.

Before adding visual editing, define stable selection identity, nested tree operations, source locations, state transitions, undo/redo, generated-file diffs, and what survives regeneration. Keep model data, generated files, user logic, build configuration and imported/unmanaged files in separate ownership views. The preview should identify approximations and unsupported widgets; do not imply that it rendered Android pixels.

Code editing should make user-owned Java/Odin easy to find without allowing routine regeneration to overwrite it. Existing-project import starts read-only; project roots must not be treated like newly generated output. The Odin-native desktop/window route is a separate host decision: `core:sys/windows` exposes Windows APIs but does not itself run HTML/CSS/TypeScript or provide a cross-platform editor.

## Odin-owned window/UI

A later desktop interface may be implemented in Odin after the CLI loop and model stabilize. The current `src/ui`, `src/designer`, and `src/rendering` folders are placeholders, not implemented modules. Evaluate a light native window/rendering stack separately; do not make the CLI depend on a future GUI. Android's `core:sys/android/native_app_glue` is for an Android NativeActivity target, not the desktop editor window.
