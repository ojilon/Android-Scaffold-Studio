package asstudio_tests

import "../../src/term"
import "core:bytes"
import "core:io"
import "core:testing"

@(test)
test_console_explicit_size :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    writer := bytes.buffer_to_stream(&buf)
    defer bytes.buffer_destroy(&buf)

    c: term.Console
    ok := term.console_init(&c, writer, writer, term.ConsoleOptions{
        width  = 120,
        height = 40,
        plain  = true,
    })
    testing.expect(t, ok)
    testing.expect_value(t, c.width, 120)
    testing.expect_value(t, c.height, 40)
    testing.expect(t, c.plain)
    testing.expect(t, !c.color)
}

@(test)
test_console_fallback_size :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    writer := bytes.buffer_to_stream(&buf)
    defer bytes.buffer_destroy(&buf)

    c: term.Console
    ok := term.console_init(&c, writer, writer, term.ConsoleOptions{plain = true})
    testing.expect(t, ok)
    testing.expect_value(t, c.width, term.DEFAULT_WIDTH)
    testing.expect_value(t, c.height, term.DEFAULT_HEIGHT)
}

@(test)
test_console_plain_disables_color :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    writer := bytes.buffer_to_stream(&buf)
    defer bytes.buffer_destroy(&buf)

    c: term.Console
    ok := term.console_init(&c, writer, writer, term.ConsoleOptions{
        plain = true,
        color = .Always,
    })
    testing.expect(t, ok)
    testing.expect(t, c.plain)
    testing.expect(t, !c.color)
}

@(test)
test_console_non_tty_is_plain :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    writer := bytes.buffer_to_stream(&buf)
    defer bytes.buffer_destroy(&buf)

    c: term.Console
    ok := term.console_init(&c, writer, writer, term.ConsoleOptions{
        tty   = false,
        color = .Always,
    })
    testing.expect(t, ok)
    testing.expect(t, c.plain)
    testing.expect(t, !c.color)
}

@(test)
test_console_color_when_tty_and_always :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    writer := bytes.buffer_to_stream(&buf)
    defer bytes.buffer_destroy(&buf)

    c: term.Console
    ok := term.console_init(&c, writer, writer, term.ConsoleOptions{
        tty   = true,
        color = .Always,
    })
    testing.expect(t, ok)
    testing.expect(t, !c.plain)
    testing.expect(t, c.color)
}

@(test)
test_console_color_never :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    writer := bytes.buffer_to_stream(&buf)
    defer bytes.buffer_destroy(&buf)

    c: term.Console
    ok := term.console_init(&c, writer, writer, term.ConsoleOptions{
        tty   = true,
        color = .Never,
    })
    testing.expect(t, ok)
    testing.expect(t, !c.plain)
    testing.expect(t, !c.color)
}

@(test)
test_console_writers_are_borrowed :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    writer := bytes.buffer_to_stream(&buf)
    defer bytes.buffer_destroy(&buf)

    c: term.Console
    ok := term.console_init(&c, writer, writer, term.ConsoleOptions{
        plain  = true,
        width  = 80,
        height = 24,
    })
    testing.expect(t, ok)

    n, err := io.write_string(c.out, "hello")
    testing.expect_value(t, err, io.Error.None)
    testing.expect_value(t, n, 5)
    testing.expect_value(t, bytes.buffer_to_string(&buf), "hello")

    term.console_destroy(&c)
    testing.expect_value(t, bytes.buffer_to_string(&buf), "hello")
}

@(test)
test_console_rejects_nil_writer :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    writer := bytes.buffer_to_stream(&buf)
    defer bytes.buffer_destroy(&buf)

    c: term.Console
    nil_writer: io.Writer
    ok := term.console_init(&c, nil_writer, writer, term.ConsoleOptions{plain = true})
    testing.expect(t, !ok)
}

@(test)
test_console_default_constants :: proc(t: ^testing.T) {
    testing.expect_value(t, term.DEFAULT_WIDTH, 80)
    testing.expect_value(t, term.DEFAULT_HEIGHT, 24)
}
