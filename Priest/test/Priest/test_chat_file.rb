require File.expand_path(__FILE__).sub(%r(/test/.*), '/test/test_helper.rb')
require File.expand_path(__FILE__).sub(%r(.*/test/), '').sub(/test_(.*)\.rb/,'\1')

require 'Priest/chat'
class TestPriestChat < Test::Unit::TestCase

  def chat_file(path = nil)
    path = Scout.scriptures.chats.glob('*.chat').first if path.nil?
    ChatFile.setup path
  end

  def chat(path=nil)
    chat_file(path).chat
  end

  def _test_message_index
    require 'pp'
    index = chat_file.message_index
  end

  def test_provenance
    chat_file = '~/git/scout-ai/chats/provenance_update'
    ppp chat_file
    graph = Chat.provenance_graph(chat_file)
    job_path = graph[:chats].values.first
    job = Step.load job_path
    work = job.step(:work)
    work_graph = Chat.provenance_graph(work)
    work_chat = Chat.load work.path

    scout = work_graph[:live].select{|p| p.include?('ScoutCoder') }.first
    scout_graph = Chat.provenance_graph(scout)
    scout_chat = Chat.load scout

    indices = scout_chat.filter_map.with_index do |msg,i|
      i if msg[:role] == 'meta'
    end

    agent = LLM.agent endpoint: 'gqwen'
    agent.start(scout_chat)

    indices[1..-1].each_with_index do |i,idx|
      sub_chat = Chat.setup(scout_chat[0..i-1])
      short_sub_chat = Chat.epoch_tool_compactation(
        sub_chat,
        threshold: 0,                 # compact from the very first tool call, every step
        full: 0,                      # no free full-fidelity window: only the newest call survives whole
        base_compacted: 10,           # compact band
        configured_max_compacted: 10, # cap the band at 19
        compacted_growth_ratio: 0.0,  # never grow the band
        initial_size: 1,              # epoch pinned to the newest call only
        epochs_per_increase: 1,       # neutralized together with...
        size_increase: 0,             # ...the two increase knobs: epoch size stays 1
        repeat_increase: 0,
        configured_max_size: 1        # hard-pins the schedule's epoch size at 1
      )

      agent.start(short_sub_chat)
      feelings = begin
                   agent.feelings
                 rescue
                   iii sub_chat.print.length
                   raise $!
                 end

      if agent.feelings.include? 'frustration'
        agent.start(scout_chat[0..i-1]-scout_chat.tooling)

        agent.assistant <<-EOF
I have an internal feeling monitor and I've detected a high level frustration at this point of the conversation, which
indicates issues with the harness, the instructions, or failed expectations.
        EOF

        agent.user <<-EOF
Thank you. Your work ends here. Explain what happened right
now that made you frustrated, did you do something wrong? why? did you have the
wrong instructions?
        EOF

        ppp agent.chat
      end
    end
  end
end

