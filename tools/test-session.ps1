[CmdletBinding()]
param([string]$Bin = (Join-Path $PSScriptRoot '..'))
$ErrorActionPreference = 'Stop'
$dir = Join-Path ([IO.Path]::GetTempPath()) ('WinBlood test ' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($dir) | Out-Null
function Assert-ProgramExit([string]$File, [string]$Arguments, [int]$Expected) {
    $p = Start-Process -FilePath (Join-Path $Bin $File) -ArgumentList $Arguments -WorkingDirectory $dir -PassThru -WindowStyle Hidden
    try {
        if (!$p.WaitForExit(20000)) { $p.Kill(); throw "$File timeout" }
        if ($p.ExitCode -ne $Expected) { throw "$File returned $($p.ExitCode), expected $Expected" }
    } finally { $p.Dispose() }
}
try {
    Assert-ProgramExit 'wb-bar.exe' '--verify-guard' 0
    $photo = Join-Path $dir 'test image.png'
    [IO.File]::WriteAllBytes($photo,[Convert]::FromBase64String('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII='))
    Assert-ProgramExit 'wb-control.exe' "--validate-photo $(('"' + $photo + '"'))" 0
    [IO.File]::WriteAllText($photo,'damaged')
    Assert-ProgramExit 'wb-control.exe' "--validate-photo $(('"' + $photo + '"'))" 1
    Write-Host 'Child supervision, image decoding and malformed input passed.'
} finally {
    if ($photo -and (Test-Path -LiteralPath $photo)) { Remove-Item -LiteralPath $photo }
    [IO.Directory]::Delete($dir,$false)
}
