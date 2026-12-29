param([Parameter(Mandatory)][string]$Setup)
$ErrorActionPreference = 'Stop'
$assembly = [Reflection.Assembly]::LoadFile((Resolve-Path -LiteralPath $Setup).Path)
$engine = $assembly.GetType('WinBloodSetup.InstallEngine',$true)
$flags = [Reflection.BindingFlags]'Static,NonPublic'
$run = $engine.GetMethod('Run',$flags)
$remove = $engine.GetMethod('Uninstall',$flags)
$options = [Activator]::CreateInstance($assembly.GetType('WinBloodSetup.InstallOptions',$true),$true)
$options.AddToUserPath = $false
$options.CreateDesktopShortcut = $false
$options.CreateStartMenuShortcut = $false
$options.EnableForceWarp = $false
$root = Join-Path ([IO.Path]::GetTempPath()) ('WinBloodTest-' + [guid]::NewGuid().ToString('N'))
$options.InstallDir = $root
# A directory collision on the third executable forces a failure after two copies.
$collision = Join-Path $root 'wb-launcher.exe'
[IO.Directory]::CreateDirectory($collision) | Out-Null
$failed = $false
try { $run.Invoke($null,@($options,$null)) }
catch { $failed = $true }
if (!$failed -or (Get-ChildItem -Force -LiteralPath $root).Count -ne 1 -or !(Test-Path -LiteralPath $collision -PathType Container)) {
    throw 'Failed installation did not roll back cleanly'
}
[IO.Directory]::Delete($collision,$false)
$run.Invoke($null,@($options,$null))
$sentinel = Join-Path $root 'unrelated.txt'
[IO.File]::WriteAllText($sentinel,'preserve')
$run.Invoke($null,@($options,$null))
foreach ($name in 'wb-control.exe','wb-launcher.exe','wb-bar.exe','wb-find.exe') {
    if (!(Test-Path -LiteralPath (Join-Path $root $name))) { throw "Missing $name" }
}
$readme = Join-Path $root 'README.md'
[IO.File]::WriteAllText($readme,'edited')
$rejected = $false
try { $run.Invoke($null,@($options,$null)) }
catch { $rejected = $_.Exception.GetBaseException().Message.Contains('manual review') }
if (!$rejected) { throw 'Installer overwrote changed files' }
$remove.Invoke($null,@($root.psobject.BaseObject))
if ([IO.File]::ReadAllText($sentinel) -ne 'preserve' -or [IO.File]::ReadAllText($readme) -ne 'edited') { throw 'User data lost' }
if ((Get-ChildItem -Force -LiteralPath $root).Count -ne 2) { throw 'Unexpected leftovers' }
Remove-Item -LiteralPath $sentinel,$readme
[IO.Directory]::Delete($root,$false)
Write-Host 'Isolated rollback, install, reinstall, collision and removal passed.'
