[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SourceDir,
    [string]$OutputExe = (Join-Path (Get-Location) 'WinBlood-Setup-x64.exe'),
    [string]$IconPath = ''
)

$ErrorActionPreference = 'Stop'

if (-not $IconPath) {
    $IconPath = Join-Path $PSScriptRoot '..\examples\gallery\WinBlood.ico'
}

$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) {
    throw "Missing C# compiler at $csc"
}

$resolvedSource = (Resolve-Path $SourceDir).Path
$resolvedOut = [System.IO.Path]::GetFullPath($OutputExe)
$outParent = Split-Path $resolvedOut -Parent
if ($outParent -and -not (Test-Path $outParent)) {
    New-Item -ItemType Directory -Path $outParent -Force | Out-Null
}

$required = @('wb-find.exe', 'winprobe.exe', 'gallery.exe')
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

    $packageFiles = @('wb-find.exe', 'winprobe.exe', 'gallery.exe', 'install.ps1', 'README.md', 'LICENSE', 'THIRD_PARTY_NOTICES.md', 'WinBlood-Checksums.txt')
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
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;

namespace WinBloodSetup
{
    internal static class Program
    {
        private static int Main(string[] args)
        {
            bool quiet = false;
            bool uninstall = false;
            foreach (string arg in args)
            {
                string lower = arg.Trim().ToLowerInvariant();
                if (lower == "/q" || lower == "/quiet" || lower == "-quiet") quiet = true;
                if (lower == "/u" || lower == "/uninstall" || lower == "-uninstall") uninstall = true;
            }

            string installDir = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Programs",
                "WinBlood"
            );

            try
            {
                if (uninstall)
                {
                    UpdateUserPath(installDir, true);
                    if (Directory.Exists(installDir))
                    {
                        Directory.Delete(installDir, true);
                    }
                    Console.WriteLine("Uninstalled WinBlood from " + installDir);
                }
                else
                {
                    Install(installDir);
                    Console.WriteLine("Installed WinBlood to " + installDir);
                    Console.WriteLine("Added to User PATH. Open a new terminal and run: wb-find.exe, winprobe.exe, or gallery.exe");
                }

                if (!quiet && !Console.IsInputRedirected)
                {
                    Console.WriteLine();
                    Console.Write("Press Enter to exit...");
                    Console.ReadLine();
                }
                return 0;
            }
            catch (Exception ex)
            {
                Console.Error.WriteLine("WinBlood setup failed: " + ex.Message);
                if (!quiet && !Console.IsInputRedirected)
                {
                    Console.Write("Press Enter to exit...");
                    Console.ReadLine();
                }
                return 1;
            }
        }

        private static void Install(string installDir)
        {
            string tempZip = Path.Combine(Path.GetTempPath(), "winblood-payload-" + Guid.NewGuid().ToString("N") + ".zip");
            string tempExtract = Path.Combine(Path.GetTempPath(), "winblood-extract-" + Guid.NewGuid().ToString("N"));
            try
            {
                using (Stream res = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip"))
                {
                    if (res == null) throw new InvalidOperationException("Embedded payload missing.");
                    using (FileStream fs = File.Create(tempZip))
                    {
                        res.CopyTo(fs);
                    }
                }

                Directory.CreateDirectory(tempExtract);
                ZipFile.ExtractToDirectory(tempZip, tempExtract);

                string checksumPath = Path.Combine(tempExtract, "WinBlood-Checksums.txt");
                if (File.Exists(checksumPath))
                {
                    foreach (string rawLine in File.ReadAllLines(checksumPath, Encoding.UTF8))
                    {
                        string line = rawLine.Trim();
                        if (line.Length == 0) continue;
                        string[] parts = line.Split(new[] { ' ', '\t' }, StringSplitOptions.RemoveEmptyEntries);
                        if (parts.Length < 2) continue;
                        string expected = parts[0].ToLowerInvariant();
                        string filePath = Path.Combine(tempExtract, parts[1]);
                        if (File.Exists(filePath))
                        {
                            string actual = ComputeSha256(filePath);
                            if (actual != expected)
                            {
                                throw new InvalidOperationException("Checksum mismatch for " + parts[1]);
                            }
                        }
                    }
                    Console.WriteLine("Verified SHA-256 checksums.");
                }

                Directory.CreateDirectory(installDir);
                foreach (string src in Directory.GetFiles(tempExtract))
                {
                    string dest = Path.Combine(installDir, Path.GetFileName(src));
                    File.Copy(src, dest, true);
                }

                UpdateUserPath(installDir, false);
            }
            finally
            {
                if (File.Exists(tempZip)) File.Delete(tempZip);
                if (Directory.Exists(tempExtract)) Directory.Delete(tempExtract, true);
            }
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

        private static void UpdateUserPath(string directory, bool remove)
        {
            string current = Environment.GetEnvironmentVariable("Path", EnvironmentVariableTarget.User) ?? string.Empty;
            string target = directory.TrimEnd('\\');
            var parts = new List<string>();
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
}
'@
    Set-Content -Path $csPath -Value $csCode -Encoding utf8

    $cscArgs = @(
        '/nologo',
        '/target:exe',
        '/platform:x64',
        '/optimize+',
        "/out:$resolvedOut",
        "/resource:$zipPath,payload.zip",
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
