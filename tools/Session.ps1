# Cooperative session state for all worktrees in this local clone.
[CmdletBinding()]
param(
    [ValidateSet('Status', 'Begin', 'Check', 'Pause')]
    [string] $Action = 'Status',
    [string] $Scope,
    [string] $Session
)

$ErrorActionPreference = 'Stop'
$common = git -C $PSScriptRoot rev-parse --path-format=absolute --git-common-dir
if ($LASTEXITCODE -ne 0 -or !$common) { throw 'Cannot verify the project. Stay paused.' }
$directory = Join-Path $common 'myownmmorpg'
$path = Join-Path $directory 'active.json'

if ($Action -eq 'Pause') {
    if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path }
    return 'PAUSED'
}

if ($Action -eq 'Begin') {
    if ([string]::IsNullOrWhiteSpace($Scope)) { throw 'Supply the scope the owner authorized.' }
    $record = [ordered]@{
        session = [guid]::NewGuid().ToString('N')
        scope = $Scope.Trim()
        startedUtc = [datetime]::UtcNow.ToString('o')
    }
    [void][IO.Directory]::CreateDirectory($directory)
    # Never overwrite a different coordinator's session.
    $stream = [IO.File]::Open($path, 'CreateNew', 'Write', 'None')
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes(($record | ConvertTo-Json))
        $stream.Write($bytes, 0, $bytes.Length)
    } finally {
        $stream.Dispose()
    }
}

if (!(Test-Path -LiteralPath $path -PathType Leaf)) {
    if ($Action -eq 'Status') { return 'PAUSED' }
    throw 'PAUSED. Stop work and wait for the owner.'
}
$active = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
if ($active.session -cnotmatch '^[0-9a-f]{32}$' -or [string]::IsNullOrWhiteSpace($active.scope)) {
    throw 'Invalid local session record. Stay paused.'
}
if ($Action -eq 'Check' -and $Session -cne $active.session) {
    throw 'Missing or stale assignment. Stop work.'
}
[pscustomobject]@{ State = 'ACTIVE'; Session = $active.session; Scope = $active.scope; StartedUtc = $active.startedUtc }
