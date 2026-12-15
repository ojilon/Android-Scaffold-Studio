# Scaffolding boundary

The active output writer currently lives in `src/app/project_generation.odin`: it creates directories, writes generated files, preserves existing user-owned starters, records `.asstudio/generated-files.txt`, removes stale recorded generated files, copies the source model, and stages model-declared assets.

`src/scaffolder/` is reserved for a future extraction of that filesystem policy from the CLI. Keep code generation about file contents and ownership metadata; keep the writer responsible for disk and overwrite behavior. See `docs/01-architecture.md` and `docs/04-codegen-and-templates.md`.
