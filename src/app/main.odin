package main

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

import "../parser"
import "../validator"
import "../codegen"
import "../core"

// Minimal CLI - Phase 1 parity with the C++ tool.
//
//   asstudio validate <model.json>
//   asstudio generate <model.json> -o <outdir>
//   asstudio --help

main :: proc() {
    //receive the erguments
    args := os.args
    if len(args) < 2 {
        print_help()
        os.exit(1)
    }

    cmd := args[1]
    switch cmd {
    case "validate":
        if len(args) < 3 {
            fmt.eprintln("usage: asstudio validate <model.json>")
            os.exit(1)
        }
        os.exit(do_validate(args[2]))

    case "generate":
        //if the command was: asstudio generate <model.json> -o <outdir>

        model_path, out_dir := "", ""

        i := 2
        //start the search right from index 2, automatic indexing within the args range
        for i in 0..< len(args) {

            //on hitting the -o, the next is expected to be the output directory
            if args[i] == "-o" {
                out_dir = args[i+1]
                i += 2 //skip to the index of the output directory
                continue
            }
            if model_path == "" {
                model_path = args[i]
            }
            i += 1
        }

        //verify the output directory and the model path
        if model_path == "" || out_dir == "" {
            fmt.eprintln("usage: asstudio generate <model.json> -o <outdir>")
            os.exit(1)
        }
        do_generate(model_path, out_dir)

    case "config":
        os.exit(do_config(arg[2:1]))

    case "--help", "-h", "help":
        print_help()
    case:
        fmt.eprintf("unknown command: %s\n", cmd)
        print_help()
        os.exit(1)
    }
}

print_help :: proc() {
    fmt.println("Android Scaffold Studio (Odin) - pure path CLI")
    fmt.println()
    fmt.println("Usage:")
    fmt.println("  asstudio validate <model.json>")
    fmt.println("  asstudio generate <model.json> -o <outdir>")
    fmt.println("  asstudio config show")
    fmt.println("  asstudio config set <key> <path>")
    fmt.println("  asstudio --help")
    fmt.println()
    fmt.println("Config keys: sdk | ndk | build_tools | platform | java_home | odin | adb")
    fmt.println("Config file: ~/.config/asstudio/config.json")
}

//check whether the rules are followed, flags any violations
do_validate :: proc(path: string) -> int {
    model, err, ok := parser.load_from_file(path)
    if !ok {
        fmt.eprintf("parse error at %s: %s\n", err.path, err.message)
        return 1 //no defers triggered
    }
    defer parser.destroy_model(&model)

    violations := validator.validate(model)
    defer delete(violations)

    if len(violations) == 0 {
        fmt.printf("valid (%d screen(s))\n", len(model.screens))
        return 0 //trigger both defers
    }

    for v in violations {
        fmt.eprintf("[%s] %s: %s\n", v.id, v.path, v.message)
    }

    return 1 //triggers both defers
}

do_generate :: proc(model_path, out_dir: string) {
    model, err, ok := parser.load_from_file(model_path)
    if !ok {
        fmt.eprintf("parse error at %s: %s\n", err.path, err.message)
        os.exit(1)
    }
    defer parser.destroy_model(&model)

    //check for any violations of the known rules
    violations := validator.validate(model)
    defer delete(violations)
    if len(violations) > 0 {
        for v in violations {
            fmt.eprintf("[%s] %s: %s\n", v.id, v.path, v.message)
        }
        fmt.eprintln("refusing to generate: model is invalid")
        os.exit(1)
    }

    // Templates dir: look relative to the binary / cwd
    templates_dir := "templates"

    files, gen_err := codegen.generate_all(model, templates_dir)
    if gen_err != "" {
        fmt.eprintf("codegen error: %s\n", gen_err)
        os.exit(1)
    }
    defer {
        for f in files do delete(f.content)
        delete(files)
    }

    // Ensure output root exists
    if !os.exists(out_dir) {
        os.make_directory_all(out_dir)
    }

    written := 0
    skipped := 0
    for f in files {

        //an allocator error returned is ingored here, handle it later
        full, _ := filepath.join({out_dir, f.path})
        defer delete(full)

        dir := filepath.dir(full)
        defer delete(dir)
        if !os.exists(dir) {
            os.make_directory_all(dir)
        }

        if f.user_owned && os.exists(full) {
            fmt.printf("skip (user-owned exists): %s\n", f.path)
            skipped += 1
            continue
        }

        if os.write_entire_file(full, transmute([]byte)f.content) != nil {
            fmt.eprintf("failed to write %s\n", full)
            os.exit(1)
        }
        fmt.printf("wrote %s\n", f.path)
        written += 1
    }

    fmt.printf("done: %d written, %d skipped\n", written, skipped)
}

do_config :: proc(args: []string) -> int {
    if len(args) == 0 {
        fmt.eprintln("usage: asstudio config show")
        fmt.eprintln("       asstudio config set <key> <path>")
        return 1
    }

    sub := args[0]
    switch sub {
    case "show":
        file_paths, path, ok := core.load_config()
        if !ok {
            fmt.eprintln("failed to parse config file")
            return 1
        }
        // Show resolved view (env + file + discovery)
        resolved, _ := core.resolve_tools()
        core.print_tools(resolved, path)
        // Also show what is only in the file if different — optional, keep simple
        _ = file_paths
        return 0

    case "set":
        if len(args) < 3 {
            fmt.eprintln("usage: asstudio config set <key> <path>")
            return 1
        }
        key := args[1]
        value := args[2]
        if err := core.config_set(key, value); err != "" {
            fmt.eprintf("%s\n", err)
            return 1
        }
        fmt.printf("set %s = %s\n", key, value)
        return 0

    case:
        fmt.eprintf("unknown config subcommand: %s\n", sub)
        fmt.eprintln("usage: asstudio config show | set <key> <path>")
        return 1
    }
}
