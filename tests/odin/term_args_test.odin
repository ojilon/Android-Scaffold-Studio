package asstudio_tests

import "../../src/term"
import "core:testing"

@(test)
test_parse_global_args_removes_flags_anywhere :: proc(t: ^testing.T) {
    parsed, err := term.parse_global_args([]string{
        "generate", "samples/hello.json", "--plain", "-o", "generated/hello",
        "--width", "120", "--height=40", "--no-color", "--trace",
    })
    defer term.destroy_parsed_args(&parsed)

    testing.expect_value(t, err, "")
    testing.expect_value(t, len(parsed.args), 4)
    testing.expect_value(t, parsed.args[0], "generate")
    testing.expect_value(t, parsed.args[1], "samples/hello.json")
    testing.expect_value(t, parsed.args[2], "-o")
    testing.expect_value(t, parsed.args[3], "generated/hello")
    testing.expect(t, parsed.options.console.plain)
    testing.expect_value(t, parsed.options.console.width, 120)
    testing.expect_value(t, parsed.options.console.height, 40)
    testing.expect_value(t, parsed.options.console.color, term.Color_Mode.Never)
    testing.expect(t, parsed.options.trace)
}

@(test)
test_parse_global_args_leaves_command_options :: proc(t: ^testing.T) {
    parsed, err := term.parse_global_args([]string{
        "generate", "--builder", "gradle", "--variant", "release", "-o", "out",
    })
    defer term.destroy_parsed_args(&parsed)

    testing.expect_value(t, err, "")
    testing.expect_value(t, len(parsed.args), 7)
    testing.expect_value(t, parsed.args[0], "generate")
    testing.expect_value(t, parsed.args[1], "--builder")
    testing.expect_value(t, parsed.args[2], "gradle")
    testing.expect_value(t, parsed.args[6], "out")
    testing.expect(t, !parsed.options.console.plain)
    testing.expect_value(t, parsed.options.console.color, term.Color_Mode.Auto)
}

@(test)
test_parse_global_args_stops_at_double_dash :: proc(t: ^testing.T) {
    parsed, err := term.parse_global_args([]string{"run", "--", "--plain", "--version"})
    defer term.destroy_parsed_args(&parsed)

    testing.expect_value(t, err, "")
    testing.expect_value(t, len(parsed.args), 3)
    testing.expect_value(t, parsed.args[0], "run")
    testing.expect_value(t, parsed.args[1], "--plain")
    testing.expect_value(t, parsed.args[2], "--version")
    testing.expect(t, !parsed.options.console.plain)
}

@(test)
test_parse_global_args_rejects_bad_dimensions :: proc(t: ^testing.T) {
    cases := []struct {
        args: []string,
        err:  string,
    }{
        {[]string{"validate", "--width"}, "--width requires a value"},
        {[]string{"validate", "--width", "0"}, "--width must be a positive integer"},
        {[]string{"validate", "--width=abc"}, "--width must be a positive integer"},
        {[]string{"validate", "--height", "-5"}, "--height must be a positive integer"},
        {[]string{"validate", "--height="}, "--height must be a positive integer"},
    }

    for tc in cases {
        parsed, err := term.parse_global_args(tc.args)
        term.destroy_parsed_args(&parsed)
        testing.expect_value(t, err, tc.err)
    }
}

@(test)
test_parse_global_args_counts_flag_like_positionals_as_command_args :: proc(t: ^testing.T) {
    parsed, err := term.parse_global_args([]string{"--bogus"})
    defer term.destroy_parsed_args(&parsed)

    testing.expect_value(t, err, "")
    testing.expect_value(t, len(parsed.args), 1)
    testing.expect_value(t, parsed.args[0], "--bogus")
}
