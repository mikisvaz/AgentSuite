require_relative 'test/test_helper.rb'
require File.expand_path(__FILE__).sub(%r(.*/test/), '').sub(/test_(.*)\.rb/,'\1')

class TestPriest < Test::Unit::TestCase
  def workflow
    @@workflow ||= Workflow.require_workflow __FILE__.sub('test_','')
  end

  def last_job
    task_name = workflow.tasks.keys.last
    workflow.job(task_name)
  end

  def first_job
    task_name = workflow.tasks.keys.first
    workflow.job(task_name)
  end

  #{{{ --- Tests
end


