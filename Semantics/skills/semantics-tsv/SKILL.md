---
name: semantics-tsv
description: "Read, create, inspect, normalize and manipulate Scout TSV files, including computational results, evidence tables, identifier mappings and TSV/CSV inputs. Use when writing a new .tsv artifact, exporting a dataframe for Scout, reading # or #: headers, handling keyed rows or pipe-separated values, or using Semantics tsv_* tools (info, read, lookup, edit, merge, attach, translate, sort)."
---

# Working with Scout TSVs

Scout TSVs are keyed tables. Use the canonical Scout format for new TSV
artifacts intended for Scout tools or agents, unless the consumer specifies
another format.

## File format

```tsv
#: :type=:list
#Gene	Score	Direction
TP53	2.4	up
MYC	-1.8	down
```

The first column is the key; the others are fields. The column-name line
begins with `#`, immediately before the key-field name. An optional `#:`
metadata preamble comes before it. Declare the intended type for new
outputs; preserve applicable namespace and other metadata when transforming
existing tables. Use actual tabs, not the literal characters `\\t`.
Separate metadata options with `#`, not spaces:
`#: :type=:single#:cast=:to_f`. Spaces within values are valid, e.g.
`#: :namespace=My Scientific Project#:type=:list`. Invalid native types
raise an exception; Semantics never rewrites the header to repair it.

| Type | Shape of value for one key |
|---|---|
| `single` | One scalar |
| `list` | One scalar per field |
| `double` | An array of values per field |
| `flat` | Flattened values, without stable named-field boundaries |

```tsv
#: :type=:double
#GO Term	Gene	Score
GO:0000278	CDK1|CCNB1	2.4|1.8
```

The default sub-value separator is `|`; the second example represents
`[["CDK1", "CCNB1"], ["2.4", "1.8"]]`. Preserve correspondence between
associated values in different fields. A type is a value-shape vocabulary,
not a uniqueness statement: repeated physical records merge under the key
while parsing (`single` and `list` are last-wins), so `single` does not mean unique keys
and `double` does not mean duplicate records. A `single` interpretation over
several physical value fields keeps only the first field; `tsv_read` rejects
that materialization — select one field or use `source_type: "list"` to reinterpret the physical source.

## Creating and reading files

- Write small tables using the ordinary Workspace file-writing tools.
  There is no `tsv_write` task. In Scout Ruby code prefer `TSV.setup`
  followed by native serialization (`tsv.to_s` or a dumper).
- For Python/dataframe outputs, explicitly select the key column, add the
  `#` header marker, and emit the intended metadata. Do not emit an
  accidental dataframe index or assume CSV quoting is decoded by Scout.
  Handle tabs, newlines and literal multi-value separators in cells
  explicitly.
- Keep keys unique for scalar records. For distinct observations sharing
  an identifier, use a composite key or an appropriate multi-valued type.
  Repeated physical keys may be merged or overwritten when materialized.
- Treat identifiers as strings. Do not coerce missing values or invalid
  numbers into zeros. A cast applies to the values, not a declaration of
  per-column types.
- When reading outside Scout, distinguish the `#:` preamble from the `#`
  column-name line; strip only the header marker from the latter before
  parsing its field names. Do not discard every `#` line or use the first
  physical line as the header. Preserve the declared value shape. Pad short
  data lines at the end against the header; never zip rows against a
  shifted or reversed field list.
- For a newly written or unfamiliar table whose interpretation matters,
  inspect it with `tsv_info` using the intended consumer's parsing options
  (defaults for canonical output). Check the key field, fields, type and
  materialized key count. Use `tsv_lookup` for representative values.
- Grouping or total rows (e.g. a `both` row totaling `positive` and
  `negative` constituents) must be selected, never summed over: the total
  already contains its constituents, so a row sum double-counts. Read one
  population and check the denominator against its constituents; the
  grouping relationship is stated by the table (e.g. a note field), not
  inferred by any generic parser. See
  `doc/user/examples/tsv/population_check.rb`.

## Executed examples

Runnable copies live in `doc/user/examples/tsv/` with fixtures
(`signatures.tsv`: `#:` metadata, named fields, trailing blanks, missing
vs zero, a `both` grouping row; `targets.tsv`: `:double` multivalued
fields and a duplicate key). Run from the Semantics checkout root:

    ruby doc/user/examples/tsv/read_named_fields.rb
    # native API: load by declared type, named-field access, missing != zero

    ruby doc/user/examples/tsv/population_check.rb
    # select 'both' and verify it against positive + negative; shows the
    # wrong row-sum total (400) for contrast

    python3 doc/user/examples/tsv/read_scalar_tsv.py
    # plain scalar read outside Scout: marked header, key identity,
    # trailing blanks, multivalued fields, duplicate keys, casts

Each command regenerates the output shown in `doc/user/TSVFormat.md`. The
Python example is scoped to small tables: it does not promise universal
streaming performance or full Scout TSV semantics in Python. For
duplicate-key merging, identifier translation, persistence, streaming
traversal or entity integration use the Semantics `tsv_*` tools or the
Ruby API; inside Scout's Python environment prefer the scout-rig pandas
interface below over hand-written parsers.

## Semantics operations

`tsv_info`, `tsv_read` and `tsv_lookup` use native Scout interpretation.
`source_type` overrides physical source parsing; `type` converts the result.
Omit both for source metadata/native defaults. A wrongly declared `single`
with several physical fields needs `source_type: "list"`, not merely
`type: "list"`. Use `tsv_info(schema_only: true)` for inexpensive native
TSV schema inspection; full inspection reports input-record and materialized
key counts plus bounded width diagnostics. `schema_ambiguity` warns about
scalar projection. Use `tsv_read` to normalize noncanonical inputs, with
`unmarked_header: true` for an ordinary unmarked TSV header or `sep: ','`
for CSV. `source_type` and `sep2` are TSV-only. Native canonical TSV cannot
represent tabs/newlines inside cells or literal pipes inside multi-valued
sub-values: use an explicit transformation instead of silently losing data.

| Need | Task |
|---|---|
| Inspect interpreted shape and counts | `tsv_info` |
| Normalize, project or select records | `tsv_read` |
| Fetch exact keys in request order | `tsv_lookup` |
| Replace a cell or row | `tsv_edit` |
| Save a reinterpreted or re-annotated table | `tsv_read` + `copy` (read-and-save) |
| Combine compatible keyed tables | `tsv_merge` |
| Attach right-side fields by explicit matching fields | `tsv_attach` |
| Translate identifiers with a mapping file | `tsv_translate` |
| Sort by key or field and page | `tsv_sort` |

Use `tsv_read(keys: ..., fields: ...)` to produce a reusable subset. `tsv_lookup` returns JSON, not TSV; it is exact-key lookup, not search. A missing key is reported
explicitly; the request limit is 5000 keys. Use `@key` for a value field
literally named `key`. Named-field operations are not supported on `flat`
rows where field boundaries are absent.

`tsv_sort` returns a native TSV page, defaulting to 500 rows. Use `tsv_info` to establish the total key count and pass an explicit size for the whole table. Its value-field ordering uses
the first value of a multi-valued field. Supply numeric `cast` when needed
and appropriate for the data.

## Mutations and results

`tsv_edit` is a live logical edit of an already canonical, uncompressed TSV
with one physical record per key. It refuses ambiguous or ragged rectangular
schemas, blank records, duplicates, symlinks and hardlinks. `type` only
asserts the existing type. Native serialization can change formatting;
normalize first with `tsv_read` when necessary. It is
declared `export_exec`: it runs live on every call, so an identical
re-request after the source was externally restored re-applies the write
instead of replaying a cached success. New calls persist no job record, and
`return_path` yields a temporary file carrying the updated table. The
other TSV tasks do not mutate their inputs. Metadata and type changes use
the read-and-save pattern: read with `tsv_read` under the wanted
interpretation and output annotation, request `return_path: true`, and
`copy` the persisted product where it is needed. A parse override (`source_type`,
`key_field`, `fields`) is an input interpretation; `type` converts the result; output annotation
(`namespace`, `identifiers`, `new_key_field`, `rename_fields`) is written
into the saved product only — neither ever rewrites the source. Materializing
`single` over more than one effective value field is rejected; select one
field or reinterpret an incorrect declaration with `source_type`.

`identifiers` associates mapping metadata; actual translation requires
`tsv_translate`. TSV-producing tasks return text; use the harness-level
`return_path: true` when a persisted result path is needed.

## Working with Scout TSVs in Python

The Workspace `python` tool makes Scout's registered Python modules available automatically. The scout-rig Python companion package provides pandas-based TSV reading and writing utilities:

```python
import scout
import pandas as pd
```

There is no need to locate the scout-rig installation, modify `sys.path`, or implement a custom reader for ordinary Scout TSV files.

### Reading TSVs

```python
df = scout.tsv("expression.tsv")
```

The Scout key field becomes the DataFrame index, and the value fields become its columns. The reader handles the `#` field header and the optional `#:` metadata preamble.

Additional pandas options can be supplied:

```python
df = scout.tsv(
    "identifiers.tsv",
    dtype=str,
    keep_default_na=False
)
```

This is useful when identifiers must retain their textual representation or empty cells must remain empty strings.

Inspect metadata separately when it affects the interpretation:

```python
header = scout.tsv_header("expression.tsv")
print(header)
```

Do not use `comment="#"` with pandas to read Scout TSVs: it discards the field header as well as the metadata.

### Creating TSVs

Use `scout.save_tsv` to produce Scout-compatible tabular artifacts from pandas DataFrames.

```python
df = pd.DataFrame({
    "Gene": ["TP53", "MYC", "CDK1"],
    "Score": [2.4, -1.8, 3.1]
}).set_index("Gene")

scout.save_tsv(
    "scores.tsv",
    df,
    metadata={"type": "list"}
)
```

This produces:

```tsv
#: :type=:list
#Gene	Score
TP53	2.4
MYC	-1.8
CDK1	3.1
```

The DataFrame index becomes the Scout key. Select an appropriate index rather than inadvertently exporting pandas' default numeric row index. The optional `key` argument overrides its name.

Supply relevant metadata through the `metadata` dictionary:

```python
scout.save_tsv(
    "expression.tsv",
    df,
    key="Ensembl Gene ID",
    metadata={
        "type": "list",
        "namespace": "Hsa"
    }
)
```

Common metadata includes `type`, `namespace`, `cast` and `filename`. Declare the type that describes the actual structure of the data. Ordinary DataFrames with one scalar per value field generally correspond to `list` TSVs.

Metadata is optional, but explicitly declaring the TSV type avoids ambiguity. Metadata values must be scalar. The output uses tab-separated columns, `#` field headers and, when provided, a `#:` metadata preamble.

### Multi-valued fields and keyed data

A pandas DataFrame is not equivalent to a native Scout TSV object. In particular:

- Pipe-separated values in `double` TSVs generally remain strings when read into pandas.
- `scout.save_tsv` does not automatically serialize Python lists as pipe-separated values. Prepare the field representation explicitly when writing multi-valued tables.
- Repeated DataFrame index values are permitted by pandas but can be merged or overwritten by Scout. Choose keys that express the intended logical records.
- Metadata is not automatically transferred from an input TSV to an output DataFrame or TSV. Retain applicable metadata explicitly, and reconsider it when transformations change the table's meaning.
- Scout's native TSV format is not quoted CSV. Avoid embedded tabs, newlines and values requiring CSV quoting.

For operations that depend on native Scout type conversion, duplicate-key merging, multi-valued field semantics or identifier translation, use Semantics' native TSV tools or ScoutCoder's workflow-aware interfaces.

When the interpretation of a generated table matters, `tsv_info` and `tsv_lookup` can verify its key field, value fields, type and representative values through the native Scout parser.

## References

- `Semantics/doc/user/TSVFormat.md` — task-specific options, interpretation, result
  shapes and mutation semantics.
- `Semantics/doc/user/examples/tsv/` — executed examples with fixtures;
  each documented command regenerates the output in `TSVFormat.md`.
- scout-gear `doc/user/ProcessingTabularData.md` — Scout TSV format, types,
  Ruby API, serialization, traversal and joins.
- `Semantics/doc/user/TSV.md` — task reference.
- The Python interfaces are documented in scout-rig's `python/README.md` and
  implemented in `python/scout/__init__.py`.
