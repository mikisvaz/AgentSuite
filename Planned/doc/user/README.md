# Using Planned (user guide)

How to drive the Planned staged-inference pipeline: request → search →
plan → work → ask. The workflow introduction and the five task entries
live in `Planned/README.md`; implementation mechanics in
[doc/developer/README.md](../developer/README.md).

## Example usage

    scout workflow task Planned ask --chat chat_file

where `chat_file` contains the user request in Scout-AI chat format. `ask`
is the entry point: running it runs the whole chain, since each stage is a
dependency of the next.

## Chat options

Options are carried as `option <name> <value>` lines in the chat file:

- `option use_search false` — skip the search stage. The `search`
  dependency is redirected to the `request` job, so the rest of the chain
  proceeds without a search step; because the redirected job keeps the
  `search` task name, later stages that consult `step(:search)` still
  resolve it without special handling.
- `option worker_agent <Agent>` — pick the agent that executes the `work`
  stage.
- `option Planned_worker_agent <Agent>` — same, with **precedence** over
  `worker_agent`; the effective order is `Planned_worker_agent`, then
  `worker_agent`, then the `Manager` default.

Choose a work agent suited to the objective. A specialist can execute the
work stage directly; Manager is useful when coordination is itself part of
the assignment. If the selected agent exposes `ask`, it may delegate work to
other roles. Its own tool and delegation configuration governs what it can do.
The shared `Agent/doctrines/collaboration` doctrine describes conversation
identity, inheritance and continuation.

## How the work stage gets its context

The `work` stage is fed by the three upstream stages: it follows the last
message of the `request` segment, the last message of the `search` segment
when the search stage ran, and the last message of the `plan` segment. The
worker prompt asks the agent to use the plan as a proposed execution
strategy, adapting it to the request's requirements and constraints, and
to close with a completion response that hands off to the final report:
the outcome status (completed, partial, blocked or failed, with the
remaining requirement when not completed), the deliverables and findings
with references to artifacts and execution receipts, the checks and
decisions actually observed — stating explicitly any required check or
gate that did not run, since a gate such as a requested review closes
only when its actual result was received and understood — and the
limitations and continuation. A short status line plus handoff is enough
for a trivial task.

## How the ask stage builds the final report

The `ask` stage follows the `request` segment — the original request with
its constraints — plus the terminal message of the `plan` segment and the
terminal completion message of the `work` segment, with the chat's tool
roles removed and tool-call traces cleared, and runs the `User` agent with
tools disabled. The report is elaborated from the executed work completion
response and any explicitly supplied authoritative results; plan segments
and proposals are context, not proof that work ran. Exact figures,
qualifiers, decision status and verified-versus-unchecked distinctions
are preserved, and the report does not claim to have reopened files or
independently verified the work.
