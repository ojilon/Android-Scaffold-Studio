# Agent handoff

This file replaces the original C++ bootstrap prompt, which no longer describes this repository. The current project is an Odin-first Android scaffolding CLI with a browser preview scaffold.

Follow `AGENTS.md` for contributor conventions, `README.md` for the supported workflow, `docs/STATUS.md` for verified state, and `docs/08-roadmap.md` for deferred work. Treat `https://github.com/odin-lang/Odin` as the Android-binding source of truth; see `docs/odin-android-reference.md`.

Do not reintroduce the deleted C++/CMake implementation. Keep the CLI and JSON model usable independently of the web preview, preserve generated/user-owned boundaries, and record toolchain failures accurately rather than claiming an APK or device test succeeded.
