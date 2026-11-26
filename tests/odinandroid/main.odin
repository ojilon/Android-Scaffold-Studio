package main

import "core:fmt"
import "base:runtime"
import "core:c"
import "core:sys/android/native_app_glue"

@(export)
native_hello :: proc "c" (message: cstring) -> c.int {
    context = runtime.default_context()
    fmt.println("Odin says:", message)
    return 0
}

main :: proc() {
    fmt.println("native lib loaded")
}

