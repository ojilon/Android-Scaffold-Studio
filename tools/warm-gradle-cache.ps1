param(
    [string]$Gradle = $env:GRADLE,
    [switch]$Offline
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Gradle)) {
    $gradleCommand = Get-Command gradle -ErrorAction Stop
    $Gradle = $gradleCommand.Source
}

$versionOutput = (& $Gradle --version | Out-String)
if ($LASTEXITCODE -ne 0) {
    throw "Could not query Gradle at '$Gradle'."
}
if ($versionOutput -notmatch 'Gradle 9\.9\.3') {
    $versionSummary = ($versionOutput -split "`r?`n" | Select-Object -First 4) -join ' '
    throw "Cache warm-up requires the configured Gradle 9.9.3 installation; found: $versionSummary"
}

$project = Join-Path $PSScriptRoot 'gradle-cache-warmup'
$arguments = @('-p', $project, 'warmGradleCache', '--no-daemon')
if ($Offline) {
    $arguments += '--offline'
}

Write-Host "Using Gradle 9.9.3: $Gradle"
Write-Host "Resolving the pinned Android, test, Firebase and editor dependency sets into the configured local Gradle cache."
& $Gradle @arguments
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}
