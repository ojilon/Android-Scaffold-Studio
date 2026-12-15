package main

import "../codegen"
import "../core"
import "../parser"
import "../term"
import "../validator"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:time"

GenerateOptions :: struct {
    templates_dir:        string,
    builder:              string,
    variant:              string,
    gradle_plugin_version: string,
}

Write_Stats :: struct {
    created:   int,
    preserved: int,
    removed:   int,
}

generate_project :: proc(console: ^term.Console, run: ^term.Run, model_path, output_dir: string, options: GenerateOptions = {}) -> (string, bool) {
    model_abs, model_abs_err := filepath.abs(model_path, context.temp_allocator)
    if model_abs_err != nil {
        message := fmt.tprintf("invalid model path %s: %v", model_path, model_abs_err)
        stage := term.stage_begin(run, "model.read")
        term.stage_fail(run, stage, message, 0)
        return message, false
    }

    model, load_message, loaded := load_model_into_report(run, model_path)
    if !loaded {
        return load_message, false
    }
    defer parser.destroy_model(&model)

    validation_stage := term.stage_begin(run, "validation")
    validation_start := time.tick_now()
    violations := validator.validate(model)
    validation_duration := time.tick_since(validation_start)
    if len(violations) > 0 {
        term.stage_fail(run, validation_stage, fmt.tprintf("%d violation(s)", len(violations)), validation_duration)
        for violation in violations {
            term.console_write_error_line(console, fmt.tprintf("[%s] %s: %s", violation.id, violation.path, violation.message))
        }
        delete_violations(violations)
        return "model validation failed", false
    }
    delete_violations(violations)
    term.stage_ok(run, validation_stage, "no violations", validation_duration)

    setup_stage := term.stage_begin(run, "project.setup")
    setup_start := time.tick_now()

    output_abs, output_abs_err := filepath.abs(output_dir, context.temp_allocator)
    if output_abs_err != nil {
        message := fmt.tprintf("invalid output directory %s: %v", output_dir, output_abs_err)
        term.stage_fail(run, setup_stage, message, time.tick_since(setup_start))
        return message, false
    }
    if err := os.make_directory_all(output_abs); err != nil {
        message := fmt.tprintf("could not create output directory %s: %v", output_abs, err)
        term.stage_fail(run, setup_stage, message, time.tick_since(setup_start))
        return message, false
    }

    config, config_err, config_ok := load_project_config(output_abs, model)
    if !config_ok {
        term.stage_fail(run, setup_stage, config_err, time.tick_since(setup_start))
        return config_err, false
    }
    defer destroy_project_config(&config)

    if options.builder != "" do replace_owned(&config.builder, options.builder)
    if options.variant != "" do set_project_variant(&config, model, options.variant)
    if options.gradle_plugin_version != "" do replace_owned(&config.android_gradle_plugin, options.gradle_plugin_version)

    validate_project_config_feedback := validate_project_config(model, config)
    if validate_project_config_feedback != "" {
        term.stage_fail(run, setup_stage, validate_project_config_feedback, time.tick_since(setup_start))
        return validate_project_config_feedback, false
    }

    tools, tools_err := core.resolve_tools()
    if tools_err != "" {
        term.stage_fail(run, setup_stage, tools_err, time.tick_since(setup_start))
        return tools_err, false
    }

    templates_dir := resolve_templates_directory(options.templates_dir, tools.templates)
    if templates_dir == "" || !os.is_dir(templates_dir) {
        message := "templates not found; use --templates <dir>, ASSTUDIO_TEMPLATES, or run from a checkout containing templates/"
        term.stage_fail(run, setup_stage, message, time.tick_since(setup_start))
        return message, false
    }
    term.stage_ok(run, setup_stage, "config and templates ready", time.tick_since(setup_start))

    model_source_dir := filepath.dir(model_abs)
    refresh_feedback := refresh_generated_project(model, model_source_dir, output_abs, config, templates_dir, run)
    if refresh_feedback != "" {
        return refresh_feedback, false
    }

    ready_stage := term.stage_begin(run, "project.ready")
    ready_start := time.tick_now()
    copy_feedback := copy_model_file(model_abs, output_abs)
    if copy_feedback != "" {
        term.stage_fail(run, ready_stage, copy_feedback, time.tick_since(ready_start))
        return copy_feedback, false
    }
    term.stage_ok(run, ready_stage, output_dir, time.tick_since(ready_start))
    return "", true
}

refresh_generated_project :: proc(
    model: parser.AppModel,
    model_source_dir: string,
    project_dir: string,
    config: ProjectConfig,
    templates_dir: string,
    run: ^term.Run = nil,
) -> string {
    options := codegen.GenerationOptions{
        builder = config.builder,
        variant = config.variant,
        gradle_plugin_version = config.android_gradle_plugin,
    }

    codegen_stage := -1
    codegen_start := time.tick_now()
    if run != nil do codegen_stage = term.stage_begin(run, "codegen")
    files, generation_err := codegen.generate_all(model, templates_dir, options)
    if generation_err != "" {
        if run != nil do term.stage_fail(run, codegen_stage, generation_err, time.tick_since(codegen_start))
        destroy_generation_files(files)
        return fmt.tprintf("generation failed: %s", generation_err)
    }
    defer destroy_generation_files(files)
    if run != nil {
        term.stage_ok(run, codegen_stage, fmt.tprintf("%d files planned", len(files)), time.tick_since(codegen_start))
    }

    write_stage := -1
    write_start := time.tick_now()
    if run != nil do write_stage = term.stage_begin(run, "write.plan")
    stats: Write_Stats
    if err := write_generated_output(files[:], project_dir, &stats); err != "" {
        if run != nil do term.stage_fail(run, write_stage, err, time.tick_since(write_start))
        return fmt.tprintf("project generation failed: %s", err)
    }
    if run != nil {
        term.stage_ok(
            run,
            write_stage,
            fmt.tprintf("%d created | %d preserved | %d removed", stats.created, stats.preserved, stats.removed),
            time.tick_since(write_start),
        )
    }

    assets_stage := -1
    assets_start := time.tick_now()
    if run != nil do assets_stage = term.stage_begin(run, "assets")
    copied := 0
    if err := copy_model_assets(model, model_source_dir, project_dir, config.builder, &copied); err != "" {
        if run != nil do term.stage_fail(run, assets_stage, err, time.tick_since(assets_start))
        return err
    }
    if run != nil {
        term.stage_ok(run, assets_stage, fmt.tprintf("%d copied", copied), time.tick_since(assets_start))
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
    for file in files {
        delete(file.path)
        delete(file.content)
    }
    delete(files)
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
copy_model_assets :: proc(model: parser.AppModel, model_source_dir, project_dir, builder: string, copied: ^int = nil) -> string {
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
        if copied != nil do copied^ += 1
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

write_generated_output :: proc(files: []codegen.GeneratedFile, project_dir: string, stats: ^Write_Stats = nil) -> string {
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
            if stats != nil do stats.preserved += 1
            continue
        }

        directory := filepath.dir(destination)
        if directory != "" && !os.exists(directory) {
            if err := os.make_directory_all(directory); err != nil {
                return fmt.tprintf("could not create directory %s: %v", directory, err)
            }
        }
        if err := os.write_entire_file(destination, file.content); err != nil {
            return fmt.tprintf("could not write %s: %v", destination, err)
        }
        if stats != nil do stats.created += 1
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
        if stats != nil do stats.removed += 1
    }

    metadata_dir := join_project_path({project_dir, ".asstudio"})
    if !os.exists(metadata_dir) {
        if err := os.make_directory_all(metadata_dir); err != nil {
            return fmt.tprintf("could not create generation metadata directory %s: %v", metadata_dir, err)
        }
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
