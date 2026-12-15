package asstudio_tests

import "core:testing"
import "core:strings"
import "base:runtime"
import "core:reflect"
import "core:fmt"

//Capture what used to be scattered printf line
// so that tests can assert on data flow
// and still print a clear trace when inspacting a case
Trace_Entry :: struct {
    stage: string,
    detail: string,
    ok: bool,
    loc: runtime.Source_Code_Location,
}

Trace_Recoder :: struct {
    entries: [dynamic]Trace_Entry,
}

recorder_init :: proc() -> Trace_Recoder {
    return Trace_Recoder{entries = make([dynamic]Trace_Entry)}
}

recorder_destroy :: proc(r: ^Trace_Recoder) {
    delete(r.entries)
}

// Call with defualt `loc := #caller_location` so as to know which
// test/helper line recorded it.
rec :: proc(r: ^Trace_Recoder, stage, detail: string, ok := true, loc := #caller_location) {
    append(&r.entries, Trace_Entry{
        stage = stage,
        detail = detail,
        ok = ok,
        loc = loc,
    })
}

rec_dump :: proc(r: ^Trace_Recoder) -> string {
    b: strings.Builder
    strings.builder_init(&b)
    defer strings.builder_destroy(&b)

    for e, i in r.entries {
        tag := e.ok ? "OK " : "FAIL"
        fmt.sbprint(&b,
            "[%d] %s %-20s | %s(%s:%d)\n",
            i,
            tag,
            e.stage,
            e.detail,
            e.loc.file_path,
            e.loc.line,
        )
    }
    return strings.to_string(b)
}

// Inspect any struct's string fields via core:reflect so tests don't
// hardcode repititive per-field checks when verifying struct snapshots.
format_string_fields :: proc(v: any, allocator := context.allocator) -> string {
    base := reflect.type_info_base(type_info_of(v.id))
    st, ok := base.variant.(^runtime.Type_Info_Struct)
    if !ok {
        return "<not-a-struct>"
    }

    b: strings.Builder
    strings.builder_init(&b, allocator)
    //defer strings.builder_destroy(&b)
    // No defer builder_destroy(&b) here because we return its buffer at the end.

    strings.write_string(&b, "{")
    first := true

    for field_type, idx in st.types[:st.field_count] {
        if field_type.id == typeid_of(string) {
            if !first {
                strings.write_string(&b, ", ")
            }
            first = false

            ptr := uintptr(v.data) + st.offsets[idx]
            val := (^string)(rawptr(ptr))^
            fmt.sbprint(&b,"%s=%q", st.names[idx], val)
        }
    }

    strings.write_string(&b, "}")
    return strings.to_string(b)
}
