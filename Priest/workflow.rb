require 'scout-ai'

Misc.add_libdir if __FILE__ == $PROGRAM_NAME

require_relative 'lib/Priest/chat'
require_relative 'lib/Priest/chat_file'
require 'scout-text'

module Belief
  extend EntityWorkflow

  CORPUS = Document::Corpus.setup Scout.var.corpus.Belief.find(:current)

  def self.code(belief)
    Misc.digest(belief)[0..4]
  end

  def self.add(belief, corpus = CORPUS, code: nil)
    code = self.code(belief) if code.nil?

    code = code.gsub(':', '')
    raise ParamterException, "Belief code was empty" if code.empty?

    document = Document.setup(belief, code: code, namespace: 'Belief')
    corpus.add_document(document) 
    document.id
  end
end


module Priest
  extend Workflow
  self.include_workflow AgentWorkflow

  CORPUS = Document::Corpus.setup Scout.var.corpus.Priest.find(:current)

  def self.add_belief(belief, code, corpus = CORPUS)
    Belief.add belief, corpus, code: code
  end

  def self.list_beliefs(corpus = CORPUS)
    CORPUS.to_s
  end

  def self.ponder(chat, *beliefs)
    chat.ponder(beliefs.flatten)
  end

  def self.stance(chat, *beliefs, **kwargs)
    chat.stance(beliefs.flatten, **kwargs)
  end

  def self.beliefs(corpus = CORPUS)
    corpus.documents('Belief')
  end

  def self.reflect(chat, corpus = CORPUS, **kwargs)
    chat = chat.current_chat if LLM::Agent === chat
    beliefs = self.beliefs
    {
      scores: ponder(chat, beliefs)
    }.merge(stance(chat, self.beliefs, **kwargs))
  end

  #{{{ Export the functions for agents

  desc <<-EOF
Add a belief
  EOF
  input :belief, :string, 'Belief statement in a single sentence', nil, required: true
  input :code, :string, 'Belief identification code (no ":" allowed)', :auto
  task add_belief: :string 
  export_exec :add_belief

  desc <<-EOF
List current beliefs
  EOF
  task list_beliefs: :tsv
  export_exec :list_beliefs

  # {{ Chat tasks

  desc <<-EOF
Take a moment to reflect on the current belief system
  EOF
  chat_task :reflect do
    agent = self.agent
    stance = Priest.reflect(agent.current_chat)

    Chat.setup [{role: :assistant, content: stance.to_json}]
  end
  export_exec :reflect

  desc <<-EOF
Take a moment to reflect on an stated belief
  EOF
  input :belief, :string, 'Belief statement in a single sentence', nil, required: true
  chat_task :ponder do |belief|
    stance = self.agent.ponder([belief])

    Chat.setup [{role: :assistant, content: stance.to_json}]
  end
  export_exec :ponder
end

if __FILE__ == $0
  sss 2

  endpoint = 'glm5'

  coder = LLM.load_agent :ScoutCoder, endpoint: endpoint
  analyst = LLM.load_agent :ChatAnalyst, endpoint: endpoint
  priest = LLM.load_agent :Priest, endpoint: endpoint

  report = {}
  [:clean, :claude, :worker, :new_worker].each do |worker_type|
    report[worker_type] ||= {}

    worker = case worker_type
             when :clean
               LLM.agent endpoint: endpoint
             when :worker
               LLM.load_agent :Worker, endpoint: endpoint
             when :new_worker
               w = LLM.load_agent :Clean, endpoint: endpoint
               w.user <<-EOF
Don't read long files unless necessary.

Run list_directory with stats before reading a file
               EOF
               w
             when :claude
               LLM.load_agent :Claude
             end
    worker.tool 'Workspace'

    worker.user <<-EOF
What is this repo about, very succinctly
    EOF

    report[worker_type][:answer] = worker.chat
    save = Scout.tmp.saved_chat.find(:current)
    worker.save_file = save
    worker.save save

    analyst.start
    analyst.user <<-EOF
Analyse the chat file #{save}
    EOF

    analyst.task ChatAnalyst, :chat_overview, file: save
    report[worker_type][:analysis] = analyst.chat
    report[worker_type][:feelings] = analyst.feeling_info
    report[worker_type][:tool_calling] = Chat.tool_calls(worker.current_chat)
  end

  report.each do |type,info|
    puts Log.color(:title, type)
    puts Log.color(:subtitle, 'Anwser:')
    puts info[:answer]
    puts Log.color(:subtitle, 'Analysis:')
    puts info[:analysis]
    puts Log.color(:subtitle, 'Feelings:')
    pp info[:feelings]
  end

  chat = Chat.setup []
  chat.user <<-EOF
What is this repo about, very succinctly
  EOF

  report.each do |type,info|
    chat.user Log.color(:title, type)
    chat.user Log.color(:subtitle, 'Anwser:')
    chat.user info[:answer]
    chat.user Log.color(:subtitle, 'Analysis:')
    chat.user info[:analysis]
    chat.user Log.color(:subtitle, 'Feelings:')
    chat.user info[:feelings].to_json
  end

  chat.user <<-EOF
Which approach was better and why? based on the Answers and on the Analysis the ChatAnalyst did separatedly on each session.
  EOF
  ppp chat.chat 


  report[:new_worker][:tool_calling].each do |info|
    iif info.values_at(:name, :arguments)
    iii info[:output_info]['content'].length
  end

  exit

  use_case = Scout.scenario.broncano

  chat_file = ChatFile.setup use_case['main.chat'].find
  chat = chat_file.chat

  iii Priest.job(:reflect, chat: chat).exec

  chat.file use_case.doc['conversation.md']

  raise

  chat_file = Path.setup('~/git/sandbox/Scenarios/runs/AGS.full.scout.glm5.doctrine6_d9232750ed4670c4e8e7c7c626766e1a/AGS/main.chat')
  chat_file = ChatFile.setup chat_file
  chat = Chat.load chat_file

  chat_file.chat_overview.each do |name|
    ppp name
  end
  raise



  agent = LLM.load_agent 
  agent.start(chat)
  ppp agent.feelings
  raise


  agent = LLM.load_agent 
  agent.user <<-EOF
What time is it?
  EOF
  agent.tool 'Workspace', 'current_time'
  agent.tool 'Workspace', 'pwd'
  agent.ponder(['I should use the pwd tool', 'I should use the current_time tool']).each do |belief,state|
    cmd = belief.include?('pwd') ? 'pwd' : 'current_time'
    next unless state == 'for'
    agent.task 'Workspace', cmd
  end
  agent.start(LLM.chat agent.current_chat)
  ppp agent.ponder <<-EOF.split("\n")
I called the right tool
  EOF
  raise

end
