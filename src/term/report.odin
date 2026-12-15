package term

import "core:fmt"
import "core:io"
import "core:strings"
import "core:time"

// Stage_Status is the semantic state of one run stage. Text is stable and
// never depends on color.
Stage_Status :: enum {
    Pending,
    Running,
    Ok,
    Warn,
    Fail,
    Skip,
}

// stage_status_text returns the fixed-width-safe status token. Every value is
// at most 4 ASCII columns so the STAGES column stays aligned.
stage_status_text :: proc(status: Stage_Status) -> string {
    switch status {
    case .Pending: return "..."
    case .Running: return "run"
    case .Ok:      return "ok"
    case .Warn:    return "warn"
    case .Fail:    return "fail"
    case .Skip:    return "--"
    }
    return "..."
}

// stage_status_style maps a status to its semantic color role.
stage_status_style :: proc(status: Stage_Status) -> Style {
    switch status {
    case .Pending: return .Muted
    case .Running: return .Accent
    case .Ok:      return .Ok
    case .Warn:    return .Warn
    case .Fail:    return .Fail
    case .Skip:    return .Muted
    }
    return .Default
}

// Stage is one step in a run report. `id` is the stable identifier from the
// stage vocabulary; `label` is optional human wording. The owned strings are
// cloned by stage_begin/stage_finish and freed by run_destroy.
Stage :: struct {
    id:       string,
    label:    string,
    status:   Stage_Status,
    detail:   string,
    duration: time.Duration,
}

// Field is one context key/value pair (for example model -> samples/hello.json).
Field :: struct {
    key:   string,
    value: string,
}

Run_Result :: enum {
    Pending,
    Success,
    Failed,
}

run_result_text :: proc(result: Run_Result) -> string {
    switch result {
    case .Pending: return "incomplete"
    case .Success: return "success"
    case .Failed:  return "failed"
    }
    return "incomplete"
}

run_result_style :: proc(result: Run_Result) -> Style {
    switch result {
    case .Pending: return .Muted
    case .Success: return .Ok
    case .Failed:  return .Fail
    }
    return .Default
}

// Run is the presentation model of one command execution. It owns its
// dynamic arrays and cloned strings; callers must call run_destroy.
Run :: struct {
    command:   string,
    run_id:    string,
    fields:    [dynamic]Field,
    values:    [dynamic]Field,
    stages:    [dynamic]Stage,
    result:    Run_Result,
    duration:  time.Duration,
    exit_code: int,
}

// Report_Options carries product identity supplied by the app. `term` does not
// import app/version packages, so the caller passes the strings in.
Report_Options :: struct {
    product: string,
    version: string,
}

// run_init resets `run` and clones the command/run id.
run_init :: proc(run: ^Run, command := "", run_id := "") {
    run^ = {}
    run.command = strings.clone(command)
    run.run_id = strings.clone(run_id)
}

// run_destroy frees everything owned by `run` and zeroes it.
run_destroy :: proc(run: ^Run) {
    delete(run.command)
    delete(run.run_id)
    for field in run.fields {
        delete(field.key)
        delete(field.value)
    }
    delete(run.fields)
    for value in run.values {
        delete(value.key)
        delete(value.value)
    }
    delete(run.values)
    for stage in run.stages {
        delete(stage.id)
        delete(stage.label)
        delete(stage.detail)
    }
    delete(run.stages)
    run^ = {}
}

// run_field appends a cloned context field.
run_field :: proc(run: ^Run, key, value: string) {
    append(&run.fields, Field{
        key   = strings.clone(key),
        value = strings.clone(value),
    })
}

// run_value appends a cloned key/value row rendered in the DETAILS section.
run_value :: proc(run: ^Run, key, value: string) {
    append(&run.values, Field{
        key   = strings.clone(key),
        value = strings.clone(value),
    })
}

// stage_begin appends a running stage and returns its index for later updates.
stage_begin :: proc(run: ^Run, id: string, label := "") -> int {
    append(&run.stages, Stage{
        id     = strings.clone(id),
        label  = strings.clone(label),
        status = .Running,
    })
    return len(run.stages) - 1
}

// stage_finish completes a stage previously returned by stage_begin.
// Out-of-range indices are ignored so callers cannot corrupt the report.
stage_finish :: proc(run: ^Run, index: int, status: Stage_Status, detail: string, duration: time.Duration) {
    if index < 0 || index >= len(run.stages) {
        return
    }
    stage := &run.stages[index]
    delete(stage.detail)
    stage.detail = strings.clone(detail)
    stage.status = status
    stage.duration = duration
}

stage_ok :: proc(run: ^Run, index: int, detail: string, duration: time.Duration) {
    stage_finish(run, index, .Ok, detail, duration)
}

stage_warn :: proc(run: ^Run, index: int, detail: string, duration: time.Duration) {
    stage_finish(run, index, .Warn, detail, duration)
}

stage_fail :: proc(run: ^Run, index: int, detail: string, duration: time.Duration) {
    stage_finish(run, index, .Fail, detail, duration)
}

stage_skip :: proc(run: ^Run, index: int, detail: string) {
    stage_finish(run, index, .Skip, detail, 0)
}

// run_finish records the final result, elapsed time, and exit code.
run_finish :: proc(run: ^Run, result: Run_Result, duration: time.Duration, exit_code: int) {
    run.result = result
    run.duration = duration
    run.exit_code = exit_code
}

// format_duration_buf writes a compact duration into `buf` without allocating.
// Under a minute it uses two decimals (0.09s); longer values use 1m 12s or
// 1h 02m. `buf` must be at least 32 bytes.
format_duration_buf :: proc(buf: []byte, d: time.Duration) -> string {
    ns := i64(d)
    neg := ns < 0
    if neg do ns = -ns
    sign := neg ? "-" : ""

    if ns < i64(time.Minute) {
        return fmt.bprintf(buf, "%s%.2fs", sign, f64(ns) / 1e9)
    }

    total_seconds := ns / i64(time.Second)
    hours := total_seconds / 3600
    minutes := (total_seconds % 3600) / 60
    seconds := total_seconds % 60

    if hours > 0 {
        return fmt.bprintf(buf, "%s%dh %02dm", sign, hours, minutes)
    }
    return fmt.bprintf(buf, "%s%dm %02ds", sign, minutes, seconds)
}

// format_duration returns an allocated duration string; the caller owns it.
format_duration :: proc(d: time.Duration, allocator := context.allocator) -> string {
    buf: [32]byte
    return strings.clone(format_duration_buf(buf[:], d), allocator)
}

stage_name :: proc(stage: Stage) -> string {
    if len(stage.id) > 0 {
        return stage.id
    }
    return stage.label
}

// stage_shows_duration reports whether the duration column applies. Completed
// stages show 0.00s when no time was recorded; pending/skip/running stages stay
// blank.
stage_shows_duration :: proc(stage: Stage) -> bool {
    return stage.status == .Ok || stage.status == .Warn || stage.status == .Fail || stage.duration > 0
}

write_run_context :: proc(b: ^strings.Builder, c: ^Console, run: ^Run, width: int) -> bool {
    tmp: strings.Builder
    strings.builder_init(&tmp)
    defer strings.builder_destroy(&tmp)

    strings.write_string(&tmp, run.command)
    for field in run.fields {
        if len(field.key) > 0 {
            fmt.sbprintf(&tmp, "  %s=%s", field.key, field.value)
        } else {
            fmt.sbprintf(&tmp, "  %s", field.value)
        }
    }

    line := strings.to_string(tmp)
    if len(line) == 0 {
        return false
    }
    write_styled_truncate(b, c, .Command, line, width)
    strings.write_byte(b, '\n')
    return true
}

write_values :: proc(b: ^strings.Builder, c: ^Console, run: ^Run, width: int) {
    if len(run.values) == 0 {
        return
    }

    strings.write_string(b, paint(c, .Title, "DETAILS"))
    strings.write_byte(b, '\n')

    key_w := 0
    for value in run.values {
        n := len(value.key)
        if n > key_w do key_w = n
    }
    if key_w < 8 do key_w = 8
    if key_w > 16 do key_w = 16

    prefix_w := 2 + key_w + 2
    value_w := width - prefix_w
    if value_w < 0 do value_w = 0

    for value in run.values {
        strings.write_string(b, "  ")
        write_fitted(b, value.key, key_w)
        strings.write_string(b, "  ")
        if value_w > 0 {
            write_truncate(b, value.value, value_w)
        }
        strings.write_byte(b, '\n')
    }
}

write_stages :: proc(b: ^strings.Builder, c: ^Console, run: ^Run, width: int) {
    if len(run.stages) == 0 {
        return
    }

    strings.write_string(b, paint(c, .Title, "STAGES"))
    strings.write_byte(b, '\n')

    max_name := 0
    for stage in run.stages {
        n := len(stage_name(stage))
        if n > max_name do max_name = n
    }
    id_w := max_name
    if id_w < 10 do id_w = 10
    if id_w > 20 do id_w = 20

    has_duration := false
    dur_w := 8
    for stage in run.stages {
        if stage_shows_duration(stage) {
            has_duration = true
            buf: [32]byte
            s := format_duration_buf(buf[:], stage.duration)
            if len(s) > dur_w do dur_w = len(s)
        }
    }

    STATUS_WIDTH :: 4
    prefix_w := 2 + STATUS_WIDTH + 1 + id_w + 2

    for stage in run.stages {
        strings.write_string(b, "  ")
        write_padded_style(b, c, stage_status_style(stage.status), stage_status_text(stage.status), STATUS_WIDTH)
        strings.write_byte(b, ' ')
        write_fitted(b, stage_name(stage), id_w)
        strings.write_string(b, "  ")

        show_duration := has_duration && stage_shows_duration(stage)
        detail_w := width - prefix_w
        if show_duration {
            detail_w -= dur_w + 1
        }
        if detail_w < 0 do detail_w = 0

        written := 0
        if detail_w > 0 && len(stage.detail) > 0 {
            write_truncate(b, stage.detail, detail_w)
            written = len(stage.detail)
            if written > detail_w do written = detail_w
        }

        if show_duration {
            for _ in 0..<(detail_w - written) {
                strings.write_byte(b, ' ')
            }
            strings.write_byte(b, ' ')
            buf: [32]byte
            write_padded_left(b, format_duration_buf(buf[:], stage.duration), dur_w)
        }

        strings.write_byte(b, '\n')
    }
}

// render_run appends the complete plain/color report for `run` to `b`.
render_run :: proc(b: ^strings.Builder, c: ^Console, run: ^Run, options := Report_Options{}) {
    width := c.width
    if width <= 0 do width = DEFAULT_WIDTH

    if len(options.product) > 0 {
        header := options.product
        if len(options.version) > 0 {
            header = fmt.tprintf("%s %s", options.product, options.version)
        }
        if len(run.run_id) > 0 {
            header = fmt.tprintf("%s - run %s", header, run.run_id)
        }
        write_styled_truncate(b, c, .Title, header, width)
        strings.write_byte(b, '\n')
        write_rule(b, width)
        strings.write_byte(b, '\n')
    }

    if write_run_context(b, c, run, width) {
        strings.write_byte(b, '\n')
    }

    write_values(b, c, run, width)
    if len(run.values) > 0 {
        strings.write_byte(b, '\n')
    }

    write_stages(b, c, run, width)
    if len(run.stages) > 0 {
        strings.write_byte(b, '\n')
    }

    strings.write_string(b, "RESULT  ")
    strings.write_string(b, paint(c, run_result_style(run.result), run_result_text(run.result)))
    buf: [32]byte
    fmt.sbprintf(b, " - %s - exit %d\n", format_duration_buf(buf[:], run.duration), run.exit_code)
}

// write_run renders `run` and writes it to the console output writer.
write_run :: proc(c: ^Console, run: ^Run, options := Report_Options{}) -> bool {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)

    render_run(&b, c, run, options)
    _, err := io.write_string(c.out, strings.to_string(b))
    return err == .None
}
