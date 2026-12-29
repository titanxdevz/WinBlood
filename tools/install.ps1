[CmdletBinding()]
param(
    [string]$SourceDir = $PSScriptRoot,
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'Programs\WinBlood'),
    [switch]$CreateShortcuts,
    [switch]$ForceWarp,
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

function Get-ShortcutPaths {
    $desktop = [Environment]::GetFolderPath('Desktop')
    $startMenuDir = Join-Path ([Environment]::GetFolderPath('Programs')) 'WinBlood'
    return @{
        DesktopDir   = $desktop
        StartMenuDir = $startMenuDir
        Desktop      = (Join-Path $desktop 'WinBlood.lnk')
        StartMenu    = (Join-Path $startMenuDir 'WinBlood.lnk')
    }
}

function New-WinBloodShortcut {
    param(
        [string]$ShortcutPath,
        [string]$TargetPath,
        [string]$WorkingDirectory,
        [string]$Description = 'WinBlood Control Center'
    )

    $parent = Split-Path $ShortcutPath -Parent
    if ($parent -and -not (Test-Path $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }

    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($ShortcutPath)
    $shortcut.TargetPath = $TargetPath
    $shortcut.WorkingDirectory = $WorkingDirectory
    $shortcut.Description = $Description
    $shortcut.IconLocation = "$TargetPath,0"
    $shortcut.Save()
}

function Remove-WinBloodShortcuts {
    $paths = Get-ShortcutPaths
    $names = @('WinBlood.lnk', 'WinBlood Bar.lnk', 'WinBlood Launcher.lnk')
    foreach ($name in $names) {
        foreach ($dir in @($paths.DesktopDir, $paths.StartMenuDir)) {
            $lnk = Join-Path $dir $name
            if (Test-Path $lnk) {
                Remove-Item -Path $lnk -Force -ErrorAction SilentlyContinue
            }
        }
    }
    if (Test-Path $paths.StartMenuDir) {
        $remaining = Get-ChildItem -Path $paths.StartMenuDir -Force -ErrorAction SilentlyContinue
        if (-not $remaining) {
            Remove-Item -Path $paths.StartMenuDir -Force -ErrorAction SilentlyContinue
        }
    }
}

function Test-D3D12ShaderModel60 {
    $probeType = 'WinBloodInstaller.D3D12Probe'
    if (-not ($probeType -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

namespace WinBloodInstaller
{
    public sealed class D3D12ProbeResult
    {
        public string AdapterName;
        public bool HardwareD3D12Supported;
        public bool ShaderModel60Supported;
        public int HighestShaderModel;
    }

    public static class D3D12Probe
    {
        private const int D3D_FEATURE_LEVEL_11_0 = 0xb000;
        private const int D3D12_FEATURE_SHADER_MODEL = 7;
        private const int D3D_SHADER_MODEL_6_0 = 0x60;
        private const uint DXGI_ADAPTER_FLAG_SOFTWARE = 2;

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct DXGI_ADAPTER_DESC1
        {
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
            public string Description;
            public uint VendorId;
            public uint DeviceId;
            public uint SubSysId;
            public uint Revision;
            public UIntPtr DedicatedVideoMemory;
            public UIntPtr DedicatedSystemMemory;
            public UIntPtr SharedSystemMemory;
            public long AdapterLuid;
            public uint Flags;
        }

        [UnmanagedFunctionPointer(CallingConvention.StdCall)]
        private delegate int EnumAdapters1Delegate(IntPtr factory, uint adapter, out IntPtr ppAdapter);

        [UnmanagedFunctionPointer(CallingConvention.StdCall)]
        private delegate int GetDesc1Delegate(IntPtr adapter, out DXGI_ADAPTER_DESC1 desc);

        [UnmanagedFunctionPointer(CallingConvention.StdCall)]
        private delegate int CheckFeatureSupportDelegate(IntPtr device, int feature, ref int data, int dataSize);

        [DllImport("dxgi.dll")]
        private static extern int CreateDXGIFactory1(ref Guid riid, out IntPtr ppFactory);

        [DllImport("d3d12.dll")]
        private static extern int D3D12CreateDevice(IntPtr pAdapter, int minimumFeatureLevel, ref Guid riid, out IntPtr ppDevice);

        public static D3D12ProbeResult Check()
        {
            var result = new D3D12ProbeResult
            {
                AdapterName = "Unknown GPU",
                HardwareD3D12Supported = false,
                ShaderModel60Supported = false,
                HighestShaderModel = 0
            };

            IntPtr factory = IntPtr.Zero;
            try
            {
                Guid iidFactory1 = new Guid("770aae78-f26f-4dba-a829-253c83d1b387");
                if (CreateDXGIFactory1(ref iidFactory1, out factory) < 0 || factory == IntPtr.Zero)
                {
                    return result;
                }

                IntPtr factoryVtbl = Marshal.ReadIntPtr(factory);
                var enumAdapters1 = (EnumAdapters1Delegate)Marshal.GetDelegateForFunctionPointer(
                    Marshal.ReadIntPtr(factoryVtbl, 12 * IntPtr.Size),
                    typeof(EnumAdapters1Delegate));

                Guid iidDevice = new Guid("189819f1-1db6-4b57-be54-1821339b85f7");
                uint index = 0;
                while (true)
                {
                    IntPtr adapter = IntPtr.Zero;
                    int hrEnum = enumAdapters1(factory, index, out adapter);
                    index++;
                    if (hrEnum < 0 || adapter == IntPtr.Zero) break;

                    try
                    {
                        IntPtr adapterVtbl = Marshal.ReadIntPtr(adapter);
                        var getDesc1 = (GetDesc1Delegate)Marshal.GetDelegateForFunctionPointer(
                            Marshal.ReadIntPtr(adapterVtbl, 10 * IntPtr.Size),
                            typeof(GetDesc1Delegate));

                        DXGI_ADAPTER_DESC1 desc;
                        if (getDesc1(adapter, out desc) < 0) continue;

                        bool isSoftware = (desc.Flags & DXGI_ADAPTER_FLAG_SOFTWARE) != 0 ||
                                          (desc.VendorId == 0x1414 && desc.DeviceId == 0x008c);
                        if (isSoftware) continue;

                        result.AdapterName = string.IsNullOrWhiteSpace(desc.Description)
                            ? "Hardware GPU"
                            : desc.Description.Trim();

                        IntPtr device = IntPtr.Zero;
                        if (D3D12CreateDevice(adapter, D3D_FEATURE_LEVEL_11_0, ref iidDevice, out device) >= 0 && device != IntPtr.Zero)
                        {
                            try
                            {
                                result.HardwareD3D12Supported = true;
                                IntPtr deviceVtbl = Marshal.ReadIntPtr(device);
                                var checkFeature = (CheckFeatureSupportDelegate)Marshal.GetDelegateForFunctionPointer(
                                    Marshal.ReadIntPtr(deviceVtbl, 13 * IntPtr.Size),
                                    typeof(CheckFeatureSupportDelegate));

                                int sm = 0x69;
                                if (checkFeature(device, D3D12_FEATURE_SHADER_MODEL, ref sm, 4) >= 0)
                                {
                                    result.HighestShaderModel = sm;
                                    result.ShaderModel60Supported = sm >= D3D_SHADER_MODEL_6_0;
                                }
                            }
                            finally
                            {
                                Marshal.Release(device);
                            }
                        }
                        break;
                    }
                    finally
                    {
                        Marshal.Release(adapter);
                    }
                }
            }
            catch
            {
                // Leave default unsupported result if D3D12/DXGI is unavailable.
            }
            finally
            {
                if (factory != IntPtr.Zero) Marshal.Release(factory);
            }

            return result;
        }
    }
}
'@
    }
    return [WinBloodInstaller.D3D12Probe]::Check()
}

if ($Uninstall) {
    Update-UserPath -Directory $InstallDir -Remove
    Remove-WinBloodShortcuts
    if ([Environment]::GetEnvironmentVariable('BLOOD_UI_FORCE_WARP', 'User') -eq '1') {
        [Environment]::SetEnvironmentVariable('BLOOD_UI_FORCE_WARP', $null, 'User')
    }
    if (Test-Path $InstallDir) {
        Remove-Item -Path $InstallDir -Recurse -Force
        Write-Host "Removed $InstallDir, shortcuts, and User PATH entry."
    } else {
        Write-Host "WinBlood is not installed at $InstallDir."
    }
    exit 0
}

$executables = @('wb-find.exe', 'winprobe.exe', 'gallery.exe')
$optionalExecutables = @('wb-bar.exe', 'wb-launcher.exe')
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

$resolvedSourceDir = [System.IO.Path]::GetFullPath($SourceDir).TrimEnd('\')
$resolvedInstallDir = [System.IO.Path]::GetFullPath($InstallDir).TrimEnd('\')

if ($resolvedSourceDir -ine $resolvedInstallDir) {
    foreach ($item in ($executables + $optionalExecutables + $docs)) {
        $src = Join-Path $SourceDir $item
        if (Test-Path $src) {
            Copy-Item -Path $src -Destination (Join-Path $InstallDir $item) -Force
        }
    }
}

Update-UserPath -Directory $InstallDir

if ($CreateShortcuts) {
    $paths = Get-ShortcutPaths
    $shortcutSpecs = @(
        @{ Name = 'WinBlood.lnk'; Exe = 'gallery.exe'; Desc = 'WinBlood Control Center' },
        @{ Name = 'WinBlood Bar.lnk'; Exe = 'wb-bar.exe'; Desc = 'WinBlood Desktop Bar' },
        @{ Name = 'WinBlood Launcher.lnk'; Exe = 'wb-launcher.exe'; Desc = 'WinBlood App Launcher' }
    )
    foreach ($spec in $shortcutSpecs) {
        $exePath = Join-Path $InstallDir $spec.Exe
        if (Test-Path $exePath) {
            New-WinBloodShortcut -ShortcutPath (Join-Path $paths.DesktopDir $spec.Name) -TargetPath $exePath -WorkingDirectory $InstallDir -Description $spec.Desc
            New-WinBloodShortcut -ShortcutPath (Join-Path $paths.StartMenuDir $spec.Name) -TargetPath $exePath -WorkingDirectory $InstallDir -Description $spec.Desc
        }
    }
    Write-Host 'Created Desktop and Start Menu shortcuts for WinBlood.'
}

if ($ForceWarp) {
    [Environment]::SetEnvironmentVariable('BLOOD_UI_FORCE_WARP', '1', 'User')
    $env:BLOOD_UI_FORCE_WARP = '1'
    Write-Host 'Enabled BLOOD_UI_FORCE_WARP=1 in User environment.'
} else {
    $probe = Test-D3D12ShaderModel60
    if ($probe.ShaderModel60Supported) {
        $smMajor = $probe.HighestShaderModel -shr 4
        $smMinor = $probe.HighestShaderModel -band 0xF
        Write-Host ("GPU check: {0} supports D3D12 Shader Model {1}.{2}." -f $probe.AdapterName, $smMajor, $smMinor)
    } else {
        Write-Warning ("GPU check: {0} does not support hardware D3D12 Shader Model 6.0. gallery.exe may require BLOOD_UI_FORCE_WARP=1." -f $probe.AdapterName)
        $shouldEnable = $false
        if ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
            $answer = Read-Host 'Enable BLOOD_UI_FORCE_WARP=1 in User environment now? [Y/n]'
            if ([string]::IsNullOrWhiteSpace($answer) -or $answer.Trim().ToLowerInvariant().StartsWith('y')) {
                $shouldEnable = $true
            }
        }
        if ($shouldEnable) {
            [Environment]::SetEnvironmentVariable('BLOOD_UI_FORCE_WARP', '1', 'User')
            $env:BLOOD_UI_FORCE_WARP = '1'
            Write-Host 'Enabled BLOOD_UI_FORCE_WARP=1 in User environment.'
        } else {
            Write-Host 'Tip: If gallery.exe fails with CreateGraphicsPipelineState (0x80004005), set $env:BLOOD_UI_FORCE_WARP = "1".'
        }
    }
}

Write-Host "Installed WinBlood to $InstallDir and added it to User PATH."
Write-Host 'Open a new terminal and run: wb-find.exe --help  or  gallery.exe'
