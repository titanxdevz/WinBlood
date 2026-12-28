# Architecture

The workspace currently has three developer executables. Each owns its own process state. There is no daemon or shell registration.

- **winprobe** owns a hidden window, callback, COM apartment and native factory references. Keep experimental declarations local until calling conventions, failure paths and lifetime tests pass on Windows. The reusable win package handles NUL-terminated UTF-16.
- **gallery** delegates window dispatch, drawing and input to Blood UI. A pure state transition handles theme and spacing actions. Control state belongs to this process.
- **find** supplies an explicit directory and query to the search package. The append-only catalog stores original and lowercase labels. Lookups return bounded indices sorted by match quality, key byte length, key and original label. An index belongs only to its originating catalog.

For BloodSearch, keep the active immutable catalog readable during refresh. Workers must publish results with a query generation so the UI can discard stale batches. Do not put synchronous filesystem operations on a UI thread. Introduce BloodIndex only with restricted per-user IPC, query cancellation and index recovery tests.

Keep Explorer available. Require verified crash recovery before any replacement integration. Installer, watchdog, updates and settings are future components.
