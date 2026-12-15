package term

import "core:fmt"
import "core:strings"

// write_relation writes `from --> to`. It is the small relationship primitive
// used by test traces and pipeline summaries.
write_relation :: proc(b: ^strings.Builder, from, to: string) {
    strings.write_string(b, from)
    strings.write_string(b, " --> ")
    strings.write_string(b, to)
}

// write_flow writes nodes joined by ` --> `.
write_flow :: proc(b: ^strings.Builder, nodes: []string) {
    for node, index in nodes {
        if index > 0 {
            strings.write_string(b, " --> ")
        }
        strings.write_string(b, node)
    }
}

// Stat is one labelled value for write_stats.
Stat :: struct {
    label: string,
    value: i64,
}

// write_bar writes a label, a fixed-width ASCII bar, and the value:
//
//   model.read        [##########----------] 42
//
// max_value <= 0 or bar_width <= 0 writes an empty bar.
write_bar :: proc(b: ^strings.Builder, label: string, value, max_value: i64, bar_width: int) {
    write_padded(b, label, 18)
    strings.write_string(b, "[")

    filled := 0
    if max_value > 0 && bar_width > 0 && value > 0 {
        filled = int((value * i64(bar_width)) / max_value)
        if filled > bar_width {
            filled = bar_width
        }
    }

    for _ in 0..<filled {
        strings.write_byte(b, '#')
    }
    for _ in 0..<(bar_width - filled) {
        strings.write_byte(b, '-')
    }

    strings.write_string(b, "]")
    fmt.sbprintf(b, " %d", value)
}

// write_stats writes one bar per stat, scaled to the largest value.
// Each line ends with a newline. It is a compact way to show stage timings,
// file counts, or test totals without pretending to be a plotting library.
write_stats :: proc(b: ^strings.Builder, stats: []Stat, bar_width := 20) {
    max_value: i64
    for stat in stats {
        if stat.value > max_value {
            max_value = stat.value
        }
    }

    for stat in stats {
        write_bar(b, stat.label, stat.value, max_value, bar_width)
        strings.write_byte(b, '\n')
    }
}
