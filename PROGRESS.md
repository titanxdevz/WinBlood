# Implementation status

Phase 0 is open. The gallery and search code are early experiments. No version has been released.

| Evidence | Result |
|---|---|
| Linux x86-64, Blood 0.0.25, Clang 19.1.7 | Archive digest matched. Ten dependencies fetched and verified. |
| Full check, native tests with BLOOD_NO_VERDICT_CACHE=1, lint | Passed, 10 of 10 tests executed, zero lint findings. |
| wb-find | Built and ran against the checkout. Verified case-insensitive, transposed and sparse matches, no hits, missing directory and invalid arguments. |
| Windows x64 LLVM emission and Clang object compilation | 33 probe and 73 gallery Blood shards compiled to COFF. Windows SDK linkage and native UI host build pending. |
| Linux gallery | Linked. Launch exited 2 because the upstream Linux host was built without window system headers. No display available. |
| Windows CI | Initial hosted run failed before compilation at the fixed Visual Studio path. CI now discovers the SDK environment with vswhere. |
| Benchmarks | No performance results yet. |

Next, run the Windows workflow and interactive matrix, verify DPI and resource lifetimes, test local named pipes, and compare rendering backends. Continue catalog work independently. Search lacks incremental discovery, cancellation, persistence, application activation and UI. Desktop components, installation, updates and recovery remain future work.

See [limitations](docs/research/technical-limitations.md) and [milestones](docs/roadmap.md).
