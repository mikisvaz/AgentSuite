# Testing Research

The test environment uses Ruby 3.3.7 with shared-library support, OpenSSL,
Psych (libyaml) and a C/C++ compiler for native extensions. With this Ruby
on PATH, install the runtime gems and run each test file in a fresh process
from the Research directory.

```sh
gem install scout-gear -v 10.13.2 --no-document
gem install scout-ai -v 2.2.0 --no-document
for suite in test/Research/*/test_*.rb; do
  ruby -Itest "$suite" || exit 1
done
```

The legacy compatibility test uses the optional historical checkout under
`tmp/bout_a/backup_before_step2` and reports an omission when it is absent.

| Suite | Covers |
|---|---|
| `tasks/test_natural_section_editing.rb` | Markdown subtree edits and heading boundaries |
| `tasks/test_no_revision_synchronization.rb` | revision-independent links and reviewed premises |
| `tasks/test_epistemic_workflow.rb` | section boundaries, prefix collisions, copy/reference receipts, reviewed premises and scientific revision |
| `line_edit/test_line_edit.rb` | pure one-based half-open line editor |
| `store/test_ids.rb` | ID allocation, cwd-based root resolution |
| `store/test_store.rb` | S/J/M/V/C protocol, locking, drift, recovery |
| `tasks/test_registration.rb` | task discovery, exec exports, grep-clean |
| `tasks/test_dossier_tasks.rb` | create/list/read/update payloads and errors |
| `tasks/test_evidence_tasks.rb` | attach modes, sandbox edges, evidence_read |
| `tasks/test_check_history_capture_tasks.rb` | checker, history, capture |
| `tasks/test_job_level_semantics.rb` | dispatcher-level freshness/isolation |
| `tasks/test_legacy_store_compatibility.rb` | pre-refactor stores stay valid |
| `tasks/test_links_and_conciseness.rb` | link coverage model, payload conciseness |

Run one suite:

    ruby -Itest test/Research/tasks/test_dossier_tasks.rb

Harness discipline:

- **Every store-writing dispatch runs inside the temp-project harness**
  (`DossierFixtures.in_project` — `Dir.mktmpdir` + `Dir.chdir`). A test
  process's cwd is never the checkout, so a leaked write cannot reach a
  real store.
- `LLM.call_workflow` **returns** exception objects instead of raising
  (agent-tool contract). Rejection tests re-raise the returned exception
  or use `Research.job(...).exec`, which raises.
- Fresh processes matter: job-level semantics (memoization, cwd-derived
  roots) are asserted per process, not within one process's warm state.
