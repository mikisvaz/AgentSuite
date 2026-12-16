# TSV tools in Semantics

The existing native TSV operations are now exposed by Semantics:
`tsv_info`, `tsv_read`, `tsv_query`, `tsv_edit`, `tsv_merge`, `tsv_attach`,
`tsv_translate`, `tsv_sort`. The same implementation is temporarily
registered in Workspace for older agent definitions. Prefer
`tool: Semantics tsv_info tsv_read tsv_query` (or `tool: Semantics`) in new
scientific agents. The authorization scope is that of the receiving workflow.
Workspace still owns ordinary file I/O and execution. Both use the same
cooperative mutation lock; it is not a lock against external writers.

See the [existing TSV contract and runnable examples](../../../Workspace/doc/user/TSV.md)
for source types, native projections, parsing options and edit semantics.
No native TSV parser or row-selection implementation has been rewritten.

`tsv_info` includes bounded representative parsed records (when small),
recognized key and value entity formats, and separate physical record and
materialized key counts. `schema_only: true` does not count or preview rows.
`tsv_read.grep` matches parsed keys and cells, not raw serialized lines: a
pattern with a tab delimiter does not select a key. An empty selection is a
valid header-only TSV. Use `tsv_query` for exact keys; its receipt includes
found and requested counts. Persist large ordinary table outputs with
`save_as`/`return_path`, then inspect them with `tsv_info`. For typed
named-list restriction and compact map receipts, see [Entity collections](Collections.md).
