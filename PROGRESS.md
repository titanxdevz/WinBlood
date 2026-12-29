# Implementation status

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
| Gallery UI Remake | Remade `examples/gallery/` (`package.blood`, `tokens.blood`, `catalog.blood`, `state.blood`, `views.blood`, `main.blood`) into a WinRust-inspired Control Center, 4-step Onboarding (`Welcome` -> `Render & Probes` -> `Theme & Bar` -> `Launch`), and Interactive Desktop Sandbox (live bar/dock, expandable Dynamic Island, Start/Quick Settings/Launcher flyouts, toggleable windows) wired to `packages/search`, with 5 unit tests. Uncompiled locally (`blood` CLI not installed); pending Windows CI verification. |
| Benchmarks | No performance results yet. |

Next, run the interactive Windows 10 and 11 matrix, verify DPI and resource lifetimes, test local named pipes, and compare rendering backends. Continue catalog work independently. Search lacks incremental discovery, cancellation, persistence, application activation and UI. Desktop components, installation, updates and recovery remain future work.

See [limitations](docs/research/technical-limitations.md) and [milestones](docs/roadmap.md).
