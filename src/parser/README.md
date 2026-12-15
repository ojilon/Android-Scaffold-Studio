# Parser package

`model.odin` defines the owned app model: app identity/runtime/version/SDKs, permissions/assets, screens/states, layouts, and nested widgets. `loader.odin` reads JSON/JSON5 into that model and `destroy_model` releases owned strings and dynamic arrays.

The parser currently reads the Studio model only. It does not import arbitrary Android XML, Java, Gradle, or existing projects. Those import/round-trip ambitions are deferred; see `docs/02-model-schema.md` and `docs/08-roadmap.md`.
