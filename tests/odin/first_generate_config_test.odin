package asstudio_tests

import "core:testing"
import "core:strings"
import "core:path/filepath"
import "core:os"
import "core:fmt"
import "../../src/app"
import "../../src/parser"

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

	args := []string{"samples/hello.json"}
	code := app.do_generate(args)

	rec(&rec_ctx, "do_generate_missing_o", fmt.tprintf("args=%v exit_code=%d", args, code), code == 2)
	testing.expect_value(t, code, 2)

	if testing.failed(t) {
		fmt.eprintf("\n--- TRACE LOG ---\n%s", rec_dump(&rec_ctx))
	}
}