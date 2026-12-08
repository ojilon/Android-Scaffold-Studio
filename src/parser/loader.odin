package parser

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strings"

LoadError :: struct {
    path:    string,
    message: string,
}

load_from_file :: proc(path: string) -> (AppModel, LoadError, bool) {
    data, read_err := os.read_entire_file(path, context.allocator)
    if read_err != nil {
        return {}, LoadError{path = path, message = fmt.tprintf("could not read model: %v", read_err)}, false
    }
    defer delete(data)
    return load_from_bytes(data)
}

load_from_bytes :: proc(data: []byte) -> (AppModel, LoadError, bool) {
    value, parse_err := json.parse(data, .JSON5, true)
    if parse_err != nil {
        return {}, LoadError{path = "$", message = fmt.tprintf("JSON parse error: %v", parse_err)}, false
    }
    defer json.destroy_value(value)

    root, is_object := value.(json.Object)
    if !is_object {
        return {}, LoadError{path = "$", message = "model root must be an object"}, false
    }

    model: AppModel
    model.schema_version = 1
    model.app = load_app({})
    if schema_value, found := root["schemaVersion"]; found {
        if schema, ok := schema_value.(json.Integer); ok {
            model.schema_version = int(schema)
        }
    }

    if app_value, found := root["app"]; found {
        if app_object, ok := app_value.(json.Object); ok {
            destroy_app(&model.app)
            model.app = load_app(app_object)
        }
    }
    if model.app.runtime_mode == "" {
        model.app.runtime_mode = strings.clone(RUNTIME_JAVA_XML)
    }

    if screens_value, found := root["screens"]; found {
        if screens, ok := screens_value.(json.Array); ok {
            for index, item in screens {
                if screen_object, ok := item.(json.Object); ok {
                    append(&model.screens, load_screen(screen_object))
                } else {
                    destroy_model(&model)
                    return {}, LoadError{
                        path = fmt.tprintf("$.screens[%d]", index),
                        message = "screen entry must be an object",
                    }, false
                }
            }
        }
    }

    return model, {}, true
}

@(private)
load_app :: proc(object: json.Object) -> App {
    app: App
    app.runtime_mode = strings.clone(RUNTIME_JAVA_XML)
    app.version_code = 1
    app.version_name = strings.clone("1.0")
    app.min_sdk = 26
    app.target_sdk = 34
    app.compile_sdk = 36
    app.orientation = strings.clone("unspecified")

    app.name = json_string(object, "name")
    app.pckg = json_string(object, "package")
    if runtime_mode := json_string(object, "runtime"); runtime_mode != "" {
        delete(app.runtime_mode)
        app.runtime_mode = runtime_mode
    }
    if app.runtime_mode == RUNTIME_JAVA_XML_ODIN_JNI || app.runtime_mode == RUNTIME_ODIN_NATIVE {
        app.min_sdk = 29
    }
    if version_name := json_string(object, "versionName"); version_name != "" {
        delete(app.version_name)
        app.version_name = version_name
    }
    if icon := json_string(object, "icon"); icon != "" {
        app.icon = icon
    }
    if icon_source := json_string(object, "iconSource"); icon_source != "" {
        app.icon_source = icon_source
        if app.icon == "" do app.icon = strings.clone("@mipmap/ic_launcher")
    }
    if orientation := json_string(object, "orientation"); orientation != "" {
        delete(app.orientation)
        app.orientation = orientation
    }

    if value, found := object["versionCode"]; found {
        if integer, ok := value.(json.Integer); ok do app.version_code = int(integer)
    }
    if value, found := object["minSdk"]; found {
        if integer, ok := value.(json.Integer); ok do app.min_sdk = int(integer)
    }
    if value, found := object["targetSdk"]; found {
        if integer, ok := value.(json.Integer); ok do app.target_sdk = int(integer)
    }
    if value, found := object["compileSdk"]; found {
        if integer, ok := value.(json.Integer); ok do app.compile_sdk = int(integer)
    }
    if permissions_value, found := object["permissions"]; found {
        if permissions, ok := permissions_value.(json.Array); ok {
            for permission in permissions {
                if text, ok := permission.(json.String); ok {
                    append(&app.permissions, strings.clone(text))
                }
            }
        }
    }
    if assets_value, found := object["assets"]; found {
        if assets, ok := assets_value.(json.Array); ok {
            for asset_value in assets {
                if asset_object, ok := asset_value.(json.Object); ok {
                    asset: Asset
                    asset.kind = json_string(asset_object, "kind")
                    if asset.kind == "" do asset.kind = strings.clone("asset")
                    asset.source = json_string(asset_object, "source")
                    asset.target = json_string(asset_object, "target")
                    append(&app.assets, asset)
                }
            }
        }
    }
    if app.icon_source != "" {
        append(&app.assets, Asset{
            kind = strings.clone("icon"),
            source = strings.clone(app.icon_source),
        })
    }
    if app.icon == "" {
        for asset in app.assets {
            if asset.kind == "icon" {
                app.icon = strings.clone("@mipmap/ic_launcher")
                break
            }
        }
    }
    return app
}

@(private)
load_screen :: proc(object: json.Object) -> Screen {
    screen: Screen
    screen.id = json_string(object, "id")

    if states_value, found := object["states"]; found {
        screen.states_declared = true
        if states, ok := states_value.(json.Array); ok {
            for state in states {
                if text, ok := state.(json.String); ok {
                    append(&screen.states, strings.clone(text))
                }
            }
        }
    }

    if layout_value, found := object["layout"]; found {
        if layout_object, ok := layout_value.(json.Object); ok {
            screen.layout = load_layout(layout_object)
        }
    }
    return screen
}

@(private)
load_layout :: proc(object: json.Object) -> Layout {
    layout: Layout
    layout.type = json_string(object, "type")
    if children_value, found := object["children"]; found {
        if children, ok := children_value.(json.Array); ok {
            for child in children {
                if child_object, ok := child.(json.Object); ok {
                    append(&layout.children, load_widget(child_object))
                }
            }
        }
    }
    return layout
}

@(private)
load_widget :: proc(object: json.Object) -> Widget {
    widget: Widget
    widget.type = json_string(object, "type")
    widget.id = json_string(object, "id")
    widget.width = json_string(object, "width")
    widget.height = json_string(object, "height")
    widget.margin = json_string(object, "margin")
    widget.padding = json_string(object, "padding")
    widget.text = json_string(object, "text")
    widget.src = json_string(object, "src")
    widget.on_click = json_string(object, "onClick")
    widget.navigate_to = json_string(object, "navigateTo")

    if children_value, found := object["children"]; found {
        if children, ok := children_value.(json.Array); ok {
            for child in children {
                if child_object, ok := child.(json.Object); ok {
                    append(&widget.children, load_widget(child_object))
                }
            }
        }
    }
    return widget
}

@(private)
json_string :: proc(object: json.Object, key: string) -> string {
    if value, found := object[key]; found {
        if text, ok := value.(json.String); ok {
            return strings.clone(text)
        }
    }
    return ""
}
