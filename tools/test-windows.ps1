[CmdletBinding()]
param([string]$Bin = (Join-Path $PSScriptRoot '..'))
$ErrorActionPreference = 'Stop'
$oldWarp = $env:BLOOD_UI_FORCE_WARP
try {
    $env:BLOOD_UI_FORCE_WARP = '1'
    foreach ($exe in 'wb-control.exe','wb-launcher.exe') {
        $path = (Resolve-Path -LiteralPath (Join-Path $Bin $exe)).Path
        $process = Start-Process -FilePath $path -WorkingDirectory $Bin -PassThru -WindowStyle Hidden
        try {
            if ($process.WaitForExit(5000)) { throw "$exe exited early with $($process.ExitCode)" }
            $process.Refresh()
            if (!$process.Responding) { throw "$exe failed the responsiveness check" }
            Write-Host "$exe survived five seconds. Working set in bytes $($process.WorkingSet64)."
        } finally {
            if (!$process.HasExited -and (!$process.CloseMainWindow() -or !$process.WaitForExit(3000))) {
                $process.Kill()
                $process.WaitForExit()
            }
            $process.Dispose()
        }
    }
} finally {
    $env:BLOOD_UI_FORCE_WARP = $oldWarp
}
