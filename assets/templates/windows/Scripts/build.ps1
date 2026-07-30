param(
    [ValidateSet("win-x64", "win-arm64")]
    [string]$Runtime = "win-x64",
    [switch]$SelfContained
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$ProjectFile = Join-Path $ProjectRoot "DesktopPet/DesktopPet.csproj"
$OutputDirectory = Join-Path $ProjectRoot "dist/$Runtime"
$SelfContainedValue = if ($SelfContained) { "true" } else { "false" }

dotnet publish $ProjectFile `
    --configuration Release `
    --runtime $Runtime `
    --self-contained $SelfContainedValue `
    --output $OutputDirectory

if ($LASTEXITCODE -ne 0) {
    throw "dotnet publish failed with exit code $LASTEXITCODE"
}

$Executable = Join-Path $OutputDirectory "DesktopPet.exe"
if (-not (Test-Path $Executable)) {
    throw "Build completed without producing $Executable"
}
Write-Output $Executable
