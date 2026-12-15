require File.expand_path(__FILE__).sub(%r(/test/.*), '/test/test_helper.rb')
require 'scout'
require 'tmpdir'
require 'json'

# Same job-store isolation as test/Workspace/tasks/test_tsv.rb (see the
# comment there): a fresh per-process jobs root, set BEFORE the workflow
# loads, keeps repeated runs of these release-gate calls from replaying
# persisted done-jobs instead of dispatching fresh.
JOBS_ROOT = Dir.mktmpdir('workspace-contract-jobs')
at_exit { FileUtils.remove_entry(JOBS_ROOT) }
Workflow.directory = Path.setup(JOBS_ROOT)

require File.expand_path('../../../workflow', __dir__)

# Release-gate tests: exercise the real exported dispatcher, not a mock.
# Run with Scout and Scout-AI installed, one suite per Ruby process.
class TestCorrectiveContract < Test::Unit::TestCase
  def with_workspace
    previous_root = Workspace.root
    saved = ENV.values_at('BWRAP_PATH', 'WORKSPACE_EXECUTION_POLICY')
    Dir.mktmpdir('workspace-contract') do |dir|
      Workspace.root = dir
      ENV['BWRAP_PATH'] = 'none'
      ENV['WORKSPACE_EXECUTION_POLICY'] = 'host'
      yield dir
    end
  ensure
    Workspace.root = previous_root
    %w[BWRAP_PATH WORKSPACE_EXECUTION_POLICY].zip(saved).each { |key, value| value ? ENV[key] = value : ENV.delete(key) }
  end

  def call(name, inputs = {})
    result = LLM.call_workflow(Workspace, name, inputs.transform_keys(&:to_s))
    result = result.load if result.respond_to?(:load) && !result.is_a?(Hash) && !result.is_a?(String)
    # Some exec-exported tasks (patch) declare a :text result whose body
    # serializes a JSON receipt; the exported surface hands that JSON text
    # to consumers. Decode it here exactly as a consumer would, leaving
    # genuine text results (read) untouched.
    if result.is_a?(String) && result.strip.start_with?('{')
      begin
        result = JSON.parse(result, symbolize_names: true)
      rescue JSON::ParserError
      end
    end
    result
  end

  # PRE-EXISTING RED (documented since the v3 preflight, never green; see
  # var/cortex/artifacts for the Part C evidence note). Root cause, verified
  # by probe on 2026-12-09: (1) every `:file`-typed task input is relocated
  # by Scout's input machinery at job-build time (Task#assign_inputs calls
  # Path#find for :file inputs), so the relative spelling 'script.rb' becomes
  # /home/<user>/.scout/script.rb before Workspace's normalize can apply
  # Workspace.root, and authorization then refuses outside_grants; and (2)
  # even with a :path-typed input, normalize's `find(:current)` absolutizes
  # the spelling against Dir.pwd instead of Workspace.root. Fixing this is a
  # cross-cutting change to the :file input declarations of the whole task
  # family plus normalize, outside Part C's ordered/batch-editing scope.

  def test_relative_write_read_and_script_share_root_and_fresh_dispatch
    with_workspace do |dir|
      assert_not_equal dir, Dir.pwd
      call(:write, path: 'script.rb', content: "puts 'first'\n")
      assert_equal "puts 'first'\n", File.binread(File.join(dir, 'script.rb'))
      assert_match(/first/, call(:read, path: 'script.rb').to_s)
      result = call(:ruby, file: 'script.rb')
      assert_equal 0, result[:exit_status]
      assert_equal "first\n", result[:stdout]
      call(:write, path: 'script.rb', content: "puts 'second'\n")
      # Deliberately identical read/execute inputs: stale cache replay fails.
      assert_match(/second/, call(:read, path: 'script.rb').to_s)
      result = call(:ruby, file: 'script.rb')
      assert_equal "second\n", result[:stdout]
      assert_equal dir, result[:cwd]
      assert_equal 'host', result[:execution_mode]
    end
  end

  def test_batch_refusal_and_markdown_section
    with_workspace do |dir|
      path = File.join(dir, 'notes.md')
      source = "# A\n## R\nold\n## Next\nkeep"
      File.binwrite(path, source)
      edits = [{operation: 'replace_section', section: %w[A R], replacement: "new\n"}, {operation: 'delete', selector: 'not-present'}]
      result = call(:precise_edit, path: path, edits: JSON.generate(edits))
      assert_equal 'precondition_failed', result[:status]
      assert_equal source, File.binread(path)
      result = call(:precise_edit, path: path, edits: JSON.generate(edits.first(1)))
      assert_equal 'updated', result[:status]
      assert_equal "# A\n## R\nnew\n## Next\nkeep", File.binread(path)
    end
  end

  def test_patch_dry_run_and_reapply_forward_only
    with_workspace do |dir|
      File.binwrite(File.join(dir, 'one'), "old\n")
      diff = "--- a/one\n+++ b/one\n@@ -1 +1 @@\n-old\n+new\n"
      preview = call(:patch, patch: diff, format: 'unified', dry_run: true)
      assert_equal 0, preview[:exit_status]
      assert_equal ['one'], preview[:planned_files]
      assert_equal [], preview[:changed_files]
      assert_equal "old\n", File.binread(File.join(dir, 'one'))
      result = call(:patch, patch: diff, format: 'unified')
      assert_equal true, result[:applied]
      assert_equal ['one'], result[:changed_files]
      repeated = call(:patch, patch: diff, format: 'unified')
      assert_not_equal 0, repeated[:exit_status]
      assert_equal "new\n", File.binread(File.join(dir, 'one'))
    end
  end

  def test_required_sandbox_never_runs_on_host_when_launcher_disabled
    with_workspace do |dir|
      ENV['WORKSPACE_EXECUTION_POLICY'] = 'required'
      result = call(:bash, command: 'touch forbidden-host-effect')
      assert_equal(-1, result[:exit_status])
      assert_equal 'not_started', result[:execution_mode]
      assert_equal 'sandbox_setup', result[:failure_kind].to_s
      refute File.exist?(File.join(dir, 'forbidden-host-effect'))
    end
  end

  def test_bounded_single_file_occurrence_continuation
    with_workspace do |dir|
      path = File.join(dir, 'large.txt')
      File.binwrite(path, "first needle needle\nsecond needle\n")
      cursor = nil; lines = []
      loop do
        result = call(:search_details, path: path, query: 'needle', mode: 'occurrences', scan_bytes: 4, continuation: cursor)
        lines.concat(result[:matches].map { |m| m[:line] })
        cursor = result[:continuation]
        break unless cursor
      end
      assert_equal [1, 2], lines
    end
  end
end
