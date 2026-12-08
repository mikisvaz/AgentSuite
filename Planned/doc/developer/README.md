# Planned developer documentation

Implementation mechanics for the Planned staged-inference workflow. The
workflow introduction and task entries live in `Planned/README.md`; agent
usage (chat options, examples) in [doc/user/README.md](../user/README.md).

## chat_task mechanics and projected segments

The workflow is built on `AgentWorkflow` (from `scout-ai`) using
`chat_task` declarations. Every task takes a single `chat` input, a text in
Scout-AI chat-file format that carries the original user request plus any
chat options. Each `chat_task` loads one named agent, appends a prompt,
lets the agent run (with or without tools), and returns the messages the
agent produced. Scout wraps each result in a projected chat segment that
starts with a `meta` marker recording the producing job, so downstream
tasks can append the segment with `chat.follow step(:name).load` and keep
provenance of where each contribution came from.

## Tool exposure per stage and clear_tools

Tool exposure is controlled per stage in `workflow.rb`: `request` and
`work` receive every `tool`, `kb`, `mcp` and `introduce` message of the
chat (the `agent` helper defaults to `tooling: self.tooling` when no
value is passed, which is what `request` relies on; `work` passes
`tooling: self.tooling` explicitly), `search` and `plan` receive only
the `introduce` messages (`tooling: self.tooling_intro` — the workflows
the user explicitly introduced), and `ask` disables tooling altogether
(`tooling: false`). In addition, the stages `plan` and `ask` inject a
`chat.message :clear_tools, true` before prompting the agent, so
tool-call traces from earlier segments are dropped from the context sent
to the model.

Segment-following differs by stage: `search` follows the full `request`
segment; `plan` and `work` follow only the `.last` message of their
upstream segments (`work` also follows `step(:search).load.last` when the
search stage ran); `ask` follows the full `request` segment — the original
request with its constraints — plus the `.last` messages of the `plan` and
`work` segments, so the reporter receives the terminal completion
response rather than intermediate worker narration. Before prompting, the
`ask` task also removes the chat's `tool`, `kb`, `mcp` and `introduce`
roles from the assembled chat: tool roles survive `clear_tools` and would
otherwise be translated back into tool definitions by the backend despite
`tooling: false`.

## Worker selection

The `work` stage resolves its agent through
`config :worker_agent, default: (options[:Planned_worker_agent] ||
options[:worker_agent] || 'Manager')` — so `Planned_worker_agent` takes
precedence over `worker_agent`, and `Manager` is the default. The stages
name the agents `User`, `Searcher`, `Planner` and `Manager`; those agents
must be resolvable in the environment's society configuration.

## Testing

Planned has no `test-unit` suite; it ships deterministic mock-backend
regressions under `test/`. Both green suites are deterministic
assembly-verification: they validate the exact input each stage's agent
receives and the persisted job files, not real-model behavioral
compliance, which would need a stochastic model. They exercise STUB
agent configurations (tool-less `start_chat` fixtures under
`test/fixtures/Agent/`), not the canonical `Manager/start_chat` /
`User/start_chat` instruction text. The runners execute from
`test/fixtures/` (so agent resolution is cwd-first to the stubs and no
execution path with cwd `Planned/` can reach them) and load the workflow
by path — scout-gear's workflow lookup by name only works with cwd
`Planned/` itself — so job persistence still lands under
`~/.scout/var/jobs/Planned/`:

- `test/regression/run_regression.rb` — runs the full pipeline in-process
  with the mock backend in `test/regression/mock_backend.rb` (every LLM
  call is answered by a scripted stage reply and logged with the exact
  input messages and the tools the backend would be offered). It asserts
  19 checks in four groups: the ask-stage evidence boundary (request
  constraints and the terminal work completion in the ask input, no tool
  roles or tool definitions offered to the ask agent, plan proposals
  present only as context before the completion), worker selection
  (`Planned_worker_agent` over `worker_agent`, `worker_agent` alone, and
  the `Manager` default) and the `use_search false` redirect. Run from the
  repository root:

      ruby Planned/test/regression/run_regression.rb

  Assertions are made in-process on persisted job files: the runner
  copies the persisted `.chat`/`.info` job files and the work job's
  `files_dir` into `test/regression/evidence/<token>/` because the job
  tree under `~/.scout/var/jobs` is not visible across processes in the
  sandboxed execution environment.
- `test/scenarios/run_scenarios.rb` — three end-to-end evaluation
  scenarios with the same mock-backend approach (a pending review gate,
  a validated check on an ordinary coding task, and a partial outcome
  with a failed check), asserting on the persisted ask-stage reports.
  Run the same way:
  `ruby Planned/test/scenarios/run_scenarios.rb` (24 checks).
- `test/ask_boundary/` — the investigation fixture that established the
  pre-change ask-stage input assembly and the chat projection mechanics;
  findings and evidence are recorded in
  `research/ask_boundary_p02.md`. Its phases also exercise the work
  stage's `.error` resume behavior:
  `PHASE=fail_resume ruby Planned/test/ask_boundary/run_fixture.rb`.

Known limitation: the `work` stage's `.error` resume branch only fires
when the errored work job is re-issued directly, because the engine's
dependency preparation (`Step#prepare_dependencies` → `clean`) removes the
job's `files_dir` — where the agent's `.error` chat lives — before the
task body runs on the normal resume path. This is engine behaviour, not
Planned's, and is left as is.
