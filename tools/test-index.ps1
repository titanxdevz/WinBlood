param([string]$Find = (Join-Path $PSScriptRoot '..\wb-find.exe'))
$ErrorActionPreference = 'Stop'
$root = Join-Path ([IO.Path]::GetTempPath()) ('wb-index-' + [guid]::NewGuid().ToString('N'))
$oldLocal = $env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA = Join-Path $root 'profile'
    $source = Join-Path $root 'documents'
    $index = Join-Path $env:LOCALAPPDATA 'WinBlood\files.txt'
    foreach ($name in 'folder A','folder B','.private','node_modules') {
        $folder = New-Item -ItemType Directory -Path (Join-Path $source $name) -Force
        [IO.File]::WriteAllText((Join-Path $folder.FullName 'Résumé 文.txt'),'not indexed')
    }
    & $Find --index $source
    if ($LASTEXITCODE -ne 0) { throw 'First scan failed' }
    $paths = [IO.File]::ReadAllLines($index)
    if ($paths.Count -ne 2 -or ($paths -match 'private|node_modules|not indexed')) { throw "Unexpected index contents $paths" }
    foreach ($item in $paths) {
        if (!(Test-Path -LiteralPath $item -PathType Leaf)) { throw 'Unicode path mismatch' }
    }
    $file = Join-Path $source 'added.txt'
    [IO.File]::WriteAllText($file,'')
    & $Find --index $source
    if ($LASTEXITCODE -ne 0 -or [IO.File]::ReadAllLines($index).Count -ne 3) { throw 'Index update failed' }
    $hash = (Get-FileHash -LiteralPath $index).Hash
    & $Find --index 'relative'
    if ($LASTEXITCODE -ne 2 -or (Get-FileHash -LiteralPath $index).Hash -ne $hash) { throw 'Invalid input damaged index' }
    $mutex = [Threading.Mutex]::new($false,'Local\WinBlood.Index.Writer')
    try {
        & $Find --index $source
        if ($LASTEXITCODE -ne 3 -or (Get-FileHash -LiteralPath $index).Hash -ne $hash) { throw 'Concurrent writer was allowed' }
    } finally { $mutex.Dispose() }
    foreach ($i in 1..750) {
        [IO.Directory]::CreateDirectory((Join-Path $source "folder$i")) | Out-Null
    }
    $profileDir = Split-Path -Parent $index
    $state = Join-Path $profileDir 'index-status.txt'
    $cancel = Join-Path $profileDir 'cancel-index'
    $scanner = Start-Process -FilePath (Resolve-Path $Find) -ArgumentList "--index ""$source""" -WindowStyle Hidden -PassThru
    try {
        $timer = [Diagnostics.Stopwatch]::StartNew()
        while (!$scanner.HasExited -and $timer.ElapsedMilliseconds -lt 10000) {
            try { $running = [IO.File]::ReadAllText($state) -eq 'Scanning' } catch { $running = $false }
            if ($running) { [IO.File]::WriteAllText($cancel,'1'); break }
            Start-Sleep -Milliseconds 1
        }
        if (!$scanner.WaitForExit(15000)) { $scanner.Kill(); throw 'Cancellation timeout' }
        if ($scanner.ExitCode -ne 4 -or (Get-FileHash -LiteralPath $index).Hash -ne $hash) { throw 'Failed to preserve prior index on cancellation' }
    } finally { $scanner.Dispose() }
    $global:LASTEXITCODE = 0
    Write-Host 'Index creation, exclusion, Unicode paths, refresh, mutual exclusion, cancellation and invalid input passed.'
} finally {
    $env:LOCALAPPDATA = $oldLocal
    $resolved = [IO.Path]::GetFullPath($root)
    if ([IO.Path]::GetDirectoryName($resolved) -eq [IO.Path]::GetTempPath().TrimEnd('\') -and [IO.Path]::GetFileName($resolved) -match '^wb-index-[0-9a-f]{32}$' -and (Test-Path -LiteralPath $resolved)) {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
