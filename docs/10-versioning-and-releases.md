# Versioning and releases

Android Scaffold Studio has several intentionally separate version numbers. Do not use an Android app's `versionCode` or `versionName` as the version of the Studio tool.

## Version identities

| Version | Source of truth | Purpose |
|---|---|---|
| Studio release version (SemVer) | `src/core/version.odin` (`core.ASSTUDIO_VERSION`) | CLI/tool release; printed by `asstudio --version` |
| Browser package version | `web/package.json` `version` | Kept equal to the Studio SemVer; `pnpm check:version` detects drift |
| Android app version | Each model's `app.versionCode` and `app.versionName` | Version metadata of a generated Android app; emitted into Gradle builds |
| Model schema version | Each model's `schemaVersion` | Compatibility of the JSON model format, not a product release |
| Android Gradle Plugin version | Generated `asstudio.project.json` `androidGradlePluginVersion` | Android build-tool version, independent of Studio and app versions |

The initial Studio release version is **0.1.0**. This is a pre-1.0 experimental tool; minor releases may still change interfaces. Keep the Studio constant and browser package version equal and run `pnpm --dir web check:version` after a bump.

## Bumping the Studio version

1. Choose a SemVer version (`MAJOR.MINOR.PATCH`; use a pre-release suffix such as `-rc.1` when appropriate).
2. Update `ASSTUDIO_VERSION` in `src/core/version.odin` and `version` in `web/package.json` to the same value.
3. Refresh the pnpm lockfile from `web/`: `pnpm install --lockfile-only`.
4. Run `pnpm check:version` and `pnpm build` in `web/`; run `odin build src/app -out:build/asstudio -collection:src=src` and `odin test tests/odin -collection:src=src` with the pinned/supported compiler.
5. Review release notes and the final diff. After the release change is merged and verified, create an annotated tag such as `v0.2.0` and publish release notes for that tag.

Do not create a release tag merely to version an unmerged working branch. CI checks that the CLI and browser package versions agree; the workflow does not publish releases or tags automatically.

## Android app versions

Increment `app.versionCode` and set `app.versionName` in the app's model when that Android application changes. Those values are independent for each generated app and are not inferred from the Studio SemVer. The Gradle builder emits both values. At the referenced upstream Odin bundler implementation, `odin bundle android` hardcodes version code `1` and version name `1.0`; use the Gradle builder for custom Android app versions.

`schemaVersion` is also independent. Change it only when the JSON model format needs a compatibility boundary, and document the reader/migration behavior in the model schema guide.

## Tool-version overrides

The default Android Gradle Plugin version used for generated Gradle projects is 9.3.2. It is a build-tool setting, not an app or Studio version. A generated project can override it in its user-owned `asstudio.project.json` file or via `--gradle-plugin-version`; keep it compatible with the Gradle distribution installed on that machine.