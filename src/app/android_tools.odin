package main

import "../core"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

AndroidToolsOptions :: struct {
    adb:      string,
    serial:   string,
    application_id: string,
    apk_path: string,
    activity: string,
    component: string,
    filters:  [dynamic]string,
    clear:    bool,
    follow:   bool,
    lines:    int,
    args:     [dynamic]string,
}

install_apk :: proc(project_dir: string, options: AndroidToolsOptions) -> string {
    if options.apk_path == "" do return "install requires --apk <path> or a valid project config"
    apk := options.apk_path
    if !filepath.is_abs(apk) do apk = path_join(project_dir, apk)
    if !os.exists(apk) do return fmt.tprintf("APK does not exist: %s", apk)
    adb, tools_err := resolve_adb(options.adb)
    if tools_err != "" do return tools_err

    command: [dynamic]string
    defer delete(command)
    append(&command, adb)
    append_device(&command, options.serial)
    for argument in options.args do append(&command, argument)
    append(&command, "install")
    append(&command, "-r")
    append(&command, apk)
    fmt.println("\n[adb] installing APK")
    if run_external(command[:], "") != 0 do return "adb install failed; check `adb devices`, device authorization, and package-manager output"
    return ""
}

launch_app :: proc(options: AndroidToolsOptions) -> string {
    if options.application_id == "" do return "run requires --package or a project directory containing model.json"
    adb, tools_err := resolve_adb(options.adb)
    if tools_err != "" do return tools_err

    command: [dynamic]string
    defer delete(command)
    append(&command, adb)
    append_device(&command, options.serial)
    for argument in options.args do append(&command, argument)
    if options.component != "" || options.activity != "" {
        component := options.component
        if component == "" {
            activity := options.activity
            if strings.has_prefix(activity, ".") {
                component = fmt.tprintf("%s/%s", options.application_id, activity)
            } else if strings.contains(activity, "/") {
                component = activity
            } else {
                component = fmt.tprintf("%s/%s", options.application_id, activity)
            }
        }
        append(&command, "shell")
        append(&command, "am")
        append(&command, "start")
        append(&command, "-n")
        append(&command, component)
    } else {
        append(&command, "shell")
        append(&command, "monkey")
        append(&command, "-p")
        append(&command, options.application_id)
        append(&command, "-c")
        append(&command, "android.intent.category.LAUNCHER")
        append(&command, "1")
    }

    fmt.printf("\n[adb] launching %s\n", options.application_id)
    if run_external(command[:], "") != 0 do return "could not launch the app; verify that it is installed and has a launcher Activity"
    return ""
}

logcat_app :: proc(options: AndroidToolsOptions) -> string {
    adb, tools_err := resolve_adb(options.adb)
    if tools_err != "" do return tools_err
    if options.clear {
        clear_command: [dynamic]string
        append(&clear_command, adb)
        append_device(&clear_command, options.serial)
        for argument in options.args do append(&clear_command, argument)
        append(&clear_command, "logcat")
        append(&clear_command, "-c")
        fmt.println("[adb] clearing logcat buffer")
        status := run_external(clear_command[:], "")
        delete(clear_command)
        if status != 0 do return "adb logcat -c failed"
    }

    command: [dynamic]string
    defer delete(command)
    append(&command, adb)
    append_device(&command, options.serial)
    for argument in options.args do append(&command, argument)
    append(&command, "logcat")
    append(&command, "-v")
    append(&command, "time")
    if options.follow {
        tail_lines := options.lines
        if tail_lines < 1 do tail_lines = 1
        append(&command, "-T")
        append(&command, fmt.tprintf("%d", tail_lines))
    } else if options.lines > 0 {
        append(&command, "-t")
        append(&command, fmt.tprintf("%d", options.lines))
    } else {
        append(&command, "-d")
    }

    if len(options.filters) > 0 {
        append(&command, "-s")
        for filter in options.filters do append(&command, filter)
    } else if options.application_id != "" {
        append(&command, "-s")
        append(&command, fmt.tprintf("%s:V", options.application_id))
        append(&command, "ASStudio:V")
        append(&command, "AndroidRuntime:E")
    }

    if options.follow {
        fmt.println("\n[adb] streaming filtered logcat; press Ctrl+C to stop")
    } else {
        fmt.println("\n[adb] dumping logcat")
    }
    if run_external(command[:], "") != 0 do return "adb logcat failed"
    return ""
}

@(private)
append_device :: proc(command: ^[dynamic]string, serial: string) {
    if serial != "" {
        append(command, "-s")
        append(command, serial)
    }
}

@(private)
resolve_adb :: proc(explicit: string) -> (string, string) {
    if explicit != "" do return explicit, ""
    tools, config_err := core.resolve_tools()
    if config_err != "" do return "", config_err
    return tools.adb, ""
}

@(private)
path_join :: proc(parts: ..string) -> string {
    joined, err := filepath.join(parts, context.temp_allocator)
    if err != nil do return ""
    return joined
}
