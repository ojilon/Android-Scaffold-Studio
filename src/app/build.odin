package main

import "../core"
import "../parser"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

BuildOptions :: struct {
    templates_dir: string,
    builder:       string,
    variant:       string,
    apk_output:    string,
    gradle_task:   string,
    offline:       bool,
    stacktrace:    bool,
    refresh:       bool,
    gradle_args:   [dynamic]string,
}

BuildResult :: struct {
    apk_path:       string,
    application_id: string,
}

build_project :: proc(project_dir: string, options: BuildOptions) -> (BuildResult, string, bool) {
    project_abs, abs_err := filepath.abs(project_dir, context.temp_allocator)
    if abs_err != nil do return {}, fmt.tprintf("invalid project directory %s: %v", project_dir, abs_err), false
    if !os.is_dir(project_abs) do return {}, fmt.tprintf("project directory does not exist: %s", project_abs), false

    model_path := join_project_path({project_abs, "model.json"})
    model, load_err, loaded := parser.load_from_file(model_path)
    if !loaded do return {}, fmt.tprintf("model parse error at %s: %s", load_err.path, load_err.message), false
    defer parser.destroy_model(&model)
    if err := validate_model_or_error(model); err != "" do return {}, err, false

    project_config, config_err, config_ok := load_project_config(project_abs, model)
    if !config_ok do return {}, config_err, false
    defer destroy_project_config(&project_config)
    if options.builder != "" do replace_owned(&project_config.builder, options.builder)
    if options.variant != "" do set_project_variant(&project_config, model, options.variant)
    if options.gradle_task != "" do replace_owned(&project_config.gradle_task, options.gradle_task)
    if err := validate_project_config(model, project_config); err != "" do return {}, err, false

    tools, tool_err := core.resolve_tools()
    if tool_err != "" do return {}, tool_err, false
    if err := apply_tool_environment(tools); err != "" do return {}, err, false

    templates_dir := options.templates_dir
    if templates_dir == "" do templates_dir = tools.templates
    templates_dir = resolve_templates_directory(templates_dir, tools.templates)
    if templates_dir == "" || !os.is_dir(templates_dir) {
        return {}, "templates not found; use --templates <dir>, ASSTUDIO_TEMPLATES, or run from a checkout containing templates/", false
    }

    if err := refresh_generated_project(model, project_abs, project_abs, project_config, templates_dir); err != "" {
        return {}, err, false
    }

    uses_odin := model.app.runtime_mode == parser.RUNTIME_JAVA_XML_ODIN_JNI || model.app.runtime_mode == parser.RUNTIME_ODIN_NATIVE
    if uses_odin {
        if tools.ndk == "" {
            return {}, "Odin native code needs the Android NDK; set ODIN_ANDROID_NDK or run `asstudio config set ndk <path>`", false
        }
        if err := build_odin_libraries(project_abs, model, project_config, tools); err != "" do return {}, err, false
    }

    output_path := options.apk_output
    if output_path == "" {
        output_path = join_project_path({project_abs, "dist", project_config.apk_name})
    } else if !filepath.is_abs(output_path) {
        output_path = join_project_path({project_abs, output_path})
    }
    output_directory := filepath.dir(output_path)
    if output_directory != "" {
        if err := os.make_directory_all(output_directory); err != nil {
            return {}, fmt.tprintf("could not create APK output directory %s: %v", output_directory, err), false
        }
    }

    if project_config.builder == "gradle" {
        if tools.sdk == "" {
            return {}, "Gradle builds need the Android SDK; set ANDROID_HOME / ANDROID_SDK_ROOT or run `asstudio config set sdk <path>`", false
        }
        if err := write_local_properties(project_abs, tools.sdk); err != "" do return {}, err, false
        source_apk, command_err := run_gradle_build(project_abs, project_config, tools, options)
        if command_err != "" do return {}, command_err, false
        if !os.exists(source_apk) {
            return {}, fmt.tprintf("Gradle completed but the expected APK was not found: %s", source_apk), false
        }
        if err := copy_apk(source_apk, output_path); err != "" do return {}, err, false
    } else {
        if tools.sdk == "" {
            return {}, "odin_bundle needs the Android SDK; set ODIN_ANDROID_SDK or run `asstudio config set sdk <path>`", false
        }
        if project_config.variant != "debug" {
            return {}, "odin_bundle currently creates a debug-signed APK only; use the Gradle builder for release variants", false
        }
        if err := ensure_debug_keystore(tools); err != "" do return {}, err, false
        if err := run_odin_bundle(project_abs, model, project_config, tools, output_path); err != "" do return {}, err, false
    }

    fmt.printf("APK ready: %s\n", output_path)
    return BuildResult{
        apk_path = strings.clone(output_path),
        application_id = strings.clone(model.app.pckg),
    }, "", true
}

@(private)
run_gradle_build :: proc(project_dir: string, config: ProjectConfig, tools: core.ToolPaths, options: BuildOptions) -> (string, string) {
    if tools.gradle == "" do return "", "Gradle executable not configured"

    task := options.gradle_task
    if task == "" do task = config.gradle_task
    if task == "" do task = fmt.tprintf(":app:assemble%s", capitalize(config.variant))

    command: [dynamic]string
    defer delete(command)
    when ODIN_OS == .Windows {
        wrapper := join_project_path({project_dir, "gradlew.bat"})
        if os.exists(wrapper) {
            append(&command, "cmd.exe")
            append(&command, "/c")
            append(&command, wrapper)
        } else if strings.has_suffix(strings.to_lower(tools.gradle), ".bat") {
            append(&command, "cmd.exe")
            append(&command, "/c")
            append(&command, tools.gradle)
        } else {
            append(&command, tools.gradle)
        }
    } else {
        wrapper := join_project_path({project_dir, "gradlew"})
        if os.exists(wrapper) {
            append(&command, wrapper)
        } else {
            append(&command, tools.gradle)
        }
    }
    append(&command, task)
    if options.offline do append(&command, "--offline")
    if options.stacktrace do append(&command, "--stacktrace")
    if options.refresh do append(&command, "--refresh-dependencies")
    for argument in config.gradle_args do append(&command, argument)
    for argument in options.gradle_args do append(&command, argument)

    fmt.printf("\n[Gradle] %s\n", task)
    if run_external(command[:], project_dir) != 0 do return "", fmt.tprintf("Gradle task failed: %s", task)

    source := join_project_path({project_dir, "app", "build", "outputs", "apk", config.variant, fmt.tprintf("app-%s.apk", config.variant)})
    return source, ""
}

@(private)
run_odin_bundle :: proc(project_dir: string, model: parser.AppModel, config: ProjectConfig, tools: core.ToolPaths, output_path: string) -> string {
    android_app_dir := join_project_path({project_dir, "app", "src", "main"})
    minimum_os := config.odin_minimum_os_version
    if model.app.min_sdk > minimum_os do minimum_os = model.app.min_sdk
    native_dir := join_project_path({android_app_dir, "lib"})
    if !os.is_dir(native_dir) do return fmt.tprintf("native libraries were not generated under %s", native_dir)

    command: [dynamic]string
    defer delete(command)
    append(&command, tools.odin)
    append(&command, "bundle")
    append(&command, "android")
    append(&command, android_app_dir)
    append(&command, fmt.tprintf("-minimum-os-version:%d", minimum_os))
    append(&command, fmt.tprintf("-out:%s", output_path))

    fmt.println("\n[Odin bundler] packaging NativeActivity APK")
    if run_external(command[:], project_dir) != 0 {
        return "odin bundle android failed; inspect the SDK, JDK, build-tools, compiler, and signing-key logs above"
    }
    return ""
}

@(private)
build_odin_libraries :: proc(project_dir: string, model: parser.AppModel, config: ProjectConfig, tools: core.ToolPaths) -> string {
    native_dir := join_project_path({project_dir, "native"})
    if !os.is_dir(native_dir) do return fmt.tprintf("native source directory is missing: %s", native_dir)

    minimum_os := config.odin_minimum_os_version
    if model.app.min_sdk > minimum_os do minimum_os = model.app.min_sdk
    for abi in config.native_abis {
        target := abi_target(abi)
        if target == "" do return fmt.tprintf("unsupported Odin Android ABI: %s", abi)
        output_dir := join_project_path({project_dir, "app", "src", "main", "lib", abi})
        if err := os.make_directory_all(output_dir); err != nil {
            return fmt.tprintf("could not create native library directory %s: %v", output_dir, err)
        }
        output := join_project_path({output_dir, "libasstudio.so"})

        command: [dynamic]string
        append(&command, tools.odin)
        append(&command, "build")
        append(&command, native_dir)
        append(&command, fmt.tprintf("-target:%s", target))
        append(&command, "-subtarget:android")
        append(&command, fmt.tprintf("-minimum-os-version:%d", minimum_os))
        append(&command, "-build-mode:shared")
        append(&command, fmt.tprintf("-out:%s", output))
        fmt.printf("\n[Odin] building %s (%s)\n", abi, target)
        status := run_external(command[:], project_dir)
        delete(command)
        if status != 0 do return fmt.tprintf("Odin shared-library build failed for ABI %s", abi)
    }
    return ""
}

@(private)
abi_target :: proc(abi: string) -> string {
    switch abi {
    case "arm64-v8a":   return "linux_arm64"
    case "armeabi-v7a": return "linux_arm32"
    case "x86":         return "linux_i386"
    case "x86_64":      return "linux_amd64"
    }
    return ""
}

@(private)
write_local_properties :: proc(project_dir, sdk: string) -> string {
    escaped, _ := strings.replace_all(sdk, "\\", "/")
    path := join_project_path({project_dir, "local.properties"})
    content := fmt.tprintf("sdk.dir=%s\n", escaped)
    if err := os.write_entire_file(path, content); err != nil {
        return fmt.tprintf("could not write %s: %v", path, err)
    }
    return ""
}

@(private)
ensure_debug_keystore :: proc(tools: core.ToolPaths) -> string {
    home := get_env("HOME")
    if home == "" do home = get_env("USERPROFILE")
    if home == "" do return "cannot locate the home directory to create the Android debug keystore"
    keystore := join_project_path({home, ".android", "debug.keystore"})
    if os.exists(keystore) do return ""

    directory := filepath.dir(keystore)
    if err := os.make_directory_all(directory); err != nil {
        return fmt.tprintf("could not create %s: %v", directory, err)
    }
    keytool := "keytool"
    when ODIN_OS == .Windows {
        if tools.java_home != "" do keytool = join_project_path({tools.java_home, "bin", "keytool.exe"})
    } else {
        if tools.java_home != "" do keytool = join_project_path({tools.java_home, "bin", "keytool"})
    }

    command := [?]string{
        keytool,
        "-genkeypair",
        "-keystore", keystore,
        "-alias", "androiddebugkey",
        "-storepass", "android",
        "-keypass", "android",
        "-keyalg", "RSA",
        "-validity", "10000",
        "-dname", "CN=Android Debug,O=Android,C=US",
    }
    fmt.println("[Android] creating a local debug keystore")
    if run_external(command[:], "") != 0 do return "keytool failed to create the Android debug keystore"
    return ""
}

@(private)
copy_apk :: proc(source, destination: string) -> string {
    if same_path(source, destination) do return ""
    directory := filepath.dir(destination)
    if directory != "" {
        if err := os.make_directory_all(directory); err != nil {
            return fmt.tprintf("could not create %s: %v", directory, err)
        }
    }
    if err := os.copy_file(destination, source); err != nil {
        return fmt.tprintf("could not copy APK %s to %s: %v", source, destination, err)
    }
    return ""
}

run_external :: proc(command: []string, working_dir: string) -> int {
    if len(command) == 0 do return 2
    fmt.print("$ ")
    for argument, index in command {
        if index > 0 do fmt.print(" ")
        fmt.print(argument)
    }
    fmt.println()

    description := os.Process_Desc{
        working_dir = working_dir,
        command = command,
        stdin = os.stdin,
        stdout = os.stdout,
        stderr = os.stderr,
    }
    process, start_err := os.process_start(description)
    if start_err != nil {
        fmt.eprintf("could not start %s: %v\n", command[0], start_err)
        return 127
    }
    state, wait_err := os.process_wait(process)
    if wait_err != nil {
        fmt.eprintf("failed while waiting for %s: %v\n", command[0], wait_err)
        return 1
    }
    return state.exit_code
}

@(private)
apply_tool_environment :: proc(tools: core.ToolPaths) -> string {
    if tools.sdk != "" {
        if err := os.set_env("ODIN_ANDROID_SDK", tools.sdk); err != nil do return fmt.tprintf("could not set ODIN_ANDROID_SDK: %v", err)
        if err := os.set_env("ANDROID_HOME", tools.sdk); err != nil do return fmt.tprintf("could not set ANDROID_HOME: %v", err)
        if err := os.set_env("ANDROID_SDK_ROOT", tools.sdk); err != nil do return fmt.tprintf("could not set ANDROID_SDK_ROOT: %v", err)
    }
    if tools.ndk != "" {
        if err := os.set_env("ODIN_ANDROID_NDK", tools.ndk); err != nil do return fmt.tprintf("could not set ODIN_ANDROID_NDK: %v", err)
    }
    if tools.java_home != "" {
        if err := os.set_env("JAVA_HOME", tools.java_home); err != nil do return fmt.tprintf("could not set JAVA_HOME: %v", err)
    }
    return ""
}

@(private)
get_env :: proc(key: string) -> string {
    return os.get_env(key, context.temp_allocator)
}

@(private)
capitalize :: proc(value: string) -> string {
    if len(value) == 0 do return ""
    first := value[0]
    if first >= 'a' && first <= 'z' {
        b: strings.Builder
        strings.builder_init(&b)
        defer strings.builder_destroy(&b)
        strings.write_byte(&b, first - 'a' + 'A')
        strings.write_string(&b, value[1:])
        return strings.clone(strings.to_string(b))
    }
    return value
}
