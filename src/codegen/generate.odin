package codegen

import "../parser"
import "core:fmt"
import "core:path/filepath"
import "core:strings"
import "core:unicode"

GeneratedFile :: struct {
    path:       string,
    content:    string,
    user_owned: bool,
}

GenerationOptions :: struct {
    builder:                string,
    variant:                string,
    gradle_plugin_version:  string,
}

generate_all :: proc(model: parser.AppModel, templates_dir: string, options: GenerationOptions = {}) -> ([dynamic]GeneratedFile, string) {
    files: [dynamic]GeneratedFile
    effective_options := options
    if effective_options.builder == "" {
        effective_options.builder = "gradle"
        if model.app.runtime_mode == parser.RUNTIME_ODIN_NATIVE do effective_options.builder = "odin_bundle"
    }
    if effective_options.variant == "" do effective_options.variant = "debug"

    manifest, manifest_err := generate_manifest(model, templates_dir, effective_options.builder)
    if manifest_err != "" do return files, manifest_err
    add_file(&files, "app/src/main/AndroidManifest.xml", manifest, false)
    delete(manifest)

    escaped_app_name := xml_escape(model.app.name)
    strings_xml := fmt.tprintf(
        "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n<!-- asstudio:generated v2 DO NOT EDIT -->\n<resources>\n    <string name=\"app_name\">%s</string>\n</resources>\n",
        escaped_app_name,
    )
    add_file(&files, "app/src/main/res/values/strings.xml", strings_xml, false)

    styles_xml := "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n<!-- asstudio:generated v2 DO NOT EDIT -->\n<resources>\n    <style name=\"AppTheme\" parent=\"@android:style/Theme.Material.Light.NoActionBar\">\n        <item name=\"android:fontFamily\">sans</item>\n        <item name=\"android:colorAccent\">#6750A4</item>\n        <item name=\"android:windowLightStatusBar\">true</item>\n    </style>\n</resources>\n"
    add_file(&files, "app/src/main/res/values/styles.xml", styles_xml, false)

    if model.app.runtime_mode != parser.RUNTIME_ODIN_NATIVE {
        for screen in model.screens {
            layout_xml, layout_err := generate_layout_xml(screen, templates_dir)
            if layout_err != "" do return files, layout_err
            add_file(&files, fmt.tprintf("app/src/main/res/layout/%s.xml", screen.id), layout_xml, false)
            delete(layout_xml)

            base_java, base_err := generate_screen_base(model, screen, templates_dir)
            if base_err != "" do return files, base_err
            class_name := screen_class_name(screen.id)
            pkg_path := package_to_path(model.app.pckg)
            add_file(&files, fmt.tprintf("app/src/main/java/%s/%sScreenBase.java", pkg_path, class_name), base_java, false)
            delete(base_java)

            activity_java, activity_err := generate_activity(model, screen, templates_dir)
            if activity_err != "" do return files, activity_err
            add_file(&files, fmt.tprintf("app/src/main/java/%s/%sActivity.java", pkg_path, class_name), activity_java, true)
            delete(activity_java)
        }
    }

    if model.app.runtime_mode == parser.RUNTIME_JAVA_XML_ODIN_JNI {
        native_bridge, bridge_err := generate_native_bridge_java(model, templates_dir)
        if bridge_err != "" do return files, bridge_err
        add_file(&files, fmt.tprintf("app/src/main/java/%s/NativeBridge.java", package_to_path(model.app.pckg)), native_bridge, false)
        delete(native_bridge)

        jni_source, jni_err := generate_jni_bridge(model, templates_dir)
        if jni_err != "" do return files, jni_err
        add_file(&files, "native/bridge.odin", jni_source, false)
        delete(jni_source)

        logic_values := make(map[string]string)
        defer delete(logic_values)
        logic_values["package.odin"] = "engine"
        logic_source, logic_err := render_named_template(templates_dir, "odin/logic.odin.in", logic_values)
        if logic_err != "" do return files, logic_err
        add_file(&files, "native/logic.odin", logic_source, true)
        delete(logic_source)
    }

    if model.app.runtime_mode == parser.RUNTIME_ODIN_NATIVE {
        native_values := make(map[string]string)
        defer delete(native_values)
        native_source, native_err := render_named_template(templates_dir, "odin/native_activity_main.odin.in", native_values)
        if native_err != "" do return files, native_err
        add_file(&files, "native/main.odin", native_source, true)
        delete(native_source)
    }

    gradle_err := append_gradle_project(&files, model, templates_dir, effective_options)
    if gradle_err != "" do return files, gradle_err

    default_project_config := default_project_config_json(model, effective_options)
    add_file(&files, "asstudio.project.json", default_project_config, true)
    delete(default_project_config)

    project_readme := default_project_readme(model)
    add_file(&files, "README.md", project_readme, true)

    add_file(&files, ".gitignore", generated_gitignore(), false)
    add_file(&files, "app/src/main/assets/.gitkeep", "", false)
    add_file(&files, "app/src/main/lib/.gitkeep", "", false)
    add_file(&files, "assets/icons/.gitkeep", "", false)
    add_file(&files, "assets/images/.gitkeep", "", false)
    add_file(&files, "resources/res/drawable/.gitkeep", "", false)
    add_file(&files, "resources/res/mipmap-hdpi/.gitkeep", "", false)

    return files, ""
}

@(private)
add_file :: proc(files: ^[dynamic]GeneratedFile, path, content: string, user_owned: bool) {
    append(files, GeneratedFile{
        path = strings.clone(path),
        content = strings.clone(content),
        user_owned = user_owned,
    })
}

@(private)
generate_manifest :: proc(model: parser.AppModel, templates_dir, builder: string) -> (string, string) {
    activity_xml := ""
    if model.app.runtime_mode == parser.RUNTIME_ODIN_NATIVE {
        activity_class := "android.app.NativeActivity"
        if builder == "odin_bundle" do activity_class = "org.odin_lang.OdinActivity"
        activity_xml = strings.clone(fmt.tprintf(`        <activity
            android:name="%s"
            android:screenOrientation="%s"
            android:configChanges="orientation|screenSize|screenLayout|smallestScreenSize|keyboard|keyboardHidden|navigation|density|uiMode"
            android:exported="true">
            <meta-data android:name="android.app.lib_name" android:value="asstudio" />
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
`, activity_class, xml_escape(model.app.orientation)))
    } else {
        b: strings.Builder
        strings.builder_init(&b)
        defer strings.builder_destroy(&b)
        for screen, index in model.screens {
            class_name := screen_class_name(screen.id)
            if index == 0 {
                fmt.sbprintf(&b, `        <activity android:name=".%sActivity" android:screenOrientation="%s" android:exported="true">
`, class_name, xml_escape(model.app.orientation))
                strings.write_string(&b, "            <intent-filter>\n")
                strings.write_string(&b, "                <action android:name=\"android.intent.action.MAIN\" />\n")
                strings.write_string(&b, "                <category android:name=\"android.intent.category.LAUNCHER\" />\n")
                strings.write_string(&b, "            </intent-filter>\n")
                strings.write_string(&b, "        </activity>\n")
            } else {
                fmt.sbprintf(&b, `        <activity android:name=".%sActivity" android:screenOrientation="%s" android:exported="false" />
`, class_name, xml_escape(model.app.orientation))
            }
        }
        activity_xml = strings.clone(strings.to_string(b))
    }

    permissions_xml := strings.Builder{}
    strings.builder_init(&permissions_xml)
    defer strings.builder_destroy(&permissions_xml)
    for permission in model.app.permissions {
        fmt.sbprintf(&permissions_xml, "<uses-permission android:name=\"%s\" />\n", xml_escape(permission))
    }

    application_attrs := ""
    if model.app.runtime_mode == parser.RUNTIME_ODIN_NATIVE && builder == "odin_bundle" {
        // Odin's bundler injects org.odin_lang.OdinActivity into the APK.
        application_attrs = " android:hasCode=\"true\""
    }
    if model.app.icon != "" {
        application_attrs = strings.concatenate({application_attrs, " android:icon=\"", xml_escape(model.app.icon), "\""}, context.temp_allocator)
    }

    package_attribute := ""
    if builder == "odin_bundle" {
        escaped_package := xml_escape(model.app.pckg)
        package_attribute = fmt.tprintf(" package=\"%s\"", escaped_package)
    }

    values := make(map[string]string)
    defer delete(values)
    values["manifest.package.attribute"] = package_attribute
    values["manifest.permissions"] = strings.to_string(permissions_xml)
    values["manifest.activities"] = activity_xml
    values["application.attributes"] = application_attrs
    result, err := render_named_template(templates_dir, "android/AndroidManifest.xml.in", values)
    delete(activity_xml)
    return result, err
}

@(private)
generate_layout_xml :: proc(screen: parser.Screen, templates_dir: string) -> (string, string) {
    content: strings.Builder
    strings.builder_init(&content)
    defer strings.builder_destroy(&content)

    if len(screen.states) == 0 {
        write_root_layout(&content, screen.layout, 0, true)
    } else {
        strings.write_string(&content, `<FrameLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:layout_width="match_parent"
    android:layout_height="match_parent">
`)
        for state, index in screen.states {
            state_id := fmt.tprintf("%s_state_%s", screen.id, state)
            initial_visibility := ""
            if index != 0 do initial_visibility = `
        android:visibility="gone"`
            center := ""
            if state == "loading" || state == "error" do center = `
        android:gravity="center"`
            fmt.sbprintf(&content, `    <LinearLayout
        android:id="@+id/%s"
        android:layout_width="match_parent"
        android:layout_height="match_parent"
        android:orientation="vertical"%s%s>
`, state_id, center, initial_visibility)
            switch state {
            case "loading":
                strings.write_string(&content, `        <ProgressBar
            android:layout_width="wrap_content"
            android:layout_height="wrap_content" />
`)
            case "content":
                write_root_layout(&content, screen.layout, 2, false)
            case "error":
                fmt.sbprintf(&content, `        <TextView
            android:id="@+id/%s_state_error_message"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:text="Something went wrong" />
        <Button
            android:id="@+id/%s_state_error_retry"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:text="Retry" />
`, screen.id, screen.id)
            }
            strings.write_string(&content, "    </LinearLayout>\n")
        }
        strings.write_string(&content, "</FrameLayout>\n")
    }

    values := make(map[string]string)
    defer delete(values)
    values["layout.content"] = strings.to_string(content)
    return render_named_template(templates_dir, "xml/layout.xml.in", values)
}

@(private)
write_root_layout :: proc(builder: ^strings.Builder, layout: parser.Layout, indent: int, with_xmlns: bool) {
    pad := strings.repeat("    ", indent)
    defer delete(pad)
    orientation := "vertical"
    if layout.type == "row" do orientation = "horizontal"

    if with_xmlns {
        strings.write_string(builder, `<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
`)
    } else {
        strings.write_string(builder, strings.concatenate({pad, "<LinearLayout\n"}, context.temp_allocator))
    }
    strings.write_string(builder, strings.concatenate({pad, "    android:layout_width=\"match_parent\"\n"}, context.temp_allocator))
    strings.write_string(builder, strings.concatenate({pad, "    android:layout_height=\"match_parent\"\n"}, context.temp_allocator))
    strings.write_string(builder, strings.concatenate({pad, fmt.tprintf("    android:orientation=\"%s\">\n", orientation)}, context.temp_allocator))

    for widget in layout.children {
        write_widget(builder, widget, indent+1)
    }
    strings.write_string(builder, strings.concatenate({pad, "</LinearLayout>\n"}, context.temp_allocator))
}

@(private)
write_widget :: proc(builder: ^strings.Builder, widget: parser.Widget, indent: int) {
    pad := strings.repeat("    ", indent)
    defer delete(pad)

    tag := "View"
    switch widget.type {
    case "column", "row": tag = "LinearLayout"
    case "text":         tag = "TextView"
    case "button":       tag = "Button"
    case "input":        tag = "EditText"
    case "image":        tag = "ImageView"
    case "spacer":       tag = "Space"
    }

    fmt.sbprintf(builder, "%s<%s\n", pad, tag)
    if widget.id != "" do fmt.sbprintf(builder, "%s    android:id=\"@+id/%s\"\n", pad, xml_escape(widget.id))

    width := widget.width
    height := widget.height
    if width == "" {
        width = "wrap_content"
        if widget.type == "column" || widget.type == "row" do width = "match_parent"
    }
    if height == "" {
        height = "wrap_content"
    }
    fmt.sbprintf(builder, "%s    android:layout_width=\"%s\"\n", pad, xml_escape(width))
    fmt.sbprintf(builder, "%s    android:layout_height=\"%s\"", pad, xml_escape(height))
    if widget.type == "column" || widget.type == "row" {
        direction := "vertical"
        if widget.type == "row" do direction = "horizontal"
        fmt.sbprintf(builder, "\n%s    android:orientation=\"%s\"", pad, direction)
    }
    if widget.margin != "" do fmt.sbprintf(builder, "\n%s    android:layout_margin=\"%s\"", pad, xml_escape(widget.margin))
    if widget.padding != "" do fmt.sbprintf(builder, "\n%s    android:padding=\"%s\"", pad, xml_escape(widget.padding))

    text_attr := "text"
    if widget.type == "input" do text_attr = "hint"
    if widget.type == "image" do text_attr = "contentDescription"
    if widget.text != "" && widget.type != "image" {
        fmt.sbprintf(builder, "\n%s    android:%s=\"%s\"", pad, text_attr, xml_escape(widget.text))
    } else if widget.type == "image" && widget.text != "" {
        fmt.sbprintf(builder, "\n%s    android:contentDescription=\"%s\"", pad, xml_escape(widget.text))
    }
    if widget.type == "image" && widget.src != "" {
        fmt.sbprintf(builder, "\n%s    android:src=\"%s\"", pad, xml_escape(widget.src))
    }

    if len(widget.children) == 0 {
        strings.write_string(builder, " />\n")
        return
    }
    strings.write_string(builder, ">\n")
    for child in widget.children {
        write_widget(builder, child, indent+1)
    }
    fmt.sbprintf(builder, "%s</%s>\n", pad, tag)
}

@(private)
generate_screen_base :: proc(model: parser.AppModel, screen: parser.Screen, templates_dir: string) -> (string, string) {
    class_name := screen_class_name(screen.id)
    imports := `import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.view.View;
import android.widget.Button;
import android.widget.EditText;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.Space;
import android.widget.TextView;`

    fields: strings.Builder
    find_views: strings.Builder
    click_listeners: strings.Builder
    abstract_handlers: strings.Builder
    state_fields: strings.Builder
    state_find_views: strings.Builder
    state_methods: strings.Builder
    strings.builder_init(&fields)
    strings.builder_init(&find_views)
    strings.builder_init(&click_listeners)
    strings.builder_init(&abstract_handlers)
    strings.builder_init(&state_fields)
    strings.builder_init(&state_find_views)
    strings.builder_init(&state_methods)
    defer strings.builder_destroy(&fields)
    defer strings.builder_destroy(&find_views)
    defer strings.builder_destroy(&click_listeners)
    defer strings.builder_destroy(&abstract_handlers)
    defer strings.builder_destroy(&state_fields)
    defer strings.builder_destroy(&state_find_views)
    defer strings.builder_destroy(&state_methods)

    write_widget_fields(&fields, screen.layout.children[:], 1)
    write_widget_find_views(&find_views, screen.layout.children[:], 2)
    write_click_listeners(&click_listeners, screen.layout.children[:], 2)

    handlers: map[string]bool
    handler_order: [dynamic]string
    defer delete(handlers)
    defer delete(handler_order)
    collect_handlers(&handlers, &handler_order, screen.layout.children[:])
    if has_state(screen, "error") && !handlers["onRetry"] {
        handlers["onRetry"] = true
        append(&handler_order, "onRetry")
    }
    for handler in handler_order {
        fmt.sbprintf(&abstract_handlers, "    protected abstract void %s();\n", handler)
    }

    for state in screen.states {
        field_name := state_field_name(screen.id, state)
        state_id := fmt.tprintf("%s_state_%s", screen.id, state)
        fmt.sbprintf(&state_fields, "    private View %s;\n", field_name)
        fmt.sbprintf(&state_find_views, "        %s = findViewById(R.id.%s);\n", field_name, state_id)
        fmt.sbprintf(&state_methods, "            case \"%s\":\n                showState(%s);\n                return;\n", state, field_name)
    }
    if has_state(screen, "error") {
        error_retry_field := strings.concatenate({state_field_name(screen.id, "error"), "Retry"}, context.temp_allocator)
        fmt.sbprintf(&fields, "    protected Button %s;\n", error_retry_field)
        fmt.sbprintf(&find_views, "        %s = findViewById(R.id.%s_state_error_retry);\n", error_retry_field, screen.id)
        fmt.sbprintf(&click_listeners, "        %s.setOnClickListener(v -> onRetry());\n", error_retry_field)
    }

    state_api: strings.Builder
    strings.builder_init(&state_api)
    defer strings.builder_destroy(&state_api)
    initial_state := ""
    if len(screen.states) > 0 {
        // Content is the safe initial screen; loading/error are explicit transitions.
        initial_state = "content"
        strings.write_string(&state_api, `
    public void setState(String state) {
        switch (state) {
`)
        strings.write_string(&state_api, strings.to_string(state_methods))
        strings.write_string(&state_api, "            default:\n                throw new IllegalArgumentException(\"Unknown state for ")
        strings.write_string(&state_api, screen.id)
        strings.write_string(&state_api, `: " + state);
        }
    }

    private void showState(View visible) {
`)
        for state in screen.states {
            fmt.sbprintf(&state_api, "        %s.setVisibility(%s == visible ? View.VISIBLE : View.GONE);\n", state_field_name(screen.id, state), state_field_name(screen.id, state))
        }
        strings.write_string(&state_api, "    }\n")
    }

    values := make(map[string]string)
    defer delete(values)
    values["package"] = model.app.pckg
    values["screen.class"] = class_name
    values["screen.id"] = screen.id
    values["imports"] = imports
    values["fields"] = strings.to_string(fields)
    values["find.views"] = strings.to_string(find_views)
    values["state.fields"] = strings.to_string(state_fields)
    values["state.find.views"] = strings.to_string(state_find_views)
    values["click.listeners"] = strings.to_string(click_listeners)
    values["abstract.handlers"] = strings.to_string(abstract_handlers)
    values["state.api"] = strings.to_string(state_api)
    values["state.initialization"] = ""
    if initial_state != "" do values["state.initialization"] = fmt.tprintf("        setState(\"%s\");\n", initial_state)

    return render_named_template(templates_dir, "java/ScreenBase.java.in", values)
}

@(private)
write_widget_fields :: proc(builder: ^strings.Builder, widgets: []parser.Widget, indent: int) {
    pad := strings.repeat("    ", indent)
    defer delete(pad)
    for widget in widgets {
        if widget.id != "" {
            fmt.sbprintf(builder, "%sprotected %s %s;\n", pad, java_view_type(widget.type), widget.id)
        }
        write_widget_fields(builder, widget.children[:], indent)
    }
}

@(private)
write_widget_find_views :: proc(builder: ^strings.Builder, widgets: []parser.Widget, indent: int) {
    pad := strings.repeat("    ", indent)
    defer delete(pad)
    for widget in widgets {
        if widget.id != "" do fmt.sbprintf(builder, "%s%s = findViewById(R.id.%s);\n", pad, widget.id, widget.id)
        write_widget_find_views(builder, widget.children[:], indent)
    }
}

@(private)
write_click_listeners :: proc(builder: ^strings.Builder, widgets: []parser.Widget, indent: int) {
    pad := strings.repeat("    ", indent)
    defer delete(pad)
    for widget in widgets {
        if widget.on_click != "" {
            method := strings.concatenate({"on", capitalize(widget.on_click)}, context.temp_allocator)
            fmt.sbprintf(builder, "%s%s.setOnClickListener(v -> %s());\n", pad, widget.id, method)
        } else if widget.navigate_to != "" {
            target := screen_class_name(widget.navigate_to)
            fmt.sbprintf(builder, "%s%s.setOnClickListener(v -> startActivity(new Intent(this, %sActivity.class)));\n", pad, widget.id, target)
        }
        write_click_listeners(builder, widget.children[:], indent)
    }
}

@(private)
collect_handlers :: proc(handlers: ^map[string]bool, ordered: ^[dynamic]string, widgets: []parser.Widget) {
    for widget in widgets {
        if widget.on_click != "" {
            method := strings.concatenate({"on", capitalize(widget.on_click)}, context.temp_allocator)
            if !handlers^[method] {
                handlers^[method] = true
                append(ordered, method)
            }
        }
        collect_handlers(handlers, ordered, widget.children[:])
    }
}

@(private)
generate_activity :: proc(model: parser.AppModel, screen: parser.Screen, templates_dir: string) -> (string, string) {
    handlers: map[string]bool
    handler_order: [dynamic]string
    defer delete(handlers)
    defer delete(handler_order)
    collect_handlers(&handlers, &handler_order, screen.layout.children[:])
    if has_state(screen, "error") && !handlers["onRetry"] {
        handlers["onRetry"] = true
        append(&handler_order, "onRetry")
    }

    handler_stubs: strings.Builder
    strings.builder_init(&handler_stubs)
    defer strings.builder_destroy(&handler_stubs)
    for handler in handler_order {
        action := handler[2:]
        strings.write_string(&handler_stubs, "    @Override\n    protected void ")
        strings.write_string(&handler_stubs, handler)
        if model.app.runtime_mode == parser.RUNTIME_JAVA_XML_ODIN_JNI {
            strings.write_string(&handler_stubs, `() {
        String output = getCacheDir().getAbsolutePath() + "/asstudio-result.json";
        int status = NativeBridge.dispatch("`)
            strings.write_string(&handler_stubs, action)
            strings.write_string(&handler_stubs, `", "{}", output);
        if (status != 0) android.util.Log.e("ASStudio", "Odin action failed with status " + status);
    }

`)
        } else {
            strings.write_string(&handler_stubs, `() {
        // TODO: implement this app action in your own Java code.
    }

`)
        }
    }

    values := make(map[string]string)
    defer delete(values)
    values["package"] = model.app.pckg
    values["screen.class"] = screen_class_name(screen.id)
    values["handler.stubs"] = strings.to_string(handler_stubs)
    return render_named_template(templates_dir, "java/Activity.java.in", values)
}

@(private)
generate_native_bridge_java :: proc(model: parser.AppModel, templates_dir: string) -> (string, string) {
    values := make(map[string]string)
    defer delete(values)
    values["package"] = model.app.pckg
    return render_named_template(templates_dir, "java/NativeBridge.java.in", values)
}

@(private)
generate_jni_bridge :: proc(model: parser.AppModel, templates_dir: string) -> (string, string) {
    class_name := strings.concatenate({package_to_path(model.app.pckg), "/NativeBridge"}, context.temp_allocator)
    values := make(map[string]string)
    defer delete(values)
    values["package.path"] = class_name[:len(class_name)-len("/NativeBridge")]
    values["package.class.path"] = class_name
    return render_named_template(templates_dir, "jni/register_natives.odin.in", values)
}

@(private)
screen_class_name :: proc(id: string) -> string {
    return capitalize(id)
}

@(private)
state_field_name :: proc(screen_id, state: string) -> string {
    return fmt.tprintf("%sState%s", screen_id, capitalize(state))
}

@(private)
package_to_path :: proc(package_name: string) -> string {
    path, _ := strings.replace_all(package_name, ".", "/", context.temp_allocator)
    return path
}

@(private)
java_view_type :: proc(widget_type: string) -> string {
    switch widget_type {
    case "column", "row": return "LinearLayout"
    case "text":         return "TextView"
    case "button":       return "Button"
    case "input":        return "EditText"
    case "image":        return "ImageView"
    case "spacer":       return "Space"
    }
    return "View"
}

@(private)
has_state :: proc(screen: parser.Screen, expected: string) -> bool {
    for state in screen.states {
        if state == expected do return true
    }
    return false
}

@(private)
capitalize :: proc(value: string) -> string {
    if len(value) == 0 do return ""
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)
    first := true
    for r in value {
        if first {
            strings.write_rune(&b, unicode.to_upper(r))
            first = false
        } else {
            strings.write_rune(&b, r)
        }
    }
    return strings.clone(strings.to_string(b), context.temp_allocator)
}

@(private)
xml_escape :: proc(value: string) -> string {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)
    for char in value {
        switch char {
        case '&':  strings.write_string(&b, "&amp;")
        case '<':  strings.write_string(&b, "&lt;")
        case '>':  strings.write_string(&b, "&gt;")
        case '"': strings.write_string(&b, "&quot;")
        case '\'': strings.write_string(&b, "&apos;")
        case:      strings.write_rune(&b, char)
        }
    }
    return strings.clone(strings.to_string(b), context.temp_allocator)
}

@(private)
render_named_template :: proc(templates_dir, relative_path: string, values: map[string]string) -> (string, string) {
    full_path, path_err := filepath.join({templates_dir, relative_path}, context.temp_allocator)
    if path_err != nil {
        return "", fmt.tprintf("could not construct template path for %s", relative_path)
    }
    template, template_ok := load_template(full_path)
    if !template_ok {
        return "", fmt.tprintf("template not found or unreadable: %s", full_path)
    }
    defer delete(template)
    rendered, render_err, render_ok := render(template, values)
    if !render_ok {
        return "", fmt.tprintf("template %s: %s", relative_path, render_err.message)
    }
    return rendered, ""
}
