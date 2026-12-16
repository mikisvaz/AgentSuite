# Sandbox and outputs

## Which directory can I use?

Scout-AI combines configuration and grants registered in the calling thread. A grant can name a file or a directory. A directory grant covers its descendants. The table assumes separate directories with no overlapping grants and an active bwrap process.

| Location | Workspace file operations | Commands launched with bwrap |
| --- | --- | --- |
| Workflow root or a shared read/write grant | Read, create, edit and delete, subject to task-specific checks | Requested as a writable mount |
| Shared read grant | Read, list and search | Requested as a read-only mount |
| Directory supplied only through bwrap configuration | Requires an independent file-tool grant | Requested with the configured mount mode |

Ordinary relative file, TSV and script paths resolve against `Workspace.root`, also the subprocess cwd. `pwd` returns that root; `sandbox_paths` separately reports the workflow process cwd. Absolute paths still need authorization. Filesystem permissions and existence matter after authorization. A read grant inside a wider writable grant does not revoke file-tool write access. See the [operational contract](OperationalContract.md) for the deployment policy and migration details.

**Example.** If the calling thread grants read access to `/data/study` and read/write access to `/analysis/results`, `read` can open `/data/study/counts.tsv` and `write` can create `/analysis/results/summary.txt`. With both directories present, a bwrap command requests the input directory as read-only and the results directory as writable. Passing a path in a message to another agent does not register a grant in that agent's thread.

## Diagnose a rejected path

Use `sandbox_paths` in the same caller context as the failed operation. Supply the rejected path directly instead of enumerating all grants:

```json
{"path": "results/counts.tsv"}
```

The response reports read and write authorization separately under `authorization`, including `allowed`, `reason`, and the grant category. For an authorized path it also reports `canonical_path` and `exists`. An authorized but missing input is different from a policy denial. A new file may be authorized for writing even though it does not yet exist.

For file operations, check the authorization for the operation that failed. For `copy`, diagnose the source for read access and the destination for write access. For command execution, also inspect `base_mount_candidates`: these are potential covering mounts, not proof of actual visibility or effective access in the child process.

A symlink inside a granted directory may resolve outside it. Workspace authorizes the physical target, including the resolved existing parent of a new file, then uses the supplied spelling for I/O. Bubblewrap mount destinations need not match canonical host paths; a symlink component may cause a mount to be redirected. Compare the mount's `requested_path`, `source`, `destination` and `mode` when investigating a visibility mismatch.

If the required grant is absent, ask the caller to supply it in this context or provide the input under an existing grant. If authorization is granted, check the exact operation through the affected tool. A successful shell read does not establish file-task authorization, and a successful file-task read does not establish subprocess visibility. Do not retry an unchanged access denial or use another execution surface to bypass it.

## Inspect the sandbox inventory

With no inputs, `sandbox_paths` returns a compact summary: `root`, `pwd`, `pwd_realpath`, the bwrap setting and counts of writable and additional readable grants. It does not enumerate the paths or construct the mount plan.

Select a diagnostic view with `detail`:

| Detail | Result |
| --- | --- |
| `summary` (default) | Root, working-directory spellings, bwrap setting and grant counts |
| `grants` | Read/write and read-only grant entries, including origin, existence, type and symlink metadata |
| `mounts` | Base bwrap mount plan, including source, destination, mode, requested path and redirection |
| `realized` | Mount table of the reporting process |

A non-empty `path` takes precedence over the inventory view and requests targeted diagnostics. Use the inventory views only when broader inspection is necessary.

For example, to find Semantics-related grants:

```json
{"detail": "grants", "filter": "Semantics", "limit": 5}
```

To inspect mounts associated with a runtime:

```json
{"detail": "mounts", "filter": "python"}
```

`filter` is a literal, case-sensitive substring, not a regular expression. It matches grant paths, mount source/destination/requested paths, or realized mountpoint/device names, depending on the view. Inventory entries are paginated with a zero-based `offset` and a positive `limit` (default 10, capped at 50). Each inventory envelope reports `total`, `offset`, `returned`, `next_offset`, `truncated` and `entries`. Continue with the returned `next_offset`, keeping the view and filter unchanged. A null `next_offset` means no further entries remain in that inventory. The inventory may change as new grants are registered.

The page also has an approximately 8 KiB serialized-entry budget, so it may contain fewer entries than requested. An exceptionally large single entry can exceed that budget to allow pagination to advance; `oversized_entry` identifies this case. The surrounding response metadata is not included in that entry budget.

## Understand execution visibility

The reported mount plan is the base plan, not the complete launcher configuration. The runner adds per-command mounts at launch, which may include the selected interpreter's runtime directories, additional PATH-derived runtime directories, network-related files and the step's files directory. Missing grant targets cannot themselves be bound. `detail: "realized"` reports the reporting process's mount table, not necessarily the mount table of a Workspace execution subprocess.

Execution policy is deployment-controlled (`WORKSPACE_EXECUTION_POLICY`): `preferred` retains host fallback when bwrap is absent; `required` refuses without running the command; `host` intentionally skips bwrap. The result reports `execution_mode` (`bwrap`, `host_fallback`, `host`, or `not_started`). A configured but failed launcher never falls back to the host. Ordinary nonzero exits retain their actual exit code.

## Which tasks use these checks?

`read`, `read_window`, `list_directory`, `list_directory_page`, `file_stats`, `search` and `search_details` check their supplied input path for read access. `write`, `delete` and `precise_edit` check the target for write access. `copy` checks both endpoints. A newly executed language job launches a separate process; job replay is not a fresh execution. An explicit script file for Python, Ruby or R must pass the file read check and be accessible to the child.

The system patch command uses the exec runner. Patch preparation and the optional direct-write fallback run in the workflow process. `dry_run: true` previews a patch and writes nothing — including when `apply_direct` is true. Native TSV tasks belong to Semantics and use its authorization scope; see the [TSV tools](../../../Semantics/doc/user/TSV.md). The shared file-tool grant list is insufficient to predict the outcome of every execution task.

## Execution results and files

A language runner returns `stdout`, `stderr` and `exit_status`. A successful wrapper call is not the same as a zero exit status, and a zero exit status is not proof of a scientific result: inspect the status before using stdout, then check that the outputs say what you claim. An ordinary nonzero exit is returned with the real exit code; `-1` appears only when no exit code exists. A classified failure additionally carries `failure_kind` (`timeout`, `signal`, `launch` or `runner_exception`).

Streams are bounded, never silently dropped. Small child stderr is returned verbatim — including empty stderr — and stdout is preserved independently of stderr. When a stream is oversized, the result carries an in-order head/tail excerpt whose budget includes the elision markers, and the complete stream is spooled to a file under the step's `files_dir`, referenced as `stdout_full`/`stderr_full` and readable with `read` in the same caller context.

When a tool wrapper supports `return_path: true`, it returns the address of the persisted **task result**. For `read` with a line limit that result contains the selected text. For a runner it contains the execution record. A file written by your script has the path you supplied in the script. Scout jobs may also have auxiliary files in a sibling `.files` directory. Pass on the returned path and check that the recipient can read it.

With Workspace available to the Scout CLI, run:

```bash
scout workflow task Workspace sandbox_paths
```

The default JSON result is the compact summary. Use the task's path or detail inputs for more specific diagnostics.
