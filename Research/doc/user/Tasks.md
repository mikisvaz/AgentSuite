# Tasks

The authoritative task reference for the Research tasks. Every input
below is the real registered declaration (`input`, `desc`) from
`lib/Research/tasks/`; every output shape is a real payload produced by
running the task in a temporary project. Inputs not shown here do not
exist.

Common conventions for all tasks:

- The store root is fixed: `<working project>/research/`, resolved at
  execution time from the process working directory. No `research_root`
  input, configuration or environment variable exists.
- Every mutation is revisioned with optimistic concurrency: pass the
  revision you read as `expected_revision`; a mismatch rejects with a
  `StaleRevision` message that names both revisions.
- All tasks are exec-exported: each call executes fresh (identical inputs
  do not replay an old result), and caller job names flow through.
- Task failures surface as Scout `ParameterException` with actionable
  messages. In tests, note that `LLM.call_workflow` *returns* exception
  objects instead of raising.

Task list: `dossier_create`, `dossier_list`, `dossier_read`,
`dossier_update`, `evidence_attach`, `evidence_read`, `dossier_check`,
`dossier_history`, `dossier_capture`, `dossier_backlinks`.

---

## dossier_create

```
Research.input :type, :select, 'Kind of dossier to create; fixes the ID prefix: question Q-###, claim C-###, hypothesis H-###', nil, select_options: %w[question claim hypothesis]
Research.input :title, :string, 'Dossier title (written as the entry heading when content is omitted)'
Research.input :content, :text, 'Optional initial Markdown for the entry document README.md', nil, nofile: true
Research.desc 'Create a scientific record dossier (question, claim or hypothesis) and its first revision. Returns the root-local ID, revision, entry document README.md and a Markdown link to it.'
```

Output: `{id, type, revision, changed, entry_document, link}`. Real example
(`create_question.json`):

```json
{"id": "Q-001", "type": "question", "revision": 1, "changed": true,
 "entry_document": "README.md",
 "link": "[Q-001](<project>/research/questions/Q-001/README.md)"}
```

Errors: unknown type; missing/empty title; placeholder transcript markers
in title or content (`TOOL-COMPACTION-RECORD`); invalid UTF-8 in content.

## dossier_list

```
Research.input :type, :select, 'Restrict the listing to one dossier type; omit to list all types', nil, select_options: %w[question claim hypothesis]
Research.input :query, :string, 'Case-insensitive substring matched against id, title, authored-document names and CURRENT authored-document contents (never history snapshots, never attachment bytes). Scan cost is one read per document per listed dossier.', nil, nofile: true
Research.input :limit, :integer, 'Maximum dossiers to return (1..1000)', 100
Research.input :continuation, :string, 'Continuation token from a previous page'
Research.desc 'List dossiers under the research root: id, title, type, revision, location. Derived live from the store; there is no index file to go stale.'
```

Output (`list.json`): `{total, offset, count, dossiers: [{id, type, title,
revision, documents}], continuation, truncated}`. Empty store returns an
empty `dossiers` array, not an error.

## dossier_read

```
Research.input :id, :string, 'Dossier id, e.g. Q-001'
Research.input :document, :string, "Authored text document to read: 'README.md' (default) or 'supplements/<name>'", 'README.md', nofile: true
Research.input :revision, :integer, 'Historical revision to read (default: current)'
Research.input :overview, :boolean, 'Compact overview mode: entry document metadata plus attachment inventory', false
Research.input :start_line, :integer, 'First line to return (one-based; default 1)', 1
Research.input :max_lines, :integer, 'Maximum lines to return per call (1..5000; default 500)', 500
Research.input :outline, :boolean, 'Return the ATX headings and section selectors for this document', false
Research.input :section, :string, 'Read one subtree using an outline selector (e.g. L3)', nil, nofile: true
Research.input :body_only, :boolean, 'Read the selected section’s editable direct body', false
Research.desc 'Read authored text documents of a dossier with bounded ranges and continuation. Raw text is returned separately from line-number metadata. Evidence binaries are rejected here.'
```

Document output (`read_default.json`): `{id, type, document, revision,
current_revision, total_lines, start_line, end_line, lines_returned,
content, continuation, truncated}` — revision and the line range are
always present so line edits can be applied against a known state.
Overview output (`overview.json`): `{id, type, revision, link,
entry_document: {name, title, total_lines, digest}, documents,
attachments}` — `link` is the dossier's canonical Markdown link for
citing it from any document.

Errors: unknown id; unknown document; evidence binaries offered as text.

## dossier_update

```
Research.input :id, :string, 'Dossier id, e.g. Q-001'
Research.input :expected_revision, :integer, 'Revision the caller read; rejects concurrent edits (optimistic concurrency)'
Research.input :mode, :select, 'Update mode: create_document, replace_document, replace_lines, delete_lines, replace_text, append, add_section or replace_section', nil, select_options: UPDATE_MODES
Research.input :document, :string, "Target authored document: 'README.md' (default) or 'supplements/<name>'", 'README.md', nofile: true
Research.input :content, :text, 'Document modes take full text. append takes arbitrary Markdown appended verbatim. add_section takes one or more Markdown sections (heading + body) inserted under the parent. replace_section takes the complete replacement section, including its heading.', nil, nofile: true
Research.input :replacement, :text, 'Replacement text for the one-based half-open span [start_line, end_line)', nil, nofile: true
Research.input :start_line, :integer, 'First line of the edited span (one-based)'
Research.input :end_line, :integer, 'End of the edited span (exclusive); required for replace_lines and delete_lines — to edit through end of document pass total_lines + 1 from the read'
Research.input :anchor, :text, 'Optional content anchor: the exact text currently occupying [start_line, end_line); a mismatch rejects the edit before anything is staged, guarding against stale line numbers. Verifies the CURRENT TEXT of the stated span only — identical text at another position also matches, and an empty span anchors against "" (no position protection for insertions)', nil, nofile: true
Research.input :change_note, :string, 'Human-readable note recorded with the new revision'
Research.input :old_text, :text, 'Exact nonempty text to find once for replace_text', nil, nofile: true
Research.input :expected_matches, :integer, 'Exact positive literal match count for replace_text (default 1)'
Research.input :new_text, :text, 'Literal replacement for replace_text', nil, nofile: true
Research.input :change_kind, :select, 'Scientific or documentary change; omitted changes remain unclassified', nil, select_options: %w[scientific documentary]
Research.input :section, :string, 'Revision-local outline selector. Parent for add_section, target section for replace_section; not used by append', nil, nofile: true
Research.desc 'append takes arbitrary Markdown; add_section inserts Markdown section(s) under a parent; replace_section replaces the selected section, including its heading and descendants. replace_text takes old_text and new_text. replace_lines takes start_line, exclusive end_line, replacement and optional anchor. Apply revisioned edits to authored documents: create, replace or line-span edit. Optimistic concurrency on expected_revision; optional anchor verifies the addressed span first; no-op edits create no revision.'
```

Output (`update_lines.json`, `delete_lines.json`): `{id, type, document,
link, mode, changed, revision, previous_revision, change_summary, change_note}`.
A no-op edit returns `changed: false` and creates no revision. The
`link` field is the dossier's canonical Markdown link — the absolute
portable form, resolvable by the checker and identical in
`dossier_create`, `dossier_read(overview: true)` and `evidence_attach` —
to cite this dossier from any document without reconstructing relative
paths.

Line-mode results also carry an `update_echo` after-state: `total_lines`,
`lines_removed`, `lines_inserted`, `newline_normalized` and a `context`
excerpt (up to 2 lines before and after the edited span plus the first
lines of the new span, each truncated with a marker) — a wrong span is
visible from the payload without another read. When a non-empty tail
follows the span and the replacement does not end with a line terminator,
the adjacent terminator is appended (the terminator of the last removed
line, reused as-is for CRLF documents) so no line is merged with the
retained tail; at end of document (empty tail) bytes are preserved
exactly and nothing is appended.

Errors: stale `expected_revision` (`stale.json`); span out of range with
the valid range in the message (`range_error.json`); placeholder markers
in content/replacement/change_note (`placeholder_guard.json`).

For a link or phrase inside a paragraph, use `replace_text` with
`old_text`, `new_text`, and the revision you read. A unique literal is required by default. For an intentional repeated edit, set
`expected_matches` to its exact positive count. Overlapping matches reject.
`replacement` and `new_text` are aliases in both text and line replacement.
For a line edit, copy the read window’s `start_line`, `end_line_exclusive`,
and `content` to the update’s `start_line`, `end_line`, and `anchor`.
A read ending on line 23 includes line 23, so its exclusive end is 24.
A line anchor may omit the span’s final LF or CRLF. All other bytes must match.

`append` writes arbitrary Markdown to the end of the document — no
heading structure, parent section or outline reasoning is required; a
missing trailing newline is added automatically (CRLF documents keep CRLF).
`add_section` inserts the supplied section(s) under the selected parent:
the content may be a single section (one heading plus body) or a run of
sibling sections at that level, and their headings must be one level
below the parent (`## …` under an `# L1` parent). `replace_section`
replaces the selected section **including its heading and all its
descendants** with the supplied complete section. Section validation
errors report the selected parent, the expected level and the heading
levels actually found, so a rejected edit names the mismatch rather than
just a rule. Section selectors are revision-local outline entries
(`1`, `1.2`, …) from `dossier_read(outline: true)`.

For a body-only edit that preserves an existing heading tree, combine
`dossier_read(section: …, body_only: true)` with
`replace_lines` on the returned line span.

## evidence_attach

```
Research.input :id, :string, 'Dossier id, e.g. Q-001'
Research.input :expected_revision, :integer, 'Revision the caller read; rejects concurrent edits (optimistic concurrency)'
Research.input :items, :text, 'JSON array of attachment items: source (absolute path, or relative resolved against the working project), slot, name, mode (copy|reference), caption, replace, and declared script/parameters/inputs/receipt. mode "reference" retains NO source bytes — only the source identity plus the digest observed at attach time, with integrity re-checked against the live source on every later read — so use mode "copy" whenever the bytes themselves must be retained durably'
Research.input :change_note, :string, 'Human-readable note recorded with the new revision'
Research.input :change_kind, :select, 'Scientific or documentary change; omitted changes remain unclassified', nil, select_options: %w[scientific documentary]
Research.input :compact, :boolean, 'Return a compact receipt with a README-relative link and pinned read arguments', true
Research.desc 'Attach evidence files (copy or reference mode) to a dossier. Batch-atomic: one invalid item rolls back the whole batch. Returns per-item retained locations and digests.'
```

Each item: `{source, slot, name?, mode: copy|reference, caption?, script?,
parameters?, inputs?, receipt?, replace?}`. Relative `source` resolves
against the working project (the process cwd) — the same base the sandbox
uses; `base_path` is **not** part of the schema and is rejected with an
actionable error (`base_path.json`). Resolution is not authorization: the
source is still checked against the process's sandbox read grants
(`escape.json`), and destination escapes are rejected.

The default item contains `attachment`, `digest_prefix`, `retained_kind`,
`readme_link` and revision-pinned `evidence_read` arguments. Paste
`readme_link` in any dossier README in this store. It targets the named
current evidence view (copy or reference pointer) and remains valid if the
project moves. Use the full receipt’s absolute `link` from a supplement or
other document. Explicit replacement changes the current view; prefer a new
attachment name for corrected evidence already cited.

Full output (`compact: false`, `attach.json`): `{id, type, revision, changed, items:
[{attachment, id, revision, slot, name, mode, source, sha256, size,
attached_at, caption?, retained_location, link, citation, evidence_read: {id, revision, attachment}}], warnings?}`.

The retained location points to the immutable copy or reference-pointer object. Pass the returned `evidence_read` arguments unchanged to read this revision.

Cite from authored text with the fields the full attach result already
returns — no extra call needed: the Markdown `link` navigates the current
attachment (the checker resolves it), `historical_citation`
(`Q-001@2:data/tbl.tsv`) is the compact durable identifier, and
`evidence_read` reopens the same revision later. A full read of an older
revision returns links to the pinned object instead of the current view.
`evidence_read` is for revisiting already-registered evidence, not a
prerequisite for citing it. Existing object-store links remain valid.

Mode semantics: `copy` retains exact bytes in the dossier store (digest
from retained bytes); `reference` retains the source identity plus the
digest observed at attach time. References under temporary roots
(`/tmp`, `/var/tmp`, `/dev/shm`) are rejected as ephemeral with a
promote-or-cite remedy (`ephemeral_reference.json`); a durable reference
to a job-tree result attaches successfully (`attach_reference_durable.json`).

Errors: one invalid item rolls back the whole batch (batch-atomic); stale
revision; source/destination escapes; name collisions without `replace`.

## evidence_read

```
Research.input :id, :string, 'Dossier id, e.g. Q-001'
Research.input :attachment, :string, "Attachment key '<slot>/<name>' as returned by dossier overview or evidence_attach", nil, nofile: true
Research.input :revision, :integer, 'Historical revision of the attachment entry (default: current)'
Research.input :start_line, :integer, 'First line to return for text evidence (one-based; default 1)', 1
Research.input :max_lines, :integer, 'Maximum lines to return per call (1..5000; default 500)', 500
Research.input :digest, :string, 'Evidence SHA-256 or unique prefix (minimum five characters) in the requested revision', nil, nofile: true
Research.input :compact, :boolean, 'Return digest prefixes and pinned read arguments', false
Research.desc 'Read an evidence attachment: metadata, integrity state, and bounded text ranges for text evidence (binary evidence returns file/media info). Never substitutes changed bytes for historical evidence.'
```

Output retains full technical detail (`evidence_read.json`,
`evidence_read_reference.json`): `{id, type, attachment, slot, name,
revision, current_revision, mode, caption?, source, sha256, size,
attached_at, attach_mode, retained_location, integrity: {state, detail},
pointer?, content?/media info, start_line, lines_returned, continuation,
truncated}`.

Errors: unknown attachment key (message lists the existing keys);
integrity mismatch is reported through `integrity`, never silently.

To cite a question’s evidence from a claim, read the attachment at its
recorded revision and insert the returned Markdown `link` verbatim. For a
reference attachment this opens the retained pointer. For a copy it opens
the retained bytes.

## dossier_check

```
Research.input :id, :string, 'Check one dossier only (overrides type/limit)'
Research.input :type, :select, 'Restrict the check to one dossier type; omit to check all types', nil, select_options: %w[question claim hypothesis]
Research.input :limit, :integer, 'Maximum dossiers to check (1..1000; default 100)', 100
Research.input :continuation, :string, 'Continuation token from a previous page'
Research.desc 'Run the mechanical integrity check over dossiers: references, retained copies, view drift, local links, metadata. Read-only; never a scientific verdict.'
```

Output (`check.json`): `{scope, checked, has_more, continuation, dossiers:
[{id, type, revision, status, finding_count, links: {checked, broken?,
external_url?, out_of_scope?, fragment_only?, in_code_fence?, images?,
unsupported_syntax?}, findings}], finding_count, not_checked}`.

Link checking resolves ordinary local Markdown links relative to the
containing document (evidence links, cross-kind links, supplementary
documents, images); a broken relative dossier entry link can carry a verified `suggested_target` relative to the containing document. Absolute generated links are resolved, not skipped;
fenced code blocks are skipped and counted; fragments are separated from
file paths and never validated; reference-style links and HTML anchors
count as `unsupported_syntax`, never silently treated as checked; the
bare-ID pseudo-link form (`[x](C-001/README.md)`) remains supported;
resolution is constrained inside the research root. `not_checked` states
exactly which categories were not validated — a clean result never
implies skipped links were checked.

The check is mechanical: a broken link or corrupted retained evidence is
an integrity problem; a newer revision of a linked dossier is **not** a
finding at all. Ordinary links identify dossiers independently of their
revision. Whether a `reviewed@N` premise warrants scientific
reassessment is reported by `dossier_backlinks`, which distinguishes
scientific and documentary changes since the reviewed revision — a
larger revision number alone never suggests an edit here.

Errors: unknown id; out-of-range limit. Read-only: findings never mutate.

## dossier_history

```
Research.input :id, :string, 'Dossier id, e.g. Q-001'
Research.input :limit, :integer, 'Maximum revisions per page (default 100)', 100
Research.input :continuation, :string, 'Continuation token from a previous page'
Research.input :detail, :select, "Revision detail: summary (default) shows revision, timestamp, change_kind, change_note, document and attachment counts; full additionally lists document names and attachment identities (keys, digests) for every revision; changes lists attachment identities only for revisions that change them", 'summary', select_options: %w[summary full changes]
Research.input :diff_document, :string, "When set, produce a line diff of this document between from_revision and to_revision ('README.md' or 'supplements/<name>')", nil, nofile: true
Research.input :from_revision, :integer, 'Diff start revision (default: first revision)'
Research.input :to_revision, :integer, 'Diff end revision (default: current revision)'
Research.desc 'Browse the immutable revision inventory of a dossier: compact revision summaries by default (revisions, timestamps, change kinds, change notes, document and attachment counts), full attachment identities with detail=full; optional line diff of one document between two revisions.'
```

Output (`history.json`): `{id, current_revision, total_revisions,
revisions: [{revision, is_current, timestamp, change_kind, change_note,
document_count, attachment_count}], continuation}` by default. With
`detail: full` every revision also lists `documents` and
`attachments: [{key, digest, digest_prefix, mode, size}]`; with
`detail: changes` only revisions whose attachment inventory changed list
their `attachments`. When `diff_document` is set, a `diff` entry is
added. Historical document content and attachment bytes are never
returned here — read them through `dossier_read` / `evidence_read`.

## dossier_capture

```
Research.input :id, :string, 'Dossier id, e.g. Q-001'
Research.input :expected_revision, :integer, 'Revision the caller read; rejects concurrent edits (optimistic concurrency)'
Research.input :documents, :string, "Documents to capture: 'all' (default), a comma/newline list, or a JSON array of document names", nil, nofile: true
Research.input :change_note, :string, 'Human-readable note recorded with the new revision'
Research.input :change_kind, :select, 'Scientific or documentary change; omitted changes remain unclassified', nil, select_options: %w[scientific documentary]
Research.desc 'Capture externally edited authored documents as a new revision (the only explicit adoption path for drift). Rejects when retained evidence is corrupted.'
```

Output (`dossier_capture.json`): `{id, revision, changed, documents,
attachments, captured_documents: {<name>: {observed_digest,
pinned_digest}}, change_note, capture_semantics}`.

Errors: no drift to capture (`dossier_capture.json` error case — capture
requires observed external edits); named documents not drifted or other edits omitted; missing entry README; corrupted
retained evidence (capture refuses to inherit a broken mapping);
placeholder markers in captured bytes.

## dossier_backlinks

```
Research.input :id, :string, 'Target dossier whose incoming links and reviewed premises to inspect'
Research.input :limit, :integer, 'Number of source dossiers to scan per page (1..1000)', 100
Research.input :continuation, :string, 'Next source dossier offset'
Research.desc 'Find authored links to a dossier and flag scientific or unclassified changes since an explicitly reviewed integer revision. Ordinary links are revision-independent mentions; a larger revision number alone never suggests review.'
```

Pass the upstream `id` to find incoming links. Each result locates the
source dossier, document, integer revision, line and enclosing heading.
The page limit counts source dossiers. For a proposition used as a
premise, record the integer revision reviewed in the Markdown link title,
for example `[panel definition](../../claims/C-001/README.md "reviewed@3")`.
Other links are mentions — an ordinary dossier link identifies the
dossier, independently of its revision, and never needs updating merely
because the target advanced. The scanner supports single-line inline links.
Heading fragments are outside the mechanical check.

Scientific changes since the reviewed baseline suggest review and include
the author's reason. Documentary changes alone leave the premise current.
Unclassified changes, including older journal entries, surface as
uncertain. The task leaves dependent text under the author's control.
A reviewed revision is a historical fact: it advances only after actual
reassessment of the premise, never because a larger revision number
exists, and never by batch-editing dependent dossiers. After review, use a
guarded edit to revise the text or advance the baseline.

## Section reads and edits

Use `dossier_read(outline: true)` on the README or a named supplement.
ATX headings (`#` through `######`) outside fenced code produce a selector,
heading path, depth and one-based half-open subtree span. A selector such as
`L3` refers to one document and integer revision. Re-read the outline after
a write. Pass `section: "L3"` for the subtree with an optional `max_lines`.
Use the returned absolute continuation as `start_line`. A read reports
the inclusive last returned line.

For editing, pass `body_only: true` with the selector. The response echoes
`section`, `revision`, and the full editable span
`[body_start_line, body_end_line_exclusive)` on every page. Follow
`continuation` at that revision and join all pages before replacing the body
with `replace_lines` on the returned span. An empty body has equal span
endpoints. To clear a populated body, pass the populated body’s returned
bounds to `delete_lines`.

Three structurally aware write modes, all guarded by
`expected_revision`:

- `append` writes arbitrary Markdown at the end of the document. No
  parent, heading level or hierarchy reasoning is needed — use it for
  adding findings, evidence narratives or reproduction sections. A
  missing trailing newline is supplied automatically using the
  document’s line ending.
- `add_section` inserts the supplied Markdown section(s) under the
  parent named by `section` (omit the parent to append root sections).
  The content is the complete section text: a heading line plus its
  body, and it may include several sibling sections at that level, each
  beginning with a heading one level below the parent. Validation
  errors name the selected parent, the expected level and the heading
  levels found, so one rejection is enough to correct the input.
  Missing blank-line separators are supplied using the document’s line
  ending; supplied content is preserved.
- `replace_section` replaces the selected section **including its
  heading and all descendant sections** with the complete new section
  text supplied in `content`. To keep the heading and edit only the
  body, read the body span (`body_only: true`) and use `replace_lines`.

For plain intra-paragraph edits, `replace_text` remains the simplest
mode.

## Evidence shortcuts and revision notes

Attachment receipts are compact by default. On reads, pass `compact: true` for a short result. It returns the short digest and pinned read arguments, plus the requested text on reads. Use the pinned arguments without `compact` for full provenance, links and locations.

Full attach and read results include `digest_prefix`, full `evidence_digest`,
`project_locator`, `retained_kind`, `retained_digest`, and pinned
`evidence_read` arguments. The locator resolves relative to the project
directory. For a reference it identifies the retained pointer file, while
the evidence digest describes the source bytes observed at attach time.
Pass `digest` to `evidence_read` in the same dossier and revision.
Prefixes start at five characters and grow to distinguish different
digests. If several attachment receipts describe identical bytes, select
one with `attachment`. Keep the full digest for durable identification.

`change_kind` on update, attach and capture records the author's classification
in history. Use `scientific` for a change to meaning, scope, warrant or
uncertainty, and `documentary` for an equivalent restatement or formatting
repair. Give the reason in `change_note`. Omitted classification is
`unclassified`.
