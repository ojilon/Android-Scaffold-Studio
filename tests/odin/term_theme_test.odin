package asstudio_tests

import "../../src/term"
import "core:bytes"
import "core:strings"
import "core:testing"

@(test)
test_style_code_is_empty_only_for_default :: proc(t: ^testing.T) {
    testing.expect_value(t, term.style_code(.Default), "")
    for style in term.Style {
        if style == .Default { continue }
        testing.expect(t, len(term.style_code(style)) > 0)
    }
}

@(test)
test_paint_plain_returns_text_unchanged :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    writer := bytes.buffer_to_stream(&buf)
    defer bytes.buffer_destroy(&buf)

    c: term.Console
    ok := term.console_init(&c, writer, writer, term.ConsoleOptions{plain = true})
    testing.expect(t, ok)

    testing.expect_value(t, term.paint(&c, .Ok, "done"), "done")
}

@(test)
test_paint_color_wraps_only_non_default :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    writer := bytes.buffer_to_stream(&buf)
    defer bytes.buffer_destroy(&buf)

    c: term.Console
    ok := term.console_init(&c, writer, writer, term.ConsoleOptions{
        tty   = true,
        color = .Always,
    })
    testing.expect(t, ok)

    // Default is a no-op even when color is on.
    testing.expect_value(t, term.paint(&c, .Default, "plain"), "plain")

    painted := term.paint(&c, .Ok, "done")
    testing.expect(t, strings.contains(painted, "\x1b["))
    testing.expect(t, strings.contains(painted, "done"))
    testing.expect(t, strings.contains(painted, "\x1b[0m"))
    // The sequence must wrap the text, not replace it.
    testing.expect(t, len(painted) > len("done"))
}

@(test)
test_write_padded_style_plain :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    writer := bytes.buffer_to_stream(&buf)
    defer bytes.buffer_destroy(&buf)

    c: term.Console
    ok := term.console_init(&c, writer, writer, term.ConsoleOptions{plain = true})
    testing.expect(t, ok)

    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)

    term.write_padded_style(&b, &c, .Ok, "ok", 5)
    testing.expect_value(t, strings.to_string(b), "ok   ")

    strings.builder_reset(&b)
    term.write_padded_style(&b, &c, .Ok, "ok", 0)
    testing.expect_value(t, strings.to_string(b), "")
}

@(test)
test_write_styled_truncate_truncates_before_styling :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    writer := bytes.buffer_to_stream(&buf)
    defer bytes.buffer_destroy(&buf)

    plain_c: term.Console
    term.console_init(&plain_c, writer, writer, term.ConsoleOptions{plain = true})

    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)

    term.write_styled_truncate(&b, &plain_c, .Ok, "abcdef", 4)
    testing.expect_value(t, strings.to_string(b), "abc~")

    strings.builder_reset(&b)
    term.write_styled_truncate(&b, &plain_c, .Ok, "abcdef", 0)
    testing.expect_value(t, strings.to_string(b), "")

    color_c: term.Console
    term.console_init(&color_c, writer, writer, term.ConsoleOptions{
        tty   = true,
        color = .Always,
    })
    term.write_styled_truncate(&b, &color_c, .Ok, "abcdef", 4)
    got := strings.to_string(b)
    testing.expect(t, strings.has_prefix(got, "\x1b["))
    testing.expect(t, strings.contains(got, "abc~"))
    testing.expect(t, strings.has_suffix(got, "\x1b[0m"))
}

@(test)
test_write_padded_style_pads_outside_ansi :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    writer := bytes.buffer_to_stream(&buf)
    defer bytes.buffer_destroy(&buf)

    c: term.Console
    ok := term.console_init(&c, writer, writer, term.ConsoleOptions{
        tty   = true,
        color = .Always,
    })
    testing.expect(t, ok)

    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)

    term.write_padded_style(&b, &c, .Ok, "ok", 5)
    got := strings.to_string(b)

    // Plain text is 2 columns, so exactly 3 trailing spaces are added after
    // the reset sequence; ANSI codes must not count toward the width.
    testing.expect(t, strings.has_prefix(got, "\x1b["))
    testing.expect(t, strings.contains(got, "ok\x1b[0m"))
    testing.expect(t, strings.has_suffix(got, "\x1b[0m   "))
    testing.expect(t, !strings.has_suffix(got, "\x1b[0m    "))
}
