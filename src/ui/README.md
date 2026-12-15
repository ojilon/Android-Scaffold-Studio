# UI package status

The current browser-based editor/preview scaffold is in `web/` and uses Vite, TypeScript, HTML, and CSS. It edits/imports/exports model JSON and previews supported XML/state structures approximately; it has no CLI, Gradle, Odin, Android SDK, adb, or logcat backend.

`src/ui/` is reserved for a future Odin-owned desktop/window interface. Do not make the CLI depend on either UI. See `docs/07-ui-plan.md`.
