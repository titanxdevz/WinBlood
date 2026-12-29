# Performance protocol

On Windows build 26300 the first companion build indexed a synthetic 10,000-file tree in 321, 298, 295, 274 and 287 ms. The median was 295 ms. Run tools/benchmark-index.ps1 with the compiled wb-find.exe to repeat the measurement. This includes a process start and snapshot write. The one-directory tool is a correctness probe. Its elapsed time includes enumeration and cannot stand in for a warm indexed query.

Record the commit, Blood version, optimization, CPU baseline, Windows build, hardware, graphics driver, DPI, power state and dataset manifest. Separate startup after reboot from subsequent launches and separate index construction from lookup. Use identical datasets, cache conditions and operations for WinRust, stock Windows and prior releases.

Use synthetic trees of 10,000, 100,000 and, when practical, 1,000,000 entries with Unicode paths, depth variation, duplicates and permission failures. Verify results before timing. Capture startup to first usable frame, input to presentation, query to visible results, enumeration, transfer, indexing and shutdown. Report sample counts and median, P95 and P99 when supported by sample size.

Sample private bytes, working set, shared pages, GPU memory, handles, GDI objects and normalized CPU separately at startup, 30 minutes and several hours. Record idle and active traces separately. Check resource drift after repeated open/close and monitor changes.

Targets include combined idle CPU below 0.5%, warm Start below 50 ms, warm indexed results below 20 ms, visible input below 16 ms and scrolling at display refresh up to 144 Hz. Aspirational idle RAM in MB is 25 for Bar, 20 each for Start and Search UI, and 5 for Watch. Report index memory by dataset separately.
