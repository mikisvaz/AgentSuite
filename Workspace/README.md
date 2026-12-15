Suite of sandboxed tools to work with the filesystem and execute scripts

See the [operational contract](doc/user/OperationalContract.md) for preferred interfaces, defaults and compatibility details.

Use Workspace to inspect project files, edit text, execute scripts, and work with Scout TSV tables. For a first call, run `sandbox_paths` with no inputs to see the workflow root, grants from Scout-AI, and the planned bwrap mounts. A directory granted outside the checkout can be a valid input or output.

Start with the [agent introduction](doc/user/README.md). For path access and job results, see [Sandbox and outputs](doc/user/SandboxAndOutputs.md). For table preparation and row shapes, see [Working with TSV files](doc/user/TSV.md).

## Tabular artifacts

Scout TSVs are keyed tables: the first column is the key, the remaining columns
are fields, and the column-name line starts with `#`, optionally preceded by a
line starting with `#:` containing metadata. Multi-valued fields use `|` as the
default sub-value separator. When producing TSV artifacts for Scout, use its
native format rather than an unmodified CSV/TSV export. The `workspace-tsv`
skill describes creation, interpretation and manipulation of these files.
Executed examples and fixtures live under `doc/user/examples/tsv/`.

The `python` tool adds the `scout` python library to the `PYTHONPATH`. This
library, defined in `scout-rig`, has some useful helpers to read and write TSV
files in python, among other things. The skill `workspace-tsv` contains details
on loading TSV files from python.

Reading: 

```python
import scout
df = scout.tsv("expression.tsv")
```

Writing: 
```python
df = pd.DataFrame({
    "Gene": ["TP53", "MYC", "CDK1"],
    "Score": [2.4, -1.8, 3.1]
}).set_index("Gene")

scout.save_tsv(
    "scores.tsv",
    df,
    metadata={"type": "list", "cast": "to_f"}
)
```

# Tasks

## `sandbox_paths` 
Inspect sandbox filesystem grants and execution mounts, or diagnose access to a specific path.

With no inputs, returns a compact summary of the workspace root, working directory and grant counts. When diagnosing an access failure, supply `path` to check read/write authorization and relevant mount candidates.

Use `detail: grants`, `mounts` or `realized` to inspect the corresponding inventory. Narrow results with a literal substring `filter` and paginate using `limit` and `offset`. Prefer targeted diagnostics over broad inventory inspection. The base mount plan does not include command-specific runtime mounts.

## pwd
Return the workspace root used by relative file paths and subprocesses. `sandbox_paths` also reports the separate workflow process cwd.

## list_directory
List entries in a readable directory as separate file and directory arrays.

Set `recursive` to false for immediate children. Immediate children are the default; set `recursive: true` explicitly. Prefer `list_directory_page` for bounded enumeration. For sizes and modification times of individual files, use `file_stats`.

## read
Read a permitted file and return its contents as text.

Omitting both limits does not fetch an unlimited file; the defaults are 100 lines and a 16 KiB inline ceiling. For line paging, use `file_end: head`, a positive `limit`, and a zero-based `start`. Use `file_end: tail` with `start` to skip lines back from the end. For character paging use head mode. Negative and zero limits are rejected — zero is not an unlimited escape; a selection past the end returns an empty string. A selection over the inline ceiling returns a structured envelope, and `read_window` pages the file from there by byte offset.
```json
{"path": "doc/user/README.md", "limit": 20}
```


## list_directory_page
List one bounded page of entries from a readable directory as JSON.

Uses the same enumeration as `list_directory` and adds explicit paging fields and a `more` flag, in deterministic order. `page_size` defaults to 100; explicit 0 means all entries, preserving the full-array behavior for migrating callers. Set `relative: true` for a compact form: the result includes the directory itself once as `root`, and `files`, `directories` and `stats` keys carry entry names relative to that root (stats are keyed by the same relative spelling); reconstruct a full path with `File.join(root, entry)`. Omitted or false keeps the absolute-path output exactly, including for programmatic callers. `total_entries` stays a lower bound when the walk stops early, and listings are computed fresh on every call.

## file_stats
Return a JSON object describing a readable file or directory.

Directories return `type`. For files the task reports size in bytes and modification time with sampled binary detection, cheaply. Set `count_lines` to true for an exact line count, which streams the whole content.

## read_window
Read a byte window of a permitted file and return it as a JSON object.

Continue a clipped `read` selection by byte offset. `byte_offset` and `max_bytes` must be non-negative and positive respectively; the window is bounded by the inline ceiling. The result is structured JSON rather than literal text, so truncation metadata never hides inside the text.

## search
Find files containing a literal string and return paths relative to the search directory.

Search walks lazily beneath `path`, skipping ignored directories, and skips compressed and binary files. `path` may also be a single readable regular file: only that file is scanned, its parent directory is never granted or walked, and match paths are reported as the file basename. A nonexistent path, a denied path and a non-regular file root (e.g. a FIFO) are each rejected before any content access. The default result limit is 10; a `max_results` of 0 returns every match up to the budget. `max_files` (default 200) caps the candidate files examined after filtering directories and ignored paths, and negative values are rejected. The query is never a regular expression. A scan that hits its budget is not a complete negative; use `search_details` for scanned counts and the truncation reason. The compact array cannot express completeness metadata.

## write
Create or overwrite a writable file with the supplied text and return a confirmation.

Supply the complete contents. For one exact edit to existing text use `precise_edit`. For a ScoutCoder resource managed by a Path kind, use that kind's writing operation.
```json
{"path": "tmp/notes.md", "content": "# Heading\nbody text"}
```


## search_details
Search contents for a literal string and return detailed matches.

Same literal matching and budgets as `search`, plus an optional relative-path `glob` restricting candidates and `filenames_only` for name matching. Returns paths with 1-based line numbers, bounded snippets, scanned/skipped counts and the truncation reason; budget exhaustion is reported as truncated, never as a complete negative. A single readable regular file may be the root: only that file is scanned, `path` identifies the supplied file, and match paths are its basename (the same relative-spelling convention the `glob` uses for a file root). Binary files are excluded; an explicit large text file can be scanned with a bounded `scan_bytes` and `continuation`. Use `mode: occurrences` for matching lines.

## precise_edit
Edit exact occurrences of a text selector in a writable file and return a verification record.

Choose `replace`, `insert_before`, `insert_after`, or `delete`. `insert` is a compatibility alias. No implicit newlines are added. The exact match count defaults to one; use `edits` (JSON array string) for an ordered all-or-nothing batch, including Markdown heading-body edits. An optional SHA-256 checks the original contents before matching. Inspect `status` for `updated` or `precondition_failed`. A successful edit includes the new hash and byte sizes.

## copy
Copy from a readable source to a writable destination.

Supply a source and target path. The task checks read and write access separately before calling Scout's file-copy operation, and a copy onto the same file is detected through file identity, not path spelling. Check the destination before relying on it.

## delete
Remove a writable file or directory and return a message naming the target.

Directory deletion is recursive. The task rejects the expanded workflow root as a target.

## bash
Run a Bash command and return stdout, stderr and exit status.

Supply `command` and optionally a timeout in seconds. With bwrap active the child starts in the workflow root. An ordinary nonzero exit returns the real exit code; the result also reports `execution_mode` (`bwrap`, `host_fallback`, `host`, or `not_started`) and, when a run is classified as failed, an additive `failure_kind` of `timeout`, `signal`, `launch`, `sandbox_setup` or `runner_exception`. Small child stderr is returned verbatim, even when empty, and stdout is preserved independently. Oversized streams are condensed in order with markers included in the budget, and the complete stream is spooled to `stderr_full`/`stdout_full` files under the step's files directory, readable with `read`.

## python
Run Python source or a script and return stdout, stderr and exit status.

Supply `code` or a readable `file`. A supplied file takes precedence and must also be visible to the interpreter. Inline code runs from a step file. Workspace looks for python3 before python.

## ruby
Run Ruby source or a script and return stdout, stderr and exit status.

Supply `code` or a readable `file`. A supplied file takes precedence and must also be visible to the interpreter. Each newly executed job starts a separate Ruby process; Scout job replay is not execution.
```json
{"file": "tmp/script.rb"}
```


## r
Run R source or a script and return stdout, stderr and exit status.

Supply `code` or a readable `file`. A supplied file takes precedence and must also be visible to the interpreter. Workspace looks for Rscript before R.

## patch
Apply or preview a diff against the workflow root and return diagnostics for the attempted edits.

Prefer `format: unified` for a strict text-only unified diff with deterministic root-relative targets and exact hunk counts. `format: auto` retains compatibility with repaired diffs and ChatGPT patch blocks. Both are forward-only; a dry run reports `planned_files` and no `changed_files`. Omit `strip` to try strip counts automatically; an ambiguous placement requires an explicit `strip`. Inspect `generated_patch`, `tried_strips`, `used_strip`, `exit_status`, `applied` and `applied_directly`. For a preview set `dry_run: true`; a dry run never writes targets, whatever `apply_direct` says. A unified diff is applied with the system `patch` command only — plain-content blocks that fail conversion are reported, not rescued by writing files directly.

## current_time
Return the current time as a string with its UTC offset.

Takes no inputs and uses the workflow process's local time zone.

## tsv_info
Report the interpreted TSV schema, materialized key counts and candidate entity fields as JSON.

Use `schema_only: true` for cheap native TSV schema inspection (header and first record, no data materialization). Full inspection reports physical input record count, materialized key count and a bounded row-width profile. Gzip and other native-supported compressed inputs are inspected through `Open.open`; CSV records are counted with the CSV parser. `declared_type`, `source_type`, `physical_value_fields` and `fields` distinguish the declaration, effective interpretation and result. `schema_ambiguity` flags an unintended scalar projection. Inspection never writes the source. Use `registered_formats: true` only for the full entity-format registry.
```json
{"file": "results/counts.tsv"}
```


## tsv_read
Parse a TSV or CSV source and return normalized Scout TSV text.

Use the native TSV value types: `single` (one scalar per key), `list` (one scalar per field), `flat` (a collection without stable field boundaries), `double` (a collection per field). Omit type options to follow source metadata/native defaults. **`source_type` overrides physical interpretation; `type` converts the result.** For a wrongly declared `single` source with several physical columns, use `source_type: "list"`. `type: "list"` alone performs native conversion and cannot recover discarded fields. Select exactly one field when materializing `single` over multiple fields. Supply `unmarked_header: true` for ordinary unmarked TSV headers, `sep: ","` for CSV. Native `#:` options are separated by `#`, not spaces (`#: :type=:list#:cast=:to_f`); invalid types raise. Space within a metadata value is allowed. Output annotations change the product only. Canonical TSV cannot represent a literal pipe inside a multivalued element, or tabs/newlines inside cells; incompatible transformations are refused rather than silently serialized differently.

Read-and-save: obtain the persisted normalized TSV with `return_path: true`, then `copy` to a project path. The original source remains unchanged. See [the TSV contract](doc/user/TSV.md) for examples and the migration from the old type override.
```json
{"file":"counts.tsv","source_type":"list","namespace":"Hsa/feb2014","return_path":true}
```

## tsv_query
Fetch exact keys and return JSON records in request order.

Each entry in `queries` contains `key`, `found` and `value`. Misses also appear in `missing_keys`. Use `column` for one value field, the exact key-field label, or the reserved alias `key`; prefix `@` for a value field literally named `key`. Use the same `source_type`, `type`, field and cast semantics as `tsv_read`. Supply at most one of `field` and `column`. Requests are capped at 5000 keys; use `tsv_read` to normalize CSV or noncanonical sources first.

## tsv_edit
Update one existing TSV row in place and return the resulting table as TSV text.

Supply `field` and `value` for a cell, or `row` as a JSON replacement in the existing type. This is a live logical edit of a canonical uncompressed TSV, not an interpretation or metadata repair. `type` is an optional assertion of the existing type. Ambiguous scalar schemas, duplicate/collapsed records, blank or ragged rectangular records, symlinks, hardlinks and nonwritable targets are refused before replacement. Literal pipes are allowed in scalar `single`/`list` cells; multivalued JSON elements cannot contain pipes. Formatting may change through native serialization. Normalize first with `tsv_read` if needed. `export_exec` re-applies the mutation on each call; `return_path` yields a temporary result file, not a persisted job.

## tsv_merge
Merge two compatible tables and return the combined TSV text.

The key field, value fields, type and annotation metadata must agree. The default `replace` strategy keeps the right row on a key collision. Use `zip` for index-wise merging of double tables.

## tsv_attach
Join right-side fields to matching source rows and return the enriched TSV text.

Supply `match_key` and `other_key` for exact matching. By default the task selects right-side value fields other than the match field. Repeated right-side match values, conflicting field names and flat tables are rejected.

## tsv_translate
Translate a key or value field through an identifier mapping and return the translated TSV text.

Supply the source `field`, the mapping TSV as `identifiers` and its destination field as `target_format`. Inspect the output keys when the mapping is incomplete.

## tsv_sort
Sort a table by key or field and return one page as a JSON object.

Choose `page` (starting at 1) and `page_size`; omitted size uses a bounded default of 500 rows and the page is never silently truncated — pass an explicit size to get everything. Sort by the key-field label, the alias `key`, or a value field name (prefix `@` for a field literally named `key`). Use `just_keys` for an ordered key array or read the canonical text in `tsv`. A numeric `cast` applies to value-field sorts. Flat tables support key sorting only.
