package asstudio_tests

import "../../src/parser"
import "../../src/validator"
import "../../src/codegen"
import "core:strings"
import "core:testing"

NATIVE_MODEL := `{
  "schemaVersion": 1,
  "app": {
    "name": "Native Window",
    "package": "org.example.nativeapp",
    "runtime": "odin_native_activity",
    "versionCode": 1,
    "versionName": "1.0",
    "minSdk": 29,
    "targetSdk": 34,
    "compileSdk": 36
  },
  "screens": []
}`

HELLO_MODEL := `{
  "schemaVersion": 1,
  "app": {
    "name": "Hello",
    "package": "org.example.hello",
    "versionCode": 2,
    "versionName": "1.2",
    "runtime": "java_xml",
    "minSdk": 26,
    "targetSdk": 34,
    "compileSdk": 36
  },
  "screens": [{
    "id": "home",
    "states": ["loading", "content", "error"],
    "layout": {
      "type": "column",
      "children": [{"type":"button", "id":"retry", "text":"Retry", "onClick":"retry"}]
    }
  }]
}`

DEFAULTS_MODEL := `{
  "schemaVersion": 1,
  "app": { "name": "Default values", "package": "org.example.defaults" }
}`

ODIN_DEFAULTS_MODEL := `{
  "schemaVersion": 1,
  "app": { "name": "Odin defaults", "package": "org.example.odin", "runtime": "odin_native_activity" },
  "screens": []
}`

@(test)
test_android_metadata_defaults_match_setup :: proc(t: ^testing.T) {
    model, load_err, ok := parser.load_from_bytes(transmute([]byte)DEFAULTS_MODEL)
    testing.expect(t, ok, load_err.message)
    if !ok do return
    defer parser.destroy_model(&model)

    testing.expect_value(t, model.app.min_sdk, 26)
    testing.expect_value(t, model.app.target_sdk, 34)
    testing.expect_value(t, model.app.compile_sdk, 36)

    native_model, native_err, native_ok := parser.load_from_bytes(transmute([]byte)ODIN_DEFAULTS_MODEL)
    testing.expect(t, native_ok, native_err.message)
    if !native_ok do return
    defer parser.destroy_model(&native_model)
    testing.expect_value(t, native_model.app.min_sdk, 29)
}

@(test)
test_model_defaults_and_validation :: proc(t: ^testing.T) {
    model, load_err, ok := parser.load_from_bytes(transmute([]byte)HELLO_MODEL)
    testing.expect(t, ok, load_err.message)
    if !ok do return
    defer parser.destroy_model(&model)

    testing.expect_value(t, model.app.pckg, "org.example.hello")
    testing.expect_value(t, model.app.version_code, 2)
    testing.expect_value(t, model.app.runtime_mode, parser.RUNTIME_JAVA_XML)
    testing.expect_value(t, len(model.screens), 1)

    violations := validator.validate(model)
    defer destroy_test_violations(violations)
    testing.expect_value(t, len(violations), 0)
}

@(test)
test_native_activity_needs_api_29 :: proc(t: ^testing.T) {
    invalid, _ := strings.replace_all(HELLO_MODEL, "java_xml", "odin_native_activity")
    defer delete(invalid)
    model, load_err, ok := parser.load_from_bytes(transmute([]byte)invalid)
    testing.expect(t, ok, load_err.message)
    if !ok do return
    defer parser.destroy_model(&model)

    violations := validator.validate(model)
    defer destroy_test_violations(violations)
    found := false
    for violation in violations {
        if violation.path == "$.app.minSdk" && strings.contains(violation.message, "29") do found = true
    }
    testing.expect(t, found, "expected the NativeActivity API 29 validation")
}

@(test)
test_codegen_emits_gradle_and_xml_scaffold :: proc(t: ^testing.T) {
    model, load_err, ok := parser.load_from_bytes(transmute([]byte)HELLO_MODEL)
    testing.expect(t, ok, load_err.message)
    if !ok do return
    defer parser.destroy_model(&model)

    files, generation_err := codegen.generate_all(model, "templates")
    testing.expect_value(t, generation_err, "")
    defer destroy_test_files(files)

    found_manifest := false
    found_layout := false
    found_screen_base := false
    found_gradle := false
    found_user_activity := false
    for file in files {
        if strings.has_suffix(file.path, ".java") {
            testing.expect(t, !strings.contains(file.content, "%!("), "generated Java contains an Odin fmt placeholder error")
        }
        if file.path == "app/src/main/AndroidManifest.xml" {
            found_manifest = true
            testing.expect(t, !strings.contains(file.content, "package=\"org.example.hello\""), "Gradle manifest should take its namespace from app/build.gradle")
        }
        if file.path == "app/src/main/res/layout/home.xml" do found_layout = true
        if strings.has_suffix(file.path, "/HomeScreenBase.java") {
            found_screen_base = true
            testing.expect(t, strings.contains(file.content, `setState("content");`), "screens with states should start in content, not remain stuck loading")
        }
        if file.path == "app/build.gradle" do found_gradle = true
        if strings.has_suffix(file.path, "/HomeActivity.java") && file.user_owned do found_user_activity = true
    }
    testing.expect(t, found_manifest, "manifest scaffold is missing")
    testing.expect(t, found_layout, "screen XML scaffold is missing")
    testing.expect(t, found_screen_base, "generated Java base class is missing")
    testing.expect(t, found_gradle, "Gradle app module is missing")
    testing.expect(t, found_user_activity, "user-owned Activity starter is missing")
}

@(test)
test_native_bundle_manifest_uses_upstream_activity_and_package :: proc(t: ^testing.T) {
    model, load_err, ok := parser.load_from_bytes(transmute([]byte)NATIVE_MODEL)
    testing.expect(t, ok, load_err.message)
    if !ok do return
    defer parser.destroy_model(&model)

    options := codegen.GenerationOptions{builder = "odin_bundle"}
    files, generation_err := codegen.generate_all(model, "templates", options)
    testing.expect_value(t, generation_err, "")
    defer destroy_test_files(files)

    found_manifest := false
    for file in files {
        if file.path == "app/src/main/AndroidManifest.xml" {
            found_manifest = true
            testing.expect(t, strings.contains(file.content, `package="org.example.nativeapp"`), "odin_bundle manifest needs its package attribute")
            testing.expect(t, strings.contains(file.content, "org.odin_lang.OdinActivity"), "odin_bundle manifest should name the upstream OdinActivity")
            testing.expect(t, !strings.contains(file.content, "android:versionCode"), "bundler version metadata is supplied by its AAPT2 command flags")
        }
    }
    testing.expect(t, found_manifest, "NativeActivity manifest scaffold is missing")
}

@(private)
destroy_test_violations :: proc(violations: [dynamic]validator.RuleViolation) {
    // Rule IDs and diagnostic text are static or temporary-allocator strings.
    // Only the dynamic violation slice is owned by this result.
    delete(violations)
}

@(private)
destroy_test_files :: proc(files: [dynamic]codegen.GeneratedFile) {
    for file in files {
        delete(file.path)
        delete(file.content)
    }
    delete(files)
}
