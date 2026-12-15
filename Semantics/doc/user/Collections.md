# Entity collections

Use named entity lists for set operations and property composition instead of
copying identifiers from tool output. These tools require `scout/entity/list`
from scout-gear. The old inline `entity_property` and `entity_list_property`
interfaces are unchanged; use `entity_list_evaluate` for named receivers.

Names use the **qualified** registered type, e.g. `Gene/experiment/shared`.
Files are project-local `var/entity_list/Gene/experiment/shared.tsv`.
They are homogeneous sorted unique sets, including empty sets. A name must be
fresh: publishing never overwrites it. To change a collection create a new
name; rename/delete/mutable alias management is deliberately deferred.
`entity_lists` discovers names and `entity_list_info` returns counts and a
bounded preview. Both read live state. Entity formats and declared annotations
are reported by `list_entities`.

The following examples use actual tool argument names. JSON-typed arguments
(`where`, `entity_options`, `property_arguments`) are JSON **strings**.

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
{"name":"AGSTF/pi-positive","file":"results/tf_predictions.tsv","field":":key","where":"[{\"field\":\"PI-T24\",\"op\":\"gt\",\"value\":0}]"}
```

Call `entity_list_create` to extract any named TSV field (or the key via
`:key`). It uses the native TSV physical shape. With no file, supply `entities`
(a small array of identifiers). The name explicitly chooses the entity role;
`format` defaults to the extracted field or, for inline lists, the entity type.
Optional `entity_options` carries declared annotations. A typed source map or
list retains its key identity and rejects conflicting overrides.

`where` is a JSON array of AND predicates. `present` and `missing` take no
value; `gt/ge/lt/le` take a finite numeric value; `eq/ne` take a nonempty string.
Missing is never zero. Filters currently support scalar `list`/`single` TSVs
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

The Workspace TSV tools are unchanged in this phase; moving them to Semantics
is a separate compatibility migration. There is no new Research reference
syntax or web-server dependency.
