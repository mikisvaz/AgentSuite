---
name: workspace-files
description: "Choose a Workspace task for reading, writing, searching or editing files, page oversized reads, and diagnose a rejected path."
---

# Workspace file operations

Use `list_directory_page` for bounded discovery (immediate children, 100 entries by default), `search_details` for literal file/occurrence/name search and `read` for contents. Ordinary relative paths use the workspace root returned by `pwd`. Use `write` for complete contents; `precise_edit` for exact changes (`replace`, `insert_before`, `insert_after`, `delete`, default one match, no implicit newline), or an ordered JSON `edits` batch. Prefer `patch(format: "unified")` for a standard unified text diff. The legacy `auto` patch format is retained for compatibility. Use the registered ScoutCoder Path kind for a managed development resource.

```json
{"path": "doc/user/README.md", "limit": 20}
```

```json
{"path": "tmp/notes.md", "content": "# Heading\nbody text"}
```

`write` requires both `path` and `content`; `read` requires `path`. The
execution surfaces take a script path the same way (`ruby` with
`{"file": "tmp/script.rb"}`) and table inspection takes the table
(`Semantics`'s `tsv_info` with `{"file": "results/counts.tsv"}`); expose
Semantics when native table inspection is needed. See `semantics-tsv`.

Compact paging for long paths: `list_directory_page` with `relative: true`
returns entry names relative to the listed directory, which is then included
once as `root`; reconstruct a full path with `File.join(root, entry)`.

```json
{"directory": "/granted/project", "recursive": false, "page_size": 20, "relative": true}
```

```
{"files": ["README.md", "lib/my_task.rb"], "directories": ["test"], "root": "/granted/project", ...}
```

Omit `relative` (or pass false) to keep absolute entry paths. Stats, when
requested, are keyed by the same relative spelling as the entries.

Bounded by design, so results are never silently truncated or clipped:

- `read` defaults to 100 lines with a 16 KiB inline ceiling. Omitting both
  limits does NOT fetch an unlimited file; an oversized selection returns a
  structured envelope (reason/offset/ceiling) and `read_window` continues by
  physical byte offset for uncompressed UTF-8 text. Negative AND zero `limit`/`chars` are rejected — zero is not an
  unlimited escape.
- Queries are literal: a search query is never a regular expression; regexp
  punctuation must match itself. Compressed files are skipped. A scan that
  hits its file or byte budget reports `truncated`, never a complete negative.
- `dry_run: true` on `patch` previews and writes nothing, even when
  `apply_direct` is true.

When a call fails on a path, request `sandbox_paths` in that context. The
default is a lean summary (root plus grant classes). Pass `path:` to check
read/write authorization and base-mount coverage for one specific path, or
`detail: grants|mounts|realized` for the paged inventories — `realized` shows
the mount table of the reporting process. File reads accept shared read
and writable grants. Writes need the root or another writable location. For a
command, check the covering mount's destination and mode. A symlink's usable
spelling depends on the mount plan.

See [Sandbox and outputs](../../doc/user/SandboxAndOutputs.md) for the
diagnostic sequence and the difference between an input path, a task result
and a script output.

See the [Operational contract](../../doc/user/OperationalContract.md) for batch editing, Markdown section selectors, large-file search continuation and mutation guarantees.
