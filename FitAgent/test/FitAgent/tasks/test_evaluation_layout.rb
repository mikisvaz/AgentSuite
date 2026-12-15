# Standalone contract test. No native Scout, job execution, or LLM required.
require 'minitest/autorun'
require 'tmpdir'
require 'fileutils'
class ParameterException < StandardError; end unless defined?(ParameterException)
module FitAgent
  class << self
    attr_reader :declared_dependencies
    def input(*args); end
    def task(*args, &block); end
    def extension(*args); end
    def export(*args); end
    def dep(name, *args, &block)
      (@declared_dependencies ||= {})[name] = block if block
    end
  end
end
require_relative '../../../lib/FitAgent/tasks/use_case'
class TestEvaluationLayout < Minitest::Test
  def test_separate_rubric_and_legacy_rejection
    Dir.mktmpdir do |dir|
      scenario=File.join(dir,'case'); FileUtils.mkdir_p(scenario)
      File.write(File.join(scenario,'main.chat'),'user: Work')
      File.write(File.join(dir,'case.analyze.chat'),'user: Evaluate')
      FitAgent.check_scenario_directory(scenario)
      %w[analyze.chat analysis.chat].each do |name|
        path=File.join(scenario,name); File.write(path,'private')
        assert_raises(ParameterException) { FitAgent.check_scenario_directory(scenario) }
        File.unlink(path)
      end
      File.symlink(File.join(dir,'absent'),File.join(scenario,'analyze.chat'))
      assert_raises(ParameterException) { FitAgent.check_scenario_directory(scenario) }
      assert_raises(ParameterException) { FitAgent.check_scenario_directory(File.join(scenario,'main.chat')) }
    end
  end
  def test_bundle_dependency_selection
    f=FitAgent.declared_dependencies.fetch(:analyze); step=Object.new
    assert_nil f.call('x',{skip_analysis:true},[step])
    assert_equal({evaluation:'external'},f.call('x',{evaluation:'external'},[step]))
    assert_same step,f.call('x',{'FitAgent#use_case'=>'old',evaluation:'external'},[step])['FitAgent#use_case']
  end
end
