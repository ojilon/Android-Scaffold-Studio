package asstudio_tests

import "../../src/term"
import "core:strings"
import "core:testing"

@(test)
test_write_relation :: proc(t: ^testing.T) {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)

    term.write_relation(&b, "parse", "validate")
    testing.expect_value(t, strings.to_string(b), "parse --> validate")
}

@(test)
test_write_flow :: proc(t: ^testing.T) {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)

    term.write_flow(&b, []string{"parse", "validate", "generate"})
    testing.expect_value(t, strings.to_string(b), "parse --> validate --> generate")

    strings.builder_reset(&b)
    term.write_flow(&b, []string{"only"})
    testing.expect_value(t, strings.to_string(b), "only")

    strings.builder_reset(&b)
    term.write_flow(&b, nil)
    testing.expect_value(t, strings.to_string(b), "")
}

@(test)
test_write_bar :: proc(t: ^testing.T) {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)

    term.write_bar(&b, "model", 5, 10, 10)
    testing.expect_value(t, strings.to_string(b), "model             [#####-----] 5")
}

@(test)
test_write_bar_clamps_and_handles_zero :: proc(t: ^testing.T) {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)

    // value above max must never overflow the bar width
    term.write_bar(&b, "big", 20, 10, 10)
    testing.expect_value(t, strings.to_string(b), "big               [##########] 20")

    // zero / negative value paints an empty bar
    strings.builder_reset(&b)
    term.write_bar(&b, "zero", 0, 10, 10)
    testing.expect_value(t, strings.to_string(b), "zero              [----------] 0")

    // non-positive max or width paints an empty bar
    strings.builder_reset(&b)
    term.write_bar(&b, "nomax", 5, 0, 4)
    testing.expect_value(t, strings.to_string(b), "nomax             [----] 5")

    strings.builder_reset(&b)
    term.write_bar(&b, "nowidth", 5, 10, 0)
    testing.expect_value(t, strings.to_string(b), "nowidth           [] 5")
}

@(test)
test_write_stats_scales_to_largest_value :: proc(t: ^testing.T) {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)

    term.write_stats(&b, []term.Stat{
        {label = "parse", value = 10},
        {label = "generate", value = 5},
    }, 10)
    testing.expect_value(t,
        strings.to_string(b),
        "parse             [##########] 10\ngenerate          [#####-----] 5\n")
}
