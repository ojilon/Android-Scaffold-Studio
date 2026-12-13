# Reference catalog and reusable-technique policy

This document records where Android Scaffold Studio should learn platform techniques and how those techniques become maintainable templates, recipes, model features, tests, and eventually GUI options. It is a source map and adoption policy, not a claim that the listed integrations already exist.

## Ground rules

1. **Upstream sources are references and dependencies, not code to copy wholesale.** Odin's `core:*` and `vendor:*` packages belong to the selected Odin checkout. Generated-project templates should contain only Studio-owned glue and starter structure.
2. **A technique is not ready to become a default because it exists in a source tree.** Record the source/version, intended use, API floor, permissions, lifecycle/threading constraints, licensing, model/config representation, fallback, generated files, and verification evidence.
3. **Separate reusable infrastructure from app behavior.** Generated files may be refreshed; user code and imported files must not be silently overwritten. A recipe should state which files it owns and how users extend it.
4. **Prefer small, selectable recipes over one giant template.** Examples: screen state handling, Java-to-Odin action bridge, camera capture, persistent storage, raylib game loop. Recipes should compose only where their lifecycle and build requirements are compatible.
5. **Keep the CLI/model as the stable product contract.** The GUI should call the same validation, generation, build, and device operations rather than maintaining a parallel generator.
6. **Pin or record every reference revision used for implementation.** Local paths below are machine-specific navigation hints. Public upstream URLs and a recorded commit/version are the maintainable references.

## Current Studio template inventory

The active templates are intentionally a starter set, not a catalogue of Android techniques:

| Template | Current role | Future reusable boundary |
|---|---|---|
| `templates/android/AndroidManifest.xml.in` | App label/theme, permissions and generated Activities; NativeActivity mode has builder-specific manifest selection. | Manifest components, intent filters, features, exported policy, permissions, and metadata need model/schema validation and Android build tests before becoming reusable options. |
| `templates/xml/layout.xml.in` | Wrapper for generated XML layout content. | XML node generation is assembled in Odin; expand with tested widget/resource recipes, not arbitrary string fragments from the UI. |
| `templates/java/ScreenBase.java.in` | Generated Activity base, view lookup, state fields/helpers, navigation and handler contract. | Keep base generated. Put custom application behavior in user-owned Activities/classes. Add lifecycle-aware patterns only with generated-project tests. |
| `templates/java/Activity.java.in` | User-owned Activity starter created only when absent. | Preserve as user code on regeneration; never treat it as a replaceable template after creation. |
| `templates/java/NativeBridge.java.in` | Generated minimal Java JNI declaration and library loading. | Keep the stable bridge surface narrow; document threading, errors, lifecycle and payload ownership before expanding. |
| `templates/jni/register_natives.odin.in` | Generated `JNI_OnLoad`/`RegisterNatives` glue for the Java-led JNI runtime. | Infrastructure only; no app-specific action behavior belongs here. |
| `templates/odin/logic.odin.in` | User-owned starter action handler for Java-led JNI apps. | Reusable action/data patterns may be recipes; business logic remains owned by the app. |
| `templates/odin/native_activity_main.odin.in` | User-owned NativeActivity event loop, basic window fill and input hook. | Not a view framework. Add rendering/game recipes as separate modes after lifecycle/build validation. |
| `templates/gradle/*.in` | Generated Gradle settings, plugin, app module and properties for the current Android app shape. | Dependencies, AndroidX/Material, multi-module projects, tests, native packaging and signing need explicit configuration ownership and integration tests. |

The `{{...}}` files are text templates. Loops/conditionals and context-sensitive escaping are handled in Odin codegen. Do not put user-authored logic into these files or hand-edit generated files in generated projects.

## Upstream Odin source map

Use the source in the Odin checkout that the Studio build actually targets. The current documented Android reference is pinned in [`odin-android-reference.md`](odin-android-reference.md); re-check it when the compiler changes.

| Odin source | What it is useful for | Studio adoption boundary |
|---|---|---|
| [`examples/android`](https://github.com/odin-lang/Odin/tree/master/examples/android) | Small end-to-end NativeActivity example: `main`, `native_app_glue`, looper, touch input, native window drawing, APK assets, logging, per-ABI `.so` builds and `odin bundle android`. | Use it as a minimal build/runtime reference. The current Studio NativeActivity mode is based on this API family; keep a build-and-device smoke test as the acceptance gate. The example is not an XML UI toolkit. |
| [`core:sys/android`](https://github.com/odin-lang/Odin/tree/master/core/sys/android) and `native_app_glue` | NDK/JNI, NativeActivity, native window/input/looper, assets, logging and other C APIs. | Import upstream. Templates may emit small project-specific call sites, not copies of Odin bindings. Record API level, ABI and ownership/thread requirements for every new feature. |
| [`vendor:android/java`](https://github.com/odin-lang/Odin/tree/master/vendor/android/java) | Odin wrappers for Android Java objects/classes, references, exceptions, and Java-interface proxies; generated class wrappers are associated with SDK platform APIs. | Candidate for a future Odin-led Android Java/UI path (including investigating Java Activity/View/resource access). Do not assume it makes XML inflation or every Android UI API usable: run a focused proof of concept for Activity creation, lifecycle callbacks, view construction/inflation, resources, permissions, and Gradle/bundler packaging first. |
| [`vendor:android/*`](https://github.com/odin-lang/Odin/tree/master/vendor/android) | Specialized Android APIs, including `camera`, `aaudio`, `media`, `jnigraphics`, `binder`, `neuralnetworks`, and others. | Add a feature recipe only when a Studio feature needs the package. Start with one service, minimal permissions, error/lifecycle handling and device checks; do not copy a vendor package into Studio. |
| [`core:testing`](https://github.com/odin-lang/Odin/tree/master/core/testing) | Odin test runner, assertions, test selection, memory tracking, terminal reporting and configurable JSON report output. | Use for Studio's Odin parser/validator/codegen/app tests. It is not an Android UI automation system and its built-in terminal/JSON reporting is not an HTML report generator. Studio can consume structured results and later render HTML itself. |
| [`core:terminal`](https://github.com/odin-lang/Odin/tree/master/core/terminal) and `core:terminal/ansi` | Terminal capability, dimensions, color and ANSI support for interactive CLI output. | Useful for CLI progress, device selection and readable diagnostics. Preserve non-interactive/redirected output and stable machine-readable output; do not couple CLI correctness to an animated TUI. |
| [`core:odin`](https://github.com/odin-lang/Odin/tree/master/core/odin) | Odin tokenizer/parser/printer/AST facilities intended for Odin-language tooling. | Potential foundation for syntax-aware Odin editing, formatting or diagnostics after compiler/API compatibility is pinned. Do not build an Odin editor by guessing syntax or shelling out to text substitutions. This does not parse Java/XML/Gradle. |
| [`core:sys/windows`](https://github.com/odin-lang/Odin/tree/master/core/sys/windows) | Windows system API bindings (windowing and OS facilities among them). | This is an API surface, not a finished desktop UI framework or HTML/JS runtime. Choose and prototype a desktop host separately (for example browser + local service, or a WebView shell) before relying on these bindings for the product GUI. Keep the toolchain/editor core platform-independent. |
| [`vendor:raylib`](https://github.com/odin-lang/Odin/tree/master/vendor/raylib) | Odin binding for raylib's 2D/3D drawing, input, audio, textures, models and game-loop APIs. The binding contains platform-specific support directories. | Candidate for a game-app recipe/runtime. Verify Android target support, native window/context ownership, required libraries, input, asset packaging, ABI outputs, lifecycle pause/resume and build packaging before offering a selectable runtime. The binding alone does not package an Android game. |
| [`vendor:vulkan`](https://github.com/odin-lang/Odin/tree/master/vendor/vulkan) | Vulkan API bindings. | Advanced optional graphics path only. Requires instance/device/surface/swapchain lifecycle and device capability work; do not present it as a drop-in raylib backend or a first game template. |

The local checkout inspected while writing this map was `D:\Dev\Odin` (HEAD `709b1cf51`, 2026-12-01). The Android reference document records a different pinned commit. That difference is a reminder to reconcile docs against the compiler actually used before implementing an API; do not infer that either checkout has been compiled by this Studio workspace.

### Odin paths: which layer owns what?

- **`core:sys/android`** owns NDK-level bindings: JNI, native activity/window/input/looper, assets, logging and related system interfaces.
- **`vendor:android/java`** owns Odin-facing wrappers for Android Java APIs and proxies/interfaces.
- **Other `vendor:android/*` packages** own domain APIs such as camera or audio.
- **Studio templates** own only the generated application glue and starter project layout needed to use an upstream package.
- **Generated app user files** own app-specific behavior and may import upstream packages directly.

This split prevents a second, stale copy of Android bindings from growing inside the Studio repository.

## Android SDK and Java references

### Local AndroidCLI SDK checkout

The inspected local SDK root is `D:\Dev\AndroidCLI\sdk`. It contains platform/build tools, NDK installations (`26.1.10909125`, `27.0.12077973`, `29.0.14206865`, `30.0.16248370` at inspection), `platforms` (`android-35`, `android-36`, `android-36.1`), and source attachments under `sources/android-36` and `sources/android-36.1`. The platform source tree includes implementation/API source such as `android.app.Activity`, `android.view.*`, `android.widget.*`, and `android.content.*`. `D:\Dev\AndroidCLI` also has a `gradle-8.14.5` folder and an `openjdk` distribution. These are local installations/reference materials, not proof that the project setup's separately reported Gradle 9.9.3/JDK 21 configuration was used; choose and record one coherent toolchain for each build.

These files are useful for checking the exact platform API surface and implementation details for the installed SDK. They are **not** a curated how-to guide, do not explain all compatibility constraints, and must not be copied wholesale into templates. Use the Android developer documentation as the primary learning/reference source:

- [Android developer guides](https://developer.android.com/guide)
- [Views and layouts](https://developer.android.com/develop/ui/views/layout/declaring-layout)
- [Activity lifecycle](https://developer.android.com/guide/components/activities/activity-lifecycle)
- [Resources](https://developer.android.com/guide/topics/resources/providing-resources)
- [Testing on Android](https://developer.android.com/training/testing)
- [Android API reference](https://developer.android.com/reference)
- [Android Gradle Plugin documentation](https://developer.android.com/build)

For Java language/runtime behavior, use the JDK version actually selected for the generated project and its official Java API documentation. The Android SDK Java stubs/source are not a substitute for Java language docs or the Android reference docs.

The local paths are machine-specific and must never become required paths in a generated project. Record the SDK platform/revision tested, source link, API floor and build/device result for any recipe based on them.

## Existing project case studies (read-only references)

The owner identified `D:\projects\Wayer`, `D:\projects\WayDirect`, and `D:\projects\Cooda` as important future import/edit targets. A shallow structure/build-file survey found that these are substantially beyond today's one-module starter:

- **Wayer**: multiple Gradle modules (`app`, `core`, `storage`, `documents`, `transfer`, `native`, `cli`), Java packages for UI/storage/network/bridge, view binding, CMake/native configuration and app-specific signing/build settings.
- **WayDirect**: similar multi-module Java/Gradle organization with native/JNI-related directories, per-project build configuration and a large Activity/UI/storage/network surface.
- **Cooda**: larger Android Studio/Gradle project with many app packages (editor, Git, domain, UI), version-catalog/plugin configuration, Firebase/other dependencies and project-specific documentation. Its inspected files include a GPL notice; review the license before reusing any code or assets.

These observations justify a phased importer and preservation strategy; they are not complete code audits, correctness endorsements or permission to copy code. Before implementing import, create sanitized fixture/manifest snapshots or use disposable copies, record each repository's license/consent, and classify modules, source sets, resources, dependencies, build variants, native code, generated files, and user-owned files. Do not let a Studio generation test modify these working projects.

## How a source becomes a Studio recipe

For each candidate technique, create a small record (in docs first, then implementation issue) with:

```text
Technique ID and user outcome:
Source URL + exact revision/platform/API tested:
Runtime(s) and minimum SDK / ABI:
Permissions, lifecycle, threading, storage and failure behavior:
Generated files vs user-owned extension points:
Model fields / CLI options / dependency impact:
Preview representation and known omissions:
Validation rules and clear unsupported cases:
Unit/golden/build/device verification plan:
License and attribution review:
```

Promote a technique through these gates:

1. **Study**: identify upstream API and official Android guidance; note lifecycle and compatibility.
2. **Spike**: build the smallest standalone project in a disposable directory; confirm compiler, Gradle and SDK integration on the declared toolchain.
3. **Recipe**: add a minimal reusable template/example and explicit user-owned extension point.
4. **Contract**: add model/config representation and validator diagnostics only if the feature is stable enough to be user-selectable.
5. **Regression**: add generated-file golden tests, regeneration/preservation tests, build checks and device behavior checks appropriate to the feature.
6. **Document**: list exact supported behavior, limitations and the evidence in `docs/STATUS.md`.

A template catalog/GUI picker should be built on these records, not on file names alone. Each item must explain when to choose it, dependencies/permissions, generated artifacts, editable files, preview support and whether its status is experimental or verified.
