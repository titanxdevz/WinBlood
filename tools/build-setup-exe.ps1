[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SourceDir,
    [string]$OutputExe = (Join-Path (Get-Location) 'WinBlood-Setup-x64.exe')
)

$ErrorActionPreference = 'Stop'

$resolvedSource = (Resolve-Path $SourceDir).Path
$resolvedOut = [System.IO.Path]::GetFullPath($OutputExe)
$outParent = Split-Path $resolvedOut -Parent
if ($outParent -and -not (Test-Path $outParent)) {
    New-Item -ItemType Directory -Path $outParent -Force | Out-Null
}

$required = @('wb-find.exe', 'winprobe.exe', 'gallery.exe', 'install.ps1')
foreach ($file in $required) {
    if (-not (Test-Path (Join-Path $resolvedSource $file))) {
        throw "Missing required file in ${resolvedSource}: $file"
    }
}

$workDir = Join-Path $env:TEMP ("winblood-iexpress-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $workDir -Force | Out-Null

try {
    $packageFiles = @('wb-find.exe', 'winprobe.exe', 'gallery.exe', 'install.ps1', 'README.md', 'LICENSE', 'THIRD_PARTY_NOTICES.md', 'WinBlood-Checksums.txt')
    $included = @()
    foreach ($file in $packageFiles) {
        $src = Join-Path $resolvedSource $file
        if (Test-Path $src) {
            Copy-Item $src (Join-Path $workDir $file) -Force
            $included += $file
        }
    }

    $launcher = @'
@echo off
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"
if errorlevel 1 (
  echo.
  echo WinBlood setup failed.
  pause
  exit /b 1
)
echo.
echo WinBlood setup completed successfully.
'@
    Set-Content -Path (Join-Path $workDir 'setup.cmd') -Value $launcher -Encoding ascii
    $included += 'setup.cmd'

    $fileEntries = @()
    $stringsSection = @()
    for ($i = 0; $i -lt $included.Count; $i++) {
        $fileEntries += "%FILE$i%="
        $stringsSection += "FILE$i=`"$($included[$i])`""
    }

    $sedPath = Join-Path $workDir 'winblood.sed'
    $sed = @"
[Version]
Class=IEXPRESS
SEDVersion=3
[Options]
PackagePurpose=InstallApp
ShowInstallProgramWindow=1
HideExtractAnimation=0
UseLongFileName=1
InsideCompressed=0
CAB_FixedSize=0
CAB_ResvCodeSigning=0
RebootMode=N
InstallPrompt=
DisplayLicense=
FinishMessage=WinBlood installed to %LOCALAPPDATA%\Programs\WinBlood and added to User PATH.
TargetName=$resolvedOut
FriendlyName=WinBlood Setup (x64)
AppLaunched=cmd /c setup.cmd
PostInstallCmd=<None>
AdminQuietInstCmd=cmd /c setup.cmd
UserQuietInstCmd=cmd /c setup.cmd
SourceFiles=SourceFiles
[Strings]
$($stringsSection -join "`r`n")
[SourceFiles]
SourceFiles0=$workDir
[SourceFiles0]
$($fileEntries -join "`r`n")
"@
    Set-Content -Path $sedPath -Value $sed -Encoding ascii

    $proc = Start-Process -FilePath "$env:SystemRoot\System32\iexpress.exe" -ArgumentList "/N /Q `"$sedPath`"" -PassThru -NoNewWindow
    if (-not $proc.WaitForExit(30000)) {
        $proc.Kill()
        throw 'iexpress.exe timed out after 30s'
    }
    if ($proc.ExitCode -ne 0 -or -not (Test-Path $resolvedOut)) {
        throw "iexpress.exe failed with exit code $($proc.ExitCode)"
    }

    Write-Host "Built setup executable: $resolvedOut"
}
finally {
    if (Test-Path $workDir) {
        Remove-Item -Path $workDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
