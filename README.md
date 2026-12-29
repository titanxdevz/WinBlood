![WinBlood](assets/branding/banner.svg)

WinBlood is a set of native desktop tools for Windows x64 written in [Blood](https://blood-lang.org). It runs alongside Explorer. The companion build is unsigned and has not passed full desktop compatibility testing.

## Run it

Choose a successful [Windows x64 build](https://github.com/titanxdevz/WinBlood/actions/workflows/windows.yml) for the commit you want. Download the WinBlood-companion-x64 artifact while signed in to GitHub and extract it. The older experimental GitHub release contains different software.

- **Portable** — Extract WinBlood-win-x64.zip into a new folder and open wb-control.exe. Keep all four programs together. Preferences and optional file paths are still stored under %LOCALAPPDATA%\WinBlood.
- **Per-user installation** — Run WinBlood-Setup-x64.exe. Choose your shortcuts. PATH integration is optional. Software rendering, if selected, sets BLOOD_UI_FORCE_WARP for the Windows user and may affect other Blood apps.
- **Removal** — Close the apps and run the same setup executable with /uninstall. Changed files, unrelated files and preferences stay in place. Remove the optional index in Control Center before uninstalling. Older experimental installations have a different manifest. Keep them in a separate folder.

No compiler or developer tools are required to run the packaged programs.

## Everyday use

| Program | Controls |
|---|---|
| wb-control.exe | Browse your user folder, filter apps and files, switch windows, inspect running processes, working sets and fixed drives, choose colors and bar position, and open Windows settings pages. Refresh updates the current view. |
| wb-launcher.exe | Search installed shortcuts and built-in utilities. Type = 6 * 7 for arithmetic or /report to find indexed files. Use the arrow keys and Enter to select, or Escape to close. File results open the containing folder. |
| wb-bar.exe | A primary-display companion bar with Search, a window switcher, Control Center and clock. More cycles through windows. Quit closes the bar. Reopen after editing appearance. |
| wb-find.exe | Run `wb-find.exe DIRECTORY QUERY` to rank names in one folder. Run `wb-find.exe --index "D:\Projects"` to replace the optional local index with a custom directory. |

### Desktop and files

- In Applications, pin up to 12 apps. Reopen the launcher to use them. Only targets in the current catalog are shown.
- In Windows, choose **Left** or **Right** to move another app into half the available area of its current display. Some windows enforce minimum dimensions.
- In Files, choose **Desktop** to browse the Windows desktop folder. Select **Manage** on a file, navigate to a destination, edit the name if needed, then select **Copy here** or **Move / rename**. Existing files will not be replaced. Moves are limited to one volume. Large copies can block the Control Center. Use Explorer for long transfers, deletion or folder operations.
- **Preview** opens supported JPEG, PNG and WebP files in a separate viewer with fit and zoom. The decoder limits input to 32 MiB and 16,777,216 pixels. Open uses your default app.
- System shows power status, passes volume commands to Windows and links to system settings.
- The bar attempts to register Alt+Space for the launcher. If another app owns the shortcut, use Search. A separate process watches the panel and retries at most twice on an unexpected exit. Quit ends both processes. A failed window initialization does not trigger repeated retries.

### Local file search

In Overview, select **Build or refresh index** to scan the Documents, Downloads, Pictures and Desktop folders directly under your user profile. Redirected folders may need a custom directory. Reopen the launcher after scanning. The index contains full paths in plain text in %LOCALAPPDATA%\WinBlood\files.txt. File contents and queries are not saved.

This is a manual snapshot. Rebuilding replaces the previous snapshot. Hidden entries, dot-prefixed names and node_modules are skipped. The scan stops at 30,000 files, 8 MiB of paths, 10,000 directories or 24 nested levels. Inaccessible folders can produce incomplete results. Select **Refresh** in Overview for current status. **Stop scan** requests cancellation and retains the previous snapshot if the scan has not yet committed. Only one scan or removal runs per session.

### Scope

Explorer, the Windows taskbar and Windows Search remain available. Windows handles cleanup, administrative task actions and advanced file operations. Full shell replacement, automatic startup, background updates and a multi-monitor taskbar are not provided by this build.

## Build and test

Use Git with LF checkout, Visual Studio C++ Build Tools, the Windows SDK, Clang 19, lld-link and [Blood 0.0.25](https://github.com/anomalyco/blood/releases/tag/v0.0.25). The [workflow](.github/workflows/windows.yml) pins the compiler archive SHA-256 and contains the packaging commands. In an x64 Native Tools environment with PowerShell 7 run

```powershell
$env:BLOOD_CPU = 'x86-64'
blood pkg fetch
blood check --frozen
blood lint
blood test --frozen
blood build control.main --frozen -o wb-control.exe
blood build launcher.main --frozen -o wb-launcher.exe
blood build bar.main --frozen -o wb-bar.exe
blood build find.main --frozen -o wb-find.exe
blood build winprobe.main --frozen -o winprobe.exe
.\winprobe.exe
.\tools\test-index.ps1
.\tools\test-session.ps1
.\tools\test-windows.ps1
```

Development examples and the native ABI probe are excluded from the consumer archive. See [verification status](PROGRESS.md), [roadmap](docs/roadmap.md), [license](LICENSE) and [dependency notices](THIRD_PARTY_NOTICES.md).
