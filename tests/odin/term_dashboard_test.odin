package asstudio_tests

import "../../src/term"
import "core:bytes"
import "core:fmt"
import "core:strings"
import "core:testing"

// test_dispatch is a minimal Command_Dispatch for dashboard tests.
// It handles "echo <text>" and "fail"; everything else is unknown.
test_dispatch :: proc(args: []string, console: ^term.Console) -> int {
    if len(args) == 0 {
        return 0
    }
    switch args[0] {
    case "echo":
        if len(args) > 1 {
            term.console_write_line(console, args[1])
        }
        return 0
    case "fail":
        return 3
    case:
        term.console_write_line(console, fmt.tprintf("unknown command: %s", args[0]))
        return 0
    }
    return 0
}

dashboard_harness :: proc(in_text: string) -> (bytes.Buffer, int) {
    out_buf: bytes.Buffer
    in_buf: bytes.Buffer
    bytes.buffer_init_string(&in_buf, in_text)

    console := test_console(&out_buf)

    input: term.Input
    in_reader := bytes.buffer_to_stream(&in_buf)
    term.input_init(&input, in_reader)

    dashboard: term.Dashboard
    term.dashboard_init(&dashboard, &console, &input, test_dispatch)

    code := term.dashboard_run(&dashboard)

    term.input_destroy(&input)
    term.dashboard_destroy(&dashboard)
    bytes.buffer_destroy(&in_buf)
    // Buffers are destroyed by the caller.
    return out_buf, code
}

@(test)
test_dashboard_init_rejects_nil :: proc(t: ^testing.T) {
    testing.expect(t, !term.dashboard_init(nil, nil, nil, nil))
    d: term.Dashboard
    testing.expect(t, !term.dashboard_init(&d, nil, nil, nil))
    testing.expect(t, !term.dashboard_init(&d, &term.Console{}, nil, nil))
}

@(test)
test_dashboard_writes_prompt_and_exits :: proc(t: ^testing.T) {
    out_buf, code := dashboard_harness("exit\n")
    defer bytes.buffer_destroy(&out_buf)

    testing.expect_value(t, code, 0)
    out := bytes.buffer_to_string(&out_buf)
    testing.expect(t, strings.contains(out, "asstudio> "))
    testing.expect(t, strings.contains(out, "interactive terminal workspace"))
}

@(test)
test_dashboard_dispatches_command :: proc(t: ^testing.T) {
    out_buf, code := dashboard_harness("echo hello\nexit\n")
    defer bytes.buffer_destroy(&out_buf)

    testing.expect_value(t, code, 0)
    out := bytes.buffer_to_string(&out_buf)
    testing.expect(t, strings.contains(out, "hello"))
}

@(test)
test_dashboard_reports_nonzero_exit :: proc(t: ^testing.T) {
    out_buf, code := dashboard_harness("fail\nexit\n")
    defer bytes.buffer_destroy(&out_buf)

    testing.expect_value(t, code, 0) // dashboard itself exits 0 on "exit"
    out := bytes.buffer_to_string(&out_buf)
    testing.expect(t, strings.contains(out, "command exited with code 3"))
}

@(test)
test_dashboard_eof_exits :: proc(t: ^testing.T) {
    out_buf, code := dashboard_harness("")
    defer bytes.buffer_destroy(&out_buf)

    testing.expect_value(t, code, 0)
    out := bytes.buffer_to_string(&out_buf)
    testing.expect(t, strings.contains(out, "asstudio> "))
}
