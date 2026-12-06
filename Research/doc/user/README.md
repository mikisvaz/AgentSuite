# Research user documentation

Research keeps the scientific record as versioned dossiers — one per
question, claim or hypothesis — each holding authored Markdown documents,
attached evidence and an immutable revision history. These are the only
record types (`Q-###`, `C-###`, `H-###`). A measured or computed observation
is a sourced finding within a question dossier, not a separate record type;
cite its real `Q-###` identifier and do not create `OBS-###` aliases. The store lives at
`<working project>/research/`; the root is fixed, so no call takes a path
argument.

## Choosing the first call

- **Start a record**: `dossier_create` with `type` (`question`, `claim` or
  `hypothesis`), `title` and optional `content`. Note the returned `id`
  (e.g. `Q-001`) and `revision`; every later call takes the `id`, and
  every mutation takes the `revision` you last read as
  `expected_revision`.
- **Back it with evidence**: `evidence_attach` with `id`,
  `expected_revision` and `items` — one `{source, slot, mode}` object per
  file; `mode: copy` retains the bytes, `mode: reference` keeps only the
  source identity and digest.
- **Revise the text**: `dossier_update` with `expected_revision` and a
  `mode`; line modes address the one-based half-open span reported by
  `dossier_read`, `append` adds arbitrary Markdown at the end, and section
  modes (`add_section`, `replace_section`) operate on outline selectors.
- **Find and inspect**: `dossier_list` (`query`, `type`) to locate
  dossiers; `dossier_read` for documents (`overview: true` for a compact
  orientation), `evidence_read` for attachments, `dossier_history` for
  past revisions and diffs.
- **Integrity**: `dossier_check` after crashes, interrupted calls or
  external edits; `dossier_capture` is the only way to adopt externally
  edited documents as a new revision.

Request `outline: true` to see a document’s sections. Pass a returned `section` selector with the same integer revision to read its subtree. To review records that cite a changed premise, call `dossier_backlinks` with its ID.

Three skills document the working conventions: `research-question-to-dossier`
(structuring records and linking them), `research-evidence-from-results`
(attaching and citing evidence) and `research-revise-and-review` (editing,
revision semantics and integrity). Section-level reading and editing are
documented there; consult the relevant skill after a rejected section edit
instead of guessing at the format.

## Revisions, review and scientific staleness

A dossier **revision** is the version of the stored document and its
attachments. A **reviewed revision** is the historical version actually
examined when a scientific relationship was established — a historical
fact, not a pointer that must always equal the latest revision. A claim
based on `Q-001` at revision 14 can legitimately continue referencing
revision 14 when the question is at revision 25, provided the intervening
changes do not affect its scientific premises.

- An ordinary dossier link (`[Q-001](…/README.md)`) identifies a dossier,
  independently of its revision. Deriving links from `dossier_create` /
  `dossier_read` output keeps them valid.
- A revision-qualified reference (`[Q-001](…/README.md "reviewed@14")`)
  records the version reviewed. It advances only after actual
  reassessment — never because a larger revision number exists.
- Documentary changes (`change_kind: documentary`) never invalidate a
  review. Scientific changes after the reviewed revision warrant
  reassessment; `dossier_backlinks` reports exactly that distinction.
- `dossier_check` is mechanical integrity (broken links, corrupted
  evidence). A larger revision number on a linked dossier is not a
  finding and never requires an edit. Do not batch-edit dossiers to
  "sync" revision references: each reviewed revision updates only after
  genuine re-review.

## Representative path

```
dossier_create   {type: question, title: "Does the intervention change the endpoint?"}
                   -> {id: Q-001, revision: 1, ...}
evidence_attach  {id: Q-001, expected_revision: 1,
                  items: [{source: "results/endpoint.tsv", slot: "data", mode: "copy"}]}
                   -> {revision: 2, items: [{attachment: "data/endpoint.tsv", ...}]}
dossier_read     {id: Q-001}
                   -> {revision: 2, start_line: 1, end_line: 1, ...}
dossier_update   {id: Q-001, expected_revision: 2, mode: "append",
                  content: "\n## Current answer\nAnswer text.\n",
                  change_kind: "scientific"}
                   -> {revision: 3, changed: true}
```

Evidence sources are absolute paths or paths relative to the working
project; a model-supplied path is never a permission grant, and
references under temporary roots are rejected as ephemeral.

Deeper guides for less common cases:

- [Task reference](Tasks.md) — every task with its real registered
  inputs, output shapes and error cases.
- [Walkthrough](Walkthrough.md) — the working loop, relative evidence
  sources, references versus copies, safe line editing and error
  recovery.
