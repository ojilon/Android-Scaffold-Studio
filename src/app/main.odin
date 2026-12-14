package main

import "../core"
import "../parser"
import "../validator"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:strings"


/*
The project entry or starting point
*/
main :: proc() {
    /*
    Using "<asstudio> <generate> samples/hello.json -o generated/hello2" as the 
    example
    */

    {
        if len(os.args) < 2 {
            print_help()
            os.exit(2)
        }
        fmt.printf("main: %s \n", os.args)

        exit_code := run_cli(os.args[1:])
        os.exit(exit_code)
    }
}

run_cli :: proc(args: []string) -> int {
    /*
    "<generate> samples/hello.json -o generated/hello2" expected as the input 
    */
    if len(args) == 0 {
        return 2
    }

    command := args[0] // <generate> picked up 
    rest := args[1:] // "amples/hello.json -o generated/hello2" is expected
    fmt.printf("run_cli: %s \n", rest)

    //given the example command used it <generate> 
    switch command {
    case "validate": return do_validate(rest)

    //this is the active case
    case "generate": 
        // "samples/hello.json -o generated/hello2" is the expected input to the function
        return do_generate(rest)
        
    case "build": return do_build(rest)
    case "install": return do_install(rest)
    case "run": return do_run(rest)
    case "logcat": return do_logcat(rest)
    case "test": return do_test(rest)
    case "config": return do_config(rest)
    case "--help", "-h", "help":
        print_help()
        return 0
    case "--version", "version":
        fmt.printf("Android Scaffold Studio %s (experimental)\n", core.ASSTUDIO_VERSION)
        return 0
    case:
        fmt.eprintf("unknown command: %s\n", command)
        print_help()
        return 2
    }
}

print_help :: proc() {
    fmt.println("Android Scaffold Studio — Odin / Android scaffolding CLI")
    fmt.println()
    fmt.println("Usage:")
    fmt.println("  asstudio validate <model.json|project-dir>")
    fmt.println("  asstudio generate <model.json> -o <project-dir> [--templates <dir>] [--builder gradle|odin_bundle]")
    fmt.println("  asstudio build <project-dir> [--builder ...] [--variant debug|release] [--apk <path>] [Gradle options]")
    fmt.println("  asstudio install <project-dir> [--apk <path>] [--device <serial>]")
    fmt.println("  asstudio run <project-dir> [--activity <class>|--component <pkg/class>] [--device <serial>]")
    fmt.println("  asstudio logcat [project-dir] [--package <id>] [--filter <tag:level>] [--dump|--lines <n>]")
    fmt.println("  asstudio test <project-dir> [--no-build] [--no-install] [--no-launch] [--no-logcat]")
    fmt.println("  asstudio config show | set <key> <path>")
    fmt.println("  asstudio --help | --version")
    fmt.println()
    fmt.println("Build options: --gradle-task <task> --gradle-arg <arg> [--offline|--online] --stacktrace --refresh-dependencies (offline by default)")
    fmt.println("ADB options:   --adb <path> --adb-arg <arg> --device <serial> --filter <tag:priority>")
    fmt.println("Config keys: sdk | ndk | build_tools | platform | java_home | odin | gradle | adb | templates")
    fmt.printf("Config file: %s\n", core.config_path())
}

do_validate :: proc(args: []string) -> int {
    if len(args) != 1 {
        fmt.eprintln("usage: asstudio validate <model.json|project-dir>")
        return 2
    }
    model_path := args[0]
    if os.is_dir(model_path) do model_path = join_project_path({model_path, "model.json"})
    model, load_err, loaded := parser.load_from_file(model_path)
    if !loaded {
        fmt.eprintf("parse error at %s: %s\n", load_err.path, load_err.message)
        return 1
    }
    defer parser.destroy_model(&model)

    violations := validator.validate(model)
    if len(violations) == 0 {
        fmt.printf("valid (%d screen(s), %d asset(s))\n", len(model.screens), len(model.app.assets))
        destroy_rule_violations(violations)
        return 0
    }
    report_violations(violations[:])
    destroy_rule_violations(violations)
    return 1
}

GenerateCommandArguments :: struct {
    model_path: string,
    output_dir: string,
    options:    GenerateOptions,
}

parse_generate_args :: proc(args: []string) -> (parsed: GenerateCommandArguments, error: string) {
    i := 0
    for i < len(args) {
        argument := args[i]
        if argument == "-o" || argument == "-out" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return {}, err
            if parsed.output_dir != "" do return {}, "output directory was specified more than once"
            parsed.output_dir = value
        } else if argument == "--templates" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return {}, err
            parsed.options.templates_dir = value
        } else if argument == "--builder" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return {}, err
            parsed.options.builder = value
        } else if argument == "--variant" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return {}, err
            parsed.options.variant = value
        } else if argument == "--gradle-plugin-version" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return {}, err
            parsed.options.gradle_plugin_version = value
        } else if strings.has_prefix(argument, "-") {
            return {}, fmt.tprintf("unknown generate option %s", argument)
        } else if parsed.model_path == "" {
            parsed.model_path = argument
        } else {
            return {}, fmt.tprintf("unexpected argument %s", argument)
        }
        i += 1
    }
    return parsed, ""
}

do_generate :: proc(args: []string) -> int {
    parsed, parse_err := parse_generate_args(args)
    if parse_err != "" do return cli_error(parse_err)
    if parsed.model_path == "" || parsed.output_dir == "" {
        fmt.eprintln("usage: asstudio generate <model.json> -o <project-dir> [--templates <dir>] [--builder gradle|odin_bundle]")
        return 2
    }
    if err, ok := generate_project(parsed.model_path, parsed.output_dir, parsed.options); !ok {
        fmt.eprintf("%s\n", err)
        return 1
    }
    return 0
}

do_build :: proc(args: []string) -> int {
    project_dir := ""
    build_options: BuildOptions
    build_options.offline = true
    android_options: AndroidToolsOptions
    install_after := false
    launch_after := false
    defer destroy_build_options(&build_options)
    defer destroy_android_options(&android_options)

    i := 0
    for i < len(args) {
        argument := args[i]
        if argument == "--templates" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            build_options.templates_dir = value
        } else if argument == "--builder" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            build_options.builder = value
        } else if argument == "--variant" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            build_options.variant = value
        } else if argument == "--apk" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            build_options.apk_output = value
            android_options.apk_path = value
        } else if argument == "--gradle-task" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            build_options.gradle_task = value
        } else if argument == "--gradle-arg" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            append(&build_options.gradle_args, value)
        } else if argument == "--adb" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            android_options.adb = value
        } else if argument == "--device" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            android_options.serial = value
        } else if argument == "--adb-arg" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            append(&android_options.args, value)
        } else if argument == "--offline" {
            build_options.offline = true
        } else if argument == "--online" {
            build_options.offline = false
        } else if argument == "--stacktrace" {
            build_options.stacktrace = true
        } else if argument == "--refresh-dependencies" {
            build_options.refresh = true
            build_options.offline = false
        } else if argument == "--install" {
            install_after = true
        } else if argument == "--launch" {
            install_after = true
            launch_after = true
        } else if strings.has_prefix(argument, "-") {
            return cli_error(fmt.tprintf("unknown build option %s", argument))
        } else if project_dir == "" {
            project_dir = argument
        } else {
            return cli_error(fmt.tprintf("unexpected argument %s", argument))
        }
        i += 1
    }
    if build_options.refresh && build_options.offline {
        return cli_error("--refresh-dependencies conflicts with --offline; use --online to refresh cached dependencies")
    }
    if project_dir == "" {
        fmt.eprintln("usage: asstudio build <project-dir> [--builder ...] [--variant ...] [--apk <path>]")
        return 2
    }

    result, err, ok := build_project(project_dir, build_options)
    if !ok {
        fmt.eprintf("%s\n", err)
        return 1
    }
    defer delete(result.apk_path)
    defer delete(result.application_id)

    if install_after {
        android_options.application_id = result.application_id
        android_options.apk_path = result.apk_path
        if error := install_apk(project_dir, android_options); error != "" {
            fmt.eprintf("%s\n", error)
            return 1
        }
    }
    if launch_after {
        android_options.application_id = result.application_id
        if error := launch_app(android_options); error != "" {
            fmt.eprintf("%s\n", error)
            return 1
        }
    }
    return 0
}

do_install :: proc(args: []string) -> int {
    project_dir := ""
    options: AndroidToolsOptions
    resolved_package_id := ""
    resolved_apk_path := ""
    defer destroy_android_options(&options)
    defer delete(resolved_package_id)
    defer delete(resolved_apk_path)
    i := 0
    for i < len(args) {
        argument := args[i]
        if argument == "--apk" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            options.apk_path = value
        } else if argument == "--device" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            options.serial = value
        } else if argument == "--adb" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            options.adb = value
        } else if argument == "--adb-arg" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            append(&options.args, value)
        } else if strings.has_prefix(argument, "-") {
            return cli_error(fmt.tprintf("unknown install option %s", argument))
        } else if project_dir == "" {
            project_dir = argument
        } else {
            return cli_error(fmt.tprintf("unexpected argument %s", argument))
        }
        i += 1
    }
    if project_dir == "" {
        fmt.eprintln("usage: asstudio install <project-dir> [--apk <path>] [--device <serial>]")
        return 2
    }
    if options.apk_path == "" {
        defaults_err: string
        defaults_ok: bool
        resolved_package_id, resolved_apk_path, defaults_err, defaults_ok = project_defaults(project_dir)
        if !defaults_ok {
            fmt.eprintf("%s\n", defaults_err)
            return 1
        }
        options.application_id = resolved_package_id
        options.apk_path = resolved_apk_path
    }
    if err := install_apk(project_dir, options); err != "" {
        fmt.eprintf("%s\n", err)
        return 1
    }
    return 0
}

do_run :: proc(args: []string) -> int {
    project_dir := ""
    options: AndroidToolsOptions
    resolved_package_id := ""
    resolved_apk_path := ""
    defer destroy_android_options(&options)
    defer delete(resolved_package_id)
    defer delete(resolved_apk_path)
    i := 0
    for i < len(args) {
        argument := args[i]
        if argument == "--package" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            options.application_id = value
        } else if argument == "--activity" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            options.activity = value
        } else if argument == "--component" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            options.component = value
        } else if argument == "--device" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            options.serial = value
        } else if argument == "--adb" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            options.adb = value
        } else if argument == "--adb-arg" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            append(&options.args, value)
        } else if strings.has_prefix(argument, "-") {
            return cli_error(fmt.tprintf("unknown run option %s", argument))
        } else if project_dir == "" {
            project_dir = argument
        } else {
            return cli_error(fmt.tprintf("unexpected argument %s", argument))
        }
        i += 1
    }
    if options.application_id == "" {
        if project_dir == "" {
            fmt.eprintln("usage: asstudio run <project-dir> [--package <id>]")
            return 2
        }
        defaults_err: string
        defaults_ok: bool
        resolved_package_id, resolved_apk_path, defaults_err, defaults_ok = project_defaults(project_dir)
        if !defaults_ok {
            fmt.eprintf("%s\n", defaults_err)
            return 1
        }
        options.application_id = resolved_package_id
    }
    if err := launch_app(options); err != "" {
        fmt.eprintf("%s\n", err)
        return 1
    }
    return 0
}

do_logcat :: proc(args: []string) -> int {
    project_dir := ""
    options: AndroidToolsOptions
    resolved_package_id := ""
    resolved_apk_path := ""
    options.follow = true
    defer destroy_android_options(&options)
    defer delete(resolved_package_id)
    defer delete(resolved_apk_path)
    i := 0
    for i < len(args) {
        argument := args[i]
        if argument == "--package" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            options.application_id = value
        } else if argument == "--filter" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            append(&options.filters, value)
        } else if argument == "--device" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            options.serial = value
        } else if argument == "--adb" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            options.adb = value
        } else if argument == "--adb-arg" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            append(&options.args, value)
        } else if argument == "--lines" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            number, ok := strconv.parse_int(value)
            if !ok || number < 1 do return cli_error("--lines must be a positive integer")
            options.lines = number
        } else if argument == "--clear" {
            options.clear = true
        } else if argument == "--dump" {
            options.follow = false
        } else if argument == "--follow" {
            options.follow = true
        } else if strings.has_prefix(argument, "-") {
            return cli_error(fmt.tprintf("unknown logcat option %s", argument))
        } else if project_dir == "" {
            project_dir = argument
        } else {
            return cli_error(fmt.tprintf("unexpected argument %s", argument))
        }
        i += 1
    }
    if options.application_id == "" && project_dir != "" {
        defaults_err: string
        defaults_ok: bool
        resolved_package_id, resolved_apk_path, defaults_err, defaults_ok = project_defaults(project_dir)
        if !defaults_ok {
            fmt.eprintf("%s\n", defaults_err)
            return 1
        }
        options.application_id = resolved_package_id
    }
    if options.application_id == "" && len(options.filters) == 0 {
        fmt.eprintln("logcat needs a project directory, --package, or at least one --filter")
        return 2
    }
    if err := logcat_app(options); err != "" {
        fmt.eprintf("%s\n", err)
        return 1
    }
    return 0
}

do_test :: proc(args: []string) -> int {
    project_dir := ""
    build_options: BuildOptions
    build_options.offline = true
    android_options: AndroidToolsOptions
    android_options.follow = true
    build_first := true
    install_first := true
    launch_after := true
    log_after := true
    clear_logs := false
    defer destroy_build_options(&build_options)
    defer destroy_android_options(&android_options)

    i := 0
    for i < len(args) {
        argument := args[i]
        if argument == "--no-build" {
            build_first = false
        } else if argument == "--no-install" {
            install_first = false
        } else if argument == "--no-launch" {
            launch_after = false
        } else if argument == "--no-logcat" {
            log_after = false
        } else if argument == "--clear-logcat" {
            clear_logs = true
        } else if argument == "--templates" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            build_options.templates_dir = value
        } else if argument == "--builder" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            build_options.builder = value
        } else if argument == "--variant" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            build_options.variant = value
        } else if argument == "--apk" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            build_options.apk_output = value
            android_options.apk_path = value
        } else if argument == "--gradle-task" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            build_options.gradle_task = value
        } else if argument == "--gradle-arg" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            append(&build_options.gradle_args, value)
        } else if argument == "--device" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            android_options.serial = value
        } else if argument == "--adb" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            android_options.adb = value
        } else if argument == "--adb-arg" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            append(&android_options.args, value)
        } else if argument == "--filter" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            append(&android_options.filters, value)
        } else if argument == "--lines" {
            value, err := next_option_value(args, &i, argument)
            if err != "" do return cli_error(err)
            number, ok := strconv.parse_int(value)
            if !ok || number < 1 do return cli_error("--lines must be a positive integer")
            android_options.lines = number
        } else if argument == "--offline" {
            build_options.offline = true
        } else if argument == "--online" {
            build_options.offline = false
        } else if argument == "--stacktrace" {
            build_options.stacktrace = true
        } else if argument == "--refresh-dependencies" {
            build_options.refresh = true
            build_options.offline = false
        } else if strings.has_prefix(argument, "-") {
            return cli_error(fmt.tprintf("unknown test option %s", argument))
        } else if project_dir == "" {
            project_dir = argument
        } else {
            return cli_error(fmt.tprintf("unexpected argument %s", argument))
        }
        i += 1
    }
    if build_options.refresh && build_options.offline {
        return cli_error("--refresh-dependencies conflicts with --offline; use --online to refresh cached dependencies")
    }
    if project_dir == "" {
        fmt.eprintln("usage: asstudio test <project-dir> [--no-build] [--no-install] [--no-launch] [--no-logcat]")
        return 2
    }

    if build_first {
        result, err, ok := build_project(project_dir, build_options)
        if !ok {
            fmt.eprintf("%s\n", err)
            return 1
        }
        android_options.application_id = strings.clone(result.application_id)
        android_options.apk_path = result.apk_path
        if clear_logs {
            if err := clear_logcat_buffer(android_options); err != "" {
                delete(result.apk_path)
                delete(result.application_id)
                fmt.eprintf("%s\n", err)
                return 1
            }
        }
        if install_first {
            if err := install_apk(project_dir, android_options); err != "" {
                delete(result.apk_path)
                delete(result.application_id)
                fmt.eprintf("%s\n", err)
                return 1
            }
        }
        if launch_after {
            if err := launch_app(android_options); err != "" {
                delete(result.apk_path)
                delete(result.application_id)
                fmt.eprintf("%s\n", err)
                return 1
            }
        }
        delete(result.apk_path)
        delete(result.application_id)
    } else {
        package_id, apk_path, err, ok := project_defaults(project_dir)
        if !ok {
            fmt.eprintf("%s\n", err)
            return 1
        }
        if android_options.application_id == "" {
            android_options.application_id = strings.clone(package_id)
        }
        if android_options.apk_path == "" {
            android_options.apk_path = strings.clone(apk_path)
        }
        delete(package_id)
        delete(apk_path)
        if clear_logs {
            if err := clear_logcat_buffer(android_options); err != "" {
                fmt.eprintf("%s\n", err)
                return 1
            }
        }
        if install_first {
            if err := install_apk(project_dir, android_options); err != "" {
                fmt.eprintf("%s\n", err)
                return 1
            }
        }
        if launch_after {
            if err := launch_app(android_options); err != "" {
                fmt.eprintf("%s\n", err)
                return 1
            }
        }
    }

    if log_after {
        android_options.clear = false
        if err := logcat_app(android_options); err != "" {
            fmt.eprintf("%s\n", err)
            return 1
        }
    }
    return 0
}

clear_logcat_buffer :: proc(options: AndroidToolsOptions) -> string {
    adb, err := resolve_adb(options.adb)
    if err != "" do return err
    command: [dynamic]string
    defer delete(command)
    append(&command, adb)
    if options.serial != "" do append(&command, "-s", options.serial)
    for argument in options.args do append(&command, argument)
    append(&command, "logcat", "-c")
    fmt.println("[adb] clearing logcat buffer before launch")
    if run_external(command[:], "") != 0 do return "adb logcat -c failed"
    return ""
}

do_config :: proc(args: []string) -> int {
    if len(args) == 0 {
        fmt.eprintln("usage: asstudio config show | set <key> <path>")
        return 2
    }
    switch args[0] {
    case "show":
        if len(args) != 1 do return cli_error("config show takes no arguments")
        tools, config_err := core.resolve_tools()
        if config_err != "" {
            fmt.eprintf("%s\n", config_err)
            return 1
        }
        core.print_tools(tools, core.config_path())
        return 0
    case "set":
        if len(args) != 3 {
            fmt.eprintln("usage: asstudio config set <key> <path>")
            return 2
        }
        if err := core.config_set(args[1], args[2]); err != "" {
            fmt.eprintf("%s\n", err)
            return 1
        }
        fmt.printf("set %s = %s\n", args[1], args[2])
        return 0
    case:
        fmt.eprintf("unknown config subcommand: %s\n", args[0])
        fmt.eprintln("usage: asstudio config show | set <key> <path>")
        return 2
    }
}

project_defaults :: proc(project_dir: string) -> (string, string, string, bool) {
    project_abs, abs_err := filepath.abs(project_dir, context.temp_allocator)
    if abs_err != nil do return "", "", fmt.tprintf("invalid project directory %s: %v", project_dir, abs_err), false
    model_path := join_project_path({project_abs, "model.json"})
    model, load_err, loaded := parser.load_from_file(model_path)
    if !loaded do return "", "", fmt.tprintf("model parse error at %s: %s", load_err.path, load_err.message), false
    defer parser.destroy_model(&model)
    config, config_err, config_ok := load_project_config(project_abs, model)
    if !config_ok do return "", "", config_err, false
    defer destroy_project_config(&config)
    if err := validate_project_config(model, config); err != "" do return "", "", err, false
    apk := join_project_path({project_abs, "dist", config.apk_name})
    return strings.clone(model.app.pckg), strings.clone(apk), "", true
}

next_option_value :: proc(args: []string, index: ^int, option: string) -> (string, string) {
    if index^ + 1 >= len(args) do return "", fmt.tprintf("%s requires a value", option)
    index^ += 1
    return args[index^], ""
}

cli_error :: proc(message: string) -> int {
    fmt.eprintf("%s\n", message)
    return 2
}

destroy_rule_violations :: proc(violations: [dynamic]validator.RuleViolation) {
    // Rule IDs and diagnostic text are static or temporary-allocator strings.
    // Only the dynamic violation slice is owned by this result.
    delete(violations)
}

destroy_build_options :: proc(options: ^BuildOptions) {
    // Option values borrow from os.args; only the dynamic array backing store is owned here.
    delete(options.gradle_args)
}

destroy_android_options :: proc(options: ^AndroidToolsOptions) {
    // Filters and passthrough flags also borrow from os.args.
    delete(options.filters)
    delete(options.args)
}
