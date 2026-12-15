package term

import "core:strconv"
import "core:strings"

// Global_Options are flags the terminal layer understands for every command.
Global_Options :: struct {
    console: ConsoleOptions,
    trace:   bool,
}

// Parsed_Args is the result of remove_global_args. `args` borrows strings from
// the input slice; call destroy_parsed_args when finished.
Parsed_Args :: struct {
    options: Global_Options,
    args:    [dynamic]string,
}

destroy_parsed_args :: proc(parsed: ^Parsed_Args) {
    delete(parsed.args)
    parsed^ = {}
}

parse_positive_int :: proc(text: string) -> (int, bool) {
    value, ok := strconv.parse_int(text)
    if !ok || value <= 0 do return 0, false
    return value, true
}

// parse_global_args removes `--plain`, `--no-color`, `--trace`, `--width`,
// `--height` from anywhere before `--` and leaves command arguments in order.
// Unknown flags stay in `args` so commands can report their own option errors.
parse_global_args :: proc(args: []string) -> (parsed: Parsed_Args, error: string) {
    stop := false
    for i := 0; i < len(args); i += 1 {
        arg := args[i]
        if stop {
            append(&parsed.args, arg)
            continue
        }
        if arg == "--" {
            stop = true
            continue
        }

        switch arg {
        case "--plain":
            parsed.options.console.plain = true
        case "--no-color":
            parsed.options.console.color = .Never
        case "--trace":
            parsed.options.trace = true
        case "--width", "--height":
            is_width := arg == "--width"
            if i + 1 >= len(args) {
                destroy_parsed_args(&parsed)
                if is_width do return {}, "--width requires a value"
                return {}, "--height requires a value"
            }
            i += 1
            value, ok := parse_positive_int(args[i])
            if !ok {
                destroy_parsed_args(&parsed)
                if is_width do return {}, "--width must be a positive integer"
                return {}, "--height must be a positive integer"
            }
            if is_width {
                parsed.options.console.width = value
            } else {
                parsed.options.console.height = value
            }
        case:
            if strings.has_prefix(arg, "--width=") {
                value, ok := parse_positive_int(arg[len("--width="):])
                if !ok {
                    destroy_parsed_args(&parsed)
                    return {}, "--width must be a positive integer"
                }
                parsed.options.console.width = value
            } else if strings.has_prefix(arg, "--height=") {
                value, ok := parse_positive_int(arg[len("--height="):])
                if !ok {
                    destroy_parsed_args(&parsed)
                    return {}, "--height must be a positive integer"
                }
                parsed.options.console.height = value
            } else {
                append(&parsed.args, arg)
            }
        }
    }
    return parsed, ""
}
