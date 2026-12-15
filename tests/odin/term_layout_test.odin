package asstudio_tests

import "../../src/term"
import "core:strings"
import "core:testing"

@(test)
test_write_rule :: proc(t: ^testing.T) {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)

    term.write_rule(&b, 4)
    testing.expect_value(t, strings.to_string(b), "----")

    // zero / negative must write nothing
    strings.builder_reset(&b)
    term.write_rule(&b, 0)
    testing.expect_value(t, strings.to_string(b), "")

    strings.builder_reset(&b)
    term.write_rule(&b, -3)
    testing.expect_value(t, strings.to_string(b), "")
}

@(test)
test_write_padded :: proc(t: ^testing.T) {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)

    // short → pad
    term.write_padded(&b, "hi", 5)
    testing.expect_value(t, strings.to_string(b), "hi   ")

    // exact → unchanged
    strings.builder_reset(&b)
    term.write_padded(&b, "hello", 5)
    testing.expect_value(t, strings.to_string(b), "hello")

    // longer → still never truncates
    strings.builder_reset(&b)
    term.write_padded(&b, "abcdef", 4)
    testing.expect_value(t, strings.to_string(b), "abcdef")

    // width <= 0
    strings.builder_reset(&b)
    term.write_padded(&b, "x", 0)
    testing.expect_value(t, strings.to_string(b), "")
}

@(test)
test_write_padded_left :: proc(t: ^testing.T) {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)

    term.write_padded_left(&b, "hi", 5)
    testing.expect_value(t, strings.to_string(b), "   hi")

    strings.builder_reset(&b)
    term.write_padded_left(&b, "hello", 5)
    testing.expect_value(t, strings.to_string(b), "hello")

    strings.builder_reset(&b)
    term.write_padded_left(&b, "abcdef", 4)
    testing.expect_value(t, strings.to_string(b), "abcdef")
}

@(test)
test_write_truncate :: proc(t: ^testing.T) {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)

    // short → unchanged
    term.write_truncate(&b, "abc", 4)
    testing.expect_value(t, strings.to_string(b), "abc")

    // needs marker
    strings.builder_reset(&b)
    term.write_truncate(&b, "abcdef", 4)
    testing.expect_value(t, strings.to_string(b), "abc~")

    // width 1 → just the marker
    strings.builder_reset(&b)
    term.write_truncate(&b, "abcdef", 1)
    testing.expect_value(t, strings.to_string(b), "~")

    // width <= 0
    strings.builder_reset(&b)
    term.write_truncate(&b, "x", 0)
    testing.expect_value(t, strings.to_string(b), "")
}

@(test)
test_write_fitted :: proc(t: ^testing.T) {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)

    // pad
    term.write_fitted(&b, "ok", 5)
    testing.expect_value(t, strings.to_string(b), "ok   ")

    // truncate
    strings.builder_reset(&b)
    term.write_fitted(&b, "abcdef", 4)
    testing.expect_value(t, strings.to_string(b), "abc~")

    // exact
    strings.builder_reset(&b)
    term.write_fitted(&b, "abcd", 4)
    testing.expect_value(t, strings.to_string(b), "abcd")
}

@(test)
test_visible_width :: proc(t: ^testing.T) {
    testing.expect_value(t, term.visible_width(""), 0)
    testing.expect_value(t, term.visible_width("abc"), 3)
    testing.expect_value(t, term.visible_width("hello"), 5)
}