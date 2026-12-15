# Architecture and lifecycle

## Starting loop

```text
model.json ──> JSON5 loader ──> model validator ──> codegen + templates
                                                    │
                                                    v
                                         output project + model.json
                                                    │
                       ┌────────────────────────────┴──────────────────────┐
                       v                                                   v
             Gradle Android build                              Odin shared-library build
                       │                                                   │
                       └────────────── APK packaging ─────────────────────┘
                                                    │
                                    adb install → launch → logcat
```

`asstudio generate` validates, generates the scaffold, copies the input model to `model.json`, and copies model-declared asset sources into the project. `asstudio build` reloads that project model, validates it, refreshes generated files, builds an Odin library for each configured ABI when needed, then invokes Gradle or `odin bundle android`. Build logs stream to the terminal. `asstudio test` combines build/install/launch and optionally follows logcat.

## Package responsibilities

- **`src/core`**: user-level tool-path configuration and small shared utilities. It does not depend on app models.
- **`src/parser`**: model data, JSON5 input, defaults, and owned-memory cleanup.
- **`src/validator`**: model/runtime/resource rules with stable rule IDs and JSON paths.
- **`src/codegen`**: template rendering and construction of generated-file records. It distinguishes generated files from user-owned starter files.
- **`src/app`**: CLI argument handling, project config, path-safe disk writes, stale generated-file tracking, asset copies, external process execution, build, and adb operations.
- **`web`**: browser-only preview/editor scaffold. It imports/exports the same style of model but has no server-side build integration.

`src/scaffolder/` and several other domain directories remain reserved for later extraction. Avoid growing higher-level dependencies in parser, validator, or codegen just to accommodate the GUI.

## Configuration layers

1. App identity, runtime, version/SDK metadata, screens, states, widgets, permissions, icons, and assets are in the app model.
2. Builder choice, variant, APK name, Android Gradle Plugin version, custom Gradle task/arguments, native ABIs, and Odin minimum OS version are in `asstudio.project.json`.
3. Tool executable/SDK/JDK/NDK/template paths are in environment variables or the user config file managed by `asstudio config`.

Explicit CLI overrides take precedence for the current operation. Tool environment variables take precedence over the user tool config.

## Filesystem ownership

`codegen.GeneratedFile.user_owned` controls the write policy. Generated files are refreshed and recorded in `.asstudio/generated-files.txt`; old recorded generated paths absent from the next generation may be removed. Existing user-owned Activities, Odin logic, NativeActivity starter, project README, and project config are kept. App assets are source data: the source path is model-relative, and the configured target is refreshed from that source.

See `docs/04-codegen-and-templates.md` for actual output paths, `docs/02-model-schema.md` for model inputs, and `docs/12-product-lifecycle.md` for the staged end-to-end product loop. The lifecycle plan distinguishes current supported runtimes from research candidates and later GUI/import/testing milestones.
