# TSV tools in Semantics

Semantics owns all agent-facing native Scout TSV operations. Workspace owns
ordinary filesystem access and code execution; it no longer registers TSV
tasks. Both workflows share the cooperative mutation lock, not a lock against
external writers. TSV authorization uses the Semantics scope and current
project root.

| Task | Product |
|---|---|
| `tsv_info` | JSON schema, counts and bounded preview |
| `tsv_lookup` | JSON exact-key lookup records, including missing keys |
| `tsv_read` | Native TSV normalization, selection and projection |
| `tsv_sort` | Native TSV sorted page |
| `tsv_merge` | Native merged TSV |
| `tsv_attach` | Native enriched TSV |
| `tsv_translate` | Native translated TSV |
| `tsv_edit` | Live mutation and native TSV text |

Use `tsv_read` with `keys` and `fields` for table subsets. Omitted or empty
keys mean all; requested keys that are absent are omitted. For a lookup that
distinguishes an absent key from an existing key with missing measurements,
use `tsv_lookup` (maximum 5000 requested keys). Its result is JSON, not a
table. Use a .json filename if retaining that report.

`tsv_sort` returns the ordered native TSV itself. It defaults to a page of
500 rows; use `tsv_info.unique_keys` and an explicit page_size at least that
large for the entire table (page 1). The old just_keys argument is removed.
Sort by the key label, key alias, or a value field (@key escapes the alias).
Use cast to_i/to_f for numeric ordering; multivalued field ordering uses
the first value. Flat tables support key sorting only.

`tsv_info` reports physical records separately from materialized keys,
entity formats, and a bounded preview. schema_only does not count rows.
`tsv_read.grep` operates on the interpreted key and projected fields, not
raw lines: include the field to be matched. Rekeying can merge records;
keep the original unique key when retaining repeated observations.
A no-match selection is a header-only TSV.

Persist table products with save_as or return_path; pass them directly to
subsequent table operations. tsv_edit is live and returns a temporary result
when return_path is requested, not a persisted computation.

## Combining and translating tables

### tsv_merge
Merge two compatible tables and return the combined TSV text.

The key field, value fields, type and annotation metadata must agree. The default `replace` strategy keeps the right row on a key collision. Use `zip` for index-wise merging of double tables.

### tsv_attach
Join right-side fields to matching source rows and return the enriched TSV text.

Supply `match_key` and `other_key` for exact matching. By default the task selects right-side value fields other than the match field. Repeated right-side match values, conflicting field names and flat tables are rejected.

### tsv_translate
Translate a key or value field through an identifier mapping and return the translated TSV text.

Supply the source `field`, the mapping TSV as `identifiers` and its destination field as `target_format`. Inspect the output keys when the mapping is incomplete.

## Migration

- Change explicit Workspace TSV task registrations to Semantics.
- Replace tsv_query with tsv_read for native subsets, or tsv_lookup when the
  JSON diagnostic contract is actually needed.
- Read tsv_sort output directly as TSV; do not extract a JSON tsv field.
  Existing saved JSON reports remain JSON. Do not reinterpret old artifacts.

See [TSV format and runnable examples](TSVFormat.md) for parsing, value shapes,
metadata, native transformations and safe editing. For typed selection using
named entity lists and maps see [Entity collections](Collections.md).
