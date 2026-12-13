package validator

import "../parser"
import "core:fmt"
import "core:strings"
import "core:unicode"

// Diagnostic strings are literals or allocated from context.temp_allocator.
// Callers own and delete only the returned dynamic RuleViolation slice.
RuleViolation :: struct {
    id:      string,
    path:    string,
    message: string,
}

ALLOWED_TYPES := []string{"column", "row", "text", "button", "input", "image", "spacer"}
KNOWN_STATES := []string{"loading", "content", "error"}
JAVA_KEYWORDS := []string{
    "abstract", "assert", "boolean", "break", "byte", "case", "catch", "char",
    "class", "const", "continue", "default", "do", "double", "else", "enum",
    "extends", "final", "finally", "float", "for", "goto", "if", "implements",
    "import", "instanceof", "int", "interface", "long", "native", "new",
    "package", "private", "protected", "public", "return", "short", "static",
    "strictfp", "super", "switch", "synchronized", "this", "throw", "throws",
    "transient", "try", "void", "volatile", "while",
}

validate :: proc(model: parser.AppModel) -> [dynamic]RuleViolation {
    violations: [dynamic]RuleViolation

    if model.schema_version < 1 || model.schema_version > 2 {
        append(&violations, RuleViolation{
            id = "V010", path = "$.schemaVersion",
            message = fmt.tprintf("unsupported schemaVersion %d (supported: 1 and 2)", model.schema_version),
        })
    }

    // V004: Android application identity.
    if strings.trim_space(model.app.name) == "" {
        append(&violations, RuleViolation{
            id = "V004", path = "$.app.name", message = "app name must not be empty",
        })
    }
    if !is_valid_package(model.app.pckg) {
        append(&violations, RuleViolation{
            id = "V004", path = "$.app.package",
            message = fmt.tprintf("invalid Java application id \"%s\"", model.app.pckg),
        })
    }

    // V007: SDK compatibility. Odin's Android target has a higher floor than
    // Java/XML, so the runtime-specific check is kept explicit below.
    if model.app.min_sdk < 21 || model.app.min_sdk > 100 {
        append(&violations, RuleViolation{
            id = "V007", path = "$.app.minSdk",
            message = fmt.tprintf("minSdk %d is outside the supported range 21..100", model.app.min_sdk),
        })
    }
    if model.app.target_sdk < model.app.min_sdk || model.app.target_sdk > 100 {
        append(&violations, RuleViolation{
            id = "V007", path = "$.app.targetSdk",
            message = "targetSdk must be at least minSdk and no greater than 100",
        })
    }
    if model.app.compile_sdk < model.app.target_sdk || model.app.compile_sdk > 100 {
        append(&violations, RuleViolation{
            id = "V007", path = "$.app.compileSdk",
            message = "compileSdk must be at least targetSdk and no greater than 100",
        })
    }

    // V010: selectable host/runtime path and Android metadata.
    mode := model.app.runtime_mode
    if mode != parser.RUNTIME_JAVA_XML && mode != parser.RUNTIME_JAVA_XML_ODIN_JNI && mode != parser.RUNTIME_ODIN_NATIVE {
        append(&violations, RuleViolation{
            id = "V010", path = "$.app.runtime",
            message = fmt.tprintf("unknown runtime \"%s\" (use java_xml, java_xml_odin_jni, or odin_native_activity)", mode),
        })
    }
    if (mode == parser.RUNTIME_JAVA_XML_ODIN_JNI || mode == parser.RUNTIME_ODIN_NATIVE) && model.app.min_sdk < 29 {
        append(&violations, RuleViolation{
            id = "V010", path = "$.app.minSdk",
            message = "Odin's Android target requires minSdk 29 or higher",
        })
    }
    if model.app.version_code < 1 || model.app.version_code > 2100000000 {
        append(&violations, RuleViolation{
            id = "V010", path = "$.app.versionCode",
            message = "versionCode must be between 1 and 2100000000",
        })
    }
    if strings.trim_space(model.app.version_name) == "" {
        append(&violations, RuleViolation{
            id = "V010", path = "$.app.versionName",
            message = "versionName must not be empty",
        })
    }
    if model.app.icon != "" && !is_android_resource_reference(model.app.icon) {
        append(&violations, RuleViolation{
            id = "V010", path = "$.app.icon",
            message = "icon must be an Android resource reference such as @mipmap/ic_launcher",
        })
    }
    if !is_supported_orientation(model.app.orientation) {
        append(&violations, RuleViolation{
            id = "V010", path = "$.app.orientation",
            message = fmt.tprintf("unsupported screen orientation \"%s\"", model.app.orientation),
        })
    }
    for permission, index in model.app.permissions {
        if !is_valid_permission(permission) {
            append(&violations, RuleViolation{
                id = "V010", path = fmt.tprintf("$.app.permissions[%d]", index),
                message = fmt.tprintf("invalid Android permission name \"%s\"", permission),
            })
        }
    }

    seen_asset_targets: map[string]bool
    defer delete(seen_asset_targets)
    for asset, index in model.app.assets {
        path := fmt.tprintf("$.app.assets[%d]", index)
        if asset.kind != "asset" && asset.kind != "resource" && asset.kind != "icon" {
            append(&violations, RuleViolation{
                id = "V013", path = strings.concatenate({path, ".kind"}, context.temp_allocator),
                message = fmt.tprintf("unknown asset kind \"%s\" (use asset, resource, or icon)", asset.kind),
            })
        }
        if !is_safe_relative_path(asset.source) {
            append(&violations, RuleViolation{
                id = "V013", path = strings.concatenate({path, ".source"}, context.temp_allocator),
                message = "asset source must be a non-empty, project-relative path using forward slashes and no '..' segments",
            })
        }
        if asset.kind == "icon" && !has_file_extension(asset.source) {
            append(&violations, RuleViolation{
                id = "V013", path = strings.concatenate({path, ".source"}, context.temp_allocator),
                message = "icon source must include a filename extension",
            })
        }
        target := asset.target
        if target == "" do target = default_asset_target(asset)
        if !is_safe_relative_path(target) {
            append(&violations, RuleViolation{
                id = "V013", path = strings.concatenate({path, ".target"}, context.temp_allocator),
                message = "asset target must be a safe project-relative path",
            })
        } else {
            allowed_target := false
            if asset.kind == "asset" do allowed_target = strings.has_prefix(target, "app/src/main/assets/")
            if asset.kind == "resource" do allowed_target = strings.has_prefix(target, "resources/res/")
            if asset.kind == "icon" do allowed_target = strings.has_prefix(target, "resources/res/mipmap-")
            if !allowed_target {
                append(&violations, RuleViolation{
                    id = "V013", path = strings.concatenate({path, ".target"}, context.temp_allocator),
                    message = "asset targets must stay under app/src/main/assets, resources/res, or resources/res/mipmap-* according to kind",
                })
            }
            if seen_asset_targets[target] {
                append(&violations, RuleViolation{
                    id = "V013", path = strings.concatenate({path, ".target"}, context.temp_allocator),
                    message = fmt.tprintf("multiple assets target the same path \"%s\"", target),
                })
            }
            seen_asset_targets[target] = true
        }
    }

    if mode == parser.RUNTIME_ODIN_NATIVE {
        if len(model.screens) != 0 {
            append(&violations, RuleViolation{
                id = "V010", path = "$.screens",
                message = "odin_native_activity owns its UI through the NativeActivity window; remove XML screens for this runtime",
            })
        }
        return violations
    }

    // XML runtimes need one screen to become the launcher activity.
    if len(model.screens) == 0 {
        append(&violations, RuleViolation{
            id = "V005", path = "$.screens", message = "XML runtimes require at least one screen",
        })
    }

    seen_screen_ids: map[string]bool
    defer delete(seen_screen_ids)
    for screen, screen_index in model.screens {
        screen_path := fmt.tprintf("$.screens[%d]", screen_index)
        if screen.id == "" {
            append(&violations, RuleViolation{
                id = "V005", path = strings.concatenate({screen_path, ".id"}, context.temp_allocator), message = "screen id must not be empty",
            })
        } else {
            if !is_valid_resource_id(screen.id) {
                append(&violations, RuleViolation{
                    id = "V005", path = strings.concatenate({screen_path, ".id"}, context.temp_allocator),
                    message = fmt.tprintf("screen id \"%s\" is not a lowercase Android resource / class name", screen.id),
                })
            }
            if seen_screen_ids[screen.id] {
                append(&violations, RuleViolation{
                    id = "V005", path = strings.concatenate({screen_path, ".id"}, context.temp_allocator),
                    message = fmt.tprintf("duplicate screen id \"%s\"", screen.id),
                })
            }
            seen_screen_ids[screen.id] = true
        }

        if screen.layout.type != "column" && screen.layout.type != "row" {
            append(&violations, RuleViolation{
                id = "V003", path = strings.concatenate({screen_path, ".layout.type"}, context.temp_allocator),
                message = fmt.tprintf("layout type must be column or row, got \"%s\"", screen.layout.type),
            })
        }
        if screen.states_declared {
            if len(screen.states) == 0 {
                append(&violations, RuleViolation{
                    id = "V006", path = strings.concatenate({screen_path, ".states"}, context.temp_allocator),
                    message = "states was declared but is empty",
                })
            }
            has_content := false
            seen_states: map[string]bool
            defer delete(seen_states)
            for state in screen.states {
                if state == "content" do has_content = true
                if !is_known_state(state) {
                    append(&violations, RuleViolation{
                        id = "V006", path = strings.concatenate({screen_path, ".states"}, context.temp_allocator),
                        message = fmt.tprintf("unknown screen state \"%s\"", state),
                    })
                }
                if seen_states[state] {
                    append(&violations, RuleViolation{
                        id = "V006", path = strings.concatenate({screen_path, ".states"}, context.temp_allocator),
                        message = fmt.tprintf("duplicate screen state \"%s\"", state),
                    })
                }
                seen_states[state] = true
            }
            if len(screen.states) > 0 && !has_content {
                append(&violations, RuleViolation{
                    id = "V006", path = strings.concatenate({screen_path, ".states"}, context.temp_allocator),
                    message = "states must include content",
                })
            }
        }

        seen_ids: map[string]bool
        seen_handlers: map[string]bool
        defer delete(seen_ids)
        defer delete(seen_handlers)
        walk_widgets(&violations, screen.layout.children[:], strings.concatenate({screen_path, ".layout"}, context.temp_allocator), screen.id, model, &seen_ids, &seen_handlers)
    }

    return violations
}

@(private)
walk_widgets :: proc(
    violations: ^[dynamic]RuleViolation,
    widgets: []parser.Widget,
    parent_path: string,
    screen_id: string,
    model: parser.AppModel,
    seen_ids: ^map[string]bool,
    seen_handlers: ^map[string]bool,
) {
    for widget, index in widgets {
        path := fmt.tprintf("%s.children[%d]", parent_path, index)

        // V003: a widget tag must have an implemented XML template.
        if !is_allowed_type(widget.type) {
            append(violations, RuleViolation{
                id = "V003", path = strings.concatenate({path, ".type"}, context.temp_allocator),
                message = fmt.tprintf("unknown widget type \"%s\"", widget.type),
            })
        }
        if len(widget.children) > 0 && widget.type != "column" && widget.type != "row" {
            append(violations, RuleViolation{
                id = "V012", path = strings.concatenate({path, ".children"}, context.temp_allocator),
                message = "only column and row widgets can contain children",
            })
        }

        // V001, V008, V009: generated ids are shared by XML and Java.
        if widget.id != "" {
            if !is_valid_resource_id(widget.id) {
                append(violations, RuleViolation{
                    id = "V008", path = strings.concatenate({path, ".id"}, context.temp_allocator),
                    message = fmt.tprintf("id \"%s\" must match [a-z][a-z0-9_]*", widget.id),
                })
            }
            if is_java_keyword(widget.id) {
                append(violations, RuleViolation{
                    id = "V009", path = strings.concatenate({path, ".id"}, context.temp_allocator),
                    message = fmt.tprintf("id \"%s\" is a Java keyword and cannot become a generated field", widget.id),
                })
            }
            if strings.has_prefix(widget.id, strings.concatenate({screen_id, "_state_"}, context.temp_allocator)) {
                append(violations, RuleViolation{
                    id = "V001", path = strings.concatenate({path, ".id"}, context.temp_allocator),
                    message = fmt.tprintf("id \"%s\" is reserved for generated state views", widget.id),
                })
            }
            if seen_ids^[widget.id] {
                append(violations, RuleViolation{
                    id = "V001", path = strings.concatenate({path, ".id"}, context.temp_allocator),
                    message = fmt.tprintf("duplicate view id \"%s\" within screen \"%s\"", widget.id, screen_id),
                })
            }
            seen_ids^[widget.id] = true
        }

        // V002: Java handlers are emitted once and attached from the same model node.
        if widget.on_click != "" {
            if !is_valid_java_identifier(widget.on_click) {
                append(violations, RuleViolation{
                    id = "V002", path = strings.concatenate({path, ".onClick"}, context.temp_allocator),
                    message = fmt.tprintf("onClick \"%s\" is not a valid Java identifier", widget.on_click),
                })
            }
            if widget.id == "" {
                append(violations, RuleViolation{
                    id = "V002", path = strings.concatenate({path, ".id"}, context.temp_allocator),
                    message = "a click handler requires a widget id",
                })
            }
            method_key := strings.concatenate({"on", capitalize_first(widget.on_click)}, context.temp_allocator)
            if seen_handlers^[method_key] {
                append(violations, RuleViolation{
                    id = "V002", path = strings.concatenate({path, ".onClick"}, context.temp_allocator),
                    message = fmt.tprintf("handler \"%s\" collides with another generated Java method", widget.on_click),
                })
            }
            seen_handlers^[method_key] = true
        }

        // V011: model navigation targets must exist before Activities are generated.
        if widget.navigate_to != "" {
            if widget.on_click != "" {
                append(violations, RuleViolation{
                    id = "V011", path = strings.concatenate({path, ".navigateTo"}, context.temp_allocator),
                    message = "use either onClick or navigateTo on a widget, not both",
                })
            }
            if widget.id == "" {
                append(violations, RuleViolation{
                    id = "V011", path = strings.concatenate({path, ".id"}, context.temp_allocator),
                    message = "a navigation action requires a widget id",
                })
            }
            if !has_screen(model, widget.navigate_to) {
                append(violations, RuleViolation{
                    id = "V011", path = strings.concatenate({path, ".navigateTo"}, context.temp_allocator),
                    message = fmt.tprintf("unknown destination screen \"%s\"", widget.navigate_to),
                })
            }
        }

        if widget.type == "image" && widget.src != "" && !is_android_resource_reference(widget.src) {
            append(violations, RuleViolation{
                id = "V012", path = strings.concatenate({path, ".src"}, context.temp_allocator),
                message = "image src must be a drawable resource such as @drawable/logo",
            })
        }
        if widget.type != "image" && widget.src != "" {
            append(violations, RuleViolation{
                id = "V012", path = strings.concatenate({path, ".src"}, context.temp_allocator),
                message = "src is only supported on image widgets",
            })
        }
        if !is_valid_dimension(widget.width, true) {
            append(violations, RuleViolation{
                id = "V012", path = strings.concatenate({path, ".width"}, context.temp_allocator),
                message = "width must be match_parent, wrap_content, or a non-negative dp value",
            })
        }
        if !is_valid_dimension(widget.height, true) {
            append(violations, RuleViolation{
                id = "V012", path = strings.concatenate({path, ".height"}, context.temp_allocator),
                message = "height must be match_parent, wrap_content, or a non-negative dp value",
            })
        }
        if !is_valid_dimension(widget.margin, false) {
            append(violations, RuleViolation{
                id = "V012", path = strings.concatenate({path, ".margin"}, context.temp_allocator),
                message = "margin must be a non-negative dp value, e.g. 8dp",
            })
        }
        if !is_valid_dimension(widget.padding, false) {
            append(violations, RuleViolation{
                id = "V012", path = strings.concatenate({path, ".padding"}, context.temp_allocator),
                message = "padding must be a non-negative dp value, e.g. 8dp",
            })
        }

        if len(widget.children) > 0 {
            walk_widgets(violations, widget.children[:], path, screen_id, model, seen_ids, seen_handlers)
        }
    }
}

@(private)
has_screen :: proc(model: parser.AppModel, id: string) -> bool {
    for screen in model.screens {
        if screen.id == id do return true
    }
    return false
}

@(private)
is_allowed_type :: proc(widget_type: string) -> bool {
    for candidate in ALLOWED_TYPES {
        if candidate == widget_type do return true
    }
    return false
}

@(private)
is_known_state :: proc(state: string) -> bool {
    for candidate in KNOWN_STATES {
        if candidate == state do return true
    }
    return false
}

@(private)
is_java_keyword :: proc(value: string) -> bool {
    for keyword in JAVA_KEYWORDS {
        if keyword == value do return true
    }
    return false
}

@(private)
is_valid_resource_id :: proc(value: string) -> bool {
    if len(value) == 0 || value[0] < 'a' || value[0] > 'z' do return false
    for char in value {
        if !((char >= 'a' && char <= 'z') || (char >= '0' && char <= '9') || char == '_') {
            return false
        }
    }
    return true
}

@(private)
is_valid_java_identifier :: proc(value: string) -> bool {
    if len(value) == 0 || is_java_keyword(value) do return false
    first := value[0]
    if !((first >= 'a' && first <= 'z') || (first >= 'A' && first <= 'Z') || first == '_' || first == '$') {
        return false
    }
    for char in value[1:] {
        if !((char >= 'a' && char <= 'z') || (char >= 'A' && char <= 'Z') || (char >= '0' && char <= '9') || char == '_' || char == '$') {
            return false
        }
    }
    return true
}

@(private)
is_valid_package :: proc(value: string) -> bool {
    if len(value) == 0 do return false
    parts := strings.split(value, ".")
    defer delete(parts)
    if len(parts) < 2 do return false
    for part in parts {
        if !is_valid_java_identifier(part) do return false
    }
    return true
}

@(private)
is_valid_dimension :: proc(value: string, allow_match: bool) -> bool {
    if value == "" do return true
    if allow_match && (value == "match_parent" || value == "wrap_content") do return true
    if len(value) <= 2 || !strings.has_suffix(value, "dp") do return false
    number := value[:len(value)-2]
    if len(number) == 0 do return false
    for char in number {
        if char < '0' || char > '9' do return false
    }
    return true
}

@(private)
is_android_resource_reference :: proc(value: string) -> bool {
    if !strings.has_prefix(value, "@drawable/") && !strings.has_prefix(value, "@mipmap/") do return false
    name := value[strings.index_byte(value, '/')+1:]
    return is_valid_resource_id(name)
}

@(private)
is_valid_permission :: proc(value: string) -> bool {
    if len(value) == 0 do return false
    has_dot := false
    for char in value {
        if char == '.' {
            has_dot = true
        } else if !((char >= 'a' && char <= 'z') || (char >= 'A' && char <= 'Z') || (char >= '0' && char <= '9') || char == '_') {
            return false
        }
    }
    return has_dot
}

@(private)
is_supported_orientation :: proc(value: string) -> bool {
    return value == "unspecified" || value == "portrait" || value == "landscape" ||
           value == "sensor" || value == "fullSensor" || value == "user" ||
           value == "behind" || value == "nosensor"
}

@(private)
default_asset_target :: proc(asset: parser.Asset) -> string {
    name := asset.source
    for index := len(name)-1; index >= 0; index -= 1 {
        if name[index] == '/' {
            name = name[index+1:]
            break
        }
    }
    switch asset.kind {
    case "asset":   return fmt.tprintf("app/src/main/assets/%s", name)
    case "resource": return fmt.tprintf("resources/res/drawable-nodpi/%s", name)
    case "icon":
        extension := ""
        for index := len(name)-1; index >= 0; index -= 1 {
            if name[index] == '.' {
                extension = name[index:]
                break
            }
        }
        return strings.concatenate({"resources/res/mipmap-hdpi/ic_launcher", extension}, context.temp_allocator)
    }
    return ""
}

@(private)
is_safe_relative_path :: proc(value: string) -> bool {
    if len(value) == 0 || strings.has_prefix(value, "/") || strings.has_prefix(value, "\\") || strings.contains(value, "\\") || strings.contains(value, ":") {
        return false
    }
    parts := strings.split(value, "/")
    defer delete(parts)
    for part in parts {
        if part == "" || part == "." || part == ".." do return false
    }
    return true
}

@(private)
has_file_extension :: proc(path: string) -> bool {
    for index := len(path)-1; index >= 0; index -= 1 {
        if path[index] == '/' do return false
        if path[index] == '.' do return index < len(path)-1
    }
    return false
}

@(private)
capitalize_first :: proc(value: string) -> string {
    if len(value) == 0 do return ""
    result: strings.Builder
    strings.builder_init(&result)
    defer strings.builder_destroy(&result)
    first := true
    for character in value {
        if first {
            strings.write_rune(&result, unicode.to_upper(character))
            first = false
        } else {
            strings.write_rune(&result, character)
        }
    }
    return strings.clone(strings.to_string(result), context.temp_allocator)
}
