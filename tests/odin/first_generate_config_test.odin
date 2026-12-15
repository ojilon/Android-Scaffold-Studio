package asstudio_tests

import "core:testing"
import "core:strings"
import "core:path/filepath"
import "core:os"
import "core:fmt"
import "../../src/app"
import "../../src/parser"
import "../../src/term"
import "../../src/codegen"
import "core:bytes"

// Helper to create a clean scratch folder per test so runs don't collide
make_test_dir :: proc(t: ^testing.T, name: string, loc := #caller_location) -> string {
    base, join_err := filepath.join({"tests", ".tmp", name}, context.temp_allocator)
    if join_err != nil {
        testing.fail_now(t, fmt.tprintf("error in joining path \" tests \", \".tmp\" and \"%s\" \n", name), loc = loc)
    }

    if err := os.make_directory_all(base); err != nil {
        testing.fail_now(t, fmt.tprintf("could not create test dir %s: %v", base, err), loc = loc)
    }

    return base
}

// Reproduces the 192-byte buinary stream that cuased `unexpected_token` at offset 0.
write_corrupted_project_config :: proc(path: string) -> bool {
	// Starts with 0x40 ('@'), followed by NUL/UTF-16-like bytes—invalid JSON5 root token.
	raw := []byte{
		0x40, 0x44, 0xB4, 0x07, 0x02, 0x02, 0x00, 0x00,
		'r', 0x00, 'o', 0x00, 'j', 0x00, 'e', 0x00,
		'c', 0x00, 't', 0x00, 's', 0x00, '\\', 0x00,
		'A', 0x00, 'n', 0x00, 'd', 0x00, 'r', 0x00,
		'o', 0x00, 'i', 0x00, 'd', 0x00, 'S', 0x00,
		'c', 0x00, 'a', 0x00, 'f', 0x00, 'f', 0x00,
	}
	return os.write_entire_file(path, raw) == nil
}

// Scans for the first byte outside JSON5 whitespace/root-introducers to give a position hint.
first_bad_json5_offset :: proc(data: []byte) -> int {
	i := 0
	for i < len(data) {
		c := data[i]
		if c == ' ' || c == '\t' || c == '\r' || c == '\n' {
			i += 1
			continue
		}
		break
	}
	if i == len(data) do return -1
	c := data[i]
	valid_root := c == '{' || c == '[' || c == '"' || c == '\'' ||
		c == 't' || c == 'f' || c == 'n' ||
		(c >= '0' && c <= '9') || c == '+' || c == '-' || c == '.'
	if !valid_root do return i
	for ; i < len(data); i += 1 {
		b := data[i]
		if b == '\t' || b == '\n' || b == '\r' || b == ' ' do continue
		if b >= 0x20 && b < 0x7F do continue
		return i
	}
	return -1
}

@(test)
test_load_project_config_corrupted_binary :: proc(t: ^testing.T) {
	rec_ctx := recorder_init()
	defer recorder_destroy(&rec_ctx)

	scratch := make_test_dir(t, "corrupt_cfg")
	defer os.remove_all(scratch)

	// Minimal AppModel fixture with no heap-allocated slices needing special teardown
	model: parser.AppModel
	model.app.name = "Hello"
	model.app.pckg = "com.example.hello"
	model.app.min_sdk = 26

	cfg_path, join_err := filepath.join({scratch, "asstudio.project.json"}, context.temp_allocator)
	if join_err != nil {
        testing.fail_now(t, fmt.tprintf("error in joining path \" tests \", \".tmp\" and \"%s\" \n", cfg_path))
    }
    
	wrote := write_corrupted_project_config(cfg_path)
	rec(&rec_ctx, "setup_corrupt_cfg", fmt.tprintf("path=%s wrote=%v", cfg_path, wrote), wrote)
	testing.expect(t, wrote, "failed to write corrupted project config")

	// Capture raw bytes & suspected bad token offset before calling load_project_config
	raw_bytes, read_err := os.read_entire_file(cfg_path, context.temp_allocator)
	testing.expect(t, read_err == nil, "failed to read back test config bytes")
	bad_offset := first_bad_json5_offset(raw_bytes)
	rec(
		&rec_ctx,
		"inspect_raw_bytes",
		fmt.tprintf("len=%d first_byte=0x%02X bad_offset=%d", len(raw_bytes), raw_bytes[0], bad_offset),
		bad_offset == 0,
	)

	// Call the real loader and capture returned ProjectConfig fields via core:reflect
	cfg, err_msg, ok := app.load_project_config(scratch, model)
	defer app.destroy_project_config(&cfg)

	cfg_snapshot := format_string_fields(cfg)
	defer delete(cfg_snapshot)
	rec(
		&rec_ctx,
		"load_project_config",
		fmt.tprintf("ok=%v err=%q strings=%s", ok, err_msg, cfg_snapshot),
		!ok,
	)

	testing.expect(t, !ok, "expected load_project_config to fail on binary file")
	testing.expect(
		t,
		strings.contains(err_msg, "Unexpected_Token"),
		"expected Unexpected_Token in load_project_config error",
	)
	testing.expect_value(t, bad_offset, 0)

	// Print the test's trace log if an assertion fails so you see every step & snapshot.
	if testing.failed(t) {
		fmt.eprintf("\n--- TRACE LOG ---\n%s", rec_dump(&rec_ctx))
	}
}

@(test)
test_do_generate_missing_output_dir :: proc(t: ^testing.T) {
	rec_ctx := recorder_init()
	defer recorder_destroy(&rec_ctx)

	err_buf: bytes.Buffer
	defer bytes.buffer_destroy(&err_buf)
	err_writer := bytes.buffer_to_stream(&err_buf)
	out_buf: bytes.Buffer
	defer bytes.buffer_destroy(&out_buf)
	out_writer := bytes.buffer_to_stream(&out_buf)
	console: term.Console
	term.console_init(&console, out_writer, err_writer, term.ConsoleOptions{plain = true})

	args := []string{"samples/hello.json"}
	code := app.do_generate(args, &console)

	rec(&rec_ctx, "do_generate_missing_o", fmt.tprintf("args=%v exit_code=%d", args, code), code == 2)
	testing.expect_value(t, code, 2)
	testing.expect(t, strings.contains(bytes.buffer_to_string(&err_buf), "usage: asstudio generate"))

	if testing.failed(t) {
		fmt.eprintf("\n--- TRACE LOG ---\n%s", rec_dump(&rec_ctx))
	}
}

@(test)
test_parse_generate_options_before_output :: proc(t: ^testing.T) {
	args := []string{"samples/native-activity.json", "--builder", "gradle", "-o", "build/generated"}
	parsed, parse_err := app.parse_generate_args(args)
	testing.expect_value(t, parse_err, "")
	testing.expect_value(t, parsed.model_path, "samples/native-activity.json")
	testing.expect_value(t, parsed.options.builder, "gradle")
	testing.expect_value(t, parsed.output_dir, "build/generated")
}

@(test)
test_parse_generate_rejects_missing_option_value :: proc(t: ^testing.T) {
	args := []string{"samples/hello.json", "--builder"}
	_, parse_err := app.parse_generate_args(args)
	testing.expect(t, strings.contains(parse_err, "requires a value"), "expected a clear missing-value diagnostic")
}

@(test)
test_load_valid_project_config_replaces_default_slices :: proc(t: ^testing.T) {
	scratch := make_test_dir(t, "valid_project_config")
	defer os.remove_all(scratch)

	model: parser.AppModel
	model.app.name = "Config test"
	model.app.pckg = "com.example.config"
	model.app.runtime_mode = parser.RUNTIME_JAVA_XML
	model.app.version_code = 1
	model.app.version_name = "1.0"
	model.app.min_sdk = 26

	config_path, join_err := filepath.join({scratch, "asstudio.project.json"}, context.temp_allocator)
	testing.expect(t, join_err == nil, "could not construct project config path")
	if join_err != nil do return

	config_text := `{
  "builder": "gradle",
  "variant": "debug",
  "androidGradlePluginVersion": "9.2.1",
  "nativeAbis": ["arm64-v8a"],
  "gradleArgs": []
}`
	write_err := os.write_entire_file(config_path, transmute([]byte)config_text)
	testing.expect(t, write_err == nil, "could not write valid project config fixture")
	if write_err != nil do return

	config, load_err, ok := app.load_project_config(scratch, model)
	defer app.destroy_project_config(&config)
	testing.expect(t, ok, load_err)
	if !ok do return
	testing.expect_value(t, config.builder, "gradle")
	testing.expect_value(t, len(config.native_abis), 1)
	testing.expect_value(t, config.native_abis[0], "arm64-v8a")
	testing.expect_value(t, len(config.gradle_args), 0)
}

@(test)
test_generation_preserves_user_activity_and_removes_stale_generated_files :: proc(t: ^testing.T) {
	scratch := make_test_dir(t, "generation_ownership")
	defer os.remove_all(scratch)

	model, load_err, loaded := parser.load_from_file("samples/hello.json")
	testing.expect(t, loaded, load_err.message)
	if !loaded do return
	defer parser.destroy_model(&model)

	files, generation_err := codegen.generate_all(model, "templates")
	testing.expect_value(t, generation_err, "")
	if generation_err != "" {
		destroy_generated_test_files(files)
		return
	}
	defer destroy_generated_test_files(files)
	testing.expect_value(t, app.write_generated_output(files[:], scratch), "")

	activity_path, activity_path_err := filepath.join({scratch, "app/src/main/java/com/oji/hello/HomeActivity.java"}, context.temp_allocator)
	testing.expect(t, activity_path_err == nil, "could not construct user Activity path")
	if activity_path_err != nil do return
	activity_data, activity_read_err := os.read_entire_file(activity_path, context.temp_allocator)
	testing.expect(t, activity_read_err == nil, "could not read generated user Activity")
	if activity_read_err != nil do return
	edited_activity := strings.concatenate({string(activity_data), "\n// retained user edit\n"}, context.temp_allocator)
	write_activity_err := os.write_entire_file(activity_path, transmute([]byte)edited_activity)
	testing.expect(t, write_activity_err == nil, "could not write user Activity edit")
	if write_activity_err != nil do return

	delete(model.screens[0].id)
	model.screens[0].id = strings.clone("settings")
	updated_files, updated_err := codegen.generate_all(model, "templates")
	testing.expect_value(t, updated_err, "")
	if updated_err != "" {
		destroy_generated_test_files(updated_files)
		return
	}
	defer destroy_generated_test_files(updated_files)
	testing.expect_value(t, app.write_generated_output(updated_files[:], scratch), "")

	retained_activity, retained_read_err := os.read_entire_file(activity_path, context.temp_allocator)
	testing.expect(t, retained_read_err == nil, "user-owned Activity was removed during regeneration")
	if retained_read_err == nil {
		testing.expect(t, strings.contains(string(retained_activity), "retained user edit"), "regeneration overwrote the user's Activity edit")
	}
	home_layout, _ := filepath.join({scratch, "app/src/main/res/layout/home.xml"}, context.temp_allocator)
	home_base, _ := filepath.join({scratch, "app/src/main/java/com/oji/hello/HomeScreenBase.java"}, context.temp_allocator)
	settings_layout, _ := filepath.join({scratch, "app/src/main/res/layout/settings.xml"}, context.temp_allocator)
	testing.expect(t, !os.exists(home_layout), "stale generated home layout should be removed")
	testing.expect(t, !os.exists(home_base), "stale generated HomeScreenBase should be removed")
	testing.expect(t, os.exists(settings_layout), "new settings layout should be generated")
}

destroy_generated_test_files :: proc(files: [dynamic]codegen.GeneratedFile) {
	for file in files {
		delete(file.path)
		delete(file.content)
	}
	delete(files)
}
