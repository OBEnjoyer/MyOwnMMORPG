# Produce a local-only Windows playtest from tracked files at a single commit.
# Run with PowerShell 7, Go 1.26+ and official Godot 4.8-stable x64.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OutputDirectory,
    [string]$Godot = 'godot',
    [string]$Go = 'go',
    [string]$Template = (Join-Path $env:APPDATA 'Godot/export_templates/4.8.stable/windows_release_x86_64.exe'),
    [string]$NoticeDirectory = '',
    [string]$Revision = 'HEAD'
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (-not $IsWindows -or -not [Environment]::Is64BitOperatingSystem) {
    throw 'Use 64-bit Windows and PowerShell 7.'
}
$repo = Split-Path -Parent $PSScriptRoot
$commit = git -C $repo rev-parse --verify --end-of-options "$Revision^{commit}"
if ($LASTEXITCODE -ne 0) { throw 'Choose an existing commit.' }
$version = & $Godot --version
if ($LASTEXITCODE -ne 0 -or "$version" -notmatch '^4\.8\.stable\.official\.') {
    throw 'Use the official Godot 4.8-stable console executable.'
}
if ((Get-FileHash -Algorithm SHA256 -LiteralPath $Template).Hash -ne '582330ED96D4981BC408E6DB5CF2C46033C5E46C43254F229A6AB1EE1711F9EB') {
    throw 'Expected the official Godot 4.8-stable Windows x86_64 release template.'
}
$dest = [IO.Directory]::CreateDirectory([IO.Path]::GetFullPath($OutputDirectory)).FullName
$zip = Join-Path $dest "Bellwater-Windows-x64-$($commit.Substring(0, 8)).zip"
if (Test-Path -LiteralPath $zip) { throw "Already exists $zip" }
$work = Join-Path ([IO.Path]::GetTempPath()) ("Bellwater-" + [guid]::NewGuid().ToString('N'))
$source = Join-Path $work 'src'
$out = Join-Path $work 'Bellwater'
$licenses = Join-Path $out 'Notices'
[void][IO.Directory]::CreateDirectory($licenses)
try {
    $inputs = Join-Path $work 'source.zip'
    git -C $repo archive --format=zip "--output=$inputs" $commit -- client server go.mod go.sum docs/materials.md
    if ($LASTEXITCODE -ne 0) { throw 'Could not read tracked project files.' }
    [IO.Compression.ZipFile]::ExtractToDirectory($inputs, $source)
    # Earlier revisions have no launcher. Use the tracked packaging helper
    # from this checkout for them, without changing any game or server file.
    $launcherRevision = $commit
    if (-not (git -C $repo ls-tree --name-only $commit -- tools/windowslauncher/main.go)) {
        $launcherRevision = git -C $repo rev-parse HEAD
    }
    $launchArchive = Join-Path $work 'launcher.zip'
    git -C $repo archive --format=zip "--output=$launchArchive" $launcherRevision -- tools/windowslauncher
    if ($LASTEXITCODE -ne 0) { throw 'Cannot find a tracked Windows launcher.' }
    [IO.Compression.ZipFile]::ExtractToDirectory($launchArchive, $source)
    $project = Join-Path $source 'client'
    $log = Join-Path $work 'godot.log'
    & $Godot --headless --path $project --import *> $log
    if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $log -Pattern 'ERROR:' -Quiet)) {
        Get-Content -LiteralPath $log -Tail 25
        throw 'Clean client import failed.'
    }
    $pack = Join-Path $out 'Bellwater.pck'
    & $Godot --headless --path $project --export-pack Windows $pack *> $log
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $pack) -or (Select-String -LiteralPath $log -Pattern 'ERROR:' -Quiet)) {
        Get-Content -LiteralPath $log -Tail 25
        throw 'Game export failed.'
    }
    Copy-Item -LiteralPath $Template -Destination (Join-Path $out 'Bellwater.exe')
    Push-Location -LiteralPath $source
    try {
        $targetOS = & $Go env GOOS
        $targetArch = & $Go env GOARCH
        if ($targetOS -ne 'windows' -or $targetArch -ne 'amd64') { throw 'Expected windows/amd64.' }
        & $Go build -mod=readonly -trimpath -buildvcs=false -ldflags '-s -w' -o (Join-Path $out 'Village.exe') ./server
        if ($LASTEXITCODE -ne 0) { throw 'Server build failed.' }
        $short = $commit.Substring(0, 8)
        & $Go build -mod=readonly -trimpath -buildvcs=false -ldflags "-s -w -X main.revision=$short" -o (Join-Path $out 'StartVillage.exe') ./tools/windowslauncher
        if ($LASTEXITCODE -ne 0) { throw 'Village launcher build failed.' }
        $goRoot = & $Go env GOROOT
        Copy-Item -LiteralPath (Join-Path $goRoot 'LICENSE') -Destination (Join-Path $licenses 'Go.txt')
        $modules = & $Go list -mod=readonly -deps -f '{{with .Module}}{{if not .Main}}{{.Path}}|{{.Dir}}{{end}}{{end}}' ./server
        if ($LASTEXITCODE -ne 0) { throw 'Cannot identify server dependencies.' }
        foreach ($row in ($modules | Where-Object { $_ -match '\|' } | Sort-Object -Unique)) {
            $module, $location = $row.Split('|', 2)
            $notice = Get-ChildItem -LiteralPath $location -Filter 'LICENSE*' -File | Select-Object -First 1
            if (!$notice) { throw "Missing notice for $module" }
            $name = ($module -replace '[^a-zA-Z0-9.-]', '_') + '.txt'
            Copy-Item -LiteralPath $notice.FullName -Destination (Join-Path $licenses $name)
        }
    } finally { Pop-Location }
    Copy-Item -LiteralPath (Join-Path $source 'docs/materials.md') -Destination $licenses
    $notices = @{
        COPYRIGHT = '6ACD88CFABBCDCA0E435CB90B2F90145E06BDD84231B63A420A9EE3585F1A07A'
        LICENSE = 'B0435E3B3E4E55238F05F4B306F30524A1B2E20147810D436EAA554FA6855C80'
    }
    foreach ($key in $notices.Keys) {
        $name = "GODOT_$key.txt"
        $file = Join-Path $licenses $name
        if ($NoticeDirectory) {
            Copy-Item -LiteralPath (Join-Path $NoticeDirectory $name) -Destination $file
        } else {
            Invoke-WebRequest -Uri "https://raw.githubusercontent.com/godotengine/godot/4.8-stable/$key.txt" -OutFile $file
        }
        if ((Get-FileHash -LiteralPath $file).Hash -ne $notices[$key]) { throw "Check $name" }
    }

    $launcher = @(
        '@echo off',
        'setlocal',
        'title Bellwater - Local village',
        '"%~dp0StartVillage.exe"',
        'if errorlevel 1 (pause & exit /b 1)'
    )
    Set-Content -LiteralPath (Join-Path $out 'Play Bellwater.cmd') -Value $launcher -Encoding ascii
    $guide = @(
        'BELLWATER   /   Windows x64 local playtest',
        "Source revision $commit",
        "Launcher revision $launcherRevision",
        '',
        'Extract the entire ZIP and open Play Bellwater.cmd. Keep the server console open while playing.',
        'Choose a character name. Use the same name to resume. Close the game, then press Ctrl+C in the server console.',
        'Close any older village console with Ctrl+C before starting this build.',
        'Saves and pre-launch backups are kept in %LOCALAPPDATA%\Bellwater.',
        'The launcher checks the server before opening the game.',
        'This build is for one PC. It does not host a network session for other computers.',
        '',
        'H replays the guide. Use WASD, arrows or click to move. Click the figure beside the map to run.',
        'Press Enter for chat. Open Friends to add or remove names. G shows gear crafting. M opens the field guide.',
        'J opens your journal. Accept A Frame for the Bell before gathering.',
        'Click the ground to walk. Click a resource and wait for the progress bar.',
        'B opens village activities and the shared ferry project. Esc interrupts work.',
        'Drag with the right mouse button to orbit. Use the wheel to zoom.',
        'Space guards when the reed sprite flashes gold.',
        '',
        'Runtime and material notices are in the Notices folder.'
    )
    Set-Content -LiteralPath (Join-Path $out 'Read me.txt') -Value $guide -Encoding ascii
    [IO.Compression.ZipFile]::CreateFromDirectory($out, $zip, [IO.Compression.CompressionLevel]::Optimal, $true)
    Get-FileHash -Algorithm SHA256 -LiteralPath $zip
} finally {
    # Only clean up the private staging folder made by this invocation.
    $parent = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
    $absolute = [IO.Path]::GetFullPath($work)
    if ((Split-Path -Parent $absolute) -eq $parent -and (Split-Path -Leaf $absolute) -match '^Bellwater-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $absolute -Recurse -Force
    }
}
