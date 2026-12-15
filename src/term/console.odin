package term

import "core:io"
import "core:os"
import "core:terminal"

// Color_Mode is the caller's color policy. `Auto` is resolved by
// console_from_studio from terminal capability; console_init treats it as
// `Never` so a pure test never depends on the machine's terminal.
Color_Mode :: enum {
    Auto,
    Always,
    Never,
}

ConsoleOptions :: struct {
    width:  int,        // 0 => DEFAULT_WIDTH
    height: int,        // 0 => DEFAULT_HEIGHT
    plain:  bool,       // force plain layout: no cursor movement, no ANSI
    color:  Color_Mode, // color policy; `Auto` is resolved by the caller
    tty:    bool,       // true when the writer is an interactive terminal
}

Console :: struct {
    out:    io.Writer,
    err:    io.Writer,
    width:  int,
    height: int,
    plain:  bool,
    color:  bool,
    tty:    bool,
}

// Default fallback when the real terminal size is unavailable.
DEFAULT_WIDTH :: 80
DEFAULT_HEIGHT :: 24

// console_init sets writers, size, and plain/color policy.
// It is pure: it never inspects the environment, so tests are deterministic.
// Writers are borrowed; the Console does not close them.
// Returns false when a writer is nil.
console_init :: proc(c: ^Console, out, err: io.Writer, options: ConsoleOptions = {}) -> bool {
    if out.procedure == nil || err.procedure == nil {
        return false
    }

    c.out = out
    c.err = err
    c.width = options.width > 0 ? options.width : DEFAULT_WIDTH
    c.height = options.height > 0 ? options.height : DEFAULT_HEIGHT

    // Plain wins over color. A non-TTY is always plain so CI and redirected
    // output stay free of cursor movement and ANSI styling.
    c.tty = options.tty
    c.plain = options.plain || !options.tty
    c.color = !c.plain && options.color == .Always

    return true
}

// console_destroy is a placeholder in the first slice.
// Writers are borrowed; nothing heap-owned exists yet. Later this is where
// cursor visibility and the alternate screen are restored.
console_destroy :: proc(c: ^Console) {
    c^ = {}
}

// console_from_studio builds a Console for the real stdout/stderr and resolves
// `Color_Mode.Auto` from the terminal capability reported by core:terminal.
console_from_studio :: proc(c: ^Console, options: ConsoleOptions = {}) -> bool {
    opts := options
    opts.tty = terminal.is_terminal(os.stdout) && !terminal.is_dumb

    if opts.color == .Auto {
        opts.color = terminal.color_enabled ? .Always : .Never
    }

    if opts.width <= 0 || opts.height <= 0 {
        width, height, ok := terminal.get_terminal_size()
        if ok {
            if opts.width <= 0 { opts.width = width }
            if opts.height <= 0 { opts.height = height }
        }
    }

    return console_init(c, os.to_writer(os.stdout), os.to_writer(os.stderr), opts)
}

// console_is_color reports whether ANSI color codes may be emitted.
console_is_color :: proc(c: ^Console) -> bool {
    return c.color
}

// console_is_plain reports whether output must stay pure text.
console_is_plain :: proc(c: ^Console) -> bool {
    return c.plain
}

// console_write writes plain text to the console's stdout writer.
console_write :: proc(c: ^Console, text: string) -> bool {
    _, err := io.write_string(c.out, text)
    return err == .None
}

// console_write_line writes text followed by a newline to stdout.
console_write_line :: proc(c: ^Console, text: string) -> bool {
    if !console_write(c, text) do return false
    _, err := io.write_string(c.out, "\n")
    return err == .None
}

// console_write_error writes plain text to the console's stderr writer.
console_write_error :: proc(c: ^Console, text: string) -> bool {
    _, err := io.write_string(c.err, text)
    return err == .None
}

// console_write_error_line writes text followed by a newline to stderr.
console_write_error_line :: proc(c: ^Console, text: string) -> bool {
    if !console_write_error(c, text) do return false
    _, err := io.write_string(c.err, "\n")
    return err == .None
}
