require 'test/unit'
require 'tmpdir'
require 'fileutils'
require 'open3'
require 'json'
require 'scout/llm/text_edit'
require 'Workspace/mutation'
require 'Workspace/unified_patch'
require 'Workspace/search_scan'

class TestWorkspaceContractHelpers < Test::Unit::TestCase
  def test_explicit_insertion_and_default_unique_match
    result, receipt = ScoutTextEdit.apply("one\r\ntwo", operation: 'insert_before', selector: 'two', replacement: "new\r\n")
    assert_equal "one\r\nnew\r\ntwo", result
    assert_equal 1, receipt[:matches]
    result, = ScoutTextEdit.apply(result, operation: 'insert_after', selector: 'two', replacement: '\\1')
    assert_equal "one\r\nnew\r\ntwo\\1", result
    result, = ScoutTextEdit.apply(result, operation: 'delete', selector: 'new')
    assert_equal "one\r\n\r\ntwo\\1", result
  end

  def test_batch_is_all_or_nothing_and_ordered
    edits = [{operation: 'replace', selector: 'old', replacement: 'new'}, {operation: 'insert_after', selector: 'new', replacement: '!'}]
    candidate, receipt = ScoutTextEdit.apply_batch('old', edits: edits)
    assert_equal 'new!', candidate
    assert_equal 'updated', receipt[:status]
    candidate, receipt = ScoutTextEdit.apply_batch('old', edits: edits + [{operation: 'delete', selector: 'absent'}])
    assert_equal 'old', candidate
    assert_equal 3, receipt[:failed_edit]
    assert_equal false, receipt[:verification][:changed]
  end

  def test_section_is_structural_fence_aware_and_preserves_surrounding_bytes
    original = "# A\r\n## Results\r\n```ruby\r\n## Fake\r\n```\r\nold\r\n## Next\r\nkeep"
    candidate, receipt = ScoutTextEdit.replace_section(original, section: %w[A Results], replacement: "new\r\n")
    assert_equal "# A\r\n## Results\r\nnew\r\n## Next\r\nkeep", candidate
    assert_equal true, receipt[:verification][:changed]
    assert_equal original, ScoutTextEdit.replace_section(original, section: %w[A Fake], replacement: 'bad').first
    dup = "# A\n## R\n1\n## R\n2"
    result, receipt = ScoutTextEdit.replace_section(dup, section: %w[A R], replacement: 'x')
    assert_equal dup, result
    assert_equal 2, receipt[:matches]
  end

  def test_cooperating_processes_preserve_nonconflicting_edits
    omit('fork unavailable') unless Process.respond_to?(:fork)
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'shared.txt')
      File.binwrite(path, "a\nb\n")
      children = [['a', 'A'], ['b', 'B']].map do |old, new|
        fork do
          WorkspaceMutation.synchronize do
            original = File.binread(path)
            sleep 0.05
            candidate, receipt = ScoutTextEdit.apply(original, operation: 'replace', selector: old, replacement: new)
            exit! 2 unless receipt[:verification][:changed]
            WorkspaceMutation.replace_file(path, candidate)
          end
          exit! 0
        end
      end
      children.each { |pid| _, status = Process.wait2(pid); assert status.success? }
      assert_equal "A\nB\n", File.binread(path)
    end
  end

  def test_atomic_replacement_preserves_symlink_and_refuses_hardlinks
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'original'); link = File.join(dir, 'symlink'); hard = File.join(dir, 'hard')
      WorkspaceMutation.create_file(path, 'old')
      File.chmod(0640, path)
      File.symlink(path, link)
      WorkspaceMutation.replace_file(link, 'new')
      assert File.symlink?(link)
      assert_equal 'new', File.binread(path)
      assert_equal 0640, File.stat(path).mode & 0777
      File.link(path, hard)
      assert_raise(IOError) { WorkspaceMutation.replace_file(path, 'no') }
      assert_equal 'new', File.binread(hard)
    end
  end

  def test_strict_patch_parser_respects_hunk_counts_and_refuses_unsafe_headers
    diff = "--- a/x\n+++ b/x\n@@ -1 +1 @@\n--- looks-like-header\n+++ looks-like-header\n"
    strip, plan, payload = WorkspaceUnifiedPatch.plan(diff, root: '/tmp')
    assert_equal 1, strip
    assert_equal ['x'], plan.map { |p| p[:rel] }
    assert_equal diff, payload
    assert_raise(ArgumentError) { WorkspaceUnifiedPatch.plan(diff.sub('a/x', 'a/../x'), root: '/tmp') }
    assert_raise(ArgumentError) { WorkspaceUnifiedPatch.plan(diff.sub('b/x', 'b/y'), root: '/tmp') }
    assert_raise(ArgumentError) { WorkspaceUnifiedPatch.plan(diff.sub('-1 +1', '-1,2 +1'), root: '/tmp') }
  end

  def test_system_patch_forward_preflight_and_reapplication
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, 'one'), "old\n")
      File.write(File.join(dir, 'two'), "other\n")
      good = "--- a/one\n+++ b/one\n@@ -1 +1 @@\n-old\n+new\n"
      bad = "--- a/two\n+++ b/two\n@@ -1 +1 @@\n-stale\n+changed\n"
      args = ['patch', '--batch', '--forward', '--fuzz=0', '--no-backup-if-mismatch', '--reject-file=-', '-p1', '-d', dir]
      _, _, status = Open3.capture3(*args, '--dry-run', stdin_data: good + bad)
      refute status.success?
      assert_equal "old\n", File.read(File.join(dir, 'one'))
      _, _, status = Open3.capture3(*args, stdin_data: good)
      assert status.success?
      _, _, status = Open3.capture3(*args, '--dry-run', stdin_data: good)
      refute status.success?
      assert_equal "new\n", File.read(File.join(dir, 'one'))
      assert_equal %w[one two], Dir.children(dir).sort
    end
  end

  def test_search_pages_preserve_boundary_matches_and_one_hit_per_line
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'data')
      File.binwrite(path, "one needle needle\nneedle\nlongneedle\n")
      cursor = nil; hits = []; scanned = 0
      loop do
        result = WorkspaceSearchScan.scan(path, 'needle', max_bytes: 4, max_results: 1, continuation: cursor)
        hits.concat(result[:matches]); scanned += result[:bytes_scanned]
        cursor = result[:continuation]
        break unless cursor
      end
      assert_equal [1, 2, 3], hits.map { |h| h[:line] }
      assert_equal [4, 18, 29], hits.map { |h| h[:byte_offset] }
      assert_equal File.size(path), scanned
      result = WorkspaceSearchScan.scan(path, 'needle', max_bytes: 4, max_results: 1)
      File.open(path, 'a') { |f| f << 'change' }
      assert_raise(ArgumentError) { WorkspaceSearchScan.scan(path, 'needle', max_bytes: 4, max_results: 1, continuation: result[:continuation]) }
    end
  end
end
