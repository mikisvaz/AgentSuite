# Workspace operational contract

Workspace is a live working environment. Use the tools appropriate to the work; an inline probe, a persistent script and a native Scout task serve different purposes. No mandatory promotion lifecycle applies to ordinary scripts.

## Paths and execution

`pwd` returns the Workspace root. Ordinary relative paths in file tools, table tools, script-file inputs and patches are relative to that root, not the Ruby workflow process's cwd. An absolute path can address another authorized resource. Scout Path objects that have already been resolved retain that resource identity. A child process may change its own cwd; it does not change the root of later calls.

The file authorization decision and subprocess visibility are different. `sandbox_paths(path: ...)` checks read/write authorization and base mount coverage; its summary includes the root, process cwd and execution policy. The base plan is not a proof of runtime visibility. Runtime mounts and step output mounts are added for each command. A missing resource, a denied path and an inaccessible subprocess resource require different remedies. Do not bypass an access denial.

Deployment setting `WORKSPACE_EXECUTION_POLICY` (or Scout config `execution_policy` for Workspace sandbox) controls execution:

| Setting | Meaning |
| --- | --- |
| `preferred` (compatibility default) | Use bwrap when configured/available; otherwise explicit `host_fallback`. A failed bwrap run is not retried on the host. |
| `required` | If no sandbox launcher is available, refuse before executing the command (`not_started`, `sandbox_setup`). |
| `host` | Intentionally run without bwrap (`host`). |

This is not a tool input. A configured but broken launcher fails; it does not trigger host fallback. Choose `required` for deployments that require isolation.

## Discover and inspect

- Prefer `list_directory_page(directory: ".")`: immediate children, deterministic ordering, 100 entries per page by default. `recursive: true` requests traversal; `page_size: 0` explicitly requests all entries. Absolute paths are the compatibility default; `relative: true` returns paths relative to the returned `root`. `more` means another page is available. `total_entries_exact` is false when enumeration stopped or subtrees could not be read. Inspect `skipped` and `skipped_directories` when completeness matters. A changing directory is not a snapshot. `list_directory` remains the legacy full-array interface, nonrecursive by default.
- Prefer `search_details(query: ..., path: ".")`. `mode: files` (default) reports one representative hit per file; `occurrences` reports one hit per matching line; `names` matches literal basenames. `filenames_only: true` is the old name-mode spelling. Results use paths relative to the search root, or the basename for an explicitly selected file. Directory searches keep conservative file/size budgets and ignore common cache directories. Binary/compressed, denied and unreadable content is excluded and disclosed. A negative result is only definitive within the completed scope.
- For a single regular text file, `search_details` can scan a bounded range even if the file is larger than 8 MiB. Supply `scan_bytes` (default 8 MiB, max 64 MiB) and reuse the returned `continuation` string with the same path and query to resume an incomplete scan. The cursor includes file identity/size/mtime and becomes invalid after detected mutation. Occurrence/range queries are literal, single-line and at most 4096 bytes. No snapshot against noncooperating writers is promised. Legacy `search` keeps its compact array and does not provide continuation or completeness.
- `read` is bounded text inspection (100 lines / 16 KiB by default). `read_window` pages physical uncompressed UTF-8 bytes; the oversized read envelope identifies the coordinate system. For compressed text use smaller line selections or decompress into a writable file before byte paging. `file_stats` gives cheap metadata; exact line count is opt-in.

## Modify

Use `write` for complete contents. Use `precise_edit` for exact literal edits. Insertion never introduces newlines automatically:

```json
{"path":"workflow.rb","operation":"insert_after","selector":"AGS.extend PythonWorkflow\n","replacement":"AGS.extend NewCapability\n"}
```

`replace`, `insert_before`, `insert_after`, `delete` are the preferred operations. `insert` remains an alias for `insert_after`. The expected exact number of nonoverlapping matches defaults to one. `expected_hash` checks SHA-256 of the original bytes. A refusal leaves the file unchanged. Single edits retain the existing `updated` status even for a successful no-op; inspect `verification.changed`. A changed edit adds a bounded byte-offset `change_preview`, not an applicable diff.

For several related edits, supply `edits` as a JSON-encoded array string instead of the single-edit fields. The array is applied in order to a private candidate; the original is unchanged if any precondition fails. `failed_edit` is 1-based. Batch `replace_section` takes a `section` array of exact ATX Markdown heading titles, and replaces the body up to the next equal-or-higher heading, including subordinate sections. Fenced code is opaque. Duplicate paths are refused. This is not a complete Markdown parser; Setext headings are not supported.

```json
{"path":"report.md","edits":"[{\"operation\":\"replace_section\",\"section\":[\"Results\",\"Verification\"],\"replacement\":\"Verified.\\n\"}]"}
```

Prefer `patch(format: "unified", patch: ...)` for an actual unified text diff. It supports ordinary Git-prefixed or unprefixed unquoted relative paths and textual create/update/delete hunks. It verifies declared hunk counts, resolves one strip count (`1` for Git markers, `0` for unprefixed paths unless explicit), rejects renames, quoted paths, binary and mode-only changes, and passes the exact textual hunks to forward-only GNU patch without fuzz. `dry_run: true` validates without touching targets; `planned_files` names targets, `changed_files` is empty. The live application is attempted only after successful full preflight. Compare `changed_files` and `unverified_files` with the result on a failure; multi-file crash atomicity is not promised. `format: auto` (compatibility default) retains the legacy repaired-diff/patch-block parser. Both modes refuse automatic reversal. Do not use legacy direct writes for an ordinary text change.

Workspace mutation tasks share a cooperative cross-process lock. Within a common host user and temporary-directory namespace, `write`, `precise_edit`, `patch`, `copy`, `delete`, and `tsv_edit` serialize their mutations; arbitrary shell/external writers do not participate. Plain single-file writes and precise edits use same-directory temporary replacement; the latter follows an authorized symlink to its target and refuses hard-linked or non-writable targets. Compressed whole writes and legacy copy/delete keep their original IO behavior under the lock. Special filesystem metadata (ACLs/xattrs) is not guaranteed to survive atomic replacement. No protection against an external writer changing path components between authorization and IO is implied.

## Execute and retain evidence

Use `bash`, `python`, `ruby` or `r` as appropriate. Inline code is retained in the job's auxiliary files; a script-file input executes the named file. Inspect `exit_status`, `execution_mode`, `cwd`, and stdout/stderr. A nonzero child exit is not a runner failure. `-1` means no exit code exists. `failure_kind: sandbox_setup`, `launch`, `timeout`, `signal`, or `runner_exception` identifies abnormal setup/execution. Large streams are bounded inline; `stdout_full`/`stderr_full` refer to retained streams. If retaining or granting a stream fails, `*_full_unavailable` is true. Do not assume a returned path can be read by another agent without the relevant grant.

The operational contract is fresh observation/execution on repeated calls. Every exported mutation task (`write`, `precise_edit`, `patch`, `copy`, `delete`, `tsv_edit`) is declared `export_exec`: it runs live on every call and an identical re-request after an ordinary external operation re-applies the side effect instead of replaying a cached result. Read-only derivations (`tsv_info`, `tsv_read`, `tsv_query`, `tsv_sort`, `tsv_merge`, `tsv_attach`, `tsv_translate`) are job-based with content-keyed file inputs: changes to the input digest yield a new job, and an intentionally identical re-request may reuse the historical result. The native digest freshness patch rejects stale MD5 sidecars and removes pathname-only memoization; the existing large-file sampling policy remains approximate. Direct `Workspace.job(...).run` bypasses the exported dispatch and can reuse a persisted job. The generic typed-file input resolution boundary remains a separate maintainer issue; `:file` can resolve a relative path before Workspace sees it. Use absolute paths when that boundary is relevant until it is qualified. Reference Scout jobs as computational records; arbitrary scripts may have implicit dependencies that are not captured by the job identity.

## Specialized TSV tools

`tsv_info`, `tsv_read` and `tsv_query` share native interpretation: `source_type` overrides physical parsing, `type` converts the result, and omission respects native source metadata and defaults. Old reinterpretation calls using `type` alone should migrate to `source_type`. A multi-field scalar interpretation is refused by materializing tools and diagnosed by `tsv_info`. `tsv_info(schema_only: true)` uses the native header/zero-row parse, including native-supported compression; full inspection counts input records via the native open stream (CSV uses CSV record boundaries), and retains only a bounded sample of width mismatches. Flat widths are variable. Use `unmarked_header: true` for an ordinary unmarked TSV header and `sep: ','` for CSV.

Metadata and type changes follow the read-and-save pattern: `tsv_read` with the wanted interpretation and annotation options plus `return_path: true` produces a normalized job product — copy it where needed. The source is never rewritten by a read. `tsv_query` and `tsv_sort` retain their existing field semantics and bounded query/page sizes. Native serialization writes the product with canonical separators and without stale source filename metadata; incompatible literal delimiters are refused when normalization would change the value shape.

Header options use `#` between pairs (`#: :type=:single#:cast=:to_f`); spaces within values (`:namespace=My Project`) remain valid. Malformed types raise; Workspace does not rewrite metadata grammar. `tsv_edit` is an in-place logical edit of canonical, uncompressed, unique-key tables, not reinterpretation. Its optional `type` asserts the existing type; ambiguous, duplicate, blank or ragged rectangular records are refused. Native serialization may change formatting. It runs live on every call (no persisted job record, `return_path` yields a temporary file).

Native type vocabulary: `single` keeps one scalar per key, `list` one scalar per named value field, `flat` a collection of values per key, `double` a collection of values per field. A type is a value-shape statement, not a uniqueness statement — repeated physical records merge under the key, so `single` does not mean unique keys and `double` does not mean duplicate records.
