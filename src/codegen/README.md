# Codegen package

`generate.odin` and `generate_gradle.odin` turn a validated model plus reusable templates into `GeneratedFile` records. Paths are project-relative; each record is marked generated or user-owned. Template rendering supports explicit placeholders; Odin code assembles loops/fragments and performs escaping for XML/Java/Groovy/JSON contexts.

Codegen emits Android manifest/resources/layouts, generated Java screen bases, user-owned Activity starters, JNI/Odin starters, Gradle files, project config/docs, and asset placeholders. The app layer owns disk writes and overwrite policy. It preserves existing user-owned files and tracks generated paths.

See `docs/04-codegen-and-templates.md` for output ownership and paths. No C++ templates or C++ renderer remain.
