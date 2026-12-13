package main

import "../codegen"
import "../core"
import "../parser"
import "../validator"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

GenerateOptions :: struct {
    templates_dir:        string,
    builder:              string,
    variant:              string,
    gradle_plugin_version: string,
}

generate_project :: proc(model_path, output_dir: string, options: GenerateOptions = {}) -> (string, bool) {
    fmt.printf("TRACE generate_project enter model_path=%s output_dir=%s \n", model_path, output_dir)
    model_abs, model_abs_err := filepath.abs(model_path, context.temp_allocator)
    if model_abs_err != nil {
        fmt.printf("invalid model path %s: %v", model_path, model_abs_err)
        return fmt.tprintf("invalid model path %s: %v", model_path, model_abs_err), false
    }
    fmt.printf("generate_project: %s \n",model_abs)

    model, load_err, loaded := parser.load_from_file(model_abs)
    if !loaded {
        fmt.printf("parse error at %s: %s", load_err.path, load_err.message)
        return fmt.tprintf("parse error at %s: %s", load_err.path, load_err.message), false
    }
    defer parser.destroy_model(&model)

    validate_model_feedback := validate_model_or_error(model)    
    if validate_model_feedback != "" {
        fmt.printf("generate_project: validate model failed -> %s \n", validate_model_feedback)
         return validate_model_feedback, false
    }
    fmt.printf("generate_project => the validation likely passed: %s \n",validate_model_feedback)

    output_abs, output_abs_err := filepath.abs(output_dir, context.temp_allocator)
    if output_abs_err != nil {
        fmt.printf("invalid output directory %s: %v", output_dir, output_abs_err)
        return fmt.tprintf("invalid output directory %s: %v", output_dir, output_abs_err), false
    }
    fmt.printf("generate_project: output directory -> %s \n", output_abs)
    
    if err := os.make_directory_all(output_abs); err != nil {
        fmt.printf("could not create output directory %s: %v", output_abs, err)
        return fmt.tprintf("could not create output directory %s: %v", output_abs, err), false
    }
    fmt.printf("generate_rproject: -> output directory: %s \n", output_abs)

    fmt.printf("TRACE generate_project -> load_project_config(project_dir=%s) \n", output_abs)
    config, config_err, config_ok := load_project_config(output_abs, model)
    if !config_ok {
        fmt.printf("generate_project: loading project config failed \n Error: %s \n", config_err)
        fmt.printf("TRACE generate_project <- load_project_config FAILED err=%s \n", config_err)
        return config_err, false
    }
    defer destroy_project_config(&config)
    fmt.printf("Config sample: %s \n", config.apk_name)
    
    if options.builder != "" {
        fmt.printf("options.builder -> %s:  config.builder -> %s \n", options.builder, config.builder)
        replace_owned(&config.builder, options.builder)

        fmt.printf("After replace => options.builder -> %s:  config.builder -> %s \n", options.builder, config.builder)
    }
    fmt.printf("options.builder -> %s:  config.builder -> %s \n", options.builder, config.builder)
    
    if options.variant != "" {
        fmt.printf("options.variant -> %s \n", options.variant)
        set_project_variant(&config, model, options.variant)

        fmt.printf("After setting project variant => options.variat -> %s \n", options.variant)
    }
    fmt.printf("options.variant -> %s \n", options.variant)
    
    if options.gradle_plugin_version != "" {
        fmt.printf("options.gradle_plugin_version -> %s:  config.gradle_plugin_version -> %s \n", options.gradle_plugin_version, config.android_gradle_plugin)
        
        replace_owned(&config.android_gradle_plugin, options.gradle_plugin_version)

        fmt.printf("After replacing => options.gradle_plugin_version -> %s:  config.gradle_plugin_version -> %s \n", options.gradle_plugin_version, config.android_gradle_plugin)
    }
    fmt.printf("options.gradle_plugin_version -> %s :  config.gradle_plugin_version -> %s \n", options.gradle_plugin_version, config.android_gradle_plugin)

    validate_project_config_feedback := validate_project_config(model, config)
    if validate_project_config_feedback != "" {
        fmt.printf("generate_project at line ~60: Validate project config failed, %s \n", validate_project_config_feedback)
         return validate_project_config_feedback, false
    }
    fmt.print(validate_project_config_feedback)

    tools, tools_err := core.resolve_tools()
    if tools_err != "" {
        return tools_err, false
    }
    fmt.printf("generate_project: tools -> %s \n", tools)
    
    templates_dir := resolve_templates_directory(options.templates_dir, tools.templates)
    if templates_dir == "" || !os.is_dir(templates_dir) {
        fmt.print("generate_project: templates not found; use --templates <dir>, ASSTUDIO_TEMPLATES, or run from a checkout containing templates/")
        return "templates not found; use --templates <dir>, ASSTUDIO_TEMPLATES, or run from a checkout containing templates/", false
    }
    fmt.printf("generate_project: templates directory -> %s \n", templates_dir)

    model_source_dir := filepath.dir(model_abs)

    refresh_generated_project_feedback := refresh_generated_project(model, model_source_dir, output_abs, config, templates_dir)
    if refresh_generated_project_feedback != "" {
        fmt.printf("generate_project: from refresh generated project -> %s \n", refresh_generated_project_feedback)
        return refresh_generated_project_feedback, false
    }
    fmt.printf("generate_project: referesh_generated_project -> %s \n", refresh_generated_project_feedback)
    fmt.printf("generate_project: model source dir -> %s \n", model_source_dir)

    copy_model_file_feedback := copy_model_file(model_abs, output_abs)
    if copy_model_file_feedback != "" {
        fmt.printf("generate_project: from copy_model_file -> %s\n", copy_model_file_feedback)
        return copy_model_file_feedback, false
    }
    fmt.printf("generate_project: from copy_model_file -> %s \n", copy_model_file_feedback)
    
    fmt.printf("\nProject ready: %s\n", output_abs)
    return "", true
}

refresh_generated_project :: proc(
    model: parser.AppModel,
    model_source_dir: string,
    project_dir: string,
    config: ProjectConfig,
    templates_dir: string,
) -> string {
    options := codegen.GenerationOptions{
        builder = config.builder,
        variant = config.variant,
        gradle_plugin_version = config.android_gradle_plugin,
    }
    files, generation_err := codegen.generate_all(model, templates_dir, options)
    if generation_err != "" {
        destroy_generation_files(files)
        return fmt.tprintf("generation failed: %s", generation_err)
    }
    defer destroy_generation_files(files)

    if err := write_generated_output(files[:], project_dir); err != "" {
        return fmt.tprintf("project generation failed: %s", err)
    }
    if err := copy_model_assets(model, model_source_dir, project_dir, config.builder); err != "" {
        return err
    }
    return ""
}

report_violations :: proc(violations: []validator.RuleViolation) {
    for violation in violations {
        fmt.eprintf("[%s] %s: %s\n", violation.id, violation.path, violation.message)
    }
}

validate_model_or_error :: proc(model: parser.AppModel) -> string {
    violations := validator.validate(model)
    if len(violations) == 0 {
        delete_violations(violations)
        return ""
    }
    report_violations(violations[:])
    delete_violations(violations)
    return "model validation failed"
}

@(private)
delete_violations :: proc(violations: [dynamic]validator.RuleViolation) {
    // Rule IDs and diagnostic text are static or temporary-allocator strings.
    // Only the dynamic violation slice is owned by this result.
    delete(violations)
}

@(private)
destroy_generation_files :: proc(files: [dynamic]codegen.GeneratedFile) {
    fmt.printf("DGF: start %d files\n", len(files))
    for file in files {
        fmt.printf("DGF: deleting %s\n", file.path)
        delete(file.path)
        delete(file.content)
    }
    fmt.printf("DGF: deleted contents\n")
    delete(files)
    fmt.printf("DGF: done\n")
}

@(private)
copy_model_file :: proc(source_path, project_dir: string) -> string {
    destination := join_project_path({project_dir, "model.json"})
    source_abs, source_err := filepath.abs(source_path, context.temp_allocator)
    destination_abs, destination_err := filepath.abs(destination, context.temp_allocator)
    if source_err == nil && destination_err == nil && source_abs == destination_abs do return ""
    if err := os.copy_file(destination, source_path); err != nil {
        return fmt.tprintf("could not copy the source model to %s: %v", destination, err)
    }
    return ""
}

@(private)
copy_model_assets :: proc(model: parser.AppModel, model_source_dir, project_dir, builder: string) -> string {
    for asset in model.app.assets {
        target := asset.target
        if target == "" do target = default_asset_target(asset)
        source := join_project_path({model_source_dir, asset.source})
        project_source := join_project_path({project_dir, asset.source})
        destination := join_project_path({project_dir, target})
        if !os.exists(source) {
            return fmt.tprintf("asset source does not exist: %s (declared by model.json)", source)
        }

        if !same_path(source, project_source) {
            if err := copy_file_with_parent(source, project_source); err != "" do return err
        }
        if !same_path(project_source, destination) {
            if err := copy_file_with_parent(project_source, destination); err != "" do return err
        }
        if builder == "odin_bundle" && strings.has_prefix(target, "resources/res/") {
            bundle_target := join_project_path({project_dir, "app", "src", "main", "res", target[len("resources/res/"):]})
            if !same_path(destination, bundle_target) {
                if err := copy_file_with_parent(destination, bundle_target); err != "" do return err
            }
        }
        fmt.printf("asset %s -> %s\n", asset.source, target)
    }
    return ""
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
    case "asset":
        return fmt.tprintf("app/src/main/assets/%s", name)
    case "resource":
        return fmt.tprintf("resources/res/drawable-nodpi/%s", name)
    case "icon":
        extension := ""
        for index := len(name)-1; index >= 0; index -= 1 {
            if name[index] == '.' {
                extension = name[index:]
                break
            }
        }
        return strings.concatenate({"resources/res/mipmap-hdpi/ic_launcher", extension})
    }
    return ""
}

@(private)
copy_file_with_parent :: proc(source, destination: string) -> string {
    directory := filepath.dir(destination)
    if directory != "" {
        if err := os.make_directory_all(directory); err != nil {
            return fmt.tprintf("could not create asset directory %s: %v", directory, err)
        }
    }
    if err := os.copy_file(destination, source); err != nil {
        return fmt.tprintf("could not copy asset %s to %s: %v", source, destination, err)
    }
    return ""
}

same_path :: proc(left, right: string) -> bool {
    if left == right do return true
    left_abs, left_err := filepath.abs(left, context.temp_allocator)
    right_abs, right_err := filepath.abs(right, context.temp_allocator)
    return left_err == nil && right_err == nil && left_abs == right_abs
}

replace_owned :: proc(target: ^string, value: string) {
    if value == "" {
        return
    }
    delete(target^)
    target^ = strings.clone(value)
}

resolve_templates_directory :: proc(explicit, configured: string) -> string {
    if explicit != "" {
        absolute, err := filepath.abs(explicit, context.temp_allocator)
        if err == nil && os.is_dir(absolute) do return absolute
    }
    if configured != "" {
        absolute, err := filepath.abs(configured, context.temp_allocator)
        if err == nil && os.is_dir(absolute) do return absolute
    }

    candidates: [dynamic]string
    defer delete(candidates)
    append(&candidates, "templates")
    if len(os.args) > 0 {
        executable_dir := filepath.dir(os.args[0])
        append(&candidates, join_project_path({executable_dir, "templates"}))
        append(&candidates, join_project_path({executable_dir, "..", "templates"}))
        append(&candidates, join_project_path({executable_dir, "..", "share", "asstudio", "templates"}))
    }
    for candidate in candidates {
        absolute, err := filepath.abs(candidate, context.temp_allocator)
        if err == nil && os.is_dir(absolute) do return absolute
    }
    return ""
}

join_project_path :: proc(parts: []string) -> string {
    path, err := filepath.join(parts, context.temp_allocator)
    if err != nil do return ""
    return path
}

write_generated_output :: proc(files: []codegen.GeneratedFile, project_dir: string) -> string {
    previous_paths, manifest_err := read_generated_paths(project_dir)
    if manifest_err != "" do return manifest_err
    defer destroy_string_paths(&previous_paths)

    current_paths: [dynamic]string
    defer delete(current_paths)
    for file in files {
        if !is_safe_project_relative_path(file.path) {
            return fmt.tprintf("generated path is not a safe relative file path: %s", file.path)
        }
        if contains_string(current_paths[:], file.path) {
            return fmt.tprintf("generator emitted a duplicate path: %s", file.path)
        }
        append(&current_paths, file.path)
    }

    for file in files {
        destination := join_project_path({project_dir, file.path})
        if os.is_dir(destination) {
            return fmt.tprintf("generated file path is a directory: %s", destination)
        }
        if file.user_owned && os.exists(destination) {
            fmt.printf("kept %s (user-owned, already exists)\n", file.path)
            continue
        }

        directory := filepath.dir(destination)
        if directory != "" {
            if err := os.make_directory_all(directory); err != nil {
                return fmt.tprintf("could not create directory %s: %v", directory, err)
            }
        }
        if err := os.write_entire_file(destination, file.content); err != nil {
            return fmt.tprintf("could not write %s: %v", destination, err)
        }
        if file.user_owned {
            fmt.printf("created user-owned starter: %s\n", file.path)
        } else {
            fmt.printf("generated: %s\n", file.path)
        }
    }

    for old_path in previous_paths {
        if contains_string(current_paths[:], old_path) do continue
        destination := join_project_path({project_dir, old_path})
        if !os.exists(destination) do continue
        if os.is_dir(destination) {
            return fmt.tprintf("stale generated path is a directory; refusing to remove it: %s", destination)
        }
        if err := os.remove(destination); err != nil {
            return fmt.tprintf("could not remove stale generated file %s: %v", destination, err)
        }
        fmt.printf("removed stale generated file: %s\n", old_path)
    }

    metadata_dir := join_project_path({project_dir, ".asstudio"})
    if err := os.make_directory_all(metadata_dir); err != nil {
        return fmt.tprintf("could not create generation metadata directory %s: %v", metadata_dir, err)
    }
    manifest := join_project_path({metadata_dir, "generated-files.txt"})
    content: strings.Builder
    strings.builder_init(&content)
    defer strings.builder_destroy(&content)
    for file in files {
        if !file.user_owned {
            strings.write_string(&content, file.path)
            strings.write_string(&content, "\n")
        }
    }
    if err := os.write_entire_file(manifest, strings.to_string(content)); err != nil {
        return fmt.tprintf("could not write generated-file manifest %s: %v", manifest, err)
    }
    return ""
}

@(private)
read_generated_paths :: proc(project_dir: string) -> ([dynamic]string, string) {
    paths: [dynamic]string
    manifest := join_project_path({project_dir, ".asstudio", "generated-files.txt"})
    if !os.exists(manifest) do return paths, ""

    data, read_err := os.read_entire_file(manifest, context.allocator)
    if read_err != nil do return paths, fmt.tprintf("could not read generated-file manifest %s: %v", manifest, read_err)
    defer delete(data)
    text := string(data)

    start := 0
    for index := 0; index < len(text); index += 1 {
        if text[index] == '\n' {
            if err := append_manifest_path(&paths, strings.trim_space(text[start:index])); err != "" {
                destroy_string_paths(&paths)
                return paths, err
            }
            start = index + 1
        }
    }
    if start < len(text) {
        if err := append_manifest_path(&paths, strings.trim_space(text[start:])); err != "" {
            destroy_string_paths(&paths)
            return paths, err
        }
    }
    return paths, ""
}

@(private)
append_manifest_path :: proc(paths: ^[dynamic]string, path: string) -> string {
    if path == "" do return ""
    if !is_safe_project_relative_path(path) || !may_remove_stale_generated_path(path) {
        return fmt.tprintf("unsafe or unsupported path in generated-file manifest: %s", path)
    }
    if !contains_string(paths^[:], path) do append(paths, strings.clone(path))
    return ""
}

@(private)
destroy_string_paths :: proc(paths: ^[dynamic]string) {
    for path in paths^ do delete(path)
    delete(paths^)
}

@(private)
contains_string :: proc(paths: []string, value: string) -> bool {
    for path in paths {
        if path == value do return true
    }
    return false
}

@(private)
is_safe_project_relative_path :: proc(path: string) -> bool {
    if path == "" || filepath.is_abs(path) || strings.contains(path, "\\") || strings.contains(path, ":") do return false
    if strings.has_prefix(path, "/") do return false

    segment_start := 0
    for index := 0; index < len(path); index += 1 {
        if path[index] == '/' {
            segment := path[segment_start:index]
            if segment == "" || segment == "." || segment == ".." do return false
            segment_start = index + 1
        }
    }
    final_segment := path[segment_start:]
    return final_segment != "" && final_segment != "." && final_segment != ".."
}

@(private)
may_remove_stale_generated_path :: proc(path: string) -> bool {
    if path == "app/src/main/AndroidManifest.xml" ||
       path == "app/build.gradle" ||
       path == "settings.gradle" ||
       path == "build.gradle" ||
       path == "gradle.properties" ||
       path == ".gitignore" ||
       path == "native/bridge.odin" ||
       path == "app/src/main/assets/.gitkeep" ||
       path == "app/src/main/lib/.gitkeep" ||
       path == "assets/icons/.gitkeep" ||
       path == "assets/images/.gitkeep" ||
       path == "resources/res/drawable/.gitkeep" ||
       path == "resources/res/mipmap-hdpi/.gitkeep" {
        return true
    }
    if strings.has_prefix(path, "app/src/main/res/") do return true
    if strings.has_prefix(path, "app/src/main/java/") {
        return strings.has_suffix(path, "ScreenBase.java") || strings.has_suffix(path, "NativeBridge.java")
    }
    return false
}
