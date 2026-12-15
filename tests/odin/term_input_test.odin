package asstudio_tests

import "../../src/term"
import "core:bytes"
import "core:io"
import "core:testing"

// test_console creates a plain console writing to `buf`. The same buffer is
// used for out and err so test output can be inspected in one string.
test_console :: proc(buf: ^bytes.Buffer) -> term.Console {
    writer := bytes.buffer_to_stream(buf)
    c: term.Console
    term.console_init(&c, writer, writer, term.ConsoleOptions{plain = true, tty = true})
    return c
}

@(test)
test_input_init_rejects_nil_reader :: proc(t: ^testing.T) {
    nil_reader: io.Reader
    input: term.Input
    testing.expect(t, !term.input_init(&input, nil_reader))
}

@(test)
test_input_reads_multiple_lines :: proc(t: ^testing.T) {
    in_buf: bytes.Buffer
    defer bytes.buffer_destroy(&in_buf)
    bytes.buffer_init_string(&in_buf, "line one\nline two\nline three\n")
    reader := bytes.buffer_to_stream(&in_buf)

    input: term.Input
    testing.expect(t, term.input_init(&input, reader))
    defer term.input_destroy(&input)

    line, eof, err := term.read_line(&input)
    testing.expect_value(t, err, "")
    testing.expect(t, !eof)
    testing.expect_value(t, line, "line one")
    delete(line)

    line, eof, err = term.read_line(&input)
    testing.expect_value(t, err, "")
    testing.expect(t, !eof)
    testing.expect_value(t, line, "line two")
    delete(line)

    line, eof, err = term.read_line(&input)
    testing.expect_value(t, err, "")
    testing.expect(t, !eof)
    testing.expect_value(t, line, "line three")
    delete(line)

    line, eof, err = term.read_line(&input)
    testing.expect_value(t, err, "")
    testing.expect(t, eof)
    testing.expect_value(t, line, "")
    delete(line)
}

@(test)
test_input_reads_empty_input_as_eof :: proc(t: ^testing.T) {
    in_buf: bytes.Buffer
    defer bytes.buffer_destroy(&in_buf)
    bytes.buffer_init_string(&in_buf, "")
    reader := bytes.buffer_to_stream(&in_buf)

    input: term.Input
    testing.expect(t, term.input_init(&input, reader))
    defer term.input_destroy(&input)

    line, eof, err := term.read_line(&input)
    testing.expect_value(t, err, "")
    testing.expect(t, eof)
    testing.expect_value(t, line, "")
    delete(line)
}

@(test)
test_input_handles_empty_lines :: proc(t: ^testing.T) {
    in_buf: bytes.Buffer
    defer bytes.buffer_destroy(&in_buf)
    bytes.buffer_init_string(&in_buf, "\n\nhello\n")
    reader := bytes.buffer_to_stream(&in_buf)

    input: term.Input
    testing.expect(t, term.input_init(&input, reader))
    defer term.input_destroy(&input)

    line, eof, err := term.read_line(&input)
    testing.expect_value(t, err, "")
    testing.expect(t, !eof)
    testing.expect_value(t, line, "")
    delete(line)

    line, eof, err = term.read_line(&input)
    testing.expect_value(t, err, "")
    testing.expect(t, !eof)
    testing.expect_value(t, line, "")
    delete(line)

    line, eof, err = term.read_line(&input)
    testing.expect_value(t, err, "")
    testing.expect(t, !eof)
    testing.expect_value(t, line, "hello")
    delete(line)

    _, eof, err = term.read_line(&input)
    testing.expect_value(t, err, "")
    testing.expect(t, eof)
}
