# Open verification work

- Blood describes Windows x64 as experimental. Upstream reports a successful compiler bootstrap and earlier UI and ABI runs. The Windows guide explicitly warns that those suites need rerunning after the store rewrite.
- Reproduce the local UI failure by building gallery.main with Clang 19 on Linux without Wayland/XCB/xkbcommon headers and starting the binary. The upstream host exits 2. This workspace also lacks an X11 or Wayland display. Rebuild on a Windows desktop for the target-platform check.
- A Windows-targeted LLVM emission contains Blood shards, resources and, for the gallery, upstream native sources. Compiling the shards to COFF exercises code generation. Resolving imports, compiling the UI host and verifying desktop behavior require the Windows SDK and runtime.
- The gallery uses upstream UI controls. Their native backend and accessibility behavior still need visual inspection. Neither hardware acceleration nor idle cost has been measured.
- The search tool reads one directory synchronously. It has no persistent file database, application discovery, history, launch actions or IPC. Unicode lowercase matching does not implement locale-specific collation or normalization.
- Remaining research includes Windows issue triage, native control and Direct2D comparison, complete reference failure analysis and per-user IPC security tests.
