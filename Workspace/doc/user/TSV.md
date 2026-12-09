> See [Operational contract](OperationalContract.md#specialized-tsv-tools): native source interpretation, type conversion and nonmutating read-and-save.

# Working with TSV files in Workspace

Workspace provides a small suite for inspecting, reading, querying, editing,
merging, attaching, translating, and sorting Scout TSV data.
The implementation uses Scout TSV parsing and serialization rather than
defining an independent format. This document carries the per-input detail for
the eight TSV tasks; the README summarizes them. TSV value-type semantics
(`single`/`list`/`flat`/`double`, `sep2`) are Scout `TSV` semantics, documented
in scout-gear `doc/user/ProcessingTabularData.md`.

Runnable copies of every example below live in
[`doc/user/examples/tsv/`](examples/tsv/) inside this checkout; each section
gives the exact command that regenerates the shown output.

## Scout TSV file format

Scout TSV is a keyed table, not just a rectangular array of records. The
canonical on-disk representation uses actual tab characters between columns:

```tsv
#: :type=:list
#Gene	Score	Direction
TP53	2.4	up
MYC	-1.8	down
```

- The first column is the key; the remaining columns are the value fields.
  The column-name line begins with `#` immediately before the key-field name.
- An optional `#:` metadata preamble precedes the column-name line. It can
  describe the value type, namespace, cast, filename and other scalar
  options. Declare the type when writing new Scout TSVs so that the intended
  value shape is explicit. Preserve applicable metadata when transforming a
  table; do not copy stale filename, cast or namespace information blindly.
- Separate options on a `#:` line with `#`, for example
  `#: :type=:single#:cast=:to_f`. Spaces are valid within values:
  `#: :namespace=My Scientific Project#:type=:list`. Space-separated
  option pairs are not a second grammar. Invalid TSV types raise a native
  exception; Workspace does not automatically repair headers.
- Data lines do not carry a header marker. `#:` metadata and the `#` field
  header are not interchangeable. Do not write an unmarked column-name line
  or discard all `#` lines as comments.
- A key identifies the logical record. Use unique keys for scalar records;
  repeated keys can collapse or merge on loading. If records are identified
  by a tuple (e.g. gene, treatment and time), use an unambiguous composite
  key, or model the multiplicity explicitly.
- A trailing blank cell is a missing value, not a zero. An omitted trailing
  cell and an explicitly written empty cell mean the same thing. Do not
  coerce missing values into zeros when computing (see
  [missing ≠ zero](#worked-examples)).

For a multi-valued table, the default sub-value separator is `|`:

```tsv
#: :type=:double
#GO Term	Gene	Score
GO:0000278	CDK1|CCNB1	2.4|1.8
```

Here the row for `GO:0000278` has two value fields, represented as
`[["CDK1", "CCNB1"], ["2.4", "1.8"]]`. Where field values describe associated
items, preserve their positional correspondence.

Compact native type reference:

- `single` — one scalar value per key (exactly one effective value field).
- `list` — one scalar per named value field.
- `flat` — a collection of values per key, without stable named-field boundaries.
- `double` — a collection of values per field; multi-valued fields are
  `|`-separated on disk by default and keep positional correspondence.

A type describes value shape, not record uniqueness. Repeated physical
records can merge (`double`, `flat`) or overwrite (`single`, `list`).

### Source interpretation versus result conversion

Workspace follows the native `TSV.open` distinction:

| Option | Meaning |
|---|---|
| `source_type` | Override the type used to parse physical records. |
| `type` | Convert interpreted values to the requested result representation. |
| Neither | Respect source metadata and native defaults. |

A correctly declared one-value `single` TSV can be converted to `list` or
`double` with `type`. If a file incorrectly declares `single` but has several
value columns, use `source_type: "list"`. The old Workspace `type` override
used to mean physical reinterpretation: migrate such calls to `source_type`.
The ordinary `type` conversion may intentionally discard multiplicity (for
example double to list). Workspace refuses a multi-field scalar interpretation
unless one field is explicitly selected (`fields: ["Score"]` or `field: "Score"`).

For a scalar list value `first|second`, conversion to double preserves one
literal value in memory; reinterpretation as double splits it into two values.
The canonical double representation cannot encode a literal `|` inside a
single sub-value. `tsv_query` may return the in-memory conversion; `tsv_read`
refuses an unrepresentable result instead of changing its meaning on disk.

Keep identifiers as strings, including leading zeros. Missing values are not
zeros. A literal tab or newline in a value, or a literal sub-value separator
in a multi-valued field, needs explicit handling rather than ordinary CSV
quoting: do not assume Scout decodes CSV quoting in canonical TSVs.

## Small keyed selections: `tsv_info` and `tsv_query`

`tsv_info` reports interpreted key/fields/type, cast, namespace and identifiers,
plus `declared_type`, `source_type` and the physical header fields. Its
materialized key count (`source_rows`/`unique_keys`) can differ from
`physical_input_records`, the number of input records before key merging.
`row_width_check` retains at most five mismatch examples; flat values have
variable width. Compressed TSV uses the native decompressed stream and CSV uses
quoted record boundaries. Blank TSV lines are reported separately. Native TSV
`schema_only: true` reads the header and first record without materializing
rows or computing counts. It is not a raw byte-offset inspection. `tsv_info`
never modifies its source; `schema_ambiguity` is a diagnostic, not a repair.

`tsv_query` fetches exact keys and returns JSON records in request order:
each entry carries `key`, `found` and `value` (the value fields in declared
order, or one field when `column` selects it); misses are also listed in
`missing_keys`. It is exact-key lookup, not search, and requests are capped
at 5000 keys. Use `@key` for a value field literally named `key`.

On the example fixture
[`doc/user/examples/tsv/signatures.tsv`](examples/tsv/signatures.tsv) — a
`:list` table whose `Note` column exercises trailing blank cells, whose
`empty` row records real zeros in `Size`/`Hits` while its `P-value` is
missing, and whose `both` row totals the `positive`/`negative` rows:

```json
tsv_info(file: "doc/user/examples/tsv/signatures.tsv")
=> {"key_field":"Signature","fields":["Direction","Size","Hits","P-value","Note"],
    "type":"list","cast":null,"namespace":null,"identifiers":null,
    "source_rows":4,"unique_keys":4,"physical_input_records":4, ...}

tsv_query(file: "doc/user/examples/tsv/signatures.tsv",
          keys: ["both", "empty", "absent"])
=> {"queries":[
      {"key":"both","found":true,"value":["","200","27","0.01","aggregate of positive and negative"]},
      {"key":"empty","found":true,"value":["","0","0","","not measured; Size and Hits are recorded zeros"]},
      {"key":"absent","found":false,"value":null}],
    "missing_keys":["absent"]}
```

Note what the `empty` row shows: `Size` and `Hits` come back as `"0"` —
recorded zeros — while the missing `P-value` comes back as `""`. The `both`
row restates its constituents (`200 = 120 + 80`), which is why it must be
selected, never summed over (see
[the population check](#population-checks-with-grouping-rows)).

## Worked examples

All commands run from the Workspace checkout root and regenerate the shown
output exactly. The scripts default to the sibling fixture and also accept a
table path argument.

### Native Ruby: named fields of the declared type

```
ruby doc/user/examples/tsv/read_named_fields.rb
```

```
file:      doc/user/examples/tsv/signatures.tsv
key_field: Signature
fields:    Direction, Size, Hits, P-value, Note
type:      :list
  both     size=200  hits=27  p-value=0.01   missing_p=false
  empty    size=0    hits=0   p-value=-      missing_p=true
  negative size=80   hits=9   p-value=0.62   missing_p=false
  positive size=120  hits=18  p-value=0.04   missing_p=false
```

`TSV.open` reads the `#:` preamble itself, so the declared `:type=:list`
selects the value shape without an explicit option, and `tsv[key]['Field']`
addresses values by name. The row's missing `P-value` prints as `-` while
the recorded zeros print as `0`: the script converts only non-missing
values. The full Ruby API (traverse, joins, persistence, streaming) is
documented in scout-gear `doc/user/ProcessingTabularData.md`; this example
deliberately covers only loading by type and named-field access.

### Plain Python: ordinary scalar reads outside Scout

```
python3 doc/user/examples/tsv/read_scalar_tsv.py
```

```
signatures.tsv: key=Signature fields=['Direction', 'Size', 'Hits', 'P-value', 'Note'] type=list
  positive:
    Direction=up
    Size=120
    Hits=18
    P-value=0.04
    Note=<missing>
  negative:
    Direction=down
    Size=80
    Hits=9
    P-value=0.62
    Note=<missing>
  both:
    Direction=<missing>
    Size=200
    Hits=27
    P-value=0.01
    Note=aggregate of positive and negative
  empty:
    Direction=<missing>
    Size=0
    Hits=0
    P-value=<missing>
    Note=not measured; Size and Hits are recorded zeros
  duplicate keys: none

targets.tsv: key=Signature fields=['Gene', 'Score'] type=double
  positive:
    Gene=[CDKN1A]
    Score=[1.1]
  negative:
    Gene=[MYC]
    Score=[-1.8]
  duplicate keys (kept the last occurrence): ['positive']

missing != zero (signatures.tsv, row 'empty'):
  Size=0 Hits=0 (recorded zeros) vs P-value=<missing> (missing)
  per-column cast 'to_i' on Size: {'positive': 120, 'negative': 80, 'both': 200, 'empty': 0} (P-value of 'empty' stays <missing>)
```

The reader (`read_scout_tsv` in the script) shows the rules that matter for
ordinary scalar reads:

- **Marked header.** The column-name line is the first line starting with
  `#`; exactly one `#` is stripped, from the key-field name. `#:` lines are
  parsed as metadata, never treated as the header and never discarded.
- **Key identity.** The first column is the key; one logical record per key.
- **Trailing blanks.** A data line shorter than the header is padded at the
  end, so each value keeps its named field; rows are never zipped against a
  shifted or reversed header. A longer line is an error.
- **Multivalued fields.** In a `:double` table each cell splits on the
  sub-value separator (default `|`) into a list.
- **Duplicate keys and casts change interpretation.** This reader keeps the
  last occurrence and reports the duplicates; Scout's own loading may
  instead merge the rows (`tsv_info` reports both counts). Casts are applied
  only to values that parse, and never to missing values — Ruby's permissive
  casts (`"up".to_i == 0`) are a Scout-side behavior this reader does not
  imitate.

**Scope limits.** This reader is for small tables. It does not promise
universal streaming performance or full coverage of Scout's TSV semantics
in Python. For duplicate-key merging, identifier translation, persistence,
streaming traversal or entity integration, use the Workspace `tsv_*` tools
or the Ruby API. Inside Scout's Python environment, prefer the scout-rig
pandas interface (see the `workspace-tsv` skill) over hand-written parsers.

## Population checks with grouping rows

When a table carries a grouping or total row alongside its constituent rows
(here `both` totals `positive` and `negative`), select ONE population and
check the denominator instead of summing rows: `both` already contains
`positive + negative`, so a sum over all rows counts every constituent
twice.

```
ruby doc/user/examples/tsv/population_check.rb
```

```
OK       Size  both.Size=200 == positive.Size=120 + negative.Size=80
OK       Hits  both.Hits=27 == positive.Hits=18 + negative.Hits=9
wrong way: sum of Size over ALL 4 rows = 400 (double-counts the both population)
population check passed: select 'both' (Size=200, Hits=27), do not sum overlapping rows
```

The script reads the total row, confirms it declares itself a grouping row
(via its `Note` field), and verifies each checked field against the sum over
its constituents. This is a programming check on key selection: no generic
parser infers aggregate-row semantics, and whether a row is a total remains
the table's (and the domain analysis's) statement, not the format's. The
constituents and the total must be disjoint selections; `both` and
`positive`/`negative` overlap.

## Reading and writing

Use `tsv_info` to inspect the interpreted structure rather than treating
the first physical line as the column names. Its materialized key count is
not necessarily the physical number of records. Use `tsv_query` for exact
key lookups and `tsv_read` for normalization or selected rows.

There is no `tsv_write` task. For small new tables use Workspace's ordinary
file-writing tools with the canonical representation above. For programmatic
outputs prefer Scout serialization in Ruby, or emit the format explicitly
from Python or another language. There is also no metadata-mutation task: to
change a table's key field, field labels, cast, namespace, identifiers or
type, re-read it with `tsv_read` under the wanted interpretation and save the
annotated product (`return_path: true` plus `copy`). No task rewrites an
existing source's metadata in place, and a read can never recover rows
already lost through incorrect key interpretation.

For an ordinary unmarked TSV header use `unmarked_header: true` (the native
empty `header_hash` is also available to direct callers). For CSV use
`sep: ','`: this selects Scout's CSV reader, which understands quoted fields.
`source_type` and `sep2` apply to TSV, not CSV. CSV values containing literal
tabs or newlines cannot be serialized as canonical Scout TSV without a
separate explicit transformation; `tsv_read` refuses them. A declared TSV
column separator must not conflict with an explicit `sep`: use the declared
separator. Other omitted parser parameters follow native metadata/defaults.

## Recommended ingest flow

1. Run `tsv_info` on an unfamiliar source to inspect the interpreted key field,
   value fields, type, materialized counts, and possible entity-format fields. Pass
   source interpretation options such as `sep`, `sep2`, `unmarked_header`, or `source_type`
   when required. `key_field` and `fields` select an alternative interpretation.
   `tsv_info` never modifies its source: it is read-only inspection.
2. Run `tsv_read` with those source options to normalize the source into canonical
   Scout TSV (tab-delimited columns, pipe-delimited multi-values, `#` headers).
   Its text result can be passed to downstream TSV tasks. Callers needing a
   persisted path can request it through the harness option `return_path: true`.
3. Use `tsv_query`, `tsv_edit`, `tsv_merge`, `tsv_attach`,
   `tsv_translate`, or `tsv_sort` on prepared/canonical TSV inputs. These tasks
   intentionally do not accept parser-only delimiter and header options. If a
   source needs reinterpretation, normalize it again with `tsv_read` first:
   input interpretation (`key_field`, `fields`, `source_type`) and native result conversion (`type`) are separate from output
   annotation (`namespace`, `identifiers`, `new_key_field`, `rename_fields`),
   which is written into the saved product only.

## Tasks at a glance

| Need | Task | Result |
|---|---|---|
| Inspect table shape | `tsv_info` | JSON summary; side-effect free |
| Normalize or subset a source | `tsv_read` | Scout TSV text; harness can return persisted result path |
| Save a reinterpreted or re-annotated table | `tsv_read` + `copy` | Annotated product; the source is never rewritten |
| Fetch exact key values | `tsv_query` | JSON query records in request order |
| Replace a cell or row in a canonical table | `tsv_edit` | Live update and normalized TSV text; temporary result path via `return_path` |
| Combine compatible keyed tables | `tsv_merge` | Merged Scout TSV text |
| Attach right-side fields by matching fields | `tsv_attach` | Enriched Scout TSV text |
| Translate identifiers with a mapping file | `tsv_translate` | Translated Scout TSV text |
| Sort by key or field and page | `tsv_sort` | JSON page (or ordered keys) |

## In-place logical editing

Use `tsv_edit` only for a canonical, authorized, uncompressed table with one
physical record per key and a consistent schema. `type`, if supplied, asserts
the existing type; it never reinterprets the source. Ragged rectangular rows,
blank records, duplicate/collapsed keys and ambiguous scalar schemas are
refused before replacement. Flat rows may have variable width. Output is native
canonical serialization, not a byte-preserving cell patch. Scalar list/single
values can contain literal pipes; a pipe inside an individual flat/double JSON
sub-value is not representable. If a table needs reinterpretation, use
`tsv_read` and `copy` first. Use a JSON row to represent an empty replacement
when the tool dispatcher drops empty-string optional arguments.

Read-only transforms are persisted Scout jobs keyed by inputs; mutation is a
live operation. `tsv_set_metadata` remains removed. The read-and-save workflow
retains the original source and the derived computational product.
