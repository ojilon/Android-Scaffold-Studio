# Core package

`src/core/config.odin` resolves Android/Odin tool paths from explicit settings, environment variables, user config, and SDK subdirectory discovery. `config show` displays the resolved view; `config set` edits the user-level `asstudio` JSON file. `version.odin` holds the Studio CLI SemVer (`ASSTUDIO_VERSION`); it is distinct from Android app `versionCode`/`versionName` and model `schemaVersion`.

This package should stay independent of app models, the CLI, Android UI, and generated projects. Platform-specific build decisions belong in the app/build layer. See `README.md` for precedence and config keys.
