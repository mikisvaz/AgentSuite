require 'scout-ai'

module Planned
  extend Workflow
  self.include_workflow AgentWorkflow

  chat_task :request do
    agent = self.agent :User, chat: chat

    agent.user <<-EOF
Restate the request from the user as self contained instructions for the agents.
    EOF

    agent
  end

  dep :request
  chat_task :search do
    chat = self.chat
    chat.follow step(:request).load
    agent = self.agent :Searcher, chat: chat, tooling: self.tooling_intro

    agent.user <<-EOF
Prepare a report that can be used as reference to help fulfill the user request
    EOF

    agent
  end

  dep :search do |jobname,options|
    options = LLM.options LLM.chat(options[:chat].dup)
    if options[:use_search].to_s != 'false'
      {inputs: options, jobname: jobname}
    else
      {task: :request, inputs: options, jobname: jobname}
    end
  end
  chat_task :plan do
    chat = self.chat
    chat.follow step(:request).load.last

    if step(:search)
      chat.follow step(:search).load.last
    end

    chat.message :clear_tools, true
    agent = self.agent :Planner, chat: chat, tooling: self.tooling_intro 

    agent.user <<-EOF
You have been asked to fulfill a user request. Elaborate a plan
    EOF

    agent
  end

  dep :plan
  chat_task :work do
    options = self.options
    chat = Chat.setup([])
    chat.follow step(:request).load.last
    chat.follow step(:search).load.last if step(:search)
    chat.follow step(:plan).load.last
    worker_agent = config :worker_agent, default: (options[:Planned_worker_agent] || options[:worker_agent] || 'Manager')

    agent = self.agent worker_agent, chat: chat, tooling: self.tooling 

    if Open.exists?(agent.save_file + '.error')
      old_chat = Chat.parse(Open.read(agent.save_file + '.error'))
      agent.current_chat = old_chat

      agent.user <<-EOF
Your work seems to have been interrupted. Please continue, and close with the completion response described earlier: outcome status, deliverables with verified references, checks and decisions actually observed (any that did not run stated explicitly), and limitations with a next useful action.
      EOF
    else
      agent.user <<-EOF
Use the plan as a proposed execution strategy. Adapt it as needed to satisfy the user's request efficiently. Explain material changes to requirements, scope or expected deliverables, rather than ordinary changes to execution strategy.

Your completion response is the handoff the reporting stage relies on, so ground it in what actually ran, not in memory or in what the plan proposed. In plain Markdown, make it establish:

- Outcome status: completed, partial, blocked or failed; when not completed, the remaining requirement.
- Deliverables and findings, with exact figures and references to artifacts or execution receipts whose accessibility you verified; recover consequential specialist-owned results as the authoritative result or a concise verified handoff from the owning specialist, never a remembered job hash.
- Checks and decisions actually observed: what ran, with scope and reference — and explicitly any required check, gate or decision that did not run. A gate such as a requested review closes only when its actual result was received and understood; a plan step proposing it does not establish that it happened. If a required role or gate cannot run, report that precisely. Label consequential claims Validated / Independently reviewed / Unverified.
- Limitations and continuation: deviations from the plan, warnings, next useful action.

A short status line plus handoff is enough for a trivial task; do not impose structure the work does not need.
      EOF

    end

    agent
  end

  dep :work
  chat_task :ask do
    chat = self.chat
    chat.follow step(:request).load
    chat.follow step(:plan).load.last
    chat.follow step(:work).load.last
    [:tool, :kb, :mcp, :introduce].each { |role| chat.remove_role role }
    chat.message :clear_tools, true

    agent = self.agent :User, tooling: false, chat: chat

    agent.user <<-EOF
Please elaborate a final report for the User.

Report from the executed work completion response and any explicitly supplied authoritative results; treat plan steps and other proposals as context, not as proof that work ran. Preserve exact figures, qualifiers, decision status and the distinction between verified and unchecked statements. This stage runs without tools: do not claim to have reopened files or independently verified the work — state unverified facts as unverified, or omit them with a caveat. For finished deliverables, prefer presenting or referencing the authoritative version over re-synthesis. Follow the output format and success criteria requested in the original request.
    EOF

    agent
  end
end

