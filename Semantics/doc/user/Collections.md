# Entity collections

Use named entity lists for set operations and property composition instead of
copying identifiers from tool output. These tools require `scout/entity/list`
from scout-gear. The old inline `entity_property` and `entity_list_property`
interfaces are unchanged; use `entity_list_evaluate` for named receivers.

Names use the **qualified** registered type, e.g. `Gene/experiment/shared`.
Files are project-local `var/entity_list/Gene/experiment/shared.tsv`.
They are homogeneous sorted unique sets, including empty sets. Creation
requires a fresh name. Use `entity_collection_manage` for explicit copy,
rename, remove or replacement of a working name; the producing jobs and
retained Research evidence remain unchanged. `entity_lists` and `entity_maps`
discover names; `entity_list_info` and `entity_map_info` inspect them with
bounded previews. All read live state. Entity formats, property descriptions
and declared annotations are reported by `list_entities`.

JSON inputs (`where`, `entity_options`, `property_arguments`) accept a direct
object/array at the scout-ai tool boundary or an encoded JSON string.
For native Ruby/CLI tasks with `nofile: true`, pass encoded JSON text (the
existing parsers also accept native objects where documented).

```json
{"name":"AGSTF/pi","entity_type":"AGSStratum","entity":"PI:T24","property":"active_tfs","format":"Associated Gene Name"}
```

Call `entity_property_list` with the above inputs. It evaluates the property
and keeps the returned collection without returning hundreds of identifiers.
The output name states the scientific type if the property returns plain
strings; a native annotated Array's type/format/annotations are preserved and
checked. On a named receiver, `list` replaces `entity_type` and `entity`.
The property is invoked exactly once as a native whole-list property: a
collection-valued result need not have the same size as its input.

```json
{"name":"AGSTF/shared","left":"AGSTF/pi","right":"AGSTF/pd","operation":"intersection"}
```

Call `entity_list_operation`. `union`, `intersection`, `difference` are
supported; difference is left minus right. Inputs must have identical type,
format and annotations. Choose consistent explicit formats when a domain
property returns plain identifiers and a TSV header names an equivalent
identifier format. Do not equate different formats/species without translation.

```json
{"name":"AGSTF/pi-positive","file":"results/tf_predictions.tsv","identifier_field":":key","where":[{"field":"PI-T24","op":"gt","value":0}]}
```

Call `entity_list_create` to extract identifiers from a named TSV field (the
key by default) or a named `map`. `identifier_field` is the column containing
identifiers, not the measurement to filter on; use `where` for row filters.
The old `field` alias remains accepted during migration. With no file/map,
supply `entities` (a small array of identifiers). The name explicitly chooses the entity role;
`format` defaults to the extracted field or, for inline lists, the entity type.
Optional `entity_options` carries declared annotations. A typed source map or
list retains its key identity and rejects conflicting overrides.

`where` is a JSON array of AND predicates. `present` and `missing` take no
value. For every comparison (`eq`, `ne`, `gt`, `ge`, `lt`, `le`), a finite
JSON number requests numeric comparison, while a nonempty JSON string
requests exact textual equality/inequality or lexical ordering. For example,
`{"field":"DMSO","op":"eq","value":0}` matches measured zeros serialized as
`0`, `0.0` or `-0.0`, whereas `"value":"0"` matches only the text `0`.
`gt` with `2` matches `10`, while `gt` with `"2"` does not. Numeric cells
are converted using Scout's existing finite floating-point conversion;
invalid numeric cells raise a parameter error. Missing never satisfies a
comparison, including `ne`.

**Compatibility:** quoted numeric thresholds in ordering predicates now
request lexical ordering. Use JSON numbers for numeric ordering.
Filters currently support scalar `list`/`single` TSVs
only. Multi-valued `double` fields may be extracted without filters. A scan
extracts observed identifiers from physical records, not last-wins materialized
scalar rows. For ambiguous header shapes normalize with existing TSV tools.

```json
{"list":"AGSTF/shared","property":"active_strata","mode":"members"}
```

Call `entity_list_evaluate` for per-member results; array and multiple
properties are evaluated in their native batch mode and must align. Scalar
and typeless properties are called per member. No silent retry on alignment
failure. `mode: "collection"` invokes the property once on the annotated list
and does not expect aligned results. For a returned entity collection use
`entity_property_list` instead. For scalar member values, additionally supply
`map: "AGSTF/my-map"` and optionally `field` (the column label). The resulting
`var/entity_map/AGSTF/my-map.tsv` is an ordinary keyed TSV with a typed identity
comment; use `entity_list_create` to select its keys or an appropriate field.
Structured/nested values belong in the JSON product, not an ambiguous TSV cell.

## Artifacts and evidence

Creation, set operations and property evaluation use a private native
`Semantics/entity_collection_product` job. Its `.files` contains the exact
TSV or JSON product; its ordinary `.info` carries inputs and execution
metadata. File-based inputs include content fingerprints in native job inputs,
so changing their bytes creates a distinct job. A named output is an independent
byte-identical copy of the native artifact, not a symlink. The live exported
wrapper supplies a compact receipt (`name`, `path`, `artifact`, `job`,
`job_result`, counts and bounded preview). `artifact` is the canonical job
product; `path` is the published project-relative scientific object. Attach
that exact file to Research. Do not attach the receipt as a substitute for
the scientific artifact or transcribe its contents.

Property internals can depend on code or data not declared as job inputs.
Use `recompute: true` and a fresh output name after changing those definitions
or inputs. This first version does not claim automatic invalidation of every
Ruby property dependency. Set operations and extraction stream members; native
property evaluation can explicitly materialize the entire annotated list.
Only bounded receipts are sent back to the model. The same typed files can
be opened from ordinary Ruby or a future scout-camp list/map view.

## Restrict a map by a named list

Use `entity_map_select`:

```json
{"name":"AGSTF/shared-scores","list":"AGSTF/shared","file":"results/tf_predictions.tsv","fields":["PI-T24","PD-T24","DMSO-T24"]}
```

The source can instead be a named `map`. The key format and collection-wide
identity must match the list; a plain table uses the explicit list's entity
role, the actual key header and any declared namespace. No identifier
translation is implied. The result preserves the native TSV shape and header
annotations and carries the typed map identity. Its receipt includes count,
missing-key count, selected fields, bounded preview and producing job.
An empty set produces a header-only typed map, not all rows. Use the resulting
name directly in `entity_list_create(map: ...)` or another map selection.

Restriction uses the native materialized table and streams list members;
only matching keys are accumulated. It is not a new bounded-memory TSV
engine. For non-key membership, first choose the intended native key/rekeying
semantics with `tsv_read(key_field: ...)`, then restrict that table. There is
no silent rekeying or duplicate-record policy change. Physical-record
extraction and native materialized TSV operations retain their existing,
different semantics.

`entity_collection_manage(kind: list|map, operation: copy|rename|remove|replace,
name: ..., destination: ...)` changes only published names. Copy/rename
require a fresh destination; replace requires an existing destination of
the same registered type, and copies the source into it. Remove takes no
destination. Rename copies then removes the original; no native jobs are
cleaned. The cooperative mutation lock does not exclude external writers.

See [TSV tools](TSV.md) for ordinary table operations and compatibility with
Workspace. There is no new Research reference syntax or web-server dependency.
