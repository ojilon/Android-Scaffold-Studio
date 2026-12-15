# App model schema (version 1)

The CLI accepts JSON and JSON5. The loader defaults missing metadata for a small starter experience; validation is responsible for Android-specific constraints. Unknown/malformed values should be fixed in the source model rather than in generated output.

## Root

```json
{
  "schemaVersion": 1,
  "app": { ... },
  "screens": [ ... ]
}
```

`schemaVersion` currently accepts 1 and 2. An omitted version defaults to 1. The model loader is intentionally distinct from `asstudio.project.json`, which stores local build choices.

## App fields

| Field | Type | Default / notes |
|---|---|---|
| `name` | string | Required; display label. |
| `package` | string | Required Java/Android application ID, e.g. `com.example.hello`. |
| `runtime` | string | `java_xml` by default; alternatives `java_xml_odin_jni`, `odin_native_activity`. |
| `versionCode` | integer | 1; positive Android version code. |
| `versionName` | string | `1.0`. |
| `minSdk` | integer | 26 for Java/XML; 29 for Odin runtimes, which require API 29 or newer. |
| `targetSdk` | integer | 34; must be at least `minSdk`. |
| `compileSdk` | integer | 36; must be at least `targetSdk`. |
| `icon` | string | Optional Android reference, e.g. `@mipmap/ic_launcher` or `@drawable/app_icon`. |
| `iconSource` | string | Optional model-relative image file; copied as `ic_launcher.<ext>` to `resources/res/mipmap-hdpi/` and referenced as `@mipmap/ic_launcher` if `icon` is omitted. |
| `orientation` | string | `unspecified` by default; currently accepts `portrait`, `landscape`, `sensor`, `fullSensor`, `user`, `behind`, and `nosensor`. |
| `permissions` | string array | Empty by default; Android permission names. |
| `assets` | asset array | Empty by default; each entry maps a model-relative source to app assets or Android resources. |

### Assets

```json
"assets": [
  { "kind": "asset", "source": "assets/data/catalog.json" },
  { "kind": "resource", "source": "images/logo.png", "target": "resources/res/drawable-nodpi/logo.png" },
  { "kind": "icon", "source": "assets/icons/launcher.png" }
]
```

`source` is relative to the directory containing the model file. It must use forward slashes and may not be absolute or contain `.`/`..` path segments. The CLI preserves the source path inside the generated project and copies it to the Android destination.

Default targets:

- `asset` → `app/src/main/assets/<source-basename>`
- `resource` → `resources/res/drawable-nodpi/<source-basename>`
- `icon` → `resources/res/mipmap-hdpi/ic_launcher.<source-extension>`

Explicit targets must remain under `app/src/main/assets/`, `resources/res/`, or `resources/res/mipmap-*` for the corresponding kind. NativeActivity projects using `odin_bundle` also stage model resources under `app/src/main/res/` because the upstream bundler consumes a single app directory.

## Screens, states, and layout

XML runtime screens are an ordered array; the first Activity is the launcher. Every screen has a lowercase `id`, optional `states`, and a root layout:

```json
{
  "id": "home",
  "states": ["loading", "content", "error"],
  "layout": { "type": "column", "children": [ ... ] }
}
```

Screen states are `loading`, `content`, and `error`. When `states` is present it must be non-empty and include `content`. NativeActivity mode uses `"screens": []`; its interface is authored in Odin and is not represented by XML screens.

Layout and container/widget `type` values supported by the starter generator are `column`, `row`, `text`, `button`, `input`, `image`, and `spacer`. Only `column` and `row` may have children.

Widget fields:

- `id`: optional unique lowercase resource/Java field name within its screen.
- `width`, `height`: `match_parent`, `wrap_content`, or a non-negative `dp` value. Defaults are `wrap_content`; containers default to `match_parent` width.
- `margin`, `padding`: optional non-negative `dp` values.
- `text`: TextView/Button text, EditText hint, or ImageView content description.
- `src`: optional drawable/mipmap resource reference for `image` widgets.
- `onClick`: Java handler name without the `on` prefix; e.g. `"retry"` generates `onRetry()`.
- `navigateTo`: existing screen ID; cannot be combined with `onClick` on the same widget.
- `children`: nested `column`/`row` children.

## Runtime constraints

- `java_xml`: one or more XML screens; Java project built by Gradle.
- `java_xml_odin_jni`: one or more XML screens; `minSdk >= 29`; requires NDK to build the Odin shared library; Gradle packages the JNI library.
- `odin_native_activity`: no XML screens; `minSdk >= 29`; compiles an Odin NativeActivity library and uses `odin bundle android` by default. The current upstream bundler sets APK `minSdk` to 29, versionCode/versionName to `1`/`1.0`, and targetSdk to the newest installed Android platform; Studio rejects incompatible non-default min/version settings. Use `builder: "gradle"` when exact model SDK/version metadata or a higher minSdk must be honored.

See `samples/hello.json`, `samples/odin-jni.json`, and `samples/native-activity.json` for examples of all three paths.
