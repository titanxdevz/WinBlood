![WinBlood](assets/branding/banner.svg)

**WinBlood** is an experimental desktop environment for Windows 10 and 11 x64. Its native utilities are written in Blood. Search runs locally, without an account or saved query history.

[Blood](https://blood-lang.org) · [Win32](https://github.com/topics/win32) · [Desktop environments](https://github.com/topics/desktop-environment) · [Fuzzy search](https://github.com/topics/fuzzy-search) · [Brand assets](assets/branding)

The project is in compatibility testing. There is no installer or portable desktop release yet.

## What runs today

- **wb-find** searches names in one directory, including subdirectory names. It returns up to 20 matches in order of exact, prefix, substring, adjacent swap and subsequence matches. It runs locally and stores no history. Verified on Linux and in Windows CI.
- **winprobe** exercises a hidden Win32 window, native callback, COM, graphics factories, DPI, monitor lookup and process enumeration. The [Windows x64 smoke test](https://github.com/titanxdevz/WinBlood/actions/runs/52264244889) passed on a hosted runner.
- **gallery** uses Blood UI to exercise light and graphite surfaces, compact spacing, a switch, checkbox and reset button. Visual and accessibility checks are pending.

## Experimental downloads

Open a successful [Windows x64 run](https://github.com/titanxdevz/WinBlood/actions/workflows/windows.yml) and download **WinBlood-experimental-x64** under Artifacts. Sign in to GitHub to download. Archives expire after 14 days. Extract the ZIP and compare the executable hashes with WinBlood-Checksums.txt using PowerShell Get-FileHash. These unsigned developer builds include the probe, gallery and search tool.

## Build on Windows

Use a standard development account, Git with LF checkout, PowerShell 7, LLVM with Clang 19 and lld-link, Visual Studio Build Tools with desktop C++ tools, and the Windows SDK. These are developer requirements. Open an x64 Native Tools prompt and start PowerShell there.

Download the [Blood 0.0.25 Windows archive](https://github.com/anomalyco/blood/releases/download/v0.0.25/blood-0.0.25-windows-x86_64.zip). Verify its SHA-256 against `5a1b0c39c73243f5371d05e60f9f9880255f1d8e3b5069a86c4c77f4bf81b914`, extract it intact and add its bin directory to PATH. From the checkout root run

```powershell
$env:BLOOD_CPU = 'x86-64'
blood --version
blood pkg fetch
blood check --frozen
blood test --frozen
blood lint
blood build find.main --frozen -o wb-find.exe
blood build winprobe.main --frozen -o winprobe.exe
blood build gallery.main --frozen -o gallery.exe
.\wb-find.exe packages srch
.\winprobe.exe
.\gallery.exe
```

The directory query should print `search`. See [probe exit codes and interactive checks](docs/research/windows-integration.md). On Linux use the matching [Linux archive](https://github.com/anomalyco/blood/releases/tag/v0.0.25), Clang 19 and the same check/test steps. Build with `blood build find.main --frozen -o wb-find` and run `./wb-find packages srch`.

There is no global shortcut or persistent configuration. Close the gallery to discard its settings. No tool registers startup, hides the taskbar or replaces Explorer. Delete the built executables to remove them.

[Status](PROGRESS.md) · [Architecture](docs/architecture.md) · [Limitations](docs/research/technical-limitations.md) · [Performance protocol](docs/performance.md) · [Roadmap](docs/roadmap.md) · [Contributing](CONTRIBUTING.md)

WinBlood is [MIT licensed](LICENSE). Thanks to the Blood project, WinRust and the [other engineering references](docs/research/reference-projects.md). See [dependency notices](THIRD_PARTY_NOTICES.md).
