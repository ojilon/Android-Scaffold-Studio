package term

import "core:fmt"
import "core:strings"

// Command_Dispatch is the signature the app provides to handle a command line.
// It receives the whitespace-split arguments and the console. It returns an
// exit code: 0 for success, non-zero for failure (reported to the user).
Command_Dispatch :: proc(args: []string, console: ^Console) -> int

// Dashboard is the first line-oriented interactive shell. It reads lines from
// an Input, splits them into arguments, and dispatches each line to the app's
// command handler. The handler is supplied by the app so term stays
// independent of src/app.
//
// Shell-only commands (exit, quit) are handled here; everything else goes to
// the dispatch proc.
Dashboard :: struct {
    console:  ^Console,
    input:    ^Input,
    dispatch: Command_Dispatch,
    running:  bool,
    prompt:   string,
}

// dashboard_init wires console, input, and dispatch. Returns false when any
// argument is nil.
dashboard_init :: proc(d: ^Dashboard, console: ^Console, input: ^Input, dispatch: Command_Dispatch) -> bool {
    if console == nil || input == nil || dispatch == nil {
        return false
    }
    d.console = console
    d.input = input
    d.dispatch = dispatch
    d.running = true
    d.prompt = "asstudio> "
    return true
}

// dashboard_destroy zeroes the dashboard. Writers are borrowed and not closed.
dashboard_destroy :: proc(d: ^Dashboard) {
    d^ = {}
}

// dashboard_run runs the REPL loop until exit/quit/EOF. Returns the last
// command's exit code, or 0 on clean exit.
dashboard_run :: proc(d: ^Dashboard) -> int {
    console_write_line(d.console, "Android Scaffold Studio — interactive terminal workspace")
    console_write_line(d.console, "Type help for available commands, or exit to quit.")
    console_write(d.console, "\n")

    for d.running {
        if !console_write(d.console, d.prompt) {
            return 1
        }

        line, eof, err := read_line(d.input)
        if err != "" {
            console_write_error_line(d.console, err)
            continue
        }
        if eof {
            console_write_line(d.console, "")
            break
        }

        trimmed := strings.trim_space(line)
        if len(trimmed) == 0 {
            delete(line)
            continue
        }

        // Shell-only commands: leave the REPL without dispatching to the app.
        if trimmed == "exit" || trimmed == "quit" {
            delete(line)
            break
        }

        args := split_args(trimmed)
        code := d.dispatch(args[:], d.console)
        delete(args)
        delete(line)
        if code != 0 {
            console_write_error_line(d.console, fmt.tprintf("command exited with code %d", code))
        }
    }

    return 0
}

// split_args splits `line` on ASCII whitespace into command arguments.
// It is byte-based; shell commands and flags are ASCII in the first slice.
split_args :: proc(line: string) -> [dynamic]string {
    args: [dynamic]string
    start := -1
    for i in 0..<len(line) {
        c := line[i]
        switch c {
        case ' ', '\t', '\r', '\n':
            if start >= 0 {
                append(&args, line[start:i])
                start = -1
            }
        case:
            if start < 0 {
                start = i
            }
        }
    }
    if start >= 0 {
        append(&args, line[start:])
    }
    return args
}
