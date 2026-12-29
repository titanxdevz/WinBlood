[CmdletBinding()]
param(
    [string]$SourceDir = $PSScriptRoot,
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'Programs\WinBlood'),
    [switch]$Uninstall
)

$ErrorActionPreference = 'Stop'

function Update-UserPath {
    param(
        [string]$Directory,
        [switch]$Remove
    )

    $current = [Environment]::GetEnvironmentVariable('Path', 'User')
    $parts = @()
    if ($current) {
        $parts = $current -split ';' | Where-Object { $_ -and $_.Trim() -ne '' }
    }

    $normalizedTarget = $Directory.TrimEnd('\')
    $filtered = $parts | Where-Object { $_.TrimEnd('\') -ine $normalizedTarget }

    if ($Remove) {
        $newPath = ($filtered -join ';')
    } else {
        if ($filtered.Count -eq $parts.Count) {
            $newPath = (($parts + $Directory) -join ';')
        } else {
            return
        }
    }

    [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
}

if ($Uninstall) {
    Update-UserPath -Directory $InstallDir -Remove
    if (Test-Path $InstallDir) {
        Remove-Item -Path $InstallDir -Recurse -Force
        Write-Host "Removed $InstallDir and cleaned User PATH."
    } else {
        Write-Host "WinBlood is not installed at $InstallDir."
    }
    exit 0
}

$executables = @('wb-find.exe', 'winprobe.exe', 'gallery.exe')
$docs = @('README.md', 'LICENSE', 'THIRD_PARTY_NOTICES.md', 'WinBlood-Checksums.txt')

foreach ($exe in $executables) {
    $path = Join-Path $SourceDir $exe
    if (-not (Test-Path $path)) {
        throw "Missing required executable: $path"
    }
}

$checksumFile = Join-Path $SourceDir 'WinBlood-Checksums.txt'
if (Test-Path $checksumFile) {
    foreach ($line in Get-Content $checksumFile) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $digest, $file = $line -split '\s+', 2
        $target = Join-Path $SourceDir $file.Trim()
        if (Test-Path $target) {
            $actual = (Get-FileHash $target -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($actual -ne $digest.Trim().ToLowerInvariant()) {
                throw "Checksum mismatch for $file (expected $digest, got $actual)"
            }
        }
    }
    Write-Host 'Verified SHA-256 checksums.'
}

New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null

foreach ($item in ($executables + $docs)) {
    $src = Join-Path $SourceDir $item
    if (Test-Path $src) {
        Copy-Item -Path $src -Destination (Join-Path $InstallDir $item) -Force
    }
}

Update-UserPath -Directory $InstallDir
Write-Host "Installed WinBlood to $InstallDir and added it to User PATH."
Write-Host 'Open a new terminal and run: wb-find.exe --help  or  wb-find.exe . srch'
