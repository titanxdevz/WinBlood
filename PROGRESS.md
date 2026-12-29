# WinBlood companion build

The consumer package contains four native Blood programs. Explorer remains the shell. The developer gallery and Win32 probe stay outside the package. Push builds have read-only repository permissions and produce CI artifacts without publishing a release.

## Local evidence

On Windows x64 with Blood 0.0.25, Clang 19.1.7 and the Windows 10.0.26100 SDK, the frozen source check and 35 native tests passed. Lint returned two advisory messages for the developer gallery. The Control Center, launcher, bar, directory search and hidden Win32 probe linked locally. The probe returned zero and the directory query matched search.

Temporary-directory checks covered index replacement, excluded folders, Unicode and duplicate names, rejected relative roots, clean installation, reinstallation, collision refusal, preservation of edited and unrelated files, and removal. Installer tests invoke the packaged installation engine with all profile integrations disabled. The hidden WARP smoke run observed roughly 104 MiB for Control Center and 103 MiB for launcher at five seconds. These snapshots are not idle benchmarks or interactive UI tests.

The Processes and Storage views use limited access process snapshots and fixed-drive queries. The first interactive pass verified the Control Center overview and exposed a launcher path problem. Companion paths now resolve from the module filename and a regression test covers a Unicode directory with spaces.

## Session and application changes

- Added a separate bar supervisor, an Alt+Space registration attempt, monitor-relative snapping, application pins, native photo previews and file actions. Storage includes fixed-drive usage bars. System queries Windows power state and sends volume commands.
- Local tests exercised a child exit from a separate working directory, valid and corrupt image input, non-overwriting copy and move with byte comparisons, and installer rollback after an induced copy failure. The guard probe runs without registering an appbar or keyboard shortcut.
- Index scans now offer cancellation, a per-session writer lock and a status file. Rerun tools/test-index.ps1 against each packaged build.
- GitHub run 52462512277 uploaded an artifact and failed to find it immediately by name. The workflow now retries by ID and verifies the downloaded archive digest before extraction.

## Still open

- Interactive rendering, accessibility, keyboard, high-DPI and multi-monitor validation. The companion bar has not been registered on the development desktop.
- File indexing is an opt-in bounded snapshot. Live indexing, progress reporting and automatic recognition of redirected folders need work.
- Desktop replacement, tray integration, custom window layouts, a complete file manager, an independent system settings suite, automatic updates and full shell recovery are outstanding. Verify shortcut conflicts, actual crash restart, audio controls and snapping on interactive test machines.
- Signing, upgrades from legacy manifests, rollback after power loss, live shortcut integration, Windows 10 and 11 VM validation, stress and performance gates remain open. Do not label this build production-ready.

## Earlier development record

Phase 0 is open. The gallery and search code are early experiments. No version has been released.

| Evidence | Result |
|---|---|
| Linux x86-64, Blood 0.0.25, Clang 19.1.7 | Archive digest matched. Ten dependencies fetched and verified. |
| Full check, native tests with BLOOD_NO_VERDICT_CACHE=1, lint | Passed, 10 of 10 tests executed, zero lint findings. |
| wb-find | Built and ran against the checkout. Verified case-insensitive, transposed and sparse matches, no hits, missing directory and invalid arguments. |
| Windows x64 LLVM emission and Clang object compilation | 33 probe and 73 gallery Blood shards compiled to COFF. The Windows runner subsequently linked all three executables. |
| Linux gallery | Linked. Launch exited 2 because the upstream Linux host was built without window system headers. No display available. |
| Windows CI | [Run 52264244889](https://github.com/titanxdevz/WinBlood/actions/runs/52264244889) passed all ten tests, lint, three builds, hidden window and directory smoke checks after switching to vswhere. |
| Git & Release Automation | Initialized local git tracking `origin/main`, configured GitHub description and topics, added `tools/install.ps1` and push-triggered release/changelog automation in `.github/workflows/windows.yml`. |
| Gallery UI Remake | Remade `examples/gallery/` (`package.blood`, `state.blood`, `views.blood`, `main.blood`) into a WinRust-inspired Control Center, 4-step Onboarding, and Interactive Desktop Sandbox wired to `packages/theme` (`%LOCALAPPDATA%\WinBlood\settings.txt` persistence), `packages/app_catalog` (Start Menu/Desktop/builtin discovery), and `packages/win32_shell` (`wb-bar.exe` / `wb-launcher.exe` / app launch), with 5 unit tests. Uncompiled locally (`blood` CLI not installed); pending Windows CI verification. |
| Benchmarks | No performance results yet. |

Next, run the interactive Windows 10 and 11 matrix, verify DPI and resource lifetimes, test local named pipes, and compare rendering backends. Continue catalog work independently. Search lacks incremental discovery, cancellation, persistence, application activation and UI. Desktop components, installation, updates and recovery remain future work.

See [limitations](docs/research/technical-limitations.md) and [milestones](docs/roadmap.md).
