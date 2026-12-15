package asstudio_tests

import "../../src/term"
import "core:bytes"
import "core:strings"
import "core:testing"
import "core:time"

report_line_at :: proc(text: string, index: int) -> string {
    start := 0
    current := 0
    for i := 0; i <= len(text); i += 1 {
        if i == len(text) || text[i] == '\n' {
            if current == index {
                return text[start:i]
            }
            current += 1
            start = i + 1
        }
    }
    return ""
}

report_line_with :: proc(text, needle: string) -> string {
    start := 0
    for i := 0; i <= len(text); i += 1 {
        if i == len(text) || text[i] == '\n' {
            line := text[start:i]
            if strings.contains(line, needle) {
                return line
            }
            start = i + 1
        }
    }
    return ""
}

report_plain_console :: proc(buf: ^bytes.Buffer, width := 80) -> term.Console {
    writer := bytes.buffer_to_stream(buf)
    c: term.Console
    term.console_init(&c, writer, writer, term.ConsoleOptions{
        width = width,
        plain = true,
    })
    return c
}

report_color_console :: proc(buf: ^bytes.Buffer, width := 80) -> term.Console {
    writer := bytes.buffer_to_stream(buf)
    c: term.Console
    term.console_init(&c, writer, writer, term.ConsoleOptions{
        width = width,
        tty   = true,
        color = .Always,
    })
    return c
}

report_options :: proc() -> term.Report_Options {
    return term.Report_Options{
        product = "Android Scaffold Studio",
        version = "0.1.0",
    }
}

report_build_sample_run :: proc(run: ^term.Run) {
    term.run_init(run, "generate", "20261215-063156")
    term.run_field(run, "model", "samples/hello.json")
    term.run_field(run, "output", "generated/hello")

    i := term.stage_begin(run, "model.read")
    term.stage_ok(run, i, "samples/hello.json (1.4 KB)", 0)

    i = term.stage_begin(run, "validation")
    term.stage_warn(run, i, "2 advisories", 20 * time.Millisecond)

    i = term.stage_begin(run, "build.result")
    term.stage_fail(run, i, "Gradle task failed (exit 1)", 72 * time.Second)

    i = term.stage_begin(run, "apk.located")
    term.stage_skip(run, i, "not reached")

    term.run_finish(run, .Failed, 72 * time.Second, 1)
}

@(test)
test_report_plain_layout :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    defer bytes.buffer_destroy(&buf)
    c := report_plain_console(&buf, 80)

    run: term.Run
    defer term.run_destroy(&run)
    report_build_sample_run(&run)

    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)
    term.render_run(&b, &c, &run, report_options())
    out := strings.to_string(b)

    testing.expect(t, !strings.contains(out, "\x1b["))
    testing.expect_value(t, report_line_at(out, 0), "Android Scaffold Studio 0.1.0 - run 20261215-063156")

    rule := report_line_at(out, 1)
    testing.expect_value(t, len(rule), 80)
    for i in 0..<len(rule) {
        testing.expect_value(t, rule[i], '-')
    }

    testing.expect_value(t, report_line_at(out, 2), "generate  model=samples/hello.json  output=generated/hello")
    testing.expect_value(t, report_line_at(out, 3), "")
    testing.expect_value(t, report_line_at(out, 4), "STAGES")

    ok_line := report_line_with(out, "model.read")
    testing.expect(t, strings.has_prefix(ok_line, "  ok   model.read"))
    testing.expect(t, strings.contains(ok_line, "samples/hello.json (1.4 KB)"))
    testing.expect(t, strings.has_suffix(ok_line, "0.00s"))

    warn_line := report_line_with(out, "validation")
    testing.expect(t, strings.has_prefix(warn_line, "  warn validation"))
    testing.expect(t, strings.has_suffix(warn_line, "0.02s"))

    fail_line := report_line_with(out, "build.result")
    testing.expect(t, strings.has_prefix(fail_line, "  fail build.result"))
    testing.expect(t, strings.has_suffix(fail_line, "1m 12s"))

    skip_line := report_line_with(out, "apk.located")
    testing.expect(t, strings.has_prefix(skip_line, "  --   apk.located"))
    testing.expect(t, strings.has_suffix(skip_line, "not reached"))

    testing.expect_value(t, report_line_with(out, "RESULT"), "RESULT  failed - 1m 12s - exit 1")

    // Every line must fit the console width and avoid trailing whitespace.
    start := 0
    for i := 0; i <= len(out); i += 1 {
        if i == len(out) || out[i] == '\n' {
            line := out[start:i]
            testing.expect(t, len(line) <= 80)
            if len(line) > 0 {
                testing.expect(t, line[len(line)-1] != ' ')
            }
            start = i + 1
        }
    }
}

@(test)
test_report_truncates_detail_to_width :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    defer bytes.buffer_destroy(&buf)
    c := report_plain_console(&buf, 40)

    run: term.Run
    defer term.run_destroy(&run)
    term.run_init(&run, "generate")
    i := term.stage_begin(&run, "model.read")
    term.stage_ok(&run, i, "a very long detail that must be cut", 0)
    term.run_finish(&run, .Success, 0, 0)

    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)
    term.render_run(&b, &c, &run)
    out := strings.to_string(b)

    line := report_line_with(out, "model.read")
    testing.expect(t, strings.has_suffix(line, "0.00s"))
    testing.expect(t, strings.contains(line, "~"))
    testing.expect_value(t, len(line), 40)
}

@(test)
test_report_color_only_when_enabled :: proc(t: ^testing.T) {
    plain_buf: bytes.Buffer
    defer bytes.buffer_destroy(&plain_buf)
    plain_c := report_plain_console(&plain_buf, 80)

    color_buf: bytes.Buffer
    defer bytes.buffer_destroy(&color_buf)
    color_c := report_color_console(&color_buf, 80)

    run: term.Run
    defer term.run_destroy(&run)
    report_build_sample_run(&run)

    plain_b: strings.Builder
    strings.builder_init(&plain_b)
    defer strings.builder_destroy(&plain_b)
    term.render_run(&plain_b, &plain_c, &run, report_options())
    plain_out := strings.to_string(plain_b)

    color_b: strings.Builder
    strings.builder_init(&color_b)
    defer strings.builder_destroy(&color_b)
    term.render_run(&color_b, &color_c, &run, report_options())
    color_out := strings.to_string(color_b)

    testing.expect(t, !strings.contains(plain_out, "\x1b["))
    testing.expect(t, strings.contains(color_out, "\x1b["))
    testing.expect(t, strings.contains(color_out, "build.result"))
    testing.expect(t, strings.contains(color_out, "failed"))
}

@(test)
test_report_without_header_or_context :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    defer bytes.buffer_destroy(&buf)
    c := report_plain_console(&buf, 80)

    run: term.Run
    defer term.run_destroy(&run)
    term.run_init(&run, "")
    term.run_finish(&run, .Pending, 0, 0)

    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)
    term.render_run(&b, &c, &run)
    out := strings.to_string(b)

    testing.expect_value(t, out, "RESULT  incomplete - 0.00s - exit 0\n")
}

@(test)
test_report_result_variants :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    defer bytes.buffer_destroy(&buf)
    c := report_plain_console(&buf, 80)

    run: term.Run
    defer term.run_destroy(&run)
    term.run_init(&run, "version")

    cases := []struct {
        result:   term.Run_Result,
        duration: time.Duration,
        code:     int,
        expected: string,
    }{
        {.Success, 90 * time.Millisecond, 0, "RESULT  success - 0.09s - exit 0"},
        {.Failed, 2 * time.Second, 2, "RESULT  failed - 2.00s - exit 2"},
        {.Pending, 0, 0, "RESULT  incomplete - 0.00s - exit 0"},
    }

    for tc in cases {
        term.run_finish(&run, tc.result, tc.duration, tc.code)
        b: strings.Builder
        strings.builder_init(&b)
        term.render_run(&b, &c, &run)
        line := report_line_with(strings.to_string(b), "RESULT")
        strings.builder_destroy(&b)
        testing.expect_value(t, line, tc.expected)
    }
}

@(test)
test_report_details_values :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    defer bytes.buffer_destroy(&buf)
    c := report_plain_console(&buf, 60)

    run: term.Run
    defer term.run_destroy(&run)
    term.run_init(&run, "config show")
    term.run_field(&run, "file", "C:/Users/test/config.json")
    term.run_value(&run, "sdk", "D:/Dev/AndroidCLI/sdk")
    term.run_value(&run, "ndk", "(not set)")
    term.run_finish(&run, .Success, 0, 0)

    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)
    term.render_run(&b, &c, &run)
    out := strings.to_string(b)

    testing.expect_value(t, report_line_with(out, "DETAILS"), "DETAILS")
    testing.expect_value(t, report_line_with(out, "sdk"), "  sdk       D:/Dev/AndroidCLI/sdk")
    testing.expect_value(t, report_line_with(out, "ndk"), "  ndk       (not set)")
    testing.expect(t, strings.contains(out, "config show  file=C:/Users/test/config.json"))
}

@(test)
test_report_stage_label_fallback :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    defer bytes.buffer_destroy(&buf)
    c := report_plain_console(&buf, 80)

    run: term.Run
    defer term.run_destroy(&run)
    term.run_init(&run, "validate")
    i := term.stage_begin(&run, "", "Read model")
    term.stage_ok(&run, i, "ok", 0)
    term.run_finish(&run, .Success, 0, 0)

    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)
    term.render_run(&b, &c, &run)
    out := strings.to_string(b)

    testing.expect(t, strings.contains(report_line_with(out, "Read model"), "Read model"))
}

@(test)
test_report_owns_cloned_strings_and_updates_stage :: proc(t: ^testing.T) {
    src_buf := [5]u8{'h', 'e', 'l', 'l', 'o'}
    src := string(src_buf[:])

    run: term.Run
    defer term.run_destroy(&run)
    term.run_init(&run, src)
    src_buf[0] = 'X'
    testing.expect_value(t, run.command, "hello")

    i := term.stage_begin(&run, "step", "Step")
    term.stage_ok(&run, i, "first", 0)
    term.stage_fail(&run, i, "second", 5 * time.Millisecond)
    testing.expect_value(t, run.stages[i].detail, "second")
    testing.expect_value(t, run.stages[i].status, term.Stage_Status.Fail)
    testing.expect_value(t, run.stages[i].duration, 5 * time.Millisecond)

    // Out-of-range indices must be ignored rather than corrupt memory.
    term.stage_fail(&run, 99, "ignored", 0)
    term.stage_fail(&run, -1, "ignored", 0)

    term.run_destroy(&run)
    testing.expect_value(t, len(run.stages), 0)
    testing.expect_value(t, len(run.fields), 0)
}

@(test)
test_write_run_writes_to_console_out :: proc(t: ^testing.T) {
    buf: bytes.Buffer
    defer bytes.buffer_destroy(&buf)
    c := report_plain_console(&buf, 80)

    run: term.Run
    defer term.run_destroy(&run)
    term.run_init(&run, "version")
    term.run_finish(&run, .Success, 0, 0)

    ok := term.write_run(&c, &run)
    testing.expect(t, ok)
    out := bytes.buffer_to_string(&buf)
    testing.expect(t, strings.contains(out, "version"))
    testing.expect(t, strings.contains(out, "RESULT  success - 0.00s - exit 0"))
}

report_check_duration :: proc(t: ^testing.T, d: time.Duration, expected: string) {
    got := term.format_duration(d)
    defer delete(got)
    testing.expect_value(t, got, expected)
}

@(test)
test_format_duration :: proc(t: ^testing.T) {
    report_check_duration(t, 0, "0.00s")
    report_check_duration(t, 90 * time.Millisecond, "0.09s")
    report_check_duration(t, 59 * time.Second, "59.00s")
    report_check_duration(t, 72 * time.Second, "1m 12s")
    report_check_duration(t, 3720 * time.Second, "1h 02m")
    report_check_duration(t, -50 * time.Millisecond, "-0.05s")
}
