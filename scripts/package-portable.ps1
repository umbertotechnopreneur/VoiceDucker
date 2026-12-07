# VBWR B
# Project: VoiceDucker
# Repository: https://github.com/umbertotechnopreneur/VoiceDucker
# Creator: Umberto Giacobbi | https://umbertogiacobbi.biz
# VibeWare: Human intent, AI execution, and plenty of tokens
# Manifesto: https://umbertogiacobbi.biz/vibeware/manifesto
# Created with AI: OpenAI Codex; portable release packaging, 2026-10-09.
# Human guidance: Umberto Giacobbi requested public Windows x64 and ARM64 ZIPs.
# Evidence: Git history and GitHub Actions; interactive audio checks are separate.
# Copyright (c) 2026 Umberto Giacobbi
# License: MIT - see LICENSE
# VBWR E

[CmdletBinding()]
param(
    [ValidateSet('win-x64', 'win-arm64')]
    [string]$Runtime = 'win-x64'
)

$ErrorActionPreference = 'Stop'
$root = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$folder = Join-Path $root "artifacts/app/$Runtime"
if (-not (Test-Path -LiteralPath (Join-Path $folder 'VoiceDucker.exe'))) {
    throw 'Build the portable Release app before packaging.'
}
[xml]$project = Get-Content -LiteralPath (Join-Path $root 'VoiceDucker.csproj') -Raw
$version = @($project.Project.PropertyGroup.Version | Where-Object { $_ })[0]
$releaseNotes = Join-Path $root "docs/releases/$version.md"
if (-not (Test-Path -LiteralPath $releaseNotes -PathType Leaf)) {
    throw "Missing release notes for VoiceDucker $version at $releaseNotes."
}
Copy-Item -LiteralPath (Join-Path $root 'README.md'), (Join-Path $root 'LICENSE') -Destination $folder
New-Item -ItemType Directory -Force -Path (Join-Path $folder 'docs/screenshots') | Out-Null
Copy-Item -LiteralPath (Join-Path $root 'docs/RELEASING.md'), (Join-Path $root 'docs/DEVELOPMENT.md') -Destination (Join-Path $folder 'docs')
Copy-Item -LiteralPath (Join-Path $root 'docs/screenshots/main-window.png') -Destination (Join-Path $folder 'docs/screenshots')
& python (Join-Path $PSScriptRoot 'collect-notices.py') --mode nuget --output (Join-Path $folder 'third-party-notices')
if ($LASTEXITCODE -ne 0) { throw 'Dependency notice collection failed.' }
New-Item -ItemType Directory -Force -Path (Join-Path $folder 'docs/releases') | Out-Null
Copy-Item -LiteralPath $releaseNotes -Destination (Join-Path $folder 'docs/releases')
$zip = Join-Path $root "artifacts/VoiceDucker-$Runtime.zip"
if (Test-Path -LiteralPath $zip) { throw "Refusing to overwrite an existing package: $zip" }
$stagingZip = Join-Path (Split-Path -Parent $zip) ("{0}.{1}.zip" -f $Runtime, [Guid]::NewGuid())
try {
    Compress-Archive -Path (Join-Path $folder '*') -DestinationPath $stagingZip
    & python (Join-Path $PSScriptRoot 'verify-portable-zip.py') $stagingZip $Runtime
    if ($LASTEXITCODE -ne 0) { throw "Portable ZIP verification failed for $Runtime." }
    [IO.File]::Move($stagingZip, $zip)
}
finally {
    if (Test-Path -LiteralPath $stagingZip) { Remove-Item -LiteralPath $stagingZip -Force }
}
$hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash  $([System.IO.Path]::GetFileName($zip))" | Set-Content -LiteralPath "$zip.sha256" -Encoding ascii
Write-Host "Package ready: $zip"
