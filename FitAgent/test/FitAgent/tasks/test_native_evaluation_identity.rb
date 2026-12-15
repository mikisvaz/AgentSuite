# Run in a fresh process with the current Scout libraries installed. Constructs
# jobs and their dependency graphs only; no agent inference or job execution.
require 'minitest/autorun'
require 'tmpdir'
require 'fileutils'
require_relative '../../../workflow'
class TestNativeEvaluationIdentity < Minitest::Test
  def test_distinct_analysis_inputs_and_run_reuse
    Dir.mktmpdir do |dir|
      scenario=File.join(dir,'scenario'); FileUtils.mkdir_p(scenario)
      File.write(File.join(scenario,'main.chat'),'user: fixture')
      ev1=File.join(dir,'one.analyze.chat'); ev2=File.join(dir,'two.analyze.chat')
      File.write(ev1,'user: evaluate correctness'); File.write(ev2,'user: evaluate efficiency')
      args={use_case:scenario}
      name='evaluation-boundary'
      run=FitAgent.job(:use_case,name,args.dup)
      a=FitAgent.job(:analyze,name,args.merge(evaluation:ev1))
      b=FitAgent.job(:analyze,name,args.merge(evaluation:ev2))
      assert_equal run.path.to_s,a.step(:use_case).path.to_s
      assert_equal run.path.to_s,b.step(:use_case).path.to_s
      refute_equal a.path.to_s,b.path.to_s
      explicit=FitAgent.job(:analyze,'new-rubric',{'FitAgent#use_case'=>run,evaluation:ev2})
      assert_equal run.path.to_s,explicit.step(:use_case).path.to_s
      bundle=FitAgent.job(:bundle,name,args.merge(evaluation:ev1))
      assert_equal run.path.to_s,bundle.step(:use_case).path.to_s
      assert_equal a.step(:use_case).path.to_s,bundle.step(:analyze).step(:use_case).path.to_s
      export=FitAgent.job(:bundle,'only-export',{'FitAgent#use_case'=>run,skip_analysis:true})
      assert_equal run.path.to_s,export.step(:use_case).path.to_s
      assert_nil export.step(:analyze)
    end
  end
end
