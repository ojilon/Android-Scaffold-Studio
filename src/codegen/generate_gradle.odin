package codegen

import "../parser"
import "core:fmt"
import "core:strings"

DEFAULT_ANDROID_GRADLE_PLUGIN_VERSION :: "9.2.1"

append_gradle_project :: proc(files: ^[dynamic]GeneratedFile, model: parser.AppModel, templates_dir: string, options: GenerationOptions) -> string {
    settings_values := make(map[string]string)
    defer delete(settings_values)
    settings_values["app.name.groovy"] = groovy_escape(model.app.name)
    settings, settings_err := render_named_template(templates_dir, "gradle/settings.gradle.in", settings_values)
    if settings_err != "" do return settings_err
    add_file(files, "settings.gradle", settings, false)
    delete(settings)

    root_values := make(map[string]string)
    defer delete(root_values)
    root_values["gradle.plugin.version"] = DEFAULT_ANDROID_GRADLE_PLUGIN_VERSION
    if options.gradle_plugin_version != "" do root_values["gradle.plugin.version"] = groovy_escape(options.gradle_plugin_version)
    root_build, root_err := render_named_template(templates_dir, "gradle/build.gradle.in", root_values)
    if root_err != "" do return root_err
    add_file(files, "build.gradle", root_build, false)
    delete(root_build)

    properties_values := make(map[string]string)
    defer delete(properties_values)
    gradle_properties, properties_err := render_named_template(templates_dir, "gradle/gradle.properties.in", properties_values)
    if properties_err != "" do return properties_err
    add_file(files, "gradle.properties", gradle_properties, false)
    delete(gradle_properties)

    app_values := make(map[string]string)
    defer delete(app_values)
    app_values["app.package"] = model.app.pckg
    app_values["app.compileSdk"] = fmt.tprintf("%d", model.app.compile_sdk)
    app_values["app.minSdk"] = fmt.tprintf("%d", model.app.min_sdk)
    app_values["app.targetSdk"] = fmt.tprintf("%d", model.app.target_sdk)
    app_values["app.versionCode"] = fmt.tprintf("%d", model.app.version_code)
    app_values["app.versionName.groovy"] = groovy_escape(model.app.version_name)
    app_values["runtime.native"] = "false"
    if model.app.runtime_mode == parser.RUNTIME_ODIN_NATIVE do app_values["runtime.native"] = "true"
    app_build, app_err := render_named_template(templates_dir, "gradle/app.build.gradle.in", app_values)
    if app_err != "" do return app_err
    add_file(files, "app/build.gradle", app_build, false)
    delete(app_build)

    return ""
}

@(private)
groovy_escape :: proc(value: string) -> string {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)
    for char in value {
        switch char {
        case '\\': strings.write_string(&b, "\\\\")
        case '\'': strings.write_string(&b, "\\'")
        case '\n': strings.write_string(&b, "\\n")
        case '\r': strings.write_string(&b, "\\r")
        case:      strings.write_rune(&b, char)
        }
    }
    return strings.clone(strings.to_string(b), context.temp_allocator)
}

default_project_config_json :: proc(model: parser.AppModel, options: GenerationOptions) -> string {
    builder := options.builder
    if builder == "" {
        builder = "gradle"
        if model.app.runtime_mode == parser.RUNTIME_ODIN_NATIVE do builder = "odin_bundle"
    }
    variant := options.variant
    if variant == "" do variant = "debug"
    plugin_version := options.gradle_plugin_version
    if plugin_version == "" do plugin_version = DEFAULT_ANDROID_GRADLE_PLUGIN_VERSION

    // NOTE: `fmt.tprintf` cannot be used here because the JSON template contains
    // literal `{` and `}` braces, which Odin's fmt interprets as format verbs and
    // would corrupt the output (e.g. "%!(MISSING CLOSE BRACE)"). Build it with a
    // strings.Builder allocated on the heap so the result is owned and can be deleted.
    sb: strings.Builder
    strings.builder_init(&sb, context.allocator)
    defer strings.builder_destroy(&sb)
    strings.write_string(&sb, `{
  "schemaVersion": 1,
  "builder": "`)
    escaped_builder := json_escape(builder)
    strings.write_string(&sb, escaped_builder)
    delete(escaped_builder)
    strings.write_string(&sb, `",
  "variant": "`)
    escaped_variant := json_escape(variant)
    strings.write_string(&sb, escaped_variant)
    delete(escaped_variant)
    strings.write_string(&sb, `",
  "androidGradlePluginVersion": "`)
    escaped_plugin_version := json_escape(plugin_version)
    strings.write_string(&sb, escaped_plugin_version)
    delete(escaped_plugin_version)
    strings.write_string(&sb, `",
  "nativeAbis": ["arm64-v8a"],
  "odinMinimumOSVersion": 29,
  "gradleArgs": []
}
`)
    return strings.clone(strings.to_string(sb))
}

@(private)
json_escape :: proc(value: string) -> string {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)
    for char in value {
        switch char {
        case '\\': strings.write_string(&b, "\\\\")
        case '"':  strings.write_string(&b, "\\\"")
        case '\n': strings.write_string(&b, "\\n")
        case '\r': strings.write_string(&b, "\\r")
        case '\t': strings.write_string(&b, "\\t")
        case:      strings.write_rune(&b, char)
        }
    }
    return strings.clone(strings.to_string(b))
}

default_project_readme :: proc(model: parser.AppModel) -> string {
    runtime_note := "Java/XML Activity scaffolding; handwritten Java stays under app/src/main/java."
    if model.app.runtime_mode == parser.RUNTIME_JAVA_XML_ODIN_JNI {
        runtime_note = "XML screens and generated Java Activity glue; native logic is in native/ and JNI is generated."
    } else if model.app.runtime_mode == parser.RUNTIME_ODIN_NATIVE {
        runtime_note = "Odin owns the NativeActivity lifecycle and native window; this mode does not render XML layouts."
    }
    return fmt.tprintf(`# %s

%s

` + "## Workflow\n\n" +
        "Edit `model.json`, then run `asstudio build .` to validate, refresh generated files, compile the Odin library if selected, and assemble an APK.\n\n" +
        "```sh\nasstudio validate model.json\nasstudio generate model.json -o .\nasstudio build . --offline\nasstudio install .\nasstudio run .\nasstudio logcat . --filter AndroidRuntime:E\n```\n\n" +
        "Generated XML, manifest, build files, and ScreenBase classes are regenerated. `*Activity.java`, `native/logic.odin`, and `native/main.odin` are user-owned and are only created when missing. Keep your implementation in those user-owned files or add new source files beside them.\n\n" +
        "Declare model-relative files under `app.assets`; they are copied into the app assets or Android resources. `asstudio.project.json` controls the builder, Gradle arguments, ABI list, and APK output name.\n",
        model.app.name,
        runtime_note,
    )
}

generated_gitignore :: proc() -> string {
    return `.gradle/
build/
app/build/
local.properties
dist/
*.apk
*.aab
app/src/main/lib/*/
`
}
