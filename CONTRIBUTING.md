# Contributing

Use the pinned Blood toolchain and setup in README.md. Read AGENTS.md and the current progress record. Pick one observable behavior and include a regression test. Keep platform imports narrow and document who owns each handle.

Run the full check, tests and lint, then build every affected executable. Use `--dev` or `--release` on the build command to select optimization. For a fresh native test run set BLOOD_NO_VERDICT_CACHE=1 and run `blood test --engine native --frozen`.

Include the OS build, compiler version, commands and actual results in a pull request. For UI work provide real captures and keyboard tests, with personal details removed. Document untested configurations and third-party licenses. Follow the performance protocol for speed claims.
