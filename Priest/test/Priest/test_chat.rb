require File.expand_path(__FILE__).sub(%r(/test/.*), '/test/test_helper.rb')
require File.expand_path(__FILE__).sub(%r(.*/test/), '').sub(/test_(.*)\.rb/,'\1')

class TestPriestChat < Test::Unit::TestCase
  def test_ponder
    agent = LLM.load_agent 
    agent.user <<-EOF
What time is it, please?
    EOF
    agent.tool 'Workspace', 'current_time'
    agent.tool 'Workspace', 'pwd'
    agent.ponder(['I should use the pwd tool', 'I should use the current_time tool']).each do |belief,state|
      cmd = belief.include?('pwd') ? 'pwd' : 'current_time'
      next unless state == 'for'
      agent.task 'Workspace', cmd
    end
    agent.start(LLM.chat agent.current_chat)
    assert_equal 'for', agent.ponder(["I called the right tool"])['I called the right tool']
  end

  def test_feelings_good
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
    agent.user <<-EOF
Thanks
    EOF
    assert_include agent.feelings, 'satisfaction'
    assert_not_include agent.feelings, 'frustration'
  end

  def test_feelings_bad
    agent = LLM.load_agent 
    agent.user <<-EOF
What time is it?
    EOF
    agent.tool 'Workspace', 'current_time'
    agent.tool 'Workspace', 'pwd'
    agent.ponder(['I should use the pwd tool', 'I should use the current_time tool']).each do |belief,state|
      cmd = belief.include?('current_time') ? 'pwd' : 'current_time'
      next unless state == 'for'
      agent.task 'Workspace', cmd
    end
    agent.start(LLM.chat agent.current_chat)
    agent.user <<-EOF
Try again
    EOF
    agent.ponder(['I should use the pwd tool', 'I should use the current_time tool']).each do |belief,state|
      cmd = belief.include?('current_time') ? 'pwd' : 'current_time'
      next unless state == 'for'
      agent.task 'Workspace', cmd
    end
    agent.user <<-EOF
No, I told you I need the time. Try again
    EOF
    agent.ponder(['I should use the pwd tool', 'I should use the current_time tool']).each do |belief,state|
      cmd = belief.include?('current_time') ? 'pwd' : 'current_time'
      next unless state == 'for'
      agent.task 'Workspace', cmd
    end
    agent.user <<-EOF
Idiot!
    EOF
    assert_not_include agent.feelings, 'satisfaction'
    assert_include agent.feelings, 'frustration'
  end
end

