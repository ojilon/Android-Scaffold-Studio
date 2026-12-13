# Windows 11 setup

This guide reflects the Windows toolchain versions supplied for this project. The Linux agent workspace is a separate environment; its missing Android tools do not mean they are missing from the Windows machine.

## Toolchain baseline

| Component | Supplied / project-aligned value |
|---|---|
| OS | Windows 11 |
| Java | JDK 21 |
| Gradle | 9.9.3 (installed on the machine and used from `PATH` or the CLI config) |
| Android SDK | `android-36` and `android-36.1`; the model defaults to `compileSdk: 36`, `targetSdk: 34` |
| Build Tools | 34 through 37 are installed |
| NDK | Version 30 for Odin native builds; legacy `ndk-bundle` 22 is not the configured NDK |
| Platform Tools | 37.0.0 |
| Browser preview | pnpm 12.26.0 and TypeScript 7.0.2 |
| Generated Android Gradle Plugin | 9.2.1 by default (verified with Gradle 9.9.3); each generated project can override it |

The Java/XML starter defaults to `minSdk: 26`. Odin's Android bindings require API 29 or newer, so both Odin JNI and NativeActivity samples stay at `minSdk: 29`. Do not lower that Odin minimum to 26.

## Environment variables

The default Android SDK location is `%LOCALAPPDATA%\Android\Sdk`. If Android Studio installed it elsewhere, use that actual location. Set user-level environment variables through **System Properties → Environment Variables**, then open a new PowerShell window. The following is a PowerShell-session example; replace the JDK path if necessary:

```powershell
$env:JAVA_HOME = 'C:\Path\To\jdk-21'
$env:ANDROID_HOME = Join-Path $env:LOCALAPPDATA 'Android\Sdk'
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:ODIN_ANDROID_SDK = $env:ANDROID_HOME

# Select the installed, versioned NDK 30 directory (not ndk-bundle / NDK 22).
$ndkRoot = Join-Path $env:ANDROID_HOME 'ndk'
$ndk30 = Get-ChildItem $ndkRoot -Directory |
  Where-Object { $_.Name -match '^30\.' } |
  Sort-Object Name -Descending |
  Select-Object -First 1
if (-not $ndk30) { throw 'No versioned NDK 30 installation found under ANDROID_HOME\ndk' }
$env:ODIN_ANDROID_NDK = $ndk30.FullName
$env:ANDROID_NDK_HOME = $env:ODIN_ANDROID_NDK

# Keep the installed Gradle 9.9.3, Android platform tools, and Odin compiler on PATH.
$env:PATH = "$env:ANDROID_HOME\platform-tools;$env:PATH"
```

Add the installed Gradle `bin` directory and Odin compiler directory to `PATH` if they are not already present. The CLI uses the `gradle` command from `PATH` by default. Alternatively, configure explicit paths after building the CLI:

```powershell
.\build\asstudio.exe config set sdk $env:ANDROID_HOME
.\build\asstudio.exe config set ndk $env:ODIN_ANDROID_NDK
.\build\asstudio.exe config set java_home $env:JAVA_HOME
.\build\asstudio.exe config set gradle 'C:\Path\To\gradle-9.9.3\bin\gradle.bat'
.\build\asstudio.exe config set adb (Join-Path $env:ANDROID_HOME 'platform-tools\adb.exe')
.\build\asstudio.exe config show
```

Environment variables take precedence over saved CLI configuration. The CLI's config file is `%APPDATA%\asstudio\config.json` on Windows.

## Verify installed tools

```powershell
java -version
$env:JAVA_HOME
gradle --version       # confirm Gradle 9.9.3 and JVM 21
adb version
odin version
pnpm --version         # 12.26.0
```

The Android SDK Manager should show at least Android SDK Platform 36, Android SDK Build-Tools, Platform-Tools, and the versioned NDK 30. API 36.1 may remain installed as well. The Java/XML and JNI Gradle projects use the model's explicit `compileSdk` and `targetSdk`; installing a newer platform does not silently change those fields. The NativeActivity `odin_bundle` path is different: upstream Odin selects the newest installed platform and fixes its APK minimum/version metadata. Use the Gradle builder when exact `targetSdk`, `compileSdk`, or Android app version fields must be honored.

## Build and use the CLI

With Odin installed and on `PATH`, build the Windows executable and validate/generate the starter project:

```powershell
.\tools\build-cli.bat
.\build\asstudio.exe --version
.\build\asstudio.exe validate samples\hello.json
.\build\asstudio.exe generate samples\hello.json -o generated\hello
.\build\asstudio.exe build generated\hello
```

To make a NativeActivity project honor the model's SDK/version metadata, select Gradle explicitly:

```powershell
.\build\asstudio.exe generate samples\native-activity.json `
  -o generated\native-activity --builder gradle
.\build\asstudio.exe build generated\native-activity
```

The default generated Gradle plugin version is 9.2.1. It can be overridden at generation time with `--gradle-plugin-version <version>` or in the user-owned `asstudio.project.json` field `androidGradlePluginVersion`. Keep the Android Gradle Plugin and installed Gradle versions compatible when changing either.

## Browser preview with pnpm

```powershell
cd web
pnpm --version
pnpm install --frozen-lockfile
pnpm exec tsc --version   # 7.0.2
pnpm check:version
pnpm build
pnpm dev
```

The web preview only edits/previews model JSON. It does not invoke Odin, Gradle, adb, or Android SDK tools. CI uses pnpm 12.26.0 and Node 22 to run the version check and production build.

## What the Linux workspace can and cannot verify

The available agent workspace is Linux and does not have the Windows JDK, Gradle, Android SDK/NDK, or an attached Android device. Its local checks cover the web build, Odin compile/tests only if a compiler is available, and static repository checks; Windows Android APK/device validation must be run on the supplied Windows setup. See [project status](STATUS.md) for the checks actually completed.