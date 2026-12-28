# Blood baseline

The [0.0.25 release](https://github.com/anomalyco/blood/releases/tag/v0.0.25) supplies the compiler, standard store and versioned dependency sources. The workspace pins 0.0.25. The lock resolves ten packages to 427981f4d5a53da52eaa1f70b75170bd23c2de46. The Linux x86-64 archive matched SHA-256 `0c5e90877eda2a174500dbe02f37b35b0c5e771a7e60919b3eb42cb517fd7e84`. Windows verification belongs to CI.

Use the installed `blood guide` topics for release-specific syntax. The separate source checkout is newer. Its AGENTS.md points to skills/blood/SKILL.md, docs/style.md and docs/invariants.md. See docs/features/ownership-spec.md for borrowing and docs/guide/ffi.md for the ABI.

| Area | Evidence and consequence |
|---|---|
| Ownership | Catalog labels are cloned once on insertion. Name lookup borrows a view. Retain the catalog while consuming hits. |
| Effects | Filesystem, environment and output requirements appear in the tool signature. Search has no host capabilities. The Win32 service names every imported symbol. |
| Error handling | Fallible conversions report the byte offset. The probe checks HRESULT sign and balances successful COM initialization, including S_FALSE. |
| Tasks | Scoped forks and a mutex exercise synchronization. Task cancellation is cooperative. A blocked foreign call needs its own cancellation mechanism. |
| Filesystem | Fs.list materializes a directory. Use the tool only for a single directory. Large-scale indexing needs bounded enumeration. |
| Tests | A test run may check only reachable code. Always run a full check and build each executable independently. |
| Builds | The CLI exposes --release, --opt and --lto. Establish the baseline before varying optimization. Set BLOOD_CPU=x86-64 for older hardware. |

Upstream tools/verify/windows-abi tests native deployment, callbacks and aggregate passing. Its README describes intended coverage. The WinBlood smoke test passed independently. Run the broader upstream harness before relying on its full ABI coverage.
