package main

import "../parser"
import "../codegen"
import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

ProjectConfig :: struct {
    builder:                 string,
    variant:                 string,
    apk_name:                string,
    apk_name_custom:         bool,
    android_gradle_plugin:   string,
    gradle_task:             string,
    native_abis:             [dynamic]string,
    odin_minimum_os_version: int,
    gradle_args:             [dynamic]string,
}

default_project_config :: proc(model: parser.AppModel) -> ProjectConfig {
    config: ProjectConfig
    config.builder = strings.clone("gradle")
    if model.app.runtime_mode == parser.RUNTIME_ODIN_NATIVE do config.builder = strings.clone("odin_bundle")
    config.variant = strings.clone("debug")
    config.apk_name = strings.clone(fmt.tprintf("%s-debug.apk", package_tail_name(model.app.pckg)))
    config.android_gradle_plugin = strings.clone(codegen.DEFAULT_ANDROID_GRADLE_PLUGIN_VERSION)
    config.odin_minimum_os_version = 29
    append(&config.native_abis, strings.clone("arm64-v8a"))
    return config
}

destroy_project_config :: proc(config: ^ProjectConfig) {
    delete(config.builder)
    delete(config.variant)
    delete(config.apk_name)
    delete(config.android_gradle_plugin)
    delete(config.gradle_task)
    for abi in config.native_abis do delete(abi)
    delete(config.native_abis)
    for arg in config.gradle_args do delete(arg)
    delete(config.gradle_args)
}

load_project_config :: proc(project_dir: string, model: parser.AppModel) -> (ProjectConfig, string, bool) {
    config := default_project_config(model)
    path, path_err := filepath.join({project_dir, "asstudio.project.json"}, context.temp_allocator)
    if path_err != nil do return config, "could not construct asstudio.project.json path", false
    fmt.printf("TRACE load_project_config enter project_dir=%s config_path=%s \n", project_dir, path)

    if !os.exists(path) {
        fmt.printf("TRACE load_project_config config file does not exist -> using defaults %s \n", path)
        return config, "", true
    }

    data, read_err := os.read_entire_file(path, context.allocator)
    if read_err != nil do return config, fmt.tprintf("could not read %s: %v", path, read_err), false
    defer delete(data)
    fmt.printf("TRACE load_project_config read %d bytes from %s \n", len(data), path)
    fmt.printf("TRACE load_project_config content preview -> %s \n", trace_preview(data))

    value, parse_err := json.parse(data, .JSON5, true)
    if parse_err != nil {
        hint := trace_unexpected_token_hint(data)
        fmt.printf("load_project_config => could not parse %s: %v \n", path, parse_err)
        fmt.printf("TRACE load_project_config parse error: %v -> unexpected token hint at byte offset %d of %d \n", parse_err, hint, len(data))
        fmt.printf("TRACE load_project_config surrounding bytes -> %s \n", trace_window(data, hint))
        return config, fmt.tprintf("could not parse %s: %v \n", path, parse_err), false
    }
    defer json.destroy_value(value)

    object, ok := json_value_object(value)
    if !ok do return config, fmt.tprintf("%s must contain a JSON object", path), false

    replace_string(&config.builder, json_string(object, "builder"))
    replace_string(&config.variant, json_string(object, "variant"))
    replace_string(&config.android_gradle_plugin, json_string(object, "androidGradlePluginVersion"))
    replace_string(&config.gradle_task, json_string(object, "gradleTask"))

    if config.builder == "" do config.builder = strings.clone("gradle")
    if config.variant == "" do config.variant = strings.clone("debug")
    if config.android_gradle_plugin == "" do config.android_gradle_plugin = strings.clone(codegen.DEFAULT_ANDROID_GRADLE_PLUGIN_VERSION)
    apk_override := json_string(object, "apkName")
    if apk_override != "" {
        replace_string(&config.apk_name, apk_override)
        config.apk_name_custom = true
    } else {
        // Missing keys return the static empty string; do not free that sentinel.
        delete(config.apk_name)
        config.apk_name = strings.clone(fmt.tprintf("%s-%s.apk", package_tail_name(model.app.pckg), config.variant))
    }

    if value, found := object["odinMinimumOSVersion"]; found {
        if integer, ok := json_value_integer(value); ok do config.odin_minimum_os_version = int(integer)
    }

    if value, found := object["nativeAbis"]; found {
        if values, ok := json_value_array(value); ok {
            for abi in config.native_abis do delete(abi)
            delete(config.native_abis)
            config.native_abis = nil
            for item in values {
                if text, ok := json_value_string(item); ok {
                    append(&config.native_abis, strings.clone(text))
                }
            }
        }
    }
    if value, found := object["gradleArgs"]; found {
        if values, ok := json_value_array(value); ok {
            for arg in config.gradle_args do delete(arg)
            delete(config.gradle_args)
            config.gradle_args = nil
            for item in values {
                if text, ok := json_value_string(item); ok {
                    append(&config.gradle_args, strings.clone(text))
                }
            }
        }
    }
    return config, "", true
}

@(private)
replace_string :: proc(target: ^string, new_value: string) {
    if new_value == "" do return
    delete(target^)
    target^ = new_value
}

set_project_variant :: proc(config: ^ProjectConfig, model: parser.AppModel, value: string) {
    if value == "" || config.variant == value {
        return
    }
    delete(config.variant)
    config.variant = strings.clone(value)

    if !config.apk_name_custom {
        delete(config.apk_name)
        config.apk_name = strings.clone(fmt.tprintf("%s-%s.apk", package_tail_name(model.app.pckg), value))

        fmt.printf("set_porject_variant: config.apk_name -> %s \n", config.apk_name)
    }
}

@(private)
json_string :: proc(object: json.Object, key: string) -> string {
    if value, found := object[key]; found {
        if text, ok := json_value_string(value); ok {
            return strings.clone(text)
        }
    }
    return ""
}

validate_project_config :: proc(model: parser.AppModel, config: ProjectConfig) -> string {
    if config.builder != "gradle" && config.builder != "odin_bundle" {
        return "asstudio.project.json builder must be gradle or odin_bundle"
    }
    if config.variant != "debug" && config.variant != "release" {
        return "asstudio.project.json variant must be debug or release"
    }
    if len(config.apk_name) == 0 || strings.contains(config.apk_name, "/") || strings.contains(config.apk_name, "\\") || strings.contains(config.apk_name, ":") || strings.contains(config.apk_name, "..") {
        return "apkName must be a simple filename, not a path"
    }
    if !strings.has_suffix(config.apk_name, ".apk") do return "apkName must end with .apk"
    if config.odin_minimum_os_version < 29 do return "odinMinimumOSVersion must be 29 or higher"
    if config.android_gradle_plugin == "" do return "androidGradlePluginVersion must not be empty"

    uses_odin := model.app.runtime_mode == parser.RUNTIME_JAVA_XML_ODIN_JNI || model.app.runtime_mode == parser.RUNTIME_ODIN_NATIVE
    if uses_odin && len(config.native_abis) == 0 do return "nativeAbis must contain at least one ABI for Odin runtimes"
    for abi in config.native_abis {
        if abi != "arm64-v8a" && abi != "armeabi-v7a" && abi != "x86" && abi != "x86_64" {
            return fmt.tprintf("unsupported ABI \"%s\"", abi)
        }
    }
    if config.builder == "odin_bundle" && model.app.runtime_mode != parser.RUNTIME_ODIN_NATIVE {
        return "builder=odin_bundle is only available with runtime=odin_native_activity; choose Gradle for Java/XML projects"
    }
    if config.builder == "odin_bundle" {
        if model.app.min_sdk != 29 {
            return "odin bundle currently sets the APK minSdk to 29; use builder=gradle when model.app.minSdk differs"
        }
        if config.odin_minimum_os_version > model.app.min_sdk {
            return "odinMinimumOSVersion cannot exceed minSdk with odin_bundle; use builder=gradle for a higher minimum"
        }
        if model.app.version_code != 1 || model.app.version_name != "1.0" {
            return "odin bundle currently hardcodes APK versionCode 1 and versionName 1.0; use builder=gradle for custom versions"
        }
    }
    if config.gradle_task != "" && config.builder != "gradle" {
        return "gradleTask is only used by the Gradle builder"
    }
    return ""
}

@(private)
package_tail_name :: proc(package_name: string) -> string {
    for index := len(package_name)-1; index >= 0; index -= 1 {
        if package_name[index] == '.' do return package_name[index+1:]
    }
    return package_name
}

@(private)
json_value_object :: proc(value: json.Value) -> (json.Object, bool) {
    #partial switch variant in value {
    case json.Object:
        return variant, true
    }
    return {}, false
}

@(private)
json_value_array :: proc(value: json.Value) -> (json.Array, bool) {
    #partial switch variant in value {
    case json.Array:
        return variant, true
    }
    return {}, false
}

@(private)
json_value_integer :: proc(value: json.Value) -> (json.Integer, bool) {
    #partial switch variant in value {
    case json.Integer:
        return variant, true
    }
    return 0, false
}

@(private)
json_value_string :: proc(value: json.Value) -> (json.String, bool) {
    #partial switch variant in value {
    case json.String:
        return variant, true
    }
    return "", false
}

// TRACE ONLY: these helpers exist to make parse errors visible during debugging.
// They do not change any program logic.

trace_preview :: proc(data: []byte, max_len: int = 200) -> string {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)
    limit := len(data)
    if limit > max_len do limit = max_len
    for i in 0..<limit {
        c := data[i]
        switch {
        case c == '\n': strings.write_string(&b, "\\n")
        case c == '\r': strings.write_string(&b, "\\r")
        case c == '\t': strings.write_string(&b, "\\t")
        case c == 0: strings.write_string(&b, "\\0")
        case c >= 0x20 && c < 0x7F: strings.write_rune(&b, cast(rune)c)
        case: strings.write_string(&b, fmt.tprintf("\\x%02X", c))
        }
    }
    if len(data) > max_len do strings.write_string(&b, fmt.tprintf(" ... (%d more bytes)", len(data)-max_len))
    return strings.clone(strings.to_string(b), context.temp_allocator)
}

trace_unexpected_token_hint :: proc(data: []byte) -> int {
    // Odin's json.Error carries no line/column/offset, so scan for the first
    // byte that cannot begin a JSON5 document and report its offset.
    i := 0
    for i < len(data) {
        c := data[i]
        if c == '\t' || c == '\n' || c == '\r' || c == ' ' { i += 1; continue }
        break
    }
    if i == len(data) do return -1
    // At the document root, a JSON5 value must begin with one of these.
    c := data[i]
    root_start := c == '{' || c == '[' || c == '"' || c == '\'' ||
        c == 't' || c == 'f' || c == 'n' ||
        (c >= '0' && c <= '9') || c == '+' || c == '-' || c == '.'
    if !root_start do return i
    for ; i < len(data); i += 1 {
        c := data[i]
        if c == '\t' || c == '\n' || c == '\r' || c == ' ' do continue
        if c >= 0x20 && c < 0x7F do continue
        return i
    }
    return -1
}

trace_window :: proc(data: []byte, center: int) -> string {
    if len(data) == 0 do return "<empty>"
    lo := center - 8
    hi := center + 9
    if lo < 0 do lo = 0
    if hi > len(data) do hi = len(data)
    if lo > hi do lo = hi
    return trace_preview(data[lo:hi])
}
