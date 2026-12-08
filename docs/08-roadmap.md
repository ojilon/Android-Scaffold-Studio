# Roadmap and deferred work

The scope is deliberately staged. Do not interpret a roadmap item as current support unless `docs/STATUS.md` records a successful check.

## Current starting loop

- Odin CLI contract and JSON/JSON5 model.
- Validation for app metadata/runtime/SDK, screens/states/widgets/navigation/assets.
- Templates for Java/XML/manifest/Gradle and the three supported app approaches.
- User-owned logic starters separated from regenerated scaffold.
- Tool-path/project configuration; Gradle or Odin bundler build orchestration.
- adb install, launch, logcat, and combined test workflow.
- Browser-only import/edit/export and approximate state/layout preview.

## Next engineering priorities

1. Obtain a supported Odin compiler and run parser/validator/codegen tests; fix all compile failures before claiming a CLI release.
2. Build each runtime against a known SDK/JDK/NDK/Gradle installation; exercise debug APK install/launch/logcat on emulator/device.
3. Add generated-project integration tests for preservation of edited user-owned Java/Odin and cleanup of stale generated files.
4. Complete the JNI file-result contract, Java result parsing, exception/thread behavior, and reproducible bridge test.
5. Validate XML/resource outputs with Android build tools and improve resource/icon handling based on actual APK builds.

## Later, not part of this starting loop

- Complete browser project editing, property panels, drag/drop, selection, preview fidelity, and a localhost/local-service API.
- Odin-owned desktop window/UI and a real native renderer.
- Android XML/Java/Gradle import and safe round-trip preservation.
- Template library/version management, plugins, undo/redo, and collaborative workflows.
- Automatic Android SDK/NDK/Gradle installation, build cache management, emulator management, and release signing/keystore UI.
- Wider platform widgets, Material/AndroidX dependency management, accessibility analysis, localization editor, state-machine authoring, and complex navigation.

An APK/device test is a gate for claiming a runtime path works. Record tool versions, exact commands, and observed failures in `docs/STATUS.md`.
