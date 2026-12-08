# Validator rules

`asstudio validate <model.json|project-dir>` loads the model and prints one or more `[Vxxx] <json-path>: <message>` diagnostics. Generation/build refuses to proceed if any rule fails. IDs are stable enough to use in tests and issue reports; add a focused sample under `samples/invalid/` when introducing a new failure family.

| Rule | Scope |
|---|---|
| V001 | Duplicate widget IDs within a screen and IDs reserved for generated screen-state views. |
| V002 | Invalid Java handler names, missing widget IDs for handlers, and handler-name collisions after Java method generation. |
| V003 | Unsupported root layout or widget type. |
| V004 | Empty app name or malformed Java/Android application ID. |
| V005 | XML runtime screen requirements, screen ID format, and duplicate screen IDs. |
| V006 | Screen state names, duplicates, empty declarations, and required `content` state. |
| V007 | `minSdk`, `targetSdk`, and `compileSdk` bounds/ordering. |
| V008 | Widget ID format (lowercase Android resource / Java field pattern). |
| V009 | Java keywords that cannot become generated field names. |
| V010 | Schema version, runtime choice, version metadata, icon reference, orientation, permission names, Odin API 29 minimum, and NativeActivity/XML incompatibility. |
| V011 | Navigation requires an ID, cannot combine with `onClick`, and must name an existing screen. |
| V012 | Children only on containers; image resource references; width, height, margin, and padding dimensions. |
| V013 | Asset kind, safe model-relative source, icon filename extension, safe target area, and destination collisions. |

## Extension policy

Keep model-structure errors in the loader where the JSON shape cannot be read. Keep Android meaning and cross-reference checks in the validator. Make diagnostics name the field and index with JSON paths, and prefer correcting the model over repairing generated files.

Not every Android platform restriction is modeled yet. XML widget support, drawable formats, permission policy, signing and ABI availability still need Android SDK/build/device verification. A passing validator means “supported by this generator model,” not “guaranteed Android runtime correctness.”
