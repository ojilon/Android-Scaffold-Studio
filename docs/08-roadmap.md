# Roadmap and deferred work

A roadmap item is not current support unless `docs/STATUS.md` records successful evidence. The detailed product sequence and acceptance gates are in [`12-product-lifecycle.md`](12-product-lifecycle.md); source provenance and recipe rules are in [`11-reference-catalog-and-reuse-plan.md`](11-reference-catalog-and-reuse-plan.md); the current Odin test suite is explained in [`13-testing-guide.md`](13-testing-guide.md).

## Current starting loop

- Odin CLI and versioned JSON/JSON5 model.
- Validation for app metadata/runtime/SDK, screens/states/widgets/navigation/assets.
- Starter templates for Java/XML/Gradle and the three current approaches: `java_xml`, `java_xml_odin_jni`, and `odin_native_activity`.
- User-owned logic starters kept separate from regenerated scaffold.
- Tool/project configuration; Gradle or Odin bundle orchestration.
- adb install, launch, logcat and a combined build/install/launch/logcat command.
- Browser-only model editor/import/export and approximate state/layout preview.

This is the current code boundary, not a fully verified Android product. See `docs/STATUS.md` for toolchain and device checks actually performed.

## Ordered engineering priorities

Follow the phase gates in `docs/12-product-lifecycle.md` and pause for owner review after each:

1. **Phase 0 — CLI baseline:** verify Odin build/tests and all three existing runtime paths; use Gradle 9.9.3/NDK 30, local caches, explicit APK output/install target, and named-device evidence. Add the terminal-interface slice described in [`15-cli-interface.md`](15-cli-interface.md): width-aware reports, plain CI fallback, and a first interactive shell.
2. **Phase 1 — Reusable techniques:** add a small provenance-backed recipe set and only claim what has build/device evidence.
3. **Phase 2 — Project/screen source model:** keep a root `model.json` with modular project files; define HTML/CSS as visual screen authoring source and model/code as behavior/runtime source.
4. **Phase 3 — User code and safe regeneration:** test file ownership, diffs and Java/Odin extension points.
5. **Phase 4 — White-box tests, traces, device workflow, reports and CI/release automation:** show internal stages and source paths, not only final pass/fail; define CI/release gates in `docs/14-ci-cd-and-release-plan.md`.
6. **Phase 7 — Prioritized GUI loop:** HTML/CSS/TypeScript screen design -> supported-subset XML/resource conversion -> CLI Gradle build -> explicit APK install/test. Then pause for visual/device review.
7. **Phase 5 — Import:** document XML/Java/Gradle parsing first, then read-only inventory and safe scoped editing of existing projects.

**Phase 6 is deferred** as the owner's later game/distribution competence test; do not build a game during these phases. Vulkan remains beyond that test unless separately requested.

## Explicitly not supported today

- Odin-led Java/XML UI or a fourth hybrid runtime beyond the three listed above.
- General AndroidX/Material, camera/storage/network or game-engine recipe library.
- Android instrumentation authoring, visual UX assertions, HTML reports or local report server.
- Full browser-to-CLI integration, code editing/round-trip regeneration, undo/redo or visual fidelity with Android.
- Android XML/Java/Gradle project import and safe round-trip editing.
- raylib/Vulkan Android app generation.
- Automatic SDK/NDK/Gradle installation, emulator management, release signing/keystore UI or plugin ecosystem.

An APK/device test is a gate for claiming a runtime or recipe works. Record tool versions, exact commands, target device/API, observed result and remaining limitations in `docs/STATUS.md`.
