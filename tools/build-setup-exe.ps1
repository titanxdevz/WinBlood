[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SourceDir,
    [string]$OutputExe = (Join-Path (Get-Location) 'WinBlood-Setup-x64.exe'),
    [string]$IconPath = ''
)

$ErrorActionPreference = 'Stop'

if (-not $IconPath) {
    $IconPath = Join-Path $PSScriptRoot '..\tools\control\WinBlood.ico'
}

$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) {
    throw "Missing C# compiler at $csc"
}

$resolvedSource = (Resolve-Path $SourceDir).Path
$resolvedOut = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputExe)
$outParent = Split-Path $resolvedOut -Parent
if ($outParent -and -not (Test-Path $outParent)) {
    New-Item -ItemType Directory -Path $outParent -Force | Out-Null
}

$required = @('wb-find.exe', 'wb-bar.exe', 'wb-launcher.exe', 'wb-control.exe', 'WinBlood-Checksums.txt')
foreach ($file in $required) {
    if (-not (Test-Path (Join-Path $resolvedSource $file))) {
        throw "Missing required file in ${resolvedSource}: $file"
    }
}

$workDir = Join-Path $env:TEMP ("winblood-setup-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $workDir -Force | Out-Null

try {
    $stageDir = Join-Path $workDir 'payload'
    New-Item -ItemType Directory -Path $stageDir -Force | Out-Null

    $packageFiles = @('wb-find.exe', 'wb-bar.exe', 'wb-launcher.exe', 'wb-control.exe', 'README.md', 'LICENSE', 'THIRD_PARTY_NOTICES.md', 'WinBlood-Checksums.txt')
    foreach ($file in $packageFiles) {
        $src = Join-Path $resolvedSource $file
        if (Test-Path $src) {
            Copy-Item $src (Join-Path $stageDir $file) -Force
        }
    }

    $zipPath = Join-Path $workDir 'payload.zip'
    Compress-Archive -Path (Join-Path $stageDir '*') -DestinationPath $zipPath -Force

    $csPath = Join-Path $workDir 'Setup.cs'
    $csCode = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Windows.Forms;

namespace WinBloodSetup
{
    internal static class NativeMethods
    {
        [DllImport("kernel32.dll", SetLastError = true)]
        internal static extern bool AttachConsole(int dwProcessId);

        [DllImport("user32.dll")]
        internal static extern bool SetProcessDPIAware();

        [DllImport("user32.dll")]
        internal static extern bool ReleaseCapture();

        [DllImport("user32.dll")]
        internal static extern IntPtr SendMessage(IntPtr hWnd, int msg, int wParam, int lParam);

        internal const int WM_NCLBUTTONDOWN = 0xA1;
        internal const int HT_CAPTION = 0x2;
    }

    internal sealed class D3D12ProbeResult
    {
        public string AdapterName;
        public long DedicatedVramMb;
        public bool HardwareD3D12Supported;
        public bool ShaderModel60Supported;
        public int HighestShaderModel;
        public string Summary;
    }

    internal static class D3D12Probe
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

        internal static D3D12ProbeResult Check()
        {
            D3D12ProbeResult result = new D3D12ProbeResult();
            result.AdapterName = "No hardware DXGI adapter detected";
            result.DedicatedVramMb = 0;
            result.HardwareD3D12Supported = false;
            result.ShaderModel60Supported = false;
            result.HighestShaderModel = 0;
            result.Summary = "WARP software renderer recommended (BLOOD_UI_FORCE_WARP=1).";

            IntPtr factory = IntPtr.Zero;
            try
            {
                Guid iidFactory1 = new Guid("770aae78-f26f-4dba-a829-253c83d1b387");
                if (CreateDXGIFactory1(ref iidFactory1, out factory) < 0 || factory == IntPtr.Zero)
                {
                    return result;
                }

                IntPtr factoryVtbl = Marshal.ReadIntPtr(factory);
                EnumAdapters1Delegate enumAdapters1 = (EnumAdapters1Delegate)Marshal.GetDelegateForFunctionPointer(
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
                        GetDesc1Delegate getDesc1 = (GetDesc1Delegate)Marshal.GetDelegateForFunctionPointer(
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
                        result.DedicatedVramMb = (long)(desc.DedicatedVideoMemory.ToUInt64() / (1024UL * 1024UL));

                        IntPtr device = IntPtr.Zero;
                        if (D3D12CreateDevice(adapter, D3D_FEATURE_LEVEL_11_0, ref iidDevice, out device) >= 0 && device != IntPtr.Zero)
                        {
                            try
                            {
                                result.HardwareD3D12Supported = true;
                                IntPtr deviceVtbl = Marshal.ReadIntPtr(device);
                                CheckFeatureSupportDelegate checkFeature = (CheckFeatureSupportDelegate)Marshal.GetDelegateForFunctionPointer(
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

                        if (result.ShaderModel60Supported)
                        {
                            int major = result.HighestShaderModel >> 4;
                            int minor = result.HighestShaderModel & 0xF;
                            result.Summary = string.Format("Hardware D3D12 Shader Model {0}.{1} supported.", major, minor);
                        }
                        else if (result.HardwareD3D12Supported)
                        {
                            result.Summary = "D3D12 device created, but Shader Model 6.0 DXIL is unsupported. WARP fallback recommended.";
                        }
                        else
                        {
                            result.Summary = "Hardware D3D12 FL 11.0 unavailable. WARP fallback recommended.";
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
                result.Summary = "D3D12 probe unavailable on this system. WARP fallback recommended.";
            }
            finally
            {
                if (factory != IntPtr.Zero) Marshal.Release(factory);
            }

            return result;
        }
    }

    internal sealed class InstallOptions
    {
        public string InstallDir;
        public bool AddToUserPath = true;
        public bool CreateDesktopShortcut = true;
        public bool CreateStartMenuShortcut = true;
        public bool EnableForceWarp = false;
    }

    internal static class InstallEngine
    {
        internal static void Run(InstallOptions opts, Action<int, string> onProgress)
        {
            string tempZip = Path.Combine(Path.GetTempPath(), "winblood-payload-" + Guid.NewGuid().ToString("N") + ".zip");
            string tempExtract = Path.Combine(Path.GetTempPath(), "winblood-extract-" + Guid.NewGuid().ToString("N"));
            try
            {
                Report(onProgress, 10, "Extracting embedded WinBlood payload...");
                using (Stream res = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip"))
                {
                    if (res == null) throw new InvalidOperationException("Embedded payload missing.");
                    using (FileStream fs = File.Create(tempZip))
                    {
                        res.CopyTo(fs);
                    }
                }

                Report(onProgress, 28, "Unpacking binaries and documentation...");
                Directory.CreateDirectory(tempExtract);
                ZipFile.ExtractToDirectory(tempZip, tempExtract);

                string checksumPath = Path.Combine(tempExtract, "WinBlood-Checksums.txt");
                Report(onProgress, 45, "Verifying package contents...");
                var hashes = ReadHashes(checksumPath);
                foreach (string name in Payload)
                {
                    string src = Path.Combine(tempExtract, name);
                    if (ComputeSha256(src) != hashes[name])
                        throw new InvalidDataException("Checksum mismatch for " + name);
                }
                Report(onProgress, 68, "Installing files...");
                Directory.CreateDirectory(opts.InstallDir);
                CheckDirectory(opts.InstallDir);
                var previous = new Dictionary<string,string>();
                string manifest = Path.Combine(opts.InstallDir, "WinBlood-Checksums.txt");
                if (File.Exists(manifest)) previous = ReadHashes(manifest);
                var names = new List<string>(Payload);
                names.Add("WinBlood-Checksums.txt");
                foreach (string name in names)
                {
                    string dest = Path.Combine(opts.InstallDir, name);
                    if (File.Exists(dest) && (previous.Count == 0 ||
                        (name != "WinBlood-Checksums.txt" && ComputeSha256(dest) != previous[name])))
                        throw new IOException("Existing file needs manual review: " + dest);
                }
                var installed = new List<string>();
                string backup = Path.Combine(tempExtract, "backup");
                Directory.CreateDirectory(backup);
                try
                {
                    foreach (string name in names)
                    {
                        string dest = Path.Combine(opts.InstallDir, name);
                        if (File.Exists(dest)) File.Copy(dest, Path.Combine(backup,name));
                        installed.Add(name);
                        File.Copy(Path.Combine(tempExtract,name),dest,true);
                    }
                }
                catch
                {
                    installed.Reverse();
                    foreach (string name in installed)
                    {
                        string dest = Path.Combine(opts.InstallDir,name);
                        string saved = Path.Combine(backup,name);
                        if (File.Exists(saved)) {
                            if (!File.Exists(dest) || ComputeSha256(saved) != ComputeSha256(dest))
                                File.Copy(saved,dest,true);
                        } else if (File.Exists(dest)) File.Delete(dest);
                    }
                    throw;
                }
                if (opts.AddToUserPath && !HasUserPath(opts.InstallDir))
                    File.WriteAllText(Path.Combine(opts.InstallDir,".wb-path"),"1");
                if (opts.CreateDesktopShortcut || opts.CreateStartMenuShortcut)
                    File.AppendAllText(Path.Combine(opts.InstallDir,".wb-links"),String.Empty);
                if (opts.AddToUserPath)
                {
                    Report(onProgress, 80, "Adding WinBlood to User PATH...");
                    UpdateUserPath(opts.InstallDir, false);
                }

                if (opts.CreateDesktopShortcut)
                {
                    Report(onProgress, 88, "Creating Desktop shortcuts...");
                    string desktopDir = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
                    CreateAppShortcuts(desktopDir, opts.InstallDir);
                }

                if (opts.CreateStartMenuShortcut)
                {
                    Report(onProgress, 93, "Creating Start Menu shortcuts...");
                    string startDir = Path.Combine(
                        Environment.GetFolderPath(Environment.SpecialFolder.Programs),
                        "WinBlood");
                    Directory.CreateDirectory(startDir);
                    CreateAppShortcuts(startDir, opts.InstallDir);
                }

                if (opts.EnableForceWarp && Environment.GetEnvironmentVariable("BLOOD_UI_FORCE_WARP", EnvironmentVariableTarget.User) == null)
                {
                    Report(onProgress, 97, "Setting BLOOD_UI_FORCE_WARP=1 in User environment...");
                    File.WriteAllText(Path.Combine(opts.InstallDir,".wb-warp"),"1");
                    Environment.SetEnvironmentVariable("BLOOD_UI_FORCE_WARP", "1", EnvironmentVariableTarget.User);
                }

                Report(onProgress, 100, "WinBlood installation complete.");
            }
            finally
            {
                if (File.Exists(tempZip)) File.Delete(tempZip);
                if (Directory.Exists(tempExtract)) Directory.Delete(tempExtract, true);
            }
        }

        private static readonly string[] Payload = { "wb-control.exe","wb-bar.exe","wb-launcher.exe","wb-find.exe","README.md","LICENSE","THIRD_PARTY_NOTICES.md" };

        private static bool HasUserPath(string dir)
        {
            string path = Environment.GetEnvironmentVariable("Path", EnvironmentVariableTarget.User) ?? "";
            foreach (string part in path.Split(';'))
                if (String.Equals(part.Trim().TrimEnd('\\'),dir.TrimEnd('\\'),StringComparison.OrdinalIgnoreCase)) return true;
            return false;
        }

        private static void CheckDirectory(string dir)
        {
            if ((File.GetAttributes(dir) & FileAttributes.ReparsePoint) != 0)
                throw new IOException("Choose a standard installation directory.");
        }

        private static Dictionary<string,string> ReadHashes(string path)
        {
            var hashes = new Dictionary<string,string>();
            foreach (string line in File.ReadAllLines(path,Encoding.UTF8))
            {
                string[] parts = line.Split(new char[] {' ', '\t'},StringSplitOptions.RemoveEmptyEntries);
                if (parts.Length != 2 || Array.IndexOf(Payload,parts[1]) < 0 || parts[0].Length != 64)
                    throw new InvalidDataException("Invalid WinBlood checksum manifest.");
                hashes.Add(parts[1],parts[0].ToLowerInvariant());
            }
            if (hashes.Count != Payload.Length) throw new InvalidDataException("Missing package entries.");
            return hashes;
        }

        internal static void Uninstall(string installDir)
        {
            if (!Directory.Exists(installDir)) return;
            CheckDirectory(installDir);
            string manifest = Path.Combine(installDir,"WinBlood-Checksums.txt");
            var hashes = ReadHashes(manifest);
            foreach (string name in Payload)
            {
                string file = Path.Combine(installDir,name);
                if (File.Exists(file) && ComputeSha256(file) == hashes[name]) File.Delete(file);
            }
            string path = Path.Combine(installDir,".wb-path");
            string links = Path.Combine(installDir,".wb-links");
            string warp = Path.Combine(installDir,".wb-warp");
            if (File.Exists(path)) UpdateUserPath(installDir,true);
            if (File.Exists(links)) RemoveShortcuts(installDir);
            if (File.Exists(warp) && Environment.GetEnvironmentVariable("BLOOD_UI_FORCE_WARP",EnvironmentVariableTarget.User) == "1")
                Environment.SetEnvironmentVariable("BLOOD_UI_FORCE_WARP",null,EnvironmentVariableTarget.User);
            File.Delete(path);
            File.Delete(links);
            File.Delete(warp);
            File.Delete(manifest);
            if (Directory.GetFileSystemEntries(installDir).Length == 0) Directory.Delete(installDir,false);
        }

        private static void Report(Action<int, string> onProgress, int percent, string message)
        {
            if (onProgress != null) onProgress(percent, message);
        }

        private static string ComputeSha256(string path)
        {
            using (SHA256 sha = SHA256.Create())
            using (FileStream fs = File.OpenRead(path))
            {
                byte[] hash = sha.ComputeHash(fs);
                StringBuilder sb = new StringBuilder(hash.Length * 2);
                foreach (byte b in hash) sb.Append(b.ToString("x2"));
                return sb.ToString();
            }
        }

        private static void CreateShortcut(string shortcutPath, string targetPath, string workingDir, string description)
        {
            if (File.Exists(shortcutPath)) return;
            Type shellType = Type.GetTypeFromProgID("WScript.Shell");
            if (shellType == null) throw new InvalidOperationException("WScript.Shell COM object unavailable.");
            object shell = Activator.CreateInstance(shellType);
            try
            {
                object shortcut = shellType.InvokeMember(
                    "CreateShortcut",
                    BindingFlags.InvokeMethod,
                    null,
                    shell,
                    new object[] { shortcutPath });
                Type scType = shortcut.GetType();
                scType.InvokeMember("TargetPath", BindingFlags.SetProperty, null, shortcut, new object[] { targetPath });
                scType.InvokeMember("WorkingDirectory", BindingFlags.SetProperty, null, shortcut, new object[] { workingDir });
                scType.InvokeMember("Description", BindingFlags.SetProperty, null, shortcut, new object[] { description });
                scType.InvokeMember("IconLocation", BindingFlags.SetProperty, null, shortcut, new object[] { targetPath + ",0" });
                scType.InvokeMember("Save", BindingFlags.InvokeMethod, null, shortcut, null);
                Marshal.FinalReleaseComObject(shortcut);
                string ownership = Path.Combine(workingDir,".wb-links");
                File.AppendAllText(ownership,ComputeSha256(shortcutPath) + Environment.NewLine);
            }
            finally
            {
                Marshal.FinalReleaseComObject(shell);
            }
        }

        private static void CreateAppShortcuts(string targetDir, string installDir)
        {
            string controlExe = Path.Combine(installDir, "wb-control.exe");
            if (File.Exists(controlExe))
            {
                CreateShortcut(Path.Combine(targetDir, "WinBlood.lnk"), controlExe, installDir, "WinBlood Control Center");
            }
            string barExe = Path.Combine(installDir, "wb-bar.exe");
            if (File.Exists(barExe))
            {
                CreateShortcut(Path.Combine(targetDir, "WinBlood Bar.lnk"), barExe, installDir, "WinBlood Desktop Bar");
            }
            string launcherExe = Path.Combine(installDir, "wb-launcher.exe");
            if (File.Exists(launcherExe))
            {
                CreateShortcut(Path.Combine(targetDir, "WinBlood Launcher.lnk"), launcherExe, installDir, "WinBlood App Launcher");
            }
        }

        private static void RemoveShortcuts(string installDir)
        {
            string[] names = new string[] { "WinBlood.lnk", "WinBlood Bar.lnk", "WinBlood Launcher.lnk" };
            string desktopDir = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
            string startDir = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.Programs),
                "WinBlood");

            var recorded = new List<string>(File.ReadAllLines(Path.Combine(installDir,".wb-links")));
            foreach (string name in names)
            {
                string desktopLnk = Path.Combine(desktopDir, name);
                if (File.Exists(desktopLnk) && recorded.Contains(ComputeSha256(desktopLnk))) File.Delete(desktopLnk);

                string startLnk = Path.Combine(startDir, name);
                if (File.Exists(startLnk) && recorded.Contains(ComputeSha256(startLnk))) File.Delete(startLnk);
            }
            if (Directory.Exists(startDir) && Directory.GetFileSystemEntries(startDir).Length == 0)
            {
                Directory.Delete(startDir, false);
            }
        }

        private static void UpdateUserPath(string directory, bool remove)
        {
            string current = Environment.GetEnvironmentVariable("Path", EnvironmentVariableTarget.User) ?? string.Empty;
            string target = directory.TrimEnd('\\');
            List<string> parts = new List<string>();
            bool found = false;

            foreach (string raw in current.Split(';'))
            {
                string item = raw.Trim();
                if (item.Length == 0) continue;
                if (string.Equals(item.TrimEnd('\\'), target, StringComparison.OrdinalIgnoreCase))
                {
                    found = true;
                    if (!remove) parts.Add(item);
                }
                else
                {
                    parts.Add(item);
                }
            }

            if (remove)
            {
                if (!found) return;
            }
            else if (!found)
            {
                parts.Add(directory);
            }
            else
            {
                return;
            }

            Environment.SetEnvironmentVariable("Path", string.Join(";", parts.ToArray()), EnvironmentVariableTarget.User);
        }
    }

    internal sealed class DarkProgressBar : Panel
    {
        private int _value;

        public DarkProgressBar()
        {
            DoubleBuffered = true;
            BackColor = Color.FromArgb(30, 37, 50);
            Height = 14;
        }

        public int Value
        {
            get { return _value; }
            set
            {
                int clamped = Math.Max(0, Math.Min(100, value));
                if (_value != clamped)
                {
                    _value = clamped;
                    Invalidate();
                }
            }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;

            using (SolidBrush track = new SolidBrush(Color.FromArgb(30, 37, 50)))
            {
                g.FillRectangle(track, 0, 0, Width, Height);
            }

            if (_value > 0)
            {
                int fillW = (int)Math.Round((Width - 2) * (_value / 100.0));
                if (fillW > 0)
                {
                    using (LinearGradientBrush fill = new LinearGradientBrush(
                        new Rectangle(1, 1, Math.Max(1, fillW), Math.Max(1, Height - 2)),
                        Color.FromArgb(224, 83, 60),
                        Color.FromArgb(244, 114, 72),
                        LinearGradientMode.Horizontal))
                    {
                        g.FillRectangle(fill, 1, 1, fillW, Math.Max(1, Height - 2));
                    }
                }
            }

            using (Pen border = new Pen(Color.FromArgb(46, 56, 74)))
            {
                g.DrawRectangle(border, 0, 0, Width - 1, Height - 1);
            }
        }
    }

    internal sealed class WizardForm : Form
    {
        private static readonly Color BgWindow = Color.FromArgb(15, 17, 23);
        private static readonly Color BgSidebar = Color.FromArgb(19, 23, 32);
        private static readonly Color BgCard = Color.FromArgb(22, 27, 36);
        private static readonly Color BgElevated = Color.FromArgb(30, 37, 50);
        private static readonly Color BorderColor = Color.FromArgb(42, 50, 66);
        private static readonly Color AccentColor = Color.FromArgb(224, 83, 60);
        private static readonly Color AccentHover = Color.FromArgb(240, 100, 78);
        private static readonly Color TextPrimary = Color.FromArgb(243, 244, 246);
        private static readonly Color TextMuted = Color.FromArgb(156, 163, 175);
        private static readonly Color SuccessColor = Color.FromArgb(34, 197, 94);
        private static readonly Color WarningColor = Color.FromArgb(245, 158, 11);
        private static readonly Color ErrorColor = Color.FromArgb(239, 68, 68);

        private readonly string _installDir;
        private readonly bool _uninstallMode;
        private int _step;
        private bool _installing;
        private bool _installFailed;
        private bool _warpTouchedByUser;
        private D3D12ProbeResult _probeResult;

        private Panel _sidebar;
        private Panel _contentHost;
        private Panel _footer;
        private Button _btnBack;
        private Button _btnNext;
        private Button _btnCancel;

        private readonly Label[] _stepLabels = new Label[5];
        private readonly Panel[] _stepBars = new Panel[5];
        private readonly Panel[] _pages = new Panel[5];

        // Step 2 controls
        private Label _lblOsVal;
        private Label _lblGpuVal;
        private Label _lblD3DVal;
        private Label _lblProbeBadge;
        private Label _lblProbeSummary;
        private Button _btnRescan;

        // Step 3 controls
        private CheckBox _chkPath;
        private CheckBox _chkDesktop;
        private CheckBox _chkStartMenu;
        private CheckBox _chkForceWarp;
        private Label _lblWarpHint;

        // Step 4 controls
        private DarkProgressBar _progressBar;
        private Label _lblProgressPct;
        private Label _lblCurrentAction;
        private TextBox _txtLog;

        // Step 5 controls
        private Label _lblDoneTitle;
        private Label _lblDoneDetails;
        private Button _btnLaunch;

        public WizardForm(string installDir, bool uninstallMode)
        {
            _installDir = installDir;
            _uninstallMode = uninstallMode;

            Text = uninstallMode ? "WinBlood Uninstall" : "WinBlood Setup";
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.CenterScreen;
            Size = new Size(760, 520);
            BackColor = BgWindow;
            ForeColor = TextPrimary;
            Font = new Font("Segoe UI", 9.5f, FontStyle.Regular);
            DoubleBuffered = true;

            try
            {
                Icon appIcon = Icon.ExtractAssociatedIcon(Assembly.GetExecutingAssembly().Location);
                if (appIcon != null) Icon = appIcon;
            }
            catch { }

            BuildChrome();
            if (_uninstallMode)
            {
                BuildUninstallView();
            }
            else
            {
                BuildWizardPages();
                ShowStep(0);
            }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            using (Pen pen = new Pen(BorderColor, 1))
            {
                e.Graphics.DrawRectangle(pen, 0, 0, Width - 1, Height - 1);
            }
        }

        private void BuildChrome()
        {
            // Top title bar
            Panel titleBar = new Panel();
            titleBar.Dock = DockStyle.Top;
            titleBar.Height = 38;
            titleBar.BackColor = BgSidebar;
            titleBar.MouseDown += delegate(object s, MouseEventArgs e)
            {
                if (e.Button == MouseButtons.Left)
                {
                    NativeMethods.ReleaseCapture();
                    NativeMethods.SendMessage(Handle, NativeMethods.WM_NCLBUTTONDOWN, NativeMethods.HT_CAPTION, 0);
                }
            };

            Label lblTitle = new Label();
            lblTitle.Text = _uninstallMode ? "WinBlood x64 Uninstaller" : "WinBlood x64 Setup Wizard";
            lblTitle.ForeColor = TextMuted;
            lblTitle.Font = new Font("Segoe UI", 9f, FontStyle.Regular);
            lblTitle.AutoSize = true;
            lblTitle.Location = new Point(16, 10);
            lblTitle.MouseDown += delegate(object s, MouseEventArgs e)
            {
                if (e.Button == MouseButtons.Left)
                {
                    NativeMethods.ReleaseCapture();
                    NativeMethods.SendMessage(Handle, NativeMethods.WM_NCLBUTTONDOWN, NativeMethods.HT_CAPTION, 0);
                }
            };

            Button btnClose = CreateChromeButton("×", Width - 42);
            btnClose.Click += delegate { if (!_installing) Close(); };
            btnClose.MouseEnter += delegate { btnClose.BackColor = Color.FromArgb(180, 45, 45); btnClose.ForeColor = Color.White; };
            btnClose.MouseLeave += delegate { btnClose.BackColor = BgSidebar; btnClose.ForeColor = TextMuted; };

            Button btnMin = CreateChromeButton("—", Width - 82);
            btnMin.Click += delegate { WindowState = FormWindowState.Minimized; };
            btnMin.MouseEnter += delegate { btnMin.BackColor = BgElevated; btnMin.ForeColor = TextPrimary; };
            btnMin.MouseLeave += delegate { btnMin.BackColor = BgSidebar; btnMin.ForeColor = TextMuted; };

            titleBar.Controls.Add(lblTitle);
            titleBar.Controls.Add(btnMin);
            titleBar.Controls.Add(btnClose);
            Controls.Add(titleBar);

            // Sidebar
            _sidebar = new Panel();
            _sidebar.Location = new Point(1, 38);
            _sidebar.Size = new Size(204, Height - 39);
            _sidebar.BackColor = BgSidebar;

            Label brand = new Label();
            brand.Text = "WinBlood";
            brand.Font = new Font("Segoe UI Semibold", 16f, FontStyle.Bold);
            brand.ForeColor = TextPrimary;
            brand.AutoSize = true;
            brand.Location = new Point(22, 20);

            Label subBrand = new Label();
            subBrand.Text = "PURE BLOOD · WIN64";
            subBrand.Font = new Font("Segoe UI", 8f, FontStyle.Bold);
            subBrand.ForeColor = AccentColor;
            subBrand.AutoSize = true;
            subBrand.Location = new Point(24, 52);

            _sidebar.Controls.Add(brand);
            _sidebar.Controls.Add(subBrand);

            if (!_uninstallMode)
            {
                string[] names = new string[]
                {
                    "1. Welcome",
                    "2. System & GPU",
                    "3. Install Options",
                    "4. Installing",
                    "5. Complete"
                };

                for (int i = 0; i < names.Length; i++)
                {
                    Panel bar = new Panel();
                    bar.Location = new Point(0, 96 + i * 42);
                    bar.Size = new Size(4, 30);
                    bar.BackColor = Color.Transparent;

                    Label lbl = new Label();
                    lbl.Text = names[i];
                    lbl.Location = new Point(22, 96 + i * 42);
                    lbl.Size = new Size(170, 30);
                    lbl.TextAlign = ContentAlignment.MiddleLeft;
                    lbl.Font = new Font("Segoe UI", 9.5f, FontStyle.Regular);
                    lbl.ForeColor = TextMuted;

                    _stepBars[i] = bar;
                    _stepLabels[i] = lbl;
                    _sidebar.Controls.Add(bar);
                    _sidebar.Controls.Add(lbl);
                }
            }

            Controls.Add(_sidebar);

            // Footer
            _footer = new Panel();
            _footer.Location = new Point(205, Height - 64);
            _footer.Size = new Size(Width - 206, 63);
            _footer.BackColor = BgWindow;

            Panel sep = new Panel();
            sep.Location = new Point(0, 0);
            sep.Size = new Size(_footer.Width, 1);
            sep.BackColor = BorderColor;
            _footer.Controls.Add(sep);

            _btnBack = CreateSecondaryButton("Back");
            _btnBack.Location = new Point(24, 16);
            _btnBack.Click += delegate { if (_step > 0 && !_installing) ShowStep(_step - 1); };

            _btnCancel = CreateSecondaryButton("Cancel");
            _btnCancel.Location = new Point(_footer.Width - 220, 16);
            _btnCancel.Click += delegate { if (!_installing) Close(); };

            _btnNext = CreatePrimaryButton("Next");
            _btnNext.Location = new Point(_footer.Width - 116, 16);
            _btnNext.Click += OnNextClick;

            _footer.Controls.Add(_btnBack);
            _footer.Controls.Add(_btnCancel);
            _footer.Controls.Add(_btnNext);
            Controls.Add(_footer);

            // Content host
            _contentHost = new Panel();
            _contentHost.Location = new Point(205, 38);
            _contentHost.Size = new Size(Width - 206, Height - 38 - 64);
            _contentHost.BackColor = BgWindow;
            Controls.Add(_contentHost);
        }

        private void BuildUninstallView()
        {
            _btnBack.Visible = false;
            _btnCancel.Visible = true;
            _btnNext.Text = "Uninstall";

            Panel page = new Panel();
            page.Dock = DockStyle.Fill;
            page.Padding = new Padding(28);

            Label h1 = CreateHeader("Uninstall WinBlood", 28, 22);
            Label sub = CreateSubtext("This will remove WinBlood binaries, Desktop/Start Menu shortcuts, and the User PATH entry.", 28, 60, 480);

            Panel card = CreateCard(28, 112, 496, 110);
            Label lblDir = new Label();
            lblDir.Text = "Target directory:\n" + _installDir;
            lblDir.ForeColor = TextPrimary;
            lblDir.Location = new Point(16, 16);
            lblDir.Size = new Size(460, 76);
            card.Controls.Add(lblDir);

            page.Controls.Add(h1);
            page.Controls.Add(sub);
            page.Controls.Add(card);
            _contentHost.Controls.Add(page);

            _btnNext.Click -= OnNextClick;
            _btnNext.Click += delegate
            {
                _btnNext.Enabled = false;
                _btnCancel.Enabled = false;
                try
                {
                    InstallEngine.Uninstall(_installDir);
                    h1.Text = "WinBlood Uninstalled";
                    sub.Text = "Removed unmodified program files. Preferences and edited files are preserved.";
                    _btnNext.Text = "Close";
                    _btnNext.Enabled = true;
                    _btnNext.Click += delegate { Close(); };
                    _btnCancel.Visible = false;
                }
                catch (Exception ex)
                {
                    MessageBox.Show("Uninstall failed: " + ex.Message, "WinBlood Setup", MessageBoxButtons.OK, MessageBoxIcon.Error);
                    _btnNext.Enabled = true;
                    _btnCancel.Enabled = true;
                }
            };
        }

        private void BuildWizardPages()
        {
            for (int i = 0; i < 5; i++)
            {
                Panel p = new Panel();
                p.Dock = DockStyle.Fill;
                p.Visible = false;
                _pages[i] = p;
                _contentHost.Controls.Add(p);
            }

            BuildPageWelcome(_pages[0]);
            BuildPageSystemCheck(_pages[1]);
            BuildPageOptions(_pages[2]);
            BuildPageInstalling(_pages[3]);
            BuildPageDone(_pages[4]);
        }

        private void BuildPageWelcome(Panel page)
        {
            page.Controls.Add(CreateHeader("Welcome to WinBlood", 28, 22));
            page.Controls.Add(CreateSubtext("Install the pure Blood Windows desktop tools and Control Center on your machine.", 28, 58, 496));

            string[,] items = new string[,]
            {
                { "wb-control.exe", "Browse files, switch windows and personalize WinBlood." },
                { "wb-find.exe", "Rank names in a directory from the command line." },
                { "Desktop bar and launcher", "Switch windows, search apps and calculate expressions." }
            };

            for (int i = 0; i < 3; i++)
            {
                Panel card = CreateCard(28, 108 + i * 74, 496, 62);
                Label title = new Label();
                title.Text = items[i, 0];
                title.Font = new Font("Segoe UI Semibold", 10f, FontStyle.Bold);
                title.ForeColor = AccentColor;
                title.AutoSize = true;
                title.Location = new Point(16, 10);

                Label desc = new Label();
                desc.Text = items[i, 1];
                desc.Font = new Font("Segoe UI", 9f);
                desc.ForeColor = TextMuted;
                desc.Location = new Point(16, 33);
                desc.Size = new Size(464, 20);

                card.Controls.Add(title);
                card.Controls.Add(desc);
                page.Controls.Add(card);
            }

            Panel destCard = CreateCard(28, 338, 496, 56);
            Label destLbl = new Label();
            destLbl.Text = "Install Location (per-user, no admin required):";
            destLbl.Font = new Font("Segoe UI", 8.5f);
            destLbl.ForeColor = TextMuted;
            destLbl.AutoSize = true;
            destLbl.Location = new Point(16, 8);

            Label destPath = new Label();
            destPath.Text = _installDir;
            destPath.Font = new Font("Consolas", 9f);
            destPath.ForeColor = TextPrimary;
            destPath.Location = new Point(16, 28);
            destPath.Size = new Size(464, 20);

            destCard.Controls.Add(destLbl);
            destCard.Controls.Add(destPath);
            page.Controls.Add(destCard);
        }

        private void BuildPageSystemCheck(Panel page)
        {
            page.Controls.Add(CreateHeader("System & GPU Check", 28, 22));
            page.Controls.Add(CreateSubtext("Verifying 64-bit Windows and D3D12 Shader Model 6.0 (DXIL) support for wb-control.exe.", 28, 58, 496));

            Panel card = CreateCard(28, 108, 496, 198);

            _lblOsVal = AddDiagRow(card, "Operating System", "Checking...", 18);
            _lblGpuVal = AddDiagRow(card, "Primary GPU", "Scanning DXGI adapters...", 68);
            _lblD3DVal = AddDiagRow(card, "D3D12 Shader Model 6.0", "Probing...", 118);

            _lblProbeBadge = new Label();
            _lblProbeBadge.Text = "SCANNING";
            _lblProbeBadge.Font = new Font("Segoe UI", 8f, FontStyle.Bold);
            _lblProbeBadge.ForeColor = BgWindow;
            _lblProbeBadge.BackColor = TextMuted;
            _lblProbeBadge.TextAlign = ContentAlignment.MiddleCenter;
            _lblProbeBadge.Size = new Size(146, 24);
            _lblProbeBadge.Location = new Point(334, 156);
            card.Controls.Add(_lblProbeBadge);

            _btnRescan = CreateSecondaryButton("Re-scan");
            _btnRescan.Size = new Size(92, 30);
            _btnRescan.Location = new Point(16, 153);
            _btnRescan.Click += delegate { RunSystemProbeAsync(); };
            card.Controls.Add(_btnRescan);

            page.Controls.Add(card);

            Panel noteCard = CreateCard(28, 320, 496, 74);
            _lblProbeSummary = new Label();
            _lblProbeSummary.Text = "Checking hardware capabilities...";
            _lblProbeSummary.ForeColor = TextMuted;
            _lblProbeSummary.Location = new Point(16, 14);
            _lblProbeSummary.Size = new Size(464, 48);
            noteCard.Controls.Add(_lblProbeSummary);
            page.Controls.Add(noteCard);
        }

        private Label AddDiagRow(Panel parent, string label, string initialValue, int y)
        {
            Label k = new Label();
            k.Text = label;
            k.Font = new Font("Segoe UI", 8.5f);
            k.ForeColor = TextMuted;
            k.AutoSize = true;
            k.Location = new Point(16, y);

            Label v = new Label();
            v.Text = initialValue;
            v.Font = new Font("Segoe UI Semibold", 9.5f, FontStyle.Bold);
            v.ForeColor = TextPrimary;
            v.Location = new Point(16, y + 18);
            v.Size = new Size(464, 22);

            parent.Controls.Add(k);
            parent.Controls.Add(v);
            return v;
        }

        private void BuildPageOptions(Panel page)
        {
            page.Controls.Add(CreateHeader("Choose Install Options", 28, 22));
            page.Controls.Add(CreateSubtext("Customize shortcuts and rendering compatibility. Explorer shell & startup are never modified.", 28, 58, 496));

            _chkPath = AddOptionCard(page, 108, "Add WinBlood to User PATH", "Run WinBlood tools from any terminal.", false);
            _chkDesktop = AddOptionCard(page, 178, "Create Desktop shortcut", "Adds a WinBlood shortcut to your Desktop.", true);
            _chkStartMenu = AddOptionCard(page, 248, "Create Start Menu shortcut", "Adds WinBlood to your Start Menu Programs list.", true);

            Panel warpCard = CreateCard(28, 318, 496, 82);
            _chkForceWarp = new CheckBox();
            _chkForceWarp.Text = "Enable BLOOD_UI_FORCE_WARP=1 (D3D12 WARP fallback)";
            _chkForceWarp.Font = new Font("Segoe UI Semibold", 9.5f, FontStyle.Bold);
            _chkForceWarp.ForeColor = TextPrimary;
            _chkForceWarp.BackColor = BgCard;
            _chkForceWarp.AutoSize = true;
            _chkForceWarp.Location = new Point(16, 12);
            _chkForceWarp.CheckedChanged += delegate { _warpTouchedByUser = true; };

            _lblWarpHint = new Label();
            _lblWarpHint.Text = "Recommended only if hardware D3D12 Shader Model 6.0 is unsupported.";
            _lblWarpHint.Font = new Font("Segoe UI", 8.5f);
            _lblWarpHint.ForeColor = TextMuted;
            _lblWarpHint.Location = new Point(34, 38);
            _lblWarpHint.Size = new Size(446, 34);

            warpCard.Controls.Add(_chkForceWarp);
            warpCard.Controls.Add(_lblWarpHint);
            page.Controls.Add(warpCard);
        }

        private CheckBox AddOptionCard(Panel page, int y, string title, string subtitle, bool defaultChecked)
        {
            Panel card = CreateCard(28, y, 496, 60);
            CheckBox chk = new CheckBox();
            chk.Text = title;
            chk.Checked = defaultChecked;
            chk.Font = new Font("Segoe UI Semibold", 9.5f, FontStyle.Bold);
            chk.ForeColor = TextPrimary;
            chk.BackColor = BgCard;
            chk.AutoSize = true;
            chk.Location = new Point(16, 10);

            Label sub = new Label();
            sub.Text = subtitle;
            sub.Font = new Font("Segoe UI", 8.5f);
            sub.ForeColor = TextMuted;
            sub.Location = new Point(34, 34);
            sub.Size = new Size(446, 18);

            card.Controls.Add(chk);
            card.Controls.Add(sub);
            page.Controls.Add(card);
            return chk;
        }

        private void BuildPageInstalling(Panel page)
        {
            page.Controls.Add(CreateHeader("Installing WinBlood", 28, 22));
            page.Controls.Add(CreateSubtext("Verifying SHA-256 checksums and copying files...", 28, 58, 496));

            _lblCurrentAction = new Label();
            _lblCurrentAction.Text = "Preparing installation...";
            _lblCurrentAction.ForeColor = TextPrimary;
            _lblCurrentAction.Font = new Font("Segoe UI Semibold", 9.5f, FontStyle.Bold);
            _lblCurrentAction.Location = new Point(28, 108);
            _lblCurrentAction.Size = new Size(420, 22);

            _lblProgressPct = new Label();
            _lblProgressPct.Text = "0%";
            _lblProgressPct.ForeColor = AccentColor;
            _lblProgressPct.Font = new Font("Segoe UI Semibold", 9.5f, FontStyle.Bold);
            _lblProgressPct.TextAlign = ContentAlignment.MiddleRight;
            _lblProgressPct.Location = new Point(456, 108);
            _lblProgressPct.Size = new Size(68, 22);

            _progressBar = new DarkProgressBar();
            _progressBar.Location = new Point(28, 136);
            _progressBar.Size = new Size(496, 14);

            _txtLog = new TextBox();
            _txtLog.Multiline = true;
            _txtLog.ReadOnly = true;
            _txtLog.ScrollBars = ScrollBars.Vertical;
            _txtLog.BackColor = BgCard;
            _txtLog.ForeColor = TextMuted;
            _txtLog.BorderStyle = BorderStyle.FixedSingle;
            _txtLog.Font = new Font("Consolas", 8.5f);
            _txtLog.Location = new Point(28, 166);
            _txtLog.Size = new Size(496, 228);

            page.Controls.Add(_lblCurrentAction);
            page.Controls.Add(_lblProgressPct);
            page.Controls.Add(_progressBar);
            page.Controls.Add(_txtLog);
        }

        private void BuildPageDone(Panel page)
        {
            _lblDoneTitle = CreateHeader("WinBlood is Ready", 28, 22);
            page.Controls.Add(_lblDoneTitle);
            page.Controls.Add(CreateSubtext("Installation completed successfully.", 28, 58, 496));

            Panel card = CreateCard(28, 108, 496, 176);
            _lblDoneDetails = new Label();
            _lblDoneDetails.ForeColor = TextPrimary;
            _lblDoneDetails.Font = new Font("Segoe UI", 9.5f);
            _lblDoneDetails.Location = new Point(16, 16);
            _lblDoneDetails.Size = new Size(464, 144);
            card.Controls.Add(_lblDoneDetails);
            page.Controls.Add(card);

            _btnLaunch = CreatePrimaryButton("Launch WinBlood");
            _btnLaunch.Size = new Size(168, 38);
            _btnLaunch.Location = new Point(28, 304);
            _btnLaunch.Click += OnLaunchClick;
            page.Controls.Add(_btnLaunch);
        }

        private void ShowStep(int step)
        {
            _step = step;
            for (int i = 0; i < 5; i++)
            {
                _pages[i].Visible = (i == step);
                if (i == step)
                {
                    _stepBars[i].BackColor = AccentColor;
                    _stepLabels[i].ForeColor = TextPrimary;
                    _stepLabels[i].Font = new Font("Segoe UI Semibold", 9.5f, FontStyle.Bold);
                }
                else if (i < step)
                {
                    _stepBars[i].BackColor = SuccessColor;
                    _stepLabels[i].ForeColor = TextMuted;
                    _stepLabels[i].Font = new Font("Segoe UI", 9.5f, FontStyle.Regular);
                }
                else
                {
                    _stepBars[i].BackColor = Color.Transparent;
                    _stepLabels[i].ForeColor = TextMuted;
                    _stepLabels[i].Font = new Font("Segoe UI", 9.5f, FontStyle.Regular);
                }
            }

            _btnBack.Visible = (step == 1 || step == 2);
            _btnCancel.Visible = (step < 4);
            _btnCancel.Enabled = (step != 3);
            _btnBack.Enabled = (step != 3);
            _btnNext.Enabled = (step != 3);

            if (step == 0) _btnNext.Text = "Next";
            else if (step == 1)
            {
                _btnNext.Text = "Next";
                if (_probeResult == null) RunSystemProbeAsync();
            }
            else if (step == 2) _btnNext.Text = "Install";
            else if (step == 3)
            {
                _btnNext.Text = "Installing...";
                StartInstallAsync();
            }
            else if (step == 4)
            {
                _btnNext.Text = "Finish";
                _btnCancel.Visible = false;
                UpdateDoneSummary();
            }
        }

        private void OnNextClick(object sender, EventArgs e)
        {
            if (_step < 4)
            {
                ShowStep(_step + 1);
            }
            else
            {
                Close();
            }
        }

        private void RunSystemProbeAsync()
        {
            _btnRescan.Enabled = false;
            _lblProbeBadge.Text = "SCANNING";
            _lblProbeBadge.BackColor = TextMuted;
            _lblOsVal.Text = string.Format("Windows {0} ({1})", Environment.OSVersion.Version, Environment.Is64BitOperatingSystem ? "x64" : "x86");
            _lblGpuVal.Text = "Scanning DXGI adapters...";
            _lblD3DVal.Text = "Probing D3D12 Shader Model 6.0...";

            Thread t = new Thread(delegate()
            {
                D3D12ProbeResult res = D3D12Probe.Check();
                BeginInvoke((MethodInvoker)delegate
                {
                    _probeResult = res;
                    _lblGpuVal.Text = res.DedicatedVramMb > 0
                        ? string.Format("{0} ({1} MB VRAM)", res.AdapterName, res.DedicatedVramMb)
                        : res.AdapterName;

                    if (res.ShaderModel60Supported)
                    {
                        int major = res.HighestShaderModel >> 4;
                        int minor = res.HighestShaderModel & 0xF;
                        _lblD3DVal.Text = string.Format("Supported (Shader Model {0}.{1})", major, minor);
                        _lblProbeBadge.Text = "HARDWARE PASS";
                        _lblProbeBadge.BackColor = SuccessColor;
                        _lblProbeSummary.ForeColor = TextPrimary;
                    }
                    else
                    {
                        _lblD3DVal.Text = "Unsupported (WARP fallback will be auto-enabled)";
                        _lblProbeBadge.Text = "WARP RECOMMENDED";
                        _lblProbeBadge.BackColor = WarningColor;
                        _lblProbeSummary.ForeColor = WarningColor;
                    }

                    _lblProbeSummary.Text = res.Summary;
                    if (!_warpTouchedByUser)
                    {
                        _chkForceWarp.Checked = !res.ShaderModel60Supported;
                        _warpTouchedByUser = false;
                        if (!res.ShaderModel60Supported)
                        {
                            _lblWarpHint.Text = "Auto-selected: hardware SM 6.0 DXIL was not detected on your GPU.";
                            _lblWarpHint.ForeColor = WarningColor;
                        }
                        else
                        {
                            _lblWarpHint.Text = "Optional: your GPU supports hardware D3D12 Shader Model 6.0.";
                            _lblWarpHint.ForeColor = TextMuted;
                        }
                    }

                    _btnRescan.Enabled = true;
                });
            });
            t.IsBackground = true;
            t.Start();
        }

        private void StartInstallAsync()
        {
            _installing = true;
            _installFailed = false;
            _txtLog.Clear();
            _progressBar.Value = 0;
            _lblProgressPct.Text = "0%";

            InstallOptions opts = new InstallOptions();
            opts.InstallDir = _installDir;
            opts.AddToUserPath = _chkPath.Checked;
            opts.CreateDesktopShortcut = _chkDesktop.Checked;
            opts.CreateStartMenuShortcut = _chkStartMenu.Checked;
            opts.EnableForceWarp = _chkForceWarp.Checked;

            Thread t = new Thread(delegate()
            {
                try
                {
                    InstallEngine.Run(opts, delegate(int pct, string msg)
                    {
                        BeginInvoke((MethodInvoker)delegate
                        {
                            _progressBar.Value = pct;
                            _lblProgressPct.Text = pct + "%";
                            _lblCurrentAction.Text = msg;
                            _txtLog.AppendText("[" + pct + "%] " + msg + Environment.NewLine);
                        });
                    });

                    BeginInvoke((MethodInvoker)delegate
                    {
                        _installing = false;
                        ShowStep(4);
                    });
                }
                catch (Exception ex)
                {
                    BeginInvoke((MethodInvoker)delegate
                    {
                        _installing = false;
                        _installFailed = true;
                        _lblCurrentAction.Text = "Installation failed.";
                        _lblCurrentAction.ForeColor = ErrorColor;
                        _txtLog.AppendText("[ERROR] " + ex.Message + Environment.NewLine);
                        _btnCancel.Enabled = true;
                        _btnBack.Enabled = true;
                    });
                }
            });
            t.IsBackground = true;
            t.Start();
        }

        private void UpdateDoneSummary()
        {
            if (_installFailed) return;
            StringBuilder sb = new StringBuilder();
            sb.AppendLine("Installed to: " + _installDir);
            sb.AppendLine("User PATH: " + (_chkPath.Checked ? "Added" : "Skipped"));
            sb.AppendLine("Desktop Shortcut: " + (_chkDesktop.Checked ? "Created" : "Skipped"));
            sb.AppendLine("Start Menu Shortcut: " + (_chkStartMenu.Checked ? "Created" : "Skipped"));
            sb.AppendLine("BLOOD_UI_FORCE_WARP=1: " + (_chkForceWarp.Checked ? "Enabled" : "Not set"));
            _lblDoneDetails.Text = sb.ToString();
        }

        private void OnLaunchClick(object sender, EventArgs e)
        {
            string controlPath = Path.Combine(_installDir, "wb-control.exe");
            if (!File.Exists(controlPath))
            {
                MessageBox.Show("Could not find " + controlPath, "WinBlood Setup", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }

            ProcessStartInfo psi = new ProcessStartInfo();
            psi.FileName = controlPath;
            psi.WorkingDirectory = _installDir;
            psi.UseShellExecute = false;
            if (_chkForceWarp.Checked)
            {
                psi.EnvironmentVariables["BLOOD_UI_FORCE_WARP"] = "1";
            }

            Process.Start(psi);
            Close();
        }

        private Label CreateHeader(string text, int x, int y)
        {
            Label lbl = new Label();
            lbl.Text = text;
            lbl.Font = new Font("Segoe UI Semibold", 17f, FontStyle.Bold);
            lbl.ForeColor = TextPrimary;
            lbl.AutoSize = true;
            lbl.Location = new Point(x, y);
            return lbl;
        }

        private Label CreateSubtext(string text, int x, int y, int width)
        {
            Label lbl = new Label();
            lbl.Text = text;
            lbl.Font = new Font("Segoe UI", 9.5f);
            lbl.ForeColor = TextMuted;
            lbl.Location = new Point(x, y);
            lbl.Size = new Size(width, 38);
            return lbl;
        }

        private Panel CreateCard(int x, int y, int w, int h)
        {
            Panel p = new Panel();
            p.Location = new Point(x, y);
            p.Size = new Size(w, h);
            p.BackColor = BgCard;
            p.Paint += delegate(object s, PaintEventArgs e)
            {
                using (Pen pen = new Pen(BorderColor))
                {
                    e.Graphics.DrawRectangle(pen, 0, 0, p.Width - 1, p.Height - 1);
                }
            };
            return p;
        }

        private Button CreateChromeButton(string text, int x)
        {
            Button b = new Button();
            b.Text = text;
            b.FlatStyle = FlatStyle.Flat;
            b.FlatAppearance.BorderSize = 0;
            b.BackColor = BgSidebar;
            b.ForeColor = TextMuted;
            b.Font = new Font("Segoe UI", 10f);
            b.Size = new Size(40, 38);
            b.Location = new Point(x, 0);
            b.TabStop = false;
            return b;
        }

        private Button CreatePrimaryButton(string text)
        {
            Button b = new Button();
            b.Text = text;
            b.FlatStyle = FlatStyle.Flat;
            b.FlatAppearance.BorderSize = 0;
            b.BackColor = AccentColor;
            b.ForeColor = Color.White;
            b.Font = new Font("Segoe UI Semibold", 9.5f, FontStyle.Bold);
            b.Size = new Size(96, 32);
            b.Cursor = Cursors.Hand;
            b.MouseEnter += delegate { if (b.Enabled) b.BackColor = AccentHover; };
            b.MouseLeave += delegate { if (b.Enabled) b.BackColor = AccentColor; };
            return b;
        }

        private Button CreateSecondaryButton(string text)
        {
            Button b = new Button();
            b.Text = text;
            b.FlatStyle = FlatStyle.Flat;
            b.FlatAppearance.BorderSize = 1;
            b.FlatAppearance.BorderColor = BorderColor;
            b.BackColor = BgCard;
            b.ForeColor = TextPrimary;
            b.Font = new Font("Segoe UI", 9.5f);
            b.Size = new Size(92, 32);
            b.Cursor = Cursors.Hand;
            b.MouseEnter += delegate { if (b.Enabled) b.BackColor = BgElevated; };
            b.MouseLeave += delegate { if (b.Enabled) b.BackColor = BgCard; };
            return b;
        }
    }

    internal static class Program
    {
        [STAThread]
        private static int Main(string[] args)
        {
            bool quiet = false;
            bool uninstall = false;
            bool help = false;

            foreach (string arg in args)
            {
                string lower = arg.Trim().ToLowerInvariant();
                if (lower == "/q" || lower == "/quiet" || lower == "-quiet") quiet = true;
                else if (lower == "/u" || lower == "/uninstall" || lower == "-uninstall") uninstall = true;
                else if (lower == "/h" || lower == "/?" || lower == "/help" || lower == "-help" || lower == "--help") help = true;
            }

            string installDir = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Programs",
                "WinBlood"
            );

            if (help)
            {
                NativeMethods.AttachConsole(-1);
                Console.WriteLine("WinBlood-Setup-x64.exe [/quiet] [/uninstall] [/help]");
                return 0;
            }

            if (quiet)
            {
                NativeMethods.AttachConsole(-1);
                try
                {
                    if (uninstall)
                    {
                        InstallEngine.Uninstall(installDir);
                        Console.WriteLine("Uninstalled WinBlood from " + installDir);
                    }
                    else
                    {
                        D3D12ProbeResult probe = D3D12Probe.Check();
                        InstallOptions opts = new InstallOptions();
                        opts.InstallDir = installDir;
                        opts.AddToUserPath = false;
                        opts.CreateDesktopShortcut = true;
                        opts.CreateStartMenuShortcut = true;
                        opts.EnableForceWarp = !probe.ShaderModel60Supported;
                        InstallEngine.Run(opts, delegate(int pct, string msg)
                        {
                            Console.WriteLine("[" + pct + "%] " + msg);
                        });
                    }
                    return 0;
                }
                catch (Exception ex)
                {
                    Console.Error.WriteLine("WinBlood setup failed: " + ex.Message);
                    return 1;
                }
            }

            try { NativeMethods.SetProcessDPIAware(); } catch { }
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new WizardForm(installDir, uninstall));
            return 0;
        }
    }
}
'@
    Set-Content -Path $csPath -Value $csCode -Encoding utf8

    $cscArgs = @(
        '/nologo',
        '/target:winexe',
        '/platform:x64',
        '/optimize+',
        "/out:$resolvedOut",
        "/resource:$zipPath,payload.zip",
        '/r:System.dll',
        '/r:System.Drawing.dll',
        '/r:System.Windows.Forms.dll',
        '/r:System.IO.Compression.dll',
        '/r:System.IO.Compression.FileSystem.dll'
    )
    if (Test-Path $IconPath) {
        $resolvedIcon = (Resolve-Path $IconPath).Path
        $cscArgs += "/win32icon:$resolvedIcon"
    }
    $cscArgs += $csPath

    & $csc @cscArgs
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $resolvedOut)) {
        throw "csc.exe failed with exit code $LASTEXITCODE"
    }

    Write-Host "Built setup executable: $resolvedOut"
}
finally {
    if (Test-Path $workDir) {
        Remove-Item -Path $workDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
