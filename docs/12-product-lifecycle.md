# Product lifecycle: from model to editable Android app

This is the intended product direction and sequencing. It is deliberately broader than the currently implemented CLI. Each phase should leave a usable product behind; later phases improve the same project rather than replacing the command-line contract.

## Product promise

Android Scaffold Studio should make Android app work less dependent on guessing XML, Java object/lifecycle behavior, JNI boundaries, and build incantations. A user should be able to select a proven technique, see the files and dependencies it will create, generate an app, add their own logic, build and test it, inspect reports/logs, then continue editing without losing work.

The Studio is not intended to hide Android behavior. For each chosen recipe it should show:

- Which runtime/build path is active and why.
- What is generated, what is user-owned, and what is imported/unmanaged.
- What the preview represents and what it cannot model.
- Required SDK/NDK/JDK/Gradle/dependencies, permissions, ABIs and API floor.
- Build/test commands, diagnostics, device/logcat activity and the exact failure stage.

## Current supported runtimes (baseline, not a future promise)

| Runtime | UI/language ownership | Current packaging intent |
|---|---|---|
| `java_xml` | Android XML layouts and Java Activities/logic. | Gradle. |
| `java_xml_odin_jni` | Java/XML UI and Java Activity lifecycle, with a small JNI bridge into Odin logic. | Odin builds shared library; Gradle packages the app. |
| `odin_native_activity` | Odin owns NativeActivity event loop/native window/input; current starter does not inflate model XML screens. | `odin bundle android` by default, with Gradle option and documented metadata tradeoffs. |

Do not conflate the existing Java-led JNI runtime with an Odin-led Java UI runtime. The latter—Odin using `vendor:android/java`/an OdinActivity path to work with Android Java Views/resources and possibly XML—is a **research candidate**, not a fourth supported runtime today. First prove lifecycle callbacks, thread rules, Activity/Context access, XML inflation/resources, permissions/results, Java exception handling and packaging. Only then decide whether it deserves a model runtime or a selectable feature recipe.

## Complete user loop

```text
choose/create project
  -> inspect/import safely (when applicable)
  -> edit model, resources, templates/recipes and user logic
  -> validate with actionable diagnostics
  -> preview states/layout and inspect generated diff
  -> generate/update only Studio-owned files
  -> compile/package with explicit toolchain and builder
  -> run checks/tests on host and/or device
  -> install/launch/observe logcat
  -> save report and project state
  -> edit again; compare; regenerate without losing user work
```

The first release-quality loop is intentionally CLI-first: `model.json` -> validate -> generate -> Gradle build -> explicit APK output path -> install selected APK -> launch/logcat -> evidence/report. Gradle 9.9.3 and Android NDK 30 are the project toolchain targets; Odin Android binding targets still require API 29 or newer. Resolve Gradle from the configured local installation, prefer already-cached dependencies and offer an explicit offline mode that fails clearly on cache misses rather than silently downloading. Every later feature must plug into this loop and preserve generated/user-owned ownership.

The project model is modular: root `model.json` is the project/runtime/navigation manifest and references screen/feature files; it must not grow into one unmaintainable monolith. For visual screens, HTML/CSS will be the authoring source of truth and generated Android XML is an output. App behavior/actions and runtime/build choices remain structured project data and handwritten Java/Odin where appropriate. This is a deliberately bounded design-to-XML pipeline, not a promise that arbitrary web pages can be converted losslessly to Android Views.

## Phased plan and completion gates

### Phase 0 — Make the CLI loop trustworthy (now)

**Goal:** A user can produce and debug a small app without a GUI.

- Keep JSON/JSON5 as the portable source contract, with schema versioning and useful validator errors.
- Make the three existing runtimes honest and reproducible; use the configured local Gradle 9.9.3 and Android NDK 30, record exact compiler/SDK/JDK/AGP/ABI versions, and report mismatches rather than selecting a different toolchain silently.
- Make Gradle build the prioritized APK path. Default APK output to a clear project `dist/` location, print and record the absolute artifact path, variant, package ID and checksum; install must name the exact artifact or resolve it through an explicit project setting.
- Reuse the configured local Gradle 9.9.3 installation and dependency cache. Gradle builds are offline by default; `--online` explicitly allows dependency downloads, while `--refresh-dependencies` is an explicit online operation. Report cache misses clearly and never download Gradle or SDK components automatically.
- Build each sample; install/launch on a named emulator/device; verify a representative UI and NativeActivity/JNI log path.
- Add generated-project integration tests: generate twice, edit user-owned Activity/Odin logic/config/README, change model, verify preservation and stale generated-file cleanup.
- Finish JNI result/error/thread/lifecycle contract before claiming general Java↔Odin data exchange.
- Add an explicit `doctor`/toolchain preflight if validation reveals frequent hidden prerequisites; fail before doing partial writes.

**Exit gate:** each supported path has passing model/codegen tests and a recorded real build/device smoke test, or it is clearly marked experimental/unverified. No GUI is required for this gate.

### Phase 1 — Reusable techniques, not just skeleton files

**Goal:** Convert repeated, verified Android/Odin work into searchable recipes.

- Start with a small library: screen states/navigation, Java Activity behavior hooks, JNI actions, asset/resource placement, permissions and logging.
- Add Android concepts in bounded slices: storage, camera, media, network, lifecycle-safe background work, accessibility, localization and theming. Do not promise every Android API at once.
- For Odin, source NDK APIs from `core:sys/android`, Java wrappers from `vendor:android/java`, and services from their appropriate `vendor:android/*` package. Never duplicate those implementations in templates.
- Separate recipe metadata, generated infrastructure and user-owned behavior. Give each recipe a stable ID/version and supported runtime matrix.
- Add a tested screen architecture option only after defining ownership and dependencies (for example plain Activities first; AndroidX/Material are opt-in, not silently injected).
- Investigate an Odin-led Java/XML or Java-View recipe as a proof of concept; keep it separate from the current three runtime labels until proven.

**Exit gate:** every published recipe has source provenance, prerequisites/permissions, generated-path ownership, validator coverage, sample project, and the level of test evidence stated in its catalog entry.

### Phase 2 — Useful project editing and visual screen design

**Goal:** Editing the model becomes more convenient than hand-editing JSON without making codegen mysterious.

- Keep `model.json` as the root contract for app identity/runtime/build-relevant model data and references; split screens, reusable components, styles, assets and feature definitions into reviewable project files as complexity grows.
- Make HTML/CSS the source of truth for authored visual screen structure/style. Build an explicit supported subset and a deterministic converter that emits Android XML/resources. The generated XML is inspectable output, not a separately hand-maintained competing design source.
- Map only semantics that have clear Android equivalents (for example supported containers, text, buttons, images, spacing, colors and typography). Unsupported CSS, browser-only controls, dynamic DOM/script behavior and layout differences must produce diagnostics or remain preview-only; never silently emit a misleading XML approximation.
- Keep actions, navigation, app state, permissions, runtime/build settings and Java/Odin behavior in structured project data or user-owned code. HTML/CSS conversion does not generate arbitrary Java/Odin business logic.
- Support multiple screens and reusable components with stable IDs, separate files, state variants, selection/source locations, property editing and undo/redo. Editing a visual value must update its authoring HTML/CSS source and preserve unrelated files.
- Preview HTML/CSS in a browser at phone dimensions and show generated XML alongside it. State clearly that the HTML view is the design renderer, not Android pixel output; compare with emulator screenshots during runtime verification.
- Add a generated diff/preview before writes and a recoverable history. Explain which authoring sources change and which generated files are refreshed.
- GUI validation is a distinct gate: automated browser tests cover model/source transformations and interaction; manual review covers real browser rendering/accessibility; an attached Android device is needed to compare generated XML behavior.

**Exit gate:** a multi-screen project opened in the GUI has the same `model.json`/HTML/CSS sources used by CLI generation; edits round-trip to source files without loss; conversion diagnostics are deterministic; the generated Android project builds; and device preview differences are recorded rather than hidden.

### Phase 3 — User code editing and safe regeneration

**Goal:** The hard structure is generated; custom Java/Odin/JNI logic is practical to add and maintain.

- Provide code navigation/editor panels for generated/read-only files versus user-owned/editable files; syntax awareness is a separate capability from generation.
- Keep generated base classes and bridge glue distinguishable. Offer extension hooks, handler stubs, recipe code snippets and file creation rather than rewriting app logic.
- Before each regeneration, calculate a file ownership/change plan: create, update-generated, preserve-user, conflict, remove-stale-generated. Require confirmation for destructive/conflicting operations.
- Track content hashes/ownership metadata cautiously; never infer that an untracked or modified file is safe to overwrite.
- Add AST-aware editing only where available and robust. Odin's `core:odin` may assist Odin syntax tooling; Java/XML/Gradle require their own parsers/tooling or conservative text/file-level editing.

**Exit gate:** edit a generated app's user-owned Java/Odin files, regenerate after model changes, and prove no user code is lost. Golden/integration tests cover conflict and stale-file cases.

### Phase 4 — Build, test, adb and useful reports

**Goal:** Replace opaque command guessing with explicit, repeatable build and test operations.

- Make build variants, Gradle tasks/arguments, ABI, SDK/NDK/JDK paths and Odin bundle choices visible and reproducible. Make the exact Gradle/adb/Odin argument vectors inspectable and copyable.
- Tests must not treat Studio internals as opaque black boxes. Add focused white-box tests for model parsing, validation rules/paths, template expansion/escaping, generated-file ownership, filesystem writes, build command construction, APK selection/install, and log filtering. Trace the stages and important values, while avoiding secrets and unbounded payload dumps.
- Use `core:odin` to tokenize/parse/inspect generated or edited Odin source where syntax-aware checks help; it parses Odin, not Android XML/Java/CSS. Use Android/XML/Java/HTML/CSS parsers or platform build tools for those languages rather than pretending one parser covers all.
- Use `core:testing` assertions and test selection for test execution, and `core:terminal` for human-readable progress, reports and log interaction. Support both concise output and opt-in verbose trace; tests remain deterministic and assert expected internal stages/results.
- Define a stable trace event vocabulary (for example `model.read`, `model.parse`, `validation.rule`, `codegen.template`, `write.plan`, `gradle.command`, `apk.located`, `adb.install`, `adb.launch`, `logcat.match`). Each event should carry a run/test ID, source/project-relative location where available, result, elapsed time and redacted detail. Emit a readable terminal trace and machine-readable JSONL/JSON artifact from the same events.
- Add test layers deliberately: Studio unit/white-box/golden tests; generated Android JVM/local tests; instrumentation/UI tests where available; device smoke scenarios; Odin app logic tests where code is host-testable. Keep development/internal tests distinct from app runtime/device tests.
- Do not call current `asstudio test` a complete UX test framework: today it is a build/install/launch/logcat workflow, not a scenario authoring engine or visual assertion system.
- Add device selection, launch intent, logcat filters/tags, clear/follow/dump actions and saved command presets. Display the exact adb command and separate tool output from Studio interpretation.
- Generate a self-contained HTML report from the stable event/result schema (summary, environment, test tree, commands, stage trace, results, log excerpts and APK/artifact links). Escape all tool/user output; reports are data, not executable project content.
- If a local report server is added, serve only an explicit report directory, bind to loopback by default, avoid exposing arbitrary project files, show the URL, and provide a stop action. Static HTML export must work without the server.
- CI must run deterministic Odin/web checks on every change and a Windows toolchain build lane for generated Android projects. Release automation should verify versions, derive draft notes from the commit range, attach build artifacts, and require a human-reviewed/tagged release rather than publishing an unreviewed branch.

**Exit gate:** a failing test/report shows the exact internal stages and source/project locations needed to trace it; test runs record tool/device identity, exact commands and outcomes, return useful process status, save machine-readable results, and render HTML without claiming more than was checked. CI blocks a release on required checks.

### Phase 5 — Import and edit existing Android projects (after Phase 7; documentation-first milestone)

**Goal:** Let a user work on real Gradle Android repositories such as Wayer, WayDirect and Cooda without forcing them into a newly generated single-module shape.

- First document how to inspect Android projects: identify Gradle settings/modules/source sets, manifests/resources, Java/Kotlin/Odin/native sources, wrappers/version catalogs, dependencies, tests, variants and signing references. Explain how Android SDK sources, official Android docs, Odin package docs/examples and build output are used to trace a capability without copying code blindly.
- Provide practical parsing guides for XML layouts/resources and Java Activity/View/lifecycle structure. Use language-appropriate parsers/build tools and mark source constructs the Studio cannot model; never rewrite source by regex or assume XML reveals runtime behavior.
- Then implement a **read-only project inspector** that produces an inventory and unsupported-feature warnings before any edits.
- Separate project discovery/import from the current model generator. Existing projects are not automatically equivalent to a Studio model.
- Add a non-destructive mapping step: import app identity/screens/resources and represent unknown build/source structures as preserved external project data, not silently discarded fields.
- Support one-way preview/analysis first. Then add safe overlays or explicitly managed generated subtrees. Do not regenerate an imported project root by default.
- Show source-control status and backup/diff before any edit. Preserve unknown XML attributes, Java/Kotlin, Gradle scripts, custom plugins, native code, generated files and user-owned resources byte-for-byte whenever they are outside the edit scope.
- Never run cleanup across an imported repository using only Studio's generated-path list. Scope ownership to a dedicated managed directory or a precise per-file manifest.
- Build a regression corpus from sanitized or consented disposable fixtures. Include multi-module Gradle, product flavors, custom manifest/resources, view binding, JNI/CMake, dependency catalogs and existing tests.
- Audit licenses before using any external project files as fixtures or examples. Wayer/WayDirect/Cooda are reference projects, not source material to copy into templates.

**Exit gate:** importing and inspecting an existing project is read-only and useful; supported edits have a clear diff/undo path; unknown constructs are preserved; generated edits pass that project's own build/tests.

### Phase 6 — Deferred user-led game/distribution competence test (not a current engineering cycle)

**Goal:** At a later date, the owner uses the mature APK lifecycle to prove the Studio can package and distribute a real game app. Do not spend the current implementation sequence building a game or Vulkan support.

- The Studio's responsibility beforehand is a stable, documented Android project/build/APK output/install/release-artifact foundation that can accommodate app types without hardcoding one UI architecture.
- When the owner schedules this competence test, use Odin + raylib as a demanding target and record graphics surface/lifecycle, input, audio, asset, ABI, signing and distribution evidence.
- Keep menus/settings/native Android screens integration explicit; raylib's game loop is not a drop-in replacement for XML Views. Vulkan remains a separate advanced experiment.

**Exit gate when deliberately scheduled:** the owner can build, install, exercise lifecycle changes, sign/package and distribute the sample on declared targets. This is a later acceptance test, not a feature phase to implement now.

### Phase 7 — HTML/CSS/TypeScript design frontend (prioritized immediately after Phase 4)

**Goal:** Complete the usable design/build/test loop before the larger existing-project importer. The browser frontend is the screen-design source of truth; CLI remains the reliable execution and verification surface.

- Start with the existing web UI and make it edit a modular project: root `model.json` references screen/component JSON and HTML/CSS design sources. The HTML/CSS files define visual layout/styles; model/JSON and Java/Odin files define app identity, runtime, navigation/actions, permissions and behavior.
- Implement the first converter for a deliberately small, documented HTML/CSS subset to Android XML/resources. Use parsers/ASTs and explicit diagnostics rather than regex rewriting. IDs and source locations must survive conversion so previews, code panes and test failures can point to the source.
- Build multiple-screen examples with reusable components/styles and state transitions. Show design preview, generated XML, generated/user-owned file status, conversion warnings and a diff before generation.
- Connect the UI to a narrow local service/CLI operation layer for validate/generate/build/install/run/logcat/reports; do not make a browser-side generic shell proxy. CLI and JSON/file editing must remain usable without the GUI.
- Test what can be automated: browser interaction/source round-trip, HTML/CSS conversion goldens, local-service path/security, and equality of CLI/UI-generated outputs. Use a manual checklist for visual browser review and a named Android device/emulator for generated UI behavior; acknowledge those are separate gates.
- Do not require an Odin `core:sys/windows` GUI to ship the first design loop. Decide later whether the web app stays browser-hosted or is wrapped in WebView/native shell.
- Defer plugin/template marketplace and arbitrary CSS/DOM support until the core authoring/conversion contract is stable.

**Exit gate:** a multi-screen design authored in HTML/CSS plus project JSON validates, produces deterministic XML/resources and app structure, builds through the CLI, installs to the selected target, and can be iterated without losing source files. GUI-specific visual polish remains honestly marked where it needs owner/device review.

## Execution order and pause points

The planned working order is **Phase 0 -> Phase 1 -> Phase 2 -> Phase 3 -> Phase 4 -> Phase 7 -> Phase 5**. Phase 6 is explicitly left for the owner to schedule later as a game/distribution competence test; do not treat it as a blocker or start building a game now. Phase 7 is intentionally brought forward because it closes the visual design/build/test loop before importer complexity.

At each phase boundary: show the implemented scope, commands/checks actually run, unresolved failures, screenshots/device evidence if relevant, and the next proposed slice. Pause for owner review before starting the next phase. A phase may be only partially complete; update its checklist/status rather than claiming the whole phase is done.

## Data and ownership model across phases

Treat a project as several related but distinct layers:

1. **App model**: app identity, supported screen/state structure, selected recipes and model-owned configuration.
2. **Generated scaffold**: files Studio owns and may update under explicit generation policy.
3. **User logic**: Java/Odin/JNI or other files the user controls.
4. **Build configuration**: Gradle/AGP, variants, ABIs, signing references and custom project tasks.
5. **Imported/external content**: files the Studio has not generated and does not own.
6. **Tool/device state**: local SDK paths, connected devices, logs and run artifacts; never silently embed secrets in the model.

Every file operation must identify its layer and ownership before write/delete. Project models should not become an excuse to round-trip unknown Gradle or Java constructs lossily.

## Test strategy by layer

| Layer | Appropriate checks | What passing means |
|---|---|---|
| Model/parser/validator | Odin unit tests for defaults, malformed input, constraints and diagnostic paths. | The supported model contract is parsed/validated as asserted. |
| Codegen/templates | Golden output, escaping/security cases, generated-path and ownership assertions. | The expected text/project structure is emitted. It does not prove Android compiles it. |
| Disk generation | Temp-project integration tests, repeated generation, edited user file preservation, stale generated file cleanup, path traversal checks. | File ownership and path safety work in tested scenarios. |
| Build | Actual Gradle/Odin builds with recorded tool versions and variants. | Those exact sources/configuration compile/package in that toolchain. |
| Android runtime | Install/launch, lifecycle, permission, interaction and logcat checks on named emulator/device. | The tested device behavior works for the recorded scenario. |
| Visual UX | Screenshot/semantic/UI automation checks with device dimensions, API and font scale recorded. | Only the measured screens/states have the asserted visual/interaction result. |
| Import/edit | Fixture copies, source-control diff checks, round-trip preservation, target-project build/tests. | The supported imported-project operation preserves and builds that fixture. |
| HTML/CSS-to-XML | Parser/AST conversion tests, supported-property matrix, golden XML/resources, source-location mapping and unsupported-feature diagnostics. | The declared subset converts deterministically; it does not prove browser/Android pixel parity. |
| Report/API/UI | Schema tests, escaping/path tests, endpoint authorization, browser automation plus manual browser/accessibility/device checks. | The report or UI behavior is correct within the tested boundaries. |

Development tests should expose the internal sequence (read -> parse -> validate -> select recipe -> render -> write plan -> external build -> artifact discovery -> install/launch -> log capture), not merely assert a final exit code. Use Odin `core:testing` for assertions/runner, `core:terminal` for human-readable progress and trace display, and `core:odin` where Odin syntax/token/AST inspection is relevant. The app should emit opt-in detailed trace events that the tests can capture and assert; default CLI output stays readable. `core:odin` is not a parser for Java/XML/HTML/CSS. Android instrumentation/UI automation has separate tooling and device requirements; keep those claims and results separate in `docs/STATUS.md`.

## Decision log template for future work

For each new capability, record in an issue or design note:

- user problem and smallest useful outcome;
- whether it changes the model schema, runtime matrix, CLI, template library, GUI, or all of them;
- source catalog entry and exact upstream/tool versions;
- generated/user-owned/imported file impact;
- permission, security, lifecycle, compatibility and licensing impact;
- implementation slice and tests/fixtures;
- success criteria and explicit non-goals;
- status evidence and known limits.

The source inventory and template provenance policy live in [`11-reference-catalog-and-reuse-plan.md`](11-reference-catalog-and-reuse-plan.md); CI/release automation is planned in [`14-ci-cd-and-release-plan.md`](14-ci-cd-and-release-plan.md); status evidence belongs in [`STATUS.md`](STATUS.md).
