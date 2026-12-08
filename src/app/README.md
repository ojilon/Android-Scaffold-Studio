# App package

`src/app/main.odin` is the CLI entry point. The package coordinates the parser, validator, code generator, project writer, configured Android/Odin tools, Gradle/Odin builds, and adb operations.

Commands: `validate`, `generate`, `build`, `install`, `run`, `logcat`, `test`, and `config`. See `README.md` for usage and `docs/STATUS.md` for verified state. External commands run as argument vectors and stream stdout/stderr to the terminal.

Project-level build settings live in `asstudio.project.json`; SDK/JDK/NDK/tool paths live in environment variables or the user config. Keep the browser UI outside this package; the CLI must remain usable without it.
