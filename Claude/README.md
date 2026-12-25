Claude: running the Claude CLI as a Scout chat agent

A bridge workflow that runs the external `claude` CLI in `--bare`
streaming mode (`--output-format stream-json --verbose
--include-partial-messages --print --dangerously-skip-permissions`) with
the task chat printed to its stdin, and assembles from the event stream a
Scout chat with per-turn token attribution. Run artifacts (`events.jsonl`,
`debug.log`, `stderr.log`, `agent.chat`) are written under the job's
files directory. Requires the `claude` CLI on PATH; `CLAUDE_MAX_TURNS`
caps the run (default 2000).

The event model, turn model, the two token-attribution layouts
(per-turn via message_delta envelopes vs aggregate result-event fallback;
never mixed), cache-inclusive prompt accounting and the helper contracts
are documented in [doc/developer/Claude.md](doc/developer/Claude.md).

## Selecting an inference endpoint

Use the usual Scout endpoint and optional model arguments:

```sh
scout-ai agent ask Claude -e glm "Say hello"
scout-ai agent ask Claude -e glm -m glm-5.2 "Say hello"
```

The workflow reads the same `~/.scout/etc/AI/<endpoint>.yaml` as native
Scout inference, including the usual `backend`, `url`, `key` and `model`
options and Scout config fallbacks. Chat `endpoint:` / `model:` and the
normal endpoint config/environment defaults are supported too. With no
selected endpoint, the existing sourced environment/Claude login behaviour
is retained.

Claude Code requires an Anthropic Messages-compatible service. If the
Scout endpoint already has `backend: anthropic`, its URL is used directly
(default: `https://api.anthropic.com`). Otherwise, configure the compatible
URL once in Scout's regular config file (e.g. `~/.scout/etc/config`):

```text
claude_url https://api.z.ai/api/anthropic/ glm
```

Here `glm` is the name of the existing Scout endpoint, not the backend
type. Keep its ordinary YAML unchanged: native Scout inference can still
use its Chat Completions URL, and Claude uses the compatible URL above.
A provider must actually expose the Anthropic Messages protocol; an
OpenAI-only endpoint cannot be used directly with this bridge.

The endpoint's key is used as `ANTHROPIC_AUTH_TOKEN` (bearer authentication)
for custom hosts, or `ANTHROPIC_API_KEY` for the official Anthropic host.
Override authentication if needed with an endpoint-scoped config entry:

```text
claude_auth api_key my_gateway
claude_auth none my_unauthenticated_gateway
claude_model provider-specific-model my_gateway
```

`claude_auth none` clears both API credential variables; the service must
accept the resulting Claude CLI configuration. `claude_model` is optional:
it overrides the endpoint's model for Claude only, while an explicit model
argument/chat option overrides both. All three default model-tier variables
and `ANTHROPIC_MODEL` receive the effective model.

The generated environment is passed only to the Claude subprocess (requires
the `CMD.cmd(env: ...)` support in scout-essentials). The parent environment
is not modified, and the inactive authentication variable is unset in the
child. Keep keys in endpoint YAML or Scout config/env, not in chat options.
A selected endpoint with no compatible URL or model fails before launching
Claude; a key is required unless explicitly using `claude_auth none`.

For benchmarking, explicitly pass `-e` so the endpoint participates in the
chat job's identity. If you change the selected endpoint's configuration
without changing its name or want to force another run, use
`SCOUT_NO_ASK_CACHE=true` as with other Scout agent workflows.

# Tasks

## ask

Run the task chat through the external `claude` CLI and return the
assembled Scout chat. The chat is printed to the CLI's stdin as the
prompt; every streamed event is logged to `<job>.files/events.jsonl`
while the pass assembles assistant text, thinking, tool calls and tool
results into messages, and a final attribution pass emits the per-turn
meta records (or the aggregate fallback) before the chat is written to
`<job>.files/agent.chat`. Usage and cost from the run's result event are
merged into the job info (`usage`, `total_cost_usd`, `model`,
`session_id`).
