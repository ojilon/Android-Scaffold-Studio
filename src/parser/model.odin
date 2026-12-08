package parser

// The versioned, UI-oriented application model. This is intentionally a data
// description: screens and widgets are model data; handwritten Java/Odin logic
// lives in the generated project beside, not inside, this structure.

RUNTIME_JAVA_XML          :: "java_xml"
RUNTIME_JAVA_XML_ODIN_JNI :: "java_xml_odin_jni"
RUNTIME_ODIN_NATIVE       :: "odin_native_activity"

Widget :: struct {
    type:        string, // column, row, text, button, input, image, spacer
    id:          string,
    width:       string,
    height:      string,
    margin:      string,
    padding:     string,
    text:        string,
    src:         string, // Android drawable reference, e.g. @drawable/logo
    on_click:    string, // Java handler name without the "on" prefix
    navigate_to: string, // destination screen id; generated as an Activity Intent
    children:    [dynamic]Widget,
}

Layout :: struct {
    type:     string, // column or row
    children: [dynamic]Widget,
}

Screen :: struct {
    id:              string,
    states:          [dynamic]string,
    states_declared: bool,
    layout:          Layout,
}

Asset :: struct {
    kind:   string, // asset, resource, icon
    source: string, // path relative to the model file
    target: string, // project-relative destination; empty selects a kind default
}

App :: struct {
    name:         string,
    pckg:         string, // JSON key: package
    runtime_mode: string,
    version_code: int,
    version_name: string,
    min_sdk:      int,
    target_sdk:   int,
    compile_sdk:  int,
    icon:         string, // Android resource reference, e.g. @mipmap/ic_launcher
    icon_source:  string, // optional model-relative image copied to resources/res/
    orientation:  string,
    permissions:  [dynamic]string,
    assets:       [dynamic]Asset,
}

AppModel :: struct {
    schema_version: int,
    app:            App,
    screens:        [dynamic]Screen,
}

destroy_widget :: proc(w: ^Widget) {
    for &child in w.children {
        destroy_widget(&child)
    }
    delete(w.children)
    delete(w.type)
    delete(w.id)
    delete(w.width)
    delete(w.height)
    delete(w.margin)
    delete(w.padding)
    delete(w.text)
    delete(w.src)
    delete(w.on_click)
    delete(w.navigate_to)
}

destroy_layout :: proc(layout: ^Layout) {
    for &child in layout.children {
        destroy_widget(&child)
    }
    delete(layout.children)
    delete(layout.type)
}

destroy_screen :: proc(screen: ^Screen) {
    delete(screen.id)
    for state in screen.states {
        delete(state)
    }
    delete(screen.states)
    destroy_layout(&screen.layout)
}

destroy_app :: proc(app: ^App) {
    delete(app.name)
    delete(app.pckg)
    delete(app.runtime_mode)
    delete(app.version_name)
    delete(app.icon)
    delete(app.icon_source)
    delete(app.orientation)
    for permission in app.permissions {
        delete(permission)
    }
    delete(app.permissions)
    for asset in app.assets {
        delete(asset.kind)
        delete(asset.source)
        delete(asset.target)
    }
    delete(app.assets)
}

destroy_model :: proc(model: ^AppModel) {
    for &screen in model.screens {
        destroy_screen(&screen)
    }
    delete(model.screens)
    destroy_app(&model.app)
}
