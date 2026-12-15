package main

import "../core"
import "../parser"
import "../term"
import "../validator"
import "core:fmt"
import "core:io"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:strings"
import "core:time"

/*
The project entry or starting point
*/
main :: proc() {
    parsed, parse_err := term.parse_global_args(os.args[1:])
    console: term.Console
    if !term.console_from_studio(&console, parsed.options.console) {
        fmt.eprintln("could not initialize terminal output")
        os.exit(1)
    }

    code := 0
    if parse_err != "" {
        term.console_write_error_line(&console, parse_err)
        code = 2
    } else if len(parsed.args) == 0 {
        if console.tty {
            code = run_shell(&console)
        } else {
            do_help(&console)
            code = 2
        }
    } else {
        code = dispatch_cli(parsed.args[:], &console, parsed.options.trace)
    }

    term.console_destroy(&console)
    term.destroy_parsed_args(&parsed)
    os.exit(code)
}

// shell_dispatch adapts dispatch_cli to the Dashboard's Command_Dispatch
// signature. Tracing is not available from the interactive shell in the first
// slice.
shell_dispatch :: proc(args: []string, console: ^term.Console) -> int {
    return dispatch_cli(args, console, false)
}

// run_shell opens the line-oriented terminal workspace. It reads from stdin
// and writes to the console until the user types exit/quit or stdin reaches EOF.
run_shell :: proc(console: ^term.Console) -> int {
    reader := os.to_reader(os.stdin)
    input: term.Input
    if !term.input_init(&input, reader) {
        term.console_write_error_line(console, "could not initialize terminal input")
        return 1
    }
    defer term.input_destroy(&input)

    dashboard: term.Dashboard
    if !term.dashboard_init(&dashboard, console, &input, shell_dispatch) {
        term.console_write_error_line(console, "could not initialize terminal workspace")
        return 1
    }
    defer term.dashboard_destroy(&dashboard)

    return term.dashboard_run(&dashboard)
}

dispatch_cli :: proc(args: []string, console: ^term.Console, trace: bool) -> int {
    _ = trace
    if len(args) == 0 {
        do_help(console)
        return 2
    }

    command := args[0]
    rest := args[1:]
    switch command {
    case "validate": return do_validate(rest, console)
    case "generate": return do_generate(rest, console)
    case "build": return do_build(rest)
    case "install": return do_install(rest)
    case "run": return do_run(rest)
    case "logcat": return do_logcat(rest)
    case "test": return do_test(rest)
    case "config": return do_config(rest, console)
    case "shell": return run_shell(console)
    case "--help", "-h", "help":
        do_help(console)
        return 0
    case "--version", "version":
        return do_version(console)
    case:
        term.console_write_error_line(console, fmt.tprintf("unknown command: %s", command))
        do_help(console, true)
        return 2
    }
}

do_validate :: proc(args: []string, console: ^term.Console) -> int {
    if len(args) != 1 {
        term.console_write_error_line(console, "usage: asstudio validate <model.json|project-dir>")
        return 2
    }
    model_path := args[0]
    if os.is_dir(model_path) do model_path = join_project_path({model_path, "model.json"})

    run: term.Run
    defer term.run_destroy(&run)
    report_run_init(&run, "validate")
    term.run_field(&run, "model", args[0])
    run_start := time.tick_now()

    model, load_message, loaded := load_model_into_report(&run, model_path)
    if !loaded {
        term.run_finish(&run, .Failed, time.tick_since(run_start), 1)
        report_write(console, &run)
        term.console_write_error_line(console, load_message)
        return 1
    }
    defer parser.destroy_model(&model)

    validation_stage := term.stage_begin(&run, "validation")
    validation_start := time.tick_now()
    violations := validator.validate(model)
    validation_duration := time.tick_since(validation_start)
    if len(violations) == 0 {
        term.stage_ok(&run, validation_stage, "no violations", validation_duration)
        term.run_finish(&run, .Success, time.tick_since(run_start), 0)
        report_write(console, &run)
        destroy_rule_violations(violations)
        return 0
    }

    term.stage_fail(&run, validation_stage, fmt.tprintf("%d violation(s)", len(violations)), validation_duration)
    term.run_finish(&run, .Failed, time.tick_since(run_start), 1)
    report_write(console, &run)
    for violation in violations {
        term.console_write_error_line(console, fmt.tprintf("[%s] %s: %s", violation.id, violation.path, violation.message))
    }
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

do_generate :: proc(args: []string, console: ^term.Console) -> int {
    parsed, parse_err := parse_generate_args(args)
    if parse_err != "" {
        term.console_write_error_line(console, parse_err)
        return 2
    }
    if parsed.model_path == "" || parsed.output_dir == "" {
        term.console_write_error_line(console, "usage: asstudio generate <model.json> -o <project-dir> [--templates <dir>] [--builder gradle|odin_bundle]")
        return 2
    }

    run: term.Run
    defer term.run_destroy(&run)
    report_run_init(&run, "generate")
    term.run_field(&run, "model", parsed.model_path)
    term.run_field(&run, "output", parsed.output_dir)
    run_start := time.tick_now()

    err, ok := generate_project(console, &run, parsed.model_path, parsed.output_dir, parsed.options)
    duration := time.tick_since(run_start)
    if !ok {
        term.run_finish(&run, .Failed, duration, 1)
        report_write(console, &run)
        if err != "" do term.console_write_error_line(console, err)
        return 1
    }
    term.run_finish(&run, .Success, duration, 0)
    report_write(console, &run)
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

do_config :: proc(args: []string, console: ^term.Console) -> int {
    if len(args) == 0 {
        term.console_write_error_line(console, "usage: asstudio config show | set <key> <path>")
        return 2
    }
    switch args[0] {
    case "show":
        if len(args) != 1 {
            term.console_write_error_line(console, "config show takes no arguments")
            return 2
        }
        tools, config_err := core.resolve_tools()
        if config_err != "" {
            term.console_write_error_line(console, config_err)
            return 1
        }

        run: term.Run
        defer term.run_destroy(&run)
        report_run_init(&run, "config show")
        term.run_field(&run, "file", core.config_path())
        term.run_value(&run, "sdk", config_value_display(tools.sdk))
        term.run_value(&run, "ndk", config_value_display(tools.ndk))
        term.run_value(&run, "build_tools", config_value_display(tools.build_tools))
        term.run_value(&run, "platform", config_value_display(tools.platform))
        term.run_value(&run, "java_home", config_value_display(tools.java_home))
        term.run_value(&run, "odin", config_value_display(tools.odin))
        term.run_value(&run, "gradle", config_value_display(tools.gradle))
        term.run_value(&run, "adb", config_value_display(tools.adb))
        term.run_value(&run, "templates", config_value_display(tools.templates))
        term.run_finish(&run, .Success, 0, 0)
        report_write(console, &run)
        return 0
    case "set":
        if len(args) != 3 {
            term.console_write_error_line(console, "usage: asstudio config set <key> <path>")
            return 2
        }
        if err := core.config_set(args[1], args[2]); err != "" {
            term.console_write_error_line(console, err)
            return 1
        }
        run: term.Run
        defer term.run_destroy(&run)
        report_run_init(&run, "config set")
        term.run_field(&run, "key", args[1])
        term.run_field(&run, "value", args[2])
        term.run_finish(&run, .Success, 0, 0)
        report_write(console, &run)
        return 0
    case:
        term.console_write_error_line(console, fmt.tprintf("unknown config subcommand: %s", args[0]))
        term.console_write_error_line(console, "usage: asstudio config show | set <key> <path>")
        return 2
    }
}

config_value_display :: proc(value: string) -> string {
    if value == "" do return "(not set)"
    return value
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
