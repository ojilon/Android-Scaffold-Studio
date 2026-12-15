package term

import "core:strings"
import "core:terminal/ansi"

// Style is a semantic role, not a raw color. Renderers ask for a role and the
// console decides whether to emit ANSI.
Style :: enum {
    Default,
    Title,
    Muted,
    Accent,
    Ok,
    Warn,
    Fail,
    Command,
    Path,
}

// style_code returns the SGR parameters for a style. It returns "" for
// Default so callers can skip painting entirely.
style_code :: proc(style: Style) -> string {
    switch style {
    case .Default: return ""
    case .Title:   return ansi.BOLD + ";" + ansi.FG_CYAN
    case .Muted:   return ansi.FG_BRIGHT_BLACK
    case .Accent:  return ansi.FG_BLUE
    case .Ok:      return ansi.FG_GREEN
    case .Warn:    return ansi.FG_YELLOW
    case .Fail:    return ansi.FG_RED
    case .Command: return ansi.FG_MAGENTA
    case .Path:    return ansi.FG_CYAN
    }
    return ""
}

// paint wraps text in the style's ANSI sequence when color is enabled.
// The returned string is borrowed when color is off and temporary-allocator
// backed when color is on. Do not free it; write it before the next temp reset.
paint :: proc(c: ^Console, style: Style, text: string) -> string {
    if !c.color || style == .Default {
        return text
    }
    return ansi.color(text, style_code(style))
}

// write_styled_truncate writes `text` painted with `style`, truncated to
// `width` columns. Truncation happens before styling so ANSI bytes are never
// counted as visible columns or cut in half.
write_styled_truncate :: proc(b: ^strings.Builder, c: ^Console, style: Style, text: string, width: int) {
    if width <= 0 {
        return
    }

    tmp: strings.Builder
    strings.builder_init(&tmp)
    defer strings.builder_destroy(&tmp)

    write_truncate(&tmp, text, width)
    strings.write_string(b, paint(c, style, strings.to_string(tmp)))
}

// write_padded_style writes a styled segment and pads it to `width` visible
// columns. Measurement uses the plain text, so ANSI codes never distort the
// column count. It never truncates; use write_fitted first when width matters.
write_padded_style :: proc(b: ^strings.Builder, c: ^Console, style: Style, text: string, width: int) {
    if width <= 0 {
        return
    }

    if c.color && style != .Default {
        strings.write_string(b, ansi.color(text, style_code(style)))
    } else {
        strings.write_string(b, text)
    }

    pad := width - visible_width(text)
    if pad > 0 {
        for _ in 0..<pad {
            strings.write_byte(b, ' ')
        }
    }
}
