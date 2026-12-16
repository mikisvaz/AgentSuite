require 'scout-ai'

Workflow.require_workflow 'ChatAnalyst'

module ChatFile
  extend Entity
  extend Path

  ChatAnalyst.tasks.keys.each do |task_name|
    property task_name => :single do |**kwargs|
      ChatAnalyst.job(task_name, kwargs.merge(file: self)).run
    end
  end

  property chat: :single do
    Chat.load self
  end

  ChatAnalyst.tasks.keys.each do |task_name|
    property task_name => :single do
      ChatAnalyst.job(task_name, file: self.find).run
    end
  end
end
