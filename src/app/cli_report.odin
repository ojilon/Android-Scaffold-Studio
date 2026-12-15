package main

import "../core"
import "../parser"
import "../term"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:time"

// make_run_id returns the UTC timestamp used in run report headers.
// The caller owns the returned string.
make_run_id :: proc() -> string {
    now := time.now()
    buf: [20]byte
    date := time.to_string_yyyy_mm_dd(now, buf[:10])
    hms := time.to_string_hms(now, buf[10:20])

    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)
    strings.write_string(&b, date[0:4])
    strings.write_string(&b, date[5:7])
    strings.write_string(&b, date[8:10])
    strings.write_byte(&b, '-')
    strings.write_string(&b, hms[0:2])
    strings.write_string(&b, hms[3:5])
    strings.write_string(&b, hms[6:8])
    return strings.clone(strings.to_string(b))
}

report_options :: proc() -> term.Report_Options {
    return term.Report_Options{
        product = "Android Scaffold Studio",
        version = core.ASSTUDIO_VERSION,
    }
}

report_run_init :: proc(run: ^term.Run, command: string) {
    run_id := make_run_id()
    defer delete(run_id)
    term.run_init(run, command, run_id)
}

report_write :: proc(console: ^term.Console, run: ^term.Run) -> bool {
    return term.write_run(console, run, report_options())
}

// load_model_into_report reads and parses a model while recording the
// model.read and model.parse stages. On failure the failing stage is recorded
// and the caller receives a user-facing error message.
load_model_into_report :: proc(run: ^term.Run, model_path: string) -> (parser.AppModel, string, bool) {
    read_stage := term.stage_begin(run, "model.read")
    read_start := time.tick_now()
    data, read_err := os.read_entire_file(model_path, context.allocator)
    read_duration := time.tick_since(read_start)
    if read_err != nil {
        message := fmt.tprintf("could not read %s: %v", model_path, read_err)
        term.stage_fail(run, read_stage, message, read_duration)
        return {}, message, false
    }
    defer delete(data)
    term.stage_ok(run, read_stage, fmt.tprintf("%s (%d bytes)", model_path, len(data)), read_duration)

    parse_stage := term.stage_begin(run, "model.parse")
    parse_start := time.tick_now()
    model, load_err, loaded := parser.load_from_bytes(data)
    parse_duration := time.tick_since(parse_start)
    if !loaded {
        message := fmt.tprintf("parse error at %s: %s", load_err.path, load_err.message)
        term.stage_fail(run, parse_stage, load_err.message, parse_duration)
        return {}, message, false
    }
    term.stage_ok(
        run,
        parse_stage,
        fmt.tprintf(
            "schema v%d | %d screen(s) | %d asset(s)",
            model.schema_version,
            len(model.screens),
            len(model.app.assets),
        ),
        parse_duration,
    )
    return model, "", true
}

help_line :: proc(b: ^strings.Builder, console: ^term.Console, style: term.Style, text: string) {
    term.write_styled_truncate(b, console, style, text, console.width)
    strings.write_byte(b, '\n')
}

// render_help appends the width-aware help screen to `b`.
render_help :: proc(b: ^strings.Builder, console: ^term.Console) {
    width := console.width
    if width <= 0 do width = term.DEFAULT_WIDTH

    help_line(b, console, .Title, fmt.tprintf("Android Scaffold Studio %s", core.ASSTUDIO_VERSION))
    term.write_rule(b, width)
    strings.write_byte(b, '\n')
    help_line(b, console, .Muted, "Odin-first Android scaffolding CLI. The CLI and the JSON model are the contract.")
    strings.write_byte(b, '\n')

    help_line(b, console, .Title, "USAGE")
    help_line(b, console, .Default, "  asstudio                          open the interactive terminal workspace on a TTY")
    help_line(b, console, .Default, "  asstudio <command> [options]      run one command and print its report")
    strings.write_byte(b, '\n')

    help_line(b, console, .Title, "COMMANDS")
    help_line(b, console, .Default, "  validate <model.json|project-dir>       validate a model or generated project")
    help_line(b, console, .Default, "  generate <model.json> -o <dir> [opts]   scaffold or refresh an Android project")
    help_line(b, console, .Default, "  build <project-dir> [options]           build an APK with Gradle or odin bundle")
    help_line(b, console, .Default, "  install <project-dir> [options]         install an APK with adb")
    help_line(b, console, .Default, "  run <project-dir> [options]             launch an app with adb")
    help_line(b, console, .Default, "  logcat [project-dir] [options]          stream or dump filtered logcat")
    help_line(b, console, .Default, "  test <project-dir> [options]            build, install, launch and capture logs")
    help_line(b, console, .Default, "  config show | set <key> <path>          show or update tool paths")
    help_line(b, console, .Default, "  shell                                   open the interactive terminal workspace")
    help_line(b, console, .Default, "  version                                 print the Studio version")
    strings.write_byte(b, '\n')

    help_line(b, console, .Title, "GLOBAL OPTIONS")
    help_line(b, console, .Default, "  --plain                 force plain text output (no ANSI, stable in CI)")
    help_line(b, console, .Default, "  --no-color              disable ANSI color")
    help_line(b, console, .Default, "  --width <columns>       override detected terminal width")
    help_line(b, console, .Default, "  --height <rows>         override detected terminal height")
    help_line(b, console, .Default, "  --trace                 include diagnostic trace details")
    help_line(b, console, .Default, "  --help, -h              show this help")
    help_line(b, console, .Default, "  --version               print the Studio version")
    strings.write_byte(b, '\n')

    help_line(b, console, .Title, "GENERATE OPTIONS")
    help_line(b, console, .Default, "  --templates <dir>       template root (default: templates/ or ASSTUDIO_TEMPLATES)")
    help_line(b, console, .Default, "  --builder <name>        gradle | odin_bundle")
    help_line(b, console, .Default, "  --variant <name>        debug | release")
    help_line(b, console, .Default, "  --gradle-plugin-version <version>")
    strings.write_byte(b, '\n')

    help_line(b, console, .Title, "BUILD AND ANDROID OPTIONS")
    help_line(b, console, .Default, "  --gradle-task <task> --gradle-arg <arg> [--offline|--online]")
    help_line(b, console, .Default, "  --stacktrace --refresh-dependencies --device <serial> --adb <path>")
    help_line(b, console, .Default, "  --apk <path> --filter <tag:priority> --dump --lines <n> --clear")
    strings.write_byte(b, '\n')

    help_line(b, console, .Title, "CONFIG KEYS")
    help_line(b, console, .Default, "  sdk | ndk | build_tools | platform | java_home | odin | gradle | adb | templates")
    help_line(b, console, .Muted, "Run `asstudio config show` to see the active config file and resolved tool paths.")
}

do_help :: proc(console: ^term.Console, to_error := false) {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)
    render_help(&b, console)
    if to_error {
        term.console_write_error(console, strings.to_string(b))
    } else {
        term.console_write(console, strings.to_string(b))
    }
}

do_version :: proc(console: ^term.Console) -> int {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)
    term.write_styled_truncate(
        &b,
        console,
        .Title,
        fmt.tprintf("Android Scaffold Studio %s", core.ASSTUDIO_VERSION),
        console.width,
    )
    strings.write_byte(&b, '\n')
    term.console_write(console, strings.to_string(b))
    return 0
}
