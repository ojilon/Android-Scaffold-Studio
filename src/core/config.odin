package core

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

// Paths the pure Android pipeline needs.
// Empty string means "not set".
ToolPaths :: struct {
    sdk:         string,
    ndk:         string,
    build_tools: string,
    platform:    string,
    java_home:   string,
    odin:        string,
    adb:         string,
}

// Default config file location (XDG-style on Linux, simple home on others).
config_path :: proc() -> string {
    home := os.get_env("HOME")
    if home == "" {
        home = os.get_env("USERPROFILE")
    }
    if home == "" {
        return "asstudio.json"
    }
    // ~/.config/asstudio/config.json
    dir := filepath.join({home, ".config", "asstudio"})
    return filepath.join({dir, "config.json"})
}

// Load from disk. Missing file → empty ToolPaths, ok=true.
load_config :: proc() -> (ToolPaths, string, bool) {
    path := config_path()
    data, err := os.read_entire_file(path, context.allocator)
    if err != nil {
        // No file yet is fine
        return {}, path, true
    }
    defer delete(data)

    val, jerr := json.parse(data, .JSON5, true)
    if jerr != nil {
        return {}, path, false
    }
    defer json.destroy_value(val)

    obj, is_obj := val.(json.Object)
    if !is_obj {
        return {}, path, false
    }

    t: ToolPaths
    t.sdk         = clone_str(obj, "sdk")
    t.ndk         = clone_str(obj, "ndk")
    t.build_tools = clone_str(obj, "build_tools")
    t.platform    = clone_str(obj, "platform")
    t.java_home   = clone_str(obj, "java_home")
    t.odin        = clone_str(obj, "odin")
    t.adb         = clone_str(obj, "adb")
    return t, path, true
}

@(private)
clone_str :: proc(obj: json.Object, key: string) -> string {
    if v, ok := obj[key]; ok {
        if s, ok := v.(json.String); ok {
            return strings.clone(s)
        }
    }
    return ""
}

// Write current paths to the config file. Creates parent dirs if needed.
save_config :: proc(t: ToolPaths) -> string {
    path := config_path()
    dir := filepath.dir(path)
    if !os.exists(dir) {
        if os.make_directory_all(dir) != nil {
            return fmt.tprintf("could not create %s", dir)
        }
    }

    // Build a small JSON object by hand (keeps deps minimal).
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)

    strings.write_string(&b, "{\n")
    write_kv(&b, "sdk",         t.sdk,         true)
    write_kv(&b, "ndk",         t.ndk,         true)
    write_kv(&b, "build_tools", t.build_tools, true)
    write_kv(&b, "platform",    t.platform,    true)
    write_kv(&b, "java_home",   t.java_home,   true)
    write_kv(&b, "odin",        t.odin,        true)
    write_kv(&b, "adb",         t.adb,         false)
    strings.write_string(&b, "}\n")

    content := strings.to_string(b)
    if os.write_entire_file(path, transmute([]byte)content) != nil {
        return fmt.tprintf("could not write %s", path)
    }
    return ""
}

@(private)
write_kv :: proc(b: ^strings.Builder, key, val: string, comma: bool) {
    // Escape backslashes and quotes for JSON
    esc := strings.clone(val)
    defer delete(esc)
    // Minimal escape: \ and "
    esc, _ = strings.replace_all(esc, "\\", "\\\\")
    esc, _ = strings.replace_all(esc, "\"", "\\\"")
    fmt.sbprintf(b, "  \"%s\": \"%s\"", key, esc)
    if comma {
        strings.write_string(b, ",\n")
    } else {
        strings.write_string(b, "\n")
    }
}

// Merge: CLI/env override file. Call this when you need tools for a build.
// Order: explicit fields already set on `base` > env > file > defaults.
resolve_tools :: proc(base: ToolPaths = {}) -> (ToolPaths, string) {
    file_paths, _, _ := load_config()

    t := base

    if t.sdk == ""         do t.sdk         = first_nonempty(os.get_env("ODIN_ANDROID_SDK"), os.get_env("ANDROID_HOME"), os.get_env("ANDROID_SDK_ROOT"), file_paths.sdk)
    if t.ndk == ""         do t.ndk         = first_nonempty(os.get_env("ODIN_ANDROID_NDK"), os.get_env("ANDROID_NDK_HOME"), file_paths.ndk)
    if t.build_tools == "" do t.build_tools = first_nonempty(os.get_env("ODIN_ANDROID_BUILD_TOOLS"), file_paths.build_tools)
    if t.platform == ""    do t.platform    = first_nonempty(os.get_env("ODIN_ANDROID_PLATFORM"), file_paths.platform)
    if t.java_home == ""   do t.java_home   = first_nonempty(os.get_env("JAVA_HOME"), file_paths.java_home)
    if t.odin == ""        do t.odin        = first_nonempty(os.get_env("ODIN"), file_paths.odin, "odin")
    if t.adb == ""         do t.adb         = first_nonempty(os.get_env("ADB"), file_paths.adb, "adb")

    // Auto-discover build_tools and platform under sdk if still empty
    if t.sdk != "" {
        if t.build_tools == "" {
            t.build_tools = find_newest_subdir(filepath.join({t.sdk, "build-tools"}))
        }
        if t.platform == "" {
            t.platform = find_newest_subdir(filepath.join({t.sdk, "platforms"}))
        }
        if t.ndk == "" {
            t.ndk = find_newest_subdir(filepath.join({t.sdk, "ndk"}))
        }
        if t.adb == "" || t.adb == "adb" {
            candidate := filepath.join({t.sdk, "platform-tools", "adb"})
            if os.exists(candidate) {
                t.adb = candidate
            }
        }
    }

    return t, ""
}

@(private)
first_nonempty :: proc(vals: ..string) -> string {
    for v in vals {
        if v != "" do return v
    }
    return ""
}

// Pick the lexicographically last directory name under parent (works for
// versioned folders like 34.0.0, 35.0.0, android-34, android-36).
@(private)
find_newest_subdir :: proc(parent: string) -> string {
    if !os.exists(parent) do return ""
    entries, err := os.read_dir(parent, -1)
    if err != nil do return ""
    defer os.file_info_slice_delete(entries)

    best := ""
    for e in entries {
        if e.is_dir {
            name := filepath.base(e.fullpath)
            if name > best {
                best = name
            }
        }
    }
    if best == "" do return ""
    return filepath.join({parent, best})
}

// Human-readable dump.
print_tools :: proc(t: ToolPaths, path: string) {
    fmt.printf("config file: %s\n", path)
    fmt.printf("  sdk:         %s\n", empty_as(t.sdk))
    fmt.printf("  ndk:         %s\n", empty_as(t.ndk))
    fmt.printf("  build_tools: %s\n", empty_as(t.build_tools))
    fmt.printf("  platform:    %s\n", empty_as(t.platform))
    fmt.printf("  java_home:   %s\n", empty_as(t.java_home))
    fmt.printf("  odin:        %s\n", empty_as(t.odin))
    fmt.printf("  adb:         %s\n", empty_as(t.adb))
}

@(private)
empty_as :: proc(s: string) -> string {
    if s == "" do return "(not set)"
    return s
}

// Set one key and save. key is one of: sdk, ndk, build_tools, platform, java_home, odin, adb
config_set :: proc(key, value: string) -> string {
    t, _, ok := load_config()
    if !ok {
        return "could not load existing config"
    }
    switch key {
    case "sdk":         t.sdk = strings.clone(value)
    case "ndk":         t.ndk = strings.clone(value)
    case "build_tools": t.build_tools = strings.clone(value)
    case "platform":    t.platform = strings.clone(value)
    case "java_home":   t.java_home = strings.clone(value)
    case "odin":        t.odin = strings.clone(value)
    case "adb":         t.adb = strings.clone(value)
    case:
        return fmt.tprintf("unknown key: %s (use sdk|ndk|build_tools|platform|java_home|odin|adb)", key)
    }
    return save_config(t)
}