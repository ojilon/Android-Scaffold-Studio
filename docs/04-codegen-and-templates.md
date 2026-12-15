# Generation and template ownership

The generator returns `GeneratedFile { path, content, user_owned }` records. The app layer creates directories, applies overwrite rules, tracks generated paths, and copies model assets. Templates describe reusable Android structure; user behavior belongs in separate project files.

## Main templates

- `templates/android/AndroidManifest.xml.in`
- `templates/xml/layout.xml.in`
- `templates/java/ScreenBase.java.in`, `Activity.java.in`, `NativeBridge.java.in`
- `templates/gradle/settings.gradle.in`, `build.gradle.in`, `app.build.gradle.in`, `gradle.properties.in`
- `templates/jni/register_natives.odin.in`
- `templates/odin/logic.odin.in`, `native_activity_main.odin.in`

The renderer supports `{{dotted.name}}` substitutions. Loops and conditional fragments are assembled in Odin before template rendering. Keep model values escaped for XML, Java/Groovy strings, or JSON at the boundary where they are inserted.

This directory is the current starter scaffold, not yet a broad library of Android techniques. Templates should contain Studio-owned structure and glue; upstream platform bindings remain dependencies, and business behavior belongs in user-owned files. The template-by-template role, upstream source map, and recipe promotion checklist are documented in [the reference catalog](11-reference-catalog-and-reuse-plan.md).

For modern AGP compatibility, the Gradle manifest omits the legacy manifest `package`, `uses-sdk`, and version attributes; Gradle's `namespace`, `minSdk`, `targetSdk`, and version fields are authoritative. The `odin_bundle` manifest includes `package` because the upstream AAPT2 bundler consumes it, while that bundler supplies its own SDK/version link flags.

## Generated project paths

```text
model.json                                      copied input model; editable source
asstudio.project.json                          user-owned build choices
.asstudio/generated-files.txt                  generated-path manifest
settings.gradle, build.gradle, gradle.properties
app/build.gradle
app/src/main/AndroidManifest.xml
app/src/main/res/{layout,values}/...
app/src/main/java/<package>/<Screen>ScreenBase.java   regenerated
app/src/main/java/<package>/<Screen>Activity.java     user-owned starter
app/src/main/java/<package>/NativeBridge.java         JNI runtime only; generated
native/bridge.odin                               JNI runtime only; generated
native/logic.odin                                JNI runtime only; user-owned
native/main.odin                                 NativeActivity only; user-owned
app/src/main/assets/...                          model-declared Android assets
resources/res/...                                model-declared Android resources
```

The project also contains `.gitignore`, an initial README, and empty asset/resource folders. Existing user-owned project README/config/Activity/Odin logic is never rewritten. Generated files are refreshed; stale paths recorded as generated are cleaned up when they are no longer emitted.

## Handwritten logic

- For `java_xml`, implement actions in `<Screen>Activity.java` and add new Java files as needed. Generated `ScreenBase` sets up views, click listeners, navigation, and state helpers.
- For `java_xml_odin_jni`, the generated Activity starter dispatches a small action name through `NativeBridge`; implement action behavior in `native/logic.odin`. The generated JNI registration file is infrastructure, not business logic.
- For `odin_native_activity`, customize `native/main.odin` to own the event loop, drawing, input, and application state. The template is a starter native-window fill, not a UI framework.

Do not edit generated `ScreenBase`, manifest, layout, Gradle, JNI bridge, or generated-path metadata by hand. Extend the model or template and regenerate. See `docs/05-jni-json-bridge.md` for the bridge's current boundary and limitations.
