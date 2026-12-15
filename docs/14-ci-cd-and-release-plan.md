# CI/CD, versions, APK artifacts and release notes

This plan distinguishes automated checks from a release claim. A green fast CI job proves only those source checks ran; it does not prove an Android app works on a phone. Current workflow state is described in [`STATUS.md`](STATUS.md), and product test layers are in [`12-product-lifecycle.md`](12-product-lifecycle.md).

## Version identities

Keep these independent and validate each explicitly:

| Version | Meaning |
|---|---|
| Studio SemVer | CLI/application release, `src/core/version.odin`; web package version mirrors it. |
| Android app version | Per-app `versionCode`/`versionName` in the project model; emitted into APK metadata by Gradle. |
| Model schema version | Compatibility of root `model.json` and referenced project data. |
| Android Gradle Plugin version | Build plugin, separate from the local Gradle executable version. |
| Toolchain profile | Odin compiler, Gradle 9.9.3, JDK 21, Android SDK/platform/build-tools, NDK 30 and ABI matrix used for a build. |

A Studio release must not silently increment a generated app's version. A model/schema migration must be documented and tested independently of Studio SemVer.

## Local build policy

For the current Windows workflow:

- Prefer the configured local Gradle 9.9.3 executable and the existing Gradle dependency cache. Do not silently use a project wrapper that downloads a different Gradle distribution; wrapper use should be an explicit, visible project choice with its version printed.
- Prefer installed Android SDK platform/build-tools and NDK 30. Odin Android shared libraries and NativeActivity builds must use the NDK expected by the pinned Odin compiler; record `ODIN_ANDROID_NDK` and ABI targets.
- Do not automatically install SDK/NDK/Gradle or refresh dependencies during a normal build.
- Run Gradle in offline mode by default, using the existing local dependency cache. `--online` is an explicit opt-in when a dependency must be downloaded; `--refresh-dependencies` is also an explicit online operation and conflicts with `--offline`. Missing cached artifacts must produce a clear error rather than a hidden network download.
- Print the executable, complete argument vector, working directory, selected toolchain profile, build variant, and whether offline mode is active.
- Write APKs to a documented project-local path such as `dist/<app>-<variant>.apk`, print the absolute path and checksum, and record those fields in the build report. The install step must consume that exact path or a clearly selected configured artifact—never guess the most recently modified APK.

### Prewarm the local Gradle cache

While online, run the checked-in dependency-only warm-up fixture:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\warm-gradle-cache.ps1
```

It requires the configured Gradle 9.9.3 executable and resolves AGP 9.2.1 plus its plugin family, the current generator's AndroidX/Material baseline, Wayer/WayDirect's older View/test versions, and the versions listed in Cooda's `gradle/libs.versions.toml` (Firebase, navigation/storage, Java utilities, editor/LSP and test artifacts). The fixture uses Google Maven, Maven Central, JitPack and Eclipse's release repository where those dependencies require them. It downloads dependency/plugin artifacts into `GRADLE_USER_HOME`; it does not edit those project checkouts, run their builds, install Android SDK packages, or copy third-party source into this repository.

After a successful online warm-up, verify the cache without network access:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\warm-gradle-cache.ps1 -Offline
```

The warm-up manifest is an explicit, reviewable list rather than a promise to prefetch arbitrary future dependencies. Add entries with their upstream/project provenance and license review when a recipe or importer actually adopts them.

CI may use an isolated runner cache, but it must pin tool versions and cache keys and must not imply that a developer's local cache was used. A cold-cache CI run may need an explicit dependency-download preparation step; subsequent offline verification should be a separate recorded job where practical.

## CI stages

The existing `.github/workflows/ci.yml` runs Linux Odin build/tests and web checks. The first CLI-interface slice adds plain-mode smoke checks; see [`15-cli-interface.md`](15-cli-interface.md). Grow CI in gates so failures are diagnosable:

1. **Fast pull-request checks (Linux):** pinned Odin build, Odin unit/white-box/golden tests, web lockfile install, version check, TypeScript build, documentation/link/diff checks. Upload logs and structured test output on failure.
2. **Windows Android generation/build lane:** pinned Odin compiler, JDK 21, Gradle 9.9.3, Android SDK 36/build-tools and NDK 30. Validate all three sample models, generate to a clean temporary directory, run regeneration/preservation tests, build Java/XML and JNI APKs with Gradle, and build NativeActivity using the declared builder. Save APK metadata, exact commands, traces and reports as CI artifacts.
3. **Device lane (optional/controlled):** emulator or self-hosted Android device tests only when the runner is reliable and authorized. Record API/device/ABI; absence of a device is `not run`, not pass. Never make pull requests silently install on a developer's phone.
4. **Release gate:** only a version tag from a reviewed/merged commit can start packaging. Re-run required checks, verify Studio/web versions match, build release artifacts in a clean pinned environment, and attach checksums/SBOM/license notices if introduced.

Keep secret signing credentials out of repository files/logs. Debug APK generation is suitable for development tests; release signing requires a protected CI secret or user-controlled local signing flow, which must be designed separately.

## Automated release notes and publishing

Automate drafting, not unreviewed claims:

1. Use conventional commit subjects where possible (`feat:`, `fix:`, `docs:`, `test:`, `build:`, `refactor:`). Pull request titles may be used when merge commits squash individual commit messages.
2. On a candidate tag, identify the previous Studio release tag and collect the exact commit range. Generate a draft grouped into Features, Fixes, Developer/Build, Documentation and Breaking Changes. Include commit/PR links and omit merge/noise commits.
3. Add a machine-generated section listing Studio version, toolchain versions, supported runtime/build artifacts, checks actually passed, checks not run, and known limitations. Never infer a device/APK success from source labels alone.
4. Generate the release body as an artifact or draft GitHub Release. A maintainer reviews wording, compatibility/schema notes, artifacts and checksums, then explicitly publishes.
5. After publishing, update a committed `CHANGELOG.md` (or its chosen source of truth) from the reviewed release notes and verify the tag/version consistency. Do not make both a hand-written changelog and generated release body competing sources.

If commits do not follow the expected format, the generator must put them under `Other changes` with their full subjects instead of guessing their effect. Breaking-change declarations and Android schema/runtime migrations always require manual review.

## Test and release report contents

A CI/release artifact should contain:

- Studio version, source commit/tag, Odin version/revision, OS/architecture;
- Gradle/AGP/JDK/SDK/build-tools/NDK versions, ABI, variant and offline/cache policy;
- exact generated model/sample and command arguments (redacted where needed);
- per-stage trace and exit result: model load, validation, codegen/write plan, compiler/build, APK discovery, optional install/launch/log capture;
- APK path, package/version metadata, file size and SHA-256 if built;
- passed/failed/skipped/not-run distinction, plus device/API identity where applicable;
- links to logs and generated HTML/JSON test reports.

Reports must distinguish `passed`, `failed`, `skipped`, `not configured` and `not run`. A missing phone/device test is never displayed as a successful runtime test.

## Release acceptance checklist

- [ ] Studio SemVer in Odin and web metadata matches the tag.
- [ ] Schema compatibility/migrations and Android app version behavior reviewed.
- [ ] CI fast checks pass on the release commit.
- [ ] Windows pinned-toolchain build lane passes or deviations are explicitly approved/documented.
- [ ] Generated Java/XML, Java/XML/Odin JNI and NativeActivity APK artifacts have the claimed build status.
- [ ] APK filenames, variants, package/version metadata and checksums are recorded.
- [ ] Device checks are accurately marked pass/fail/not run with device/API details.
- [ ] Draft notes are generated from the correct tag range and reviewed; known limitations and breaking changes are explicit.
- [ ] Release artifacts are attached; signing/secrets and licenses are handled safely.
- [ ] Human approval publishes the release; no automation publishes from an unreviewed branch.
