# Source ledger

Research clones live beside WinBlood in a separate research directory. No reference application files, assets or binaries are distributed here.

| Repository | Studied commit | Observation |
|---|---|---|
| [Blood](https://github.com/anomalyco/blood) | 0a6ad304594fbb47e14234fe9ee3d4933e08929e | UI examples, Windows host, bootstrap, ABI tests, CLI, memory and effects guides. Release source is pinned separately. |
| [WinRust](https://github.com/irondes/winrust) | de8f62f60f25a223788ff1ed04c414da57fe912f | [Subsystem notes](winrust-analysis.md). MIT or Apache-2.0. |
| [Seelen UI](https://github.com/eythaann/Seelen-UI) | 63c14f89965861fda4fc0b813757e6740df0c0de | Monitor platform module separates physical identity from geometry. AGPL v3 license file. |
| [Zebar](https://github.com/glzr-io/zebar) | 5f90d341867122175cb4a57af594a44752885056 | Audio provider uses a channel and time-based events. Keep subscriptions scoped to enabled features. GPL license file. |
| [Flux Launcher](https://github.com/m1nuzz/flux-launcher) | 16c239553b7b2fe8d0041143b5ce8ce4e23fde85 | Search matcher separates query preparation and path detection. PolyForm Noncommercial 1.0.0. |
| [Explorer](https://github.com/kirillzhosul/explorer) | 74246e9e793d4d1b83b4db256d1459d8af0a9fd6 | Search module uses glob and filesystem paths. WinBlood treats typed query text literally. MIT. |

Use [Microsoft Win32 documentation](https://learn.microsoft.com/windows/win32/) and the Windows SDK for platform contracts. Reassess licenses at the pinned revision before any redistribution.
