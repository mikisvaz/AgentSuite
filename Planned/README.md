Planned multi-agent inference workflow

A staged inference pipeline for Scout-AI: a user request is restated by a
liaison agent, optionally enriched with a research report, turned into a plan
by a Planner agent, executed by a worker agent with full tooling, and finally
summarized back into a report for the user.

The tasks form a linear dependency chain, and `ask` is the entry point that
triggers the whole pipeline:

    request -> search -> plan -> work -> ask

Stage by stage:

- `request` runs the `User` agent to restate the raw user request as self
  contained instructions, so later stages no longer depend on conversational
  context.
- `search` runs the `Searcher` agent to produce a reference report for the
  request. This stage can be switched off with the chat option `use_search`,
  in which case the dependency is redirected to the `request` job so the rest
  of the chain proceeds without a search step.
- `plan` runs the `Planner` agent over the restated request (plus the search
  report when available) to elaborate a plan. It only receives the workflow
  introductions as tooling, not the full tool set, so the plan stays at the
  design level.
- `work` runs a worker agent that executes the plan, treating it as a
  proposed execution strategy to adapt as the work progresses, and closes
  with a completion response that hands off to the final report: outcome
  status, deliverables with verified references, checks and decisions
  actually observed — with any required check or gate that did not run
  stated explicitly, since a gate closes only when its actual result was
  received and understood — and limitations with a next useful action. By
  default this is the `Manager` agent; it can be changed with the chat
  options `worker_agent` or `Planned_worker_agent` (the latter takes
  precedence). This is the stage that receives the full tooling declared
  in the chat.
- `ask` runs the `User` agent once more, with tools disabled, to elaborate
  the final report from the executed work completion response: it follows
  the original request segment plus the terminal messages of the `plan`
  and `work` segments, and treats plan proposals as context rather than
  evidence of executed work.

**Usage detail:** chat options (`use_search false`, `worker_agent`,
`Planned_worker_agent` precedence), example invocation and how the work
stage assembles its context are in [doc/user/README.md](doc/user/README.md);
`chat_task` mechanics, tool exposure per stage and `clear_tools` semantics
are in [doc/developer/README.md](doc/developer/README.md).

# Tasks

## request
Restate the user request as self contained instructions

This task loads the `User` agent and passes it the input chat, then asks it to
restate the request as instructions that make sense on their own, without
relying on prior conversation or implicit context.

The result is the projected chat segment of the job, whose last message is the
restated request. It is the first stage of the pipeline and the anchor that
all later stages follow.

## search
Gather reference material for the request

This task loads the `Searcher` agent over the chat extended with the `request`
segment and asks it to prepare a report that can be used as reference to
fulfil the user request. The agent receives only the workflow introductions
present in the chat as tooling, so it can read the tools but not exercise
them.

The dependency is declared through a block that inspects the chat options of
the job. When the `use_search` option is set to `false`, the dependency is
redirected to the `request` task instead, so the search stage is skipped and
the pipeline continues from the restated request directly. Because the
redirected job keeps the `search` task name, later stages that consult
`step(:search)` still resolve the dependency without special handling.

## plan
Elaborate a plan to fulfil the request

This task follows the last message of the `request` segment and, when the
search stage ran, the last message of the `search` segment. It then injects a
`clear_tools` message and loads the `Planner` agent, asking it to elaborate a
plan for the user request.

The agent receives only the workflow introductions as tooling, keeping the
planning conversation free of tool-call noise and focused on deciding what to
do rather than doing it.

## work
Execute the plan

This task follows the last messages of the `request` and `plan` segments
(and the `search` segment's, when the search stage ran) and loads the agent
in charge of executing the plan with the full tooling of the chat. The
worker prompt asks the agent to use the plan as a proposed execution
strategy, adapting it to the request's requirements and constraints, and to
close with a completion response that establishes the outcome status
(completed, partial, blocked or failed, with the remaining requirement when
not completed), the deliverables and findings with verified references, the
checks and decisions actually observed — stating explicitly any required
check or gate that did not run, since a gate such as a requested review
closes only when its actual result was received and understood — and the
limitations and continuation, with the next useful action. A short status
line plus handoff is enough for a trivial task. Unlike `plan` and `ask`,
it injects no `clear_tools` message: the worker keeps the chat's tool-call
context.

The executing agent is selected from the chat options: `Planned_worker_agent`
if present, then `worker_agent`, and the `Manager` agent by default. This is
the stage where files are actually read, written, and commands run, so it is
also the stage that produces the artifacts referenced by the final report.

## ask
Elaborate the final report for the user

This task follows the `request` segment, the `plan` segment's terminal
message and the `work` segment's terminal completion message, removes the
chat's `tool`, `kb`, `mcp` and `introduce` roles, injects a `clear_tools`
message, and loads the `User` agent with tools disabled, asking it to
elaborate a final report for the user. The report is written from the
executed work completion response and any explicitly supplied authoritative
results: exact figures, qualifiers, decision status and
verified-versus-unchecked distinctions are preserved, plan proposals are
treated as context rather than executed evidence, and the report does not
claim to have reopened files or independently verified work.

It is the entry point of the workflow: running the `ask` task runs the whole
chain, since each stage is a dependency of the next. The result is the chat
segment containing the final report.
