[CmdletBinding()]
param([string]$Find = (Join-Path $PSScriptRoot '..\wb-find.exe'),
      [ValidateRange(1,30000)][int]$Count = 10000,
      [ValidateRange(1,50)][int]$Runs = 5)
$ErrorActionPreference = 'Stop'
$dir = Join-Path ([IO.Path]::GetTempPath()) ('WinBloodBench-' + [guid]::NewGuid().ToString('N'))
$before = $env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA = Join-Path $dir 'profile'
    $source = Join-Path $dir 'documents'
    for ($i = 0; $i -lt $Count; $i++) {
        if ($i % 100 -eq 0) {
            $folder = [IO.Directory]::CreateDirectory((Join-Path $source "Batch $i")).FullName
        }
        [IO.File]::WriteAllText((Join-Path $folder "File 文 $i.txt"),'')
    }
    $index = Join-Path $env:LOCALAPPDATA 'WinBlood\files.txt'
    $times = for ($i = 0; $i -lt $Runs; $i++) {
        $watch = [Diagnostics.Stopwatch]::StartNew()
        $null = & $Find --index $source
        $watch.Stop()
        if ($LASTEXITCODE -ne 0 -or [IO.File]::ReadAllLines($index).Length -ne $Count) {
            throw 'Index validation failed'
        }
        $watch.ElapsedMilliseconds
    }
    $sorted = @($times | Sort-Object)
    [pscustomobject]@{
        Files = $Count
        Runs = $Runs
        IndexBytes = (Get-Item -LiteralPath $index).Length
        MedianMs = $sorted[[int][Math]::Floor(($Runs - 1) / 2)]
        SamplesMs = $times -join ', '
    }
} finally {
    $env:LOCALAPPDATA = $before
    $resolved = [IO.Path]::GetFullPath($dir)
    if ([IO.Path]::GetDirectoryName($resolved) -eq [IO.Path]::GetTempPath().TrimEnd('\') -and [IO.Path]::GetFileName($resolved) -match '^WinBloodBench-[0-9a-f]{32}$' -and (Test-Path -LiteralPath $resolved)) {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
