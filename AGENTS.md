# Maintaining WinBlood

Read PROGRESS.md, inspect the working tree and check current build and test status before editing. Preserve verified behavior and keep reference checkouts outside the repository.

Write first-party logic, bindings and tests in Blood. Follow the pinned compiler's guide and verify foreign layouts against the SDK. Do not work around compiler limitations with native shims. Record minimal reproductions and continue independent work.

Use the README commands. Always build changed entry points because tests can skip unreachable code. Keep platform checks distinct from Windows runtime results. Update PROGRESS.md with evidence and unresolved failures. Never push, publish, change a live shell or enable startup without explicit authorization.
