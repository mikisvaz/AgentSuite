---
name: workspace-execution
description: "Run shell commands, Python, Ruby or R scripts; inspect exit status and streams; retain job evidence and diagnose execution failures."
---

# Workspace execution

Use Bash, Python, Ruby or R according to the computation. Inline `code` and an explicit script `file` are both useful; choose a persistent script when the work benefits from reuse, inspection or verification. A file input runs the actual script; inline code is saved in the job's auxiliary files. All relative file and script paths use the workspace root returned by `pwd`.

Inspect `exit_status`, `stdout`, `stderr`, `cwd` and `execution_mode`. A nonzero child exit is a computation outcome, not necessarily a tool failure; `-1` means no exit code exists. `failure_kind` describes setup/launch, timeout, signal or runner failure. Oversized streams retain bounded excerpts and `stdout_full`/`stderr_full` artifact paths when available. `*_full_unavailable` discloses a failed spool or grant. A job result is not the same as a script output.

For access or visibility problems, call `sandbox_paths` with the specific path. Distinguish authorization from mount coverage and actual subprocess visibility. Deployment policy controls whether host fallback is allowed. Do not bypass a denied operation.

A newly executed job starts a separate process; a cached result is not a fresh execution. When using a computation as evidence, retain its job path and important inputs/outputs, and verify that the recipient can read them. Use existing native Scout tasks and properties where appropriate; ScoutCoder can help author or diagnose registered capabilities.

See [Operational contract](../../doc/user/OperationalContract.md) and [Sandbox and outputs](../../doc/user/SandboxAndOutputs.md).
