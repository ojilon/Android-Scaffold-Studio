package term

import "core:strings"

// First slice: ASCII/byte width. Callers pass plain text, not ANSI-colored text
// Not run- or ANSI-aware yet
visible_width :: proc(text: string) -> int {
    return len(text)
}

// Write text, then spaced until `width` columns.
// If text is already atleast `width`, write it unchanged.
// width <= 0 writes nothing.
write_padded :: proc(b: ^strings.Builder, text: string, width: int) {
    if width <= 0 {
        return
    }

    strings.write_string(b, text)
    pad := width - visible_width(text)
    if pad > 0 {
        for _ in 0..< pad {
            strings.write_byte(b, ' ')
        }
    }
}

// Write spaces, then text, until `width` columns.
// If text is already atleast `width`, write it unchanged.
// width <= 0 writes nothing.
write_padded_left :: proc(b: ^strings.Builder, text: string, width: int) {
    if width <= 0 {
        return
    }

    pad := width - visible_width(text)
    if pad > 0 {
        for _ in 0..< pad {
            strings.write_byte(b, ' ')
        }
    }
    strings.write_string(b, text)
}

// Write at most `width` coumns. If truncated, the last columns is '~'
// width <= 0 writes nothing.
write_truncate :: proc(b: ^strings.Builder, text: string, width: int) {
    if width <= 0 {
        return
    }

    w := visible_width(text)
    if w <= width {
        strings.write_string(b, text)
        return
    }

    // Need room for the `~` marker
    if width == 1 {
        strings.write_byte(b, '~')
        return
    }

    // Write the first (width - 1) bytes, then '~'
    strings.write_string(b, text[:width-1])
    strings.write_byte(b, '~')    
}

// Exactly `width` columns: truncate or pad.
// width <= 0 writes nothing.
write_fitted :: proc(b: ^strings.Builder, text: string, width: int) {
    if width <= 0 do return

    w := visible_width(text)
    if w > width {
        write_truncate(b, text, width)
    } else {
        write_padded(b, text, width)
    }
}

// '-' repeated `width` times. width <= 0 writes nothing.
write_rule :: proc(b: ^strings.Builder, width: int) {
    if width <= 0 do return
    for _ in 0..<width {
        strings.write_byte(b, '-')
    }
}