package core

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

// User-level paths to external Android/Odin tools. Environment variables take
// precedence over this file, so a project can be built with a temporary SDK.
ToolPaths :: struct {
    sdk:         string,
    ndk:         string,
    build_tools: string,
    platform:    string,
    java_home:   string,
    odin:        string,
    gradle:      string,
    adb:         string,
    templates:   string,
}

@(private)
get_env :: proc(key: string) -> string {
    return os.get_env(key, context.temp_allocator)
}

config_path :: proc() -> string {
    when ODIN_OS == .Windows {
        app_data := get_env("APPDATA")
        if app_data != "" {
            path, _ := filepath.join({app_data, "asstudio", "config.json"}, context.temp_allocator)
            return strings.clone(path)
        }
        home := get_env("USERPROFILE")
        if home != "" {
            path, _ := filepath.join({home, ".config", "asstudio", "config.json"}, context.temp_allocator)
            return strings.clone(path)
        }
    } else {
        xdg := get_env("XDG_CONFIG_HOME")
        if xdg != "" {
            path, _ := filepath.join({xdg, "asstudio", "config.json"}, context.temp_allocator)
            return strings.clone(path)
        }
        home := get_env("HOME")
        if home != "" {
            path, _ := filepath.join({home, ".config", "asstudio", "config.json"}, context.temp_allocator)
            return strings.clone(path)
        }
    }
    return "asstudio.config.json"
}

// Missing file is the normal first-run state; malformed or unreadable files
// are errors, never silently treated as an empty configuration.
load_config :: proc() -> (ToolPaths, string, bool) {
    path := config_path()
    if !os.exists(path) do return {}, path, true

    data, read_err := os.read_entire_file(path, context.allocator)
    if read_err != nil do return {}, path, false
    defer delete(data)

    value, parse_err := json.parse(data, .JSON5, true)
    if parse_err != nil do return {}, path, false
    defer json.destroy_value(value)

    object, ok := json_value_object(value)
    if !ok do return {}, path, false

    tools: ToolPaths
    tools.sdk = json_string(object, "sdk")
    tools.ndk = json_string(object, "ndk")
    tools.build_tools = json_string(object, "build_tools")
    tools.platform = json_string(object, "platform")
    tools.java_home = json_string(object, "java_home")
    tools.odin = json_string(object, "odin")
    tools.gradle = json_string(object, "gradle")
    tools.adb = json_string(object, "adb")
    tools.templates = json_string(object, "templates")
    return tools, path, true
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

save_config :: proc(tools: ToolPaths) -> string {
    path := config_path()
    directory := filepath.dir(path)
    if directory != "" && !os.exists(directory) {
        if err := os.make_directory_all(directory); err != nil {
            return fmt.tprintf("could not create config directory %s: %v", directory, err)
        }
    }

    builder: strings.Builder
    strings.builder_init(&builder)
    defer strings.builder_destroy(&builder)
    strings.write_string(&builder, "{\n")
    write_kv(&builder, "sdk", tools.sdk, true)
    write_kv(&builder, "ndk", tools.ndk, true)
    write_kv(&builder, "build_tools", tools.build_tools, true)
    write_kv(&builder, "platform", tools.platform, true)
    write_kv(&builder, "java_home", tools.java_home, true)
    write_kv(&builder, "odin", tools.odin, true)
    write_kv(&builder, "gradle", tools.gradle, true)
    write_kv(&builder, "adb", tools.adb, true)
    write_kv(&builder, "templates", tools.templates, false)
    strings.write_string(&builder, "}\n")

    if err := os.write_entire_file(path, strings.to_string(builder)); err != nil {
        return fmt.tprintf("could not write %s: %v", path, err)
    }
    return ""
}

@(private)
write_kv :: proc(builder: ^strings.Builder, key, value: string, comma: bool) {
    escaped := json_escape(value)
    defer delete(escaped)
    fmt.sbprintf(builder, "  \"%s\": \"%s\"", key, escaped)
    if comma {
        strings.write_string(builder, ",\n")
    } else {
        strings.write_string(builder, "\n")
    }
}

@(private)
json_escape :: proc(value: string) -> string {
    builder: strings.Builder
    strings.builder_init(&builder)
    defer strings.builder_destroy(&builder)
    for char in value {
        switch char {
        case '\\': strings.write_string(&builder, "\\\\")
        case '"':  strings.write_string(&builder, "\\\"")
        case '\n': strings.write_string(&builder, "\\n")
        case '\r': strings.write_string(&builder, "\\r")
        case '\t': strings.write_string(&builder, "\\t")
        case:      strings.write_rune(&builder, char)
        }
    }
    return strings.clone(strings.to_string(builder))
}

resolve_tools :: proc(base: ToolPaths = {}) -> (ToolPaths, string) {
    file_tools, _, file_ok := load_config()
    if !file_ok do return {}, "could not parse the asstudio tool config; run `asstudio config show` and fix it"

    tools := base
    if tools.sdk == "" do tools.sdk = first_nonempty(get_env("ODIN_ANDROID_SDK"), get_env("ANDROID_HOME"), get_env("ANDROID_SDK_ROOT"), file_tools.sdk)
    if tools.ndk == "" do tools.ndk = first_nonempty(get_env("ODIN_ANDROID_NDK"), get_env("ANDROID_NDK_HOME"), file_tools.ndk)
    if tools.build_tools == "" do tools.build_tools = first_nonempty(get_env("ODIN_ANDROID_BUILD_TOOLS"), file_tools.build_tools)
    if tools.platform == "" do tools.platform = first_nonempty(get_env("ODIN_ANDROID_PLATFORM"), file_tools.platform)
    if tools.java_home == "" do tools.java_home = first_nonempty(get_env("JAVA_HOME"), file_tools.java_home)
    if tools.odin == "" do tools.odin = first_nonempty(get_env("ODIN"), file_tools.odin, "odin")
    if tools.gradle == "" do tools.gradle = first_nonempty(get_env("GRADLE"), file_tools.gradle, "gradle")
    if tools.adb == "" do tools.adb = first_nonempty(get_env("ADB"), file_tools.adb)
    if tools.templates == "" do tools.templates = first_nonempty(get_env("ASSTUDIO_TEMPLATES"), file_tools.templates)

    if tools.sdk != "" {
        if tools.build_tools == "" do tools.build_tools = find_newest_subdir(join_path({tools.sdk, "build-tools"}))
        if tools.platform == "" do tools.platform = find_newest_subdir(join_path({tools.sdk, "platforms"}))
        if tools.ndk == "" do tools.ndk = find_newest_subdir(join_path({tools.sdk, "ndk"}))
        if tools.adb == "" {
            candidate := join_path({tools.sdk, "platform-tools", "adb"})
            if os.exists(candidate) do tools.adb = candidate
        }
    }
    if tools.adb == "" do tools.adb = "adb"
    return tools, ""
}

@(private)
join_path :: proc(parts: []string) -> string {
    joined, err := filepath.join(parts, context.temp_allocator)
    if err != nil do return ""
    return strings.clone(joined)
}

@(private)
first_nonempty :: proc(values: ..string) -> string {
    for value in values {
        if value != "" do return value
    }
    return ""
}

@(private)
find_newest_subdir :: proc(parent: string) -> string {
    if !os.exists(parent) do return ""
    entries, err := os.read_all_directory_by_path(parent, context.temp_allocator)
    if err != nil do return ""
    defer os.file_info_slice_delete(entries, context.temp_allocator)

    newest := ""
    for entry in entries {
        if entry.type == .Directory {
            name := filepath.base(entry.fullpath)
            if name > newest do newest = name
        }
    }
    if newest == "" do return ""
    return join_path({parent, newest})
}

print_tools :: proc(tools: ToolPaths, path: string) {
    fmt.printf("config file: %s\n", path)
    fmt.printf("  sdk:         %s\n", empty_as(tools.sdk))
    fmt.printf("  ndk:         %s\n", empty_as(tools.ndk))
    fmt.printf("  build_tools: %s\n", empty_as(tools.build_tools))
    fmt.printf("  platform:    %s\n", empty_as(tools.platform))
    fmt.printf("  java_home:   %s\n", empty_as(tools.java_home))
    fmt.printf("  odin:        %s\n", empty_as(tools.odin))
    fmt.printf("  gradle:      %s\n", empty_as(tools.gradle))
    fmt.printf("  adb:         %s\n", empty_as(tools.adb))
    fmt.printf("  templates:   %s\n", empty_as(tools.templates))
}

@(private)
empty_as :: proc(value: string) -> string {
    if value == "" do return "(not set)"
    return value
}

config_set :: proc(key, value: string) -> string {
    tools, _, ok := load_config()
    if !ok do return "existing config is invalid; fix it before changing tool paths"

    switch key {
    case "sdk":         tools.sdk = strings.clone(value)
    case "ndk":         tools.ndk = strings.clone(value)
    case "build_tools": tools.build_tools = strings.clone(value)
    case "platform":    tools.platform = strings.clone(value)
    case "java_home":   tools.java_home = strings.clone(value)
    case "odin":        tools.odin = strings.clone(value)
    case "gradle":      tools.gradle = strings.clone(value)
    case "adb":         tools.adb = strings.clone(value)
    case "templates":   tools.templates = strings.clone(value)
    case:
        return fmt.tprintf("unknown key %q (valid: sdk, ndk, build_tools, platform, java_home, odin, gradle, adb, templates)", key)
    }
    return save_config(tools)
}

@(private)
json_value_object :: proc(value: json.Value) -> (json.Object, bool) {
    switch variant in value {
    case json.Object:
        return variant, true
    case:
        return {}, false
    }
}

@(private)
json_value_string :: proc(value: json.Value) -> (json.String, bool) {
    switch variant in value {
    case json.String:
        return variant, true
    case:
        return "", false
    }
}
