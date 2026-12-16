require File.expand_path(__FILE__).sub(%r(/test/.*), '/test/test_helper.rb')
require 'scout'
require 'tmpdir'
require 'fileutils'
require 'stringio'
require 'securerandom'

# Scout resolves job paths from Workflow.directory, shared with every other
# process on the host.  Two runs that hand a task the same non-default inputs
# get the same digest and silently reuse each other's artifacts: a job whose
# result was already persisted is reloaded from disk (JSON: string keys,
# possibly re-encoded text) instead of executed, which changes what `.run`
# returns for identical inputs.  Point the jobs root at a fresh directory per
# process BEFORE the workflow loads, so every task directory derives from it
# and the suite observes only its own executions.
JOBS_ROOT = Dir.mktmpdir('semantics-tsv-jobs')
at_exit { FileUtils.remove_entry(JOBS_ROOT) }
Workflow.directory = Path.setup(JOBS_ROOT)

require File.expand_path('../../../workflow', __dir__)
# Load Workspace explicitly only for the cross-workflow copy/retirement checks.
require File.expand_path('../../../../Workspace/workflow', __dir__)

class TestSemanticsTSV < Test::Unit::TestCase
  def setup
    @old_dir = Dir.pwd
    @old_workspace_root = Workspace.root
    Dir.chdir(ROOT)
    Workspace.root = ROOT
    @fixtures = Dir.mktmpdir('semantics-tsv-fixtures-', ROOT)
    File.binwrite(File.join(@fixtures, 'navigation.tsv'),
      "#: :type=:list\r\n#Waypoint\tSpeed\tHeading\tStatus\tCheckpoint\tNote\tCrew\r\nWP01\t12.5\tN\tactive\tCP-1\tfirst leg|calm seas\tAlice\r\nWP02\t\tNE\tpending\t\t\tBob|Carol\r\nWP03\t9.5\tS\tdelayed\tCP-3\tweather hold|awaiting window\t\r\nWP04\t\t\t\t\t\t\r\n")
    File.binwrite(File.join(@fixtures, 'declared-single-multi.tsv'),
      "#: :type=:single\n#Sample\tGene\tScore\tCohort\nS1\tTP53\t7.2\tA\nS2\tMYC\t-1.8\tB\n")
    File.binwrite(File.join(@fixtures, 'flat-nav.tsv'),
      "#: :type=:flat\n#Route\tWaypoint\noutbound\tWP01|WP02\nreturn\tWP03|WP01\n")
  end

  def teardown
    FileUtils.remove_entry(@fixtures) if @fixtures && File.directory?(@fixtures)
    Workspace.root = @old_workspace_root
    Dir.chdir(@old_dir)
  end

  def with_tsv(content, name = 'source.tsv')
    Dir.mktmpdir('semantics-tsv', ROOT) do |dir|
      path = File.join(dir, name)
      File.binwrite(path, content)
      yield path, dir
    end
  end

  def job(name, **inputs)
    Semantics.job(name, nil, inputs)
  end

  def read_job(name, file, **inputs)
    # Direct .run calls on mutation tasks are validation probes, not live
    # exports. Give each a fresh job name so a prior test cannot supply its
    # result, exception or pathname. Live behavior is tested via the dispatcher.
    return Semantics.job(name, "edit-#{SecureRandom.hex(8)}", inputs.merge(file: file)) if name == :tsv_edit
    job(name, file: file, **inputs)
  end

  def tsv_text(type: 'double', fields: "#ID\tGene\tScore", rows: "A\tTP53|BRCA1\t1|2\n")
    "#: :type=:#{type}\n#{fields}\n#{rows}"
  end

  # scout-ai's LLM.call_workflow drops empty-string parameter values
  # ("Some models use '' for optional parameters") BEFORE building the job,
  # so the harness never runs a job carrying header_hash: ''. The job built
  # from the raw inputs is therefore a different input vector (a different
  # digest) even when the persisted content is identical. Predicting the
  # harness path must use the same filtered inputs; equality with a job
  # built from raw inputs is NOT contractual.
  def run_with_harness_return_path(name, **inputs)
    effective = inputs.reject { |_key, value| value == '' }
    expected = job(name, **effective).path.to_s
    path = LLM.call_workflow(Semantics, name, inputs.merge(return_path: true)).to_s
    assert(File.file?(path), 'harness return_path points to the persisted job result')
    assert_equal File.expand_path(expected), File.expand_path(path)
    path
  end

  def inputs_for(name)
    Semantics.tasks[name].inputs.map { |input| input.respond_to?(:name) ? input.name : input }
  end

  def error_message(job)
    job.run
    nil
  rescue ParameterException => e
    e.message
  end

  # ------------------------------------------------------------------
  # Task surface
  # ------------------------------------------------------------------

  def test_task_surface_is_consolidated_and_harness_owns_return_path
    names = Semantics.tasks.keys.grep(/\Atsv_/).map(&:to_sym).sort
    assert_empty Workspace.tasks.keys.grep(/\Atsv_/), 'Workspace no longer registers TSV tools'
    refute_includes inputs_for(:tsv_sort), :just_keys
    assert_equal %i[tsv_attach tsv_edit tsv_info tsv_lookup tsv_merge tsv_read tsv_sort tsv_translate], names
    names.each do |name|
      inputs = inputs_for(name)
      assert_not_include inputs, :return_path, "#{name} must not declare the harness option as a task input"
    end
    %i[tsv_lookup tsv_edit tsv_merge tsv_attach tsv_translate].each do |name|
      inputs = inputs_for(name)
      assert_empty(%i[sep sep2 header_hash] & inputs, "#{name} consumes prepared Scout TSV")
    end
    tool = LLM.task_tool_definition(Semantics, :tsv_read)
    assert_include tool[:parameters][:properties].keys.map(&:to_sym), :return_path
    assert_equal 'boolean', tool[:parameters][:properties][:return_path][:type].to_s
    assert_match(/result file location/i, tool[:parameters][:properties][:return_path][:description].to_s)
    assert_include tool[:parameters][:properties].keys.map(&:to_sym), :save_as
  end

  def test_harness_option_is_extracted_not_an_input_on_persistent_result_workflow_task
    with_tsv("#: :type=:double\n#ID\tScore\nA\t1\n") do |file, _dir|
      # Behavioral: the option is not a task input, is not forwarded to the
      # task body, and still controls whether the harness answers with the
      # persisted job path instead of the task's text product.
      refute_includes inputs_for(:tsv_read), :return_path

      job = Semantics.job(:tsv_read, nil, file: file)
      returned = LLM.call_workflow(Semantics, :tsv_read, {file: file})
      assert_equal job.path.to_s, returned.path.to_s,
                   'without return_path the harness hands back the job itself'
      assert_equal job.run.to_s, returned.run.to_s, 'the job product is the rendered Scout TSV text'
      answer = returned.run.to_s
      assert_match(/\A#:/, answer)

      path = LLM.call_workflow(Semantics, :tsv_read, {file: file, return_path: true}).to_s
      assert(File.file?(path), 'return_path yields the persisted job result path')
      assert_equal job.run.to_s, File.binread(path)
    end
  end

  # ------------------------------------------------------------------
  # tsv_info: side-effect free inspection
  # ------------------------------------------------------------------

  def test_info_reports_shape_and_entity_format_candidates
    with_tsv("#: :type=:double\n#ID\tGene\tScore\nA\tTP53|BRCA1\t1|2\n") do |file, _dir|
      result = read_job(:tsv_info, file).run
      assert_equal 'ID', result[:key_field]
      assert_equal %w[Gene Score], result[:fields]
      assert_equal :double, result[:type]
      assert_equal 1, result[:source_rows]
      assert_equal 1, result[:unique_keys]
      assert_equal 1, result[:physical_input_records]
      assert_equal [], result[:entity_field_candidates]
    end
  end

  def test_info_reports_materialized_keys_separately_from_physical_input_records
    with_tsv("#: :type=:double\n#ID\tScore\nA\tfirst\nA\tlast\nB\t5\n") do |file, _dir|
      result = read_job(:tsv_info, file).run
      assert_equal 2, result[:source_rows], 'materialized keys collapse duplicates'
      assert_equal 2, result[:unique_keys]
      assert_equal 3, result[:physical_input_records], 'three physical records were read'
    end
  end

  def test_info_is_side_effect_free_and_does_not_persist_metadata_options
    with_tsv("#: :type=:list\n#ID\tGene\tScore\nA\tTP53\t7\n") do |file, dir|
      identifiers = File.join(dir, 'ids.tsv')
      File.write(identifiers, "#ID\tSample\nA\tS1\n")
      before = File.binread(file)
      result = read_job(:tsv_info, file, new_key_field: 'Sample', rename_fields: %w[Symbol Rank],
                        cast: 'to_i', new_type: 'double', namespace: 'study',
                        identifiers: identifiers).run
      assert_equal 'ID', result[:key_field], 'inspection never renames'
      assert_equal %w[Gene Score], result[:fields]
      assert_equal :list, result[:type]
      assert_equal before, File.binread(file), 'tsv_info must not rewrite its source'
      reopened = TSV.open(file, persist: false)
      assert_equal 'ID', reopened.key_field
      assert_equal %w[Gene Score], reopened.fields
    end
  end

  def test_info_with_projection_reports_the_projected_view_without_persisting_it
    with_tsv("#: :type=:list\n#ID\tGene\tScore\nA\tTP53\t7\n") do |file, _dir|
      before = File.binread(file)
      result = read_job(:tsv_info, file, fields: ['Score']).run
      assert_equal %w[Score], result[:fields]
      assert_equal before, File.binread(file), 'projection is interpreted, not persisted'
      assert_equal %w[Gene Score], TSV.open(file, persist: false).fields
    end
  end

  def test_info_resolves_symlinks_for_reads_but_mutations_reject_them
    with_tsv("#: :type=:single\n#ID\tScore\nA\t12\n", 'target.tsv') do |target, dir|
      link = File.join(dir, 'source-link.tsv')
      File.symlink(target, link)
      before = File.binread(target)

      info = read_job(:tsv_info, link).run
      assert_equal 1, info[:unique_keys], 'reads resolve a symlink inside the granted root'

      error = assert_raise(ParameterException) { read_job(:tsv_edit, link, key: 'A', field: 'Score', value: '7').run }
      assert_match(/non-symlink/, error.message)
      assert_equal before, File.binread(target), 'no mutation path accepts a symlink'
    end
  end

  def test_merge_false_keeps_last_duplicate_key_row_in_read_and_info
    with_tsv("#: :type=:double\n#ID\tScore\nA\tfirst\nA\tlast\n") do |file, _dir|
      read = read_job(:tsv_read, file, merge: 'false').run
      table = TSV.open(StringIO.new(read), persist: false)
      assert_equal ['A'], table.keys
      assert_equal [%w[last]], table['A']

      info = read_job(:tsv_info, file, merge: 'false').run
      assert_equal 1, info[:source_rows]
      assert_equal 1, info[:unique_keys]
      assert_equal 2, info[:physical_input_records]
      assert_equal [%w[first last]], TSV.open(file, persist: false)['A'],
                   'the source keeps the default merge; merge:false is an interpretation for this call only'
    end
  end

  # ------------------------------------------------------------------
  # Read policy: mutations must be authorized even when the OS allows them
  # ------------------------------------------------------------------

  def with_read_grant(path)
    LLM::Sandbox.allow_read_path(path)
    begin
      yield
    ensure
      Thread.current['allowed_read_paths'] = (Thread.current['allowed_read_paths'] || []).reject { |p| p == path }
    end
  end

  # A grant directory outside every configured grant, used to prove that
  # mutation authorization does not fall back to OS writability.
  ISOLATED_ROOT = '/var/tmp/semantics-tsv-isolated'

  def test_ungranted_writable_file_can_be_read_but_not_mutated
    FileUtils.mkdir_p(ISOLATED_ROOT)
    Dir.mktmpdir('grant', ISOLATED_ROOT) do |dir|
      # Unique content: Scout digests path inputs by content, so an identical
      # table elsewhere in this suite would collide on the job digest and hand
      # this test a cached step bound to another test's path.
      file = File.join(dir, 'rw-grant-probe.tsv')
      File.binwrite(file, "#: :type=:single\n#ID\tScore\nGRANT1\t42\n")
      File.chmod(0o666, file)
      File.chmod(0o777, dir)
      before = File.binread(file)

      with_read_grant(file) do
        assert_equal 1, read_job(:tsv_info, file).run[:unique_keys],
                     'read of an OS-writable, read-granted file works'

        # The read grant stays ACTIVE through both mutation attempts: the file
        # is readable (inspection succeeds above) yet still not writable
        # authorization-wise. This proves write authorization refuses on its
        # own, not because the read was denied first (regression: the grant
        # used to be dropped before the mutations, so both jobs failed at
        # normalize(file, :read) — a read denial).
        assert_includes (Thread.current['allowed_read_paths'] || []), file
        denial = assert_raise(ParameterException) { read_job(:tsv_edit, file, key: 'GRANT1', field: 'Score', value: '7').run }
        assert_match(/not write authorized/, denial.message)
        assert_equal before, File.binread(file), 'the mutation was refused before opening for rewrite'
      end
    end
  end

  # ------------------------------------------------------------------
  # tsv_read read-and-save contract. This section replaces the removed
  # tsv_set_metadata mutation interface: tsv_read never rewrites the
  # source. The caller saves the returned product (return_path) and
  # copies it where it is needed. All checks below go through the real
  # exported interface, LLM.call_workflow, not internal task calls.
  # ------------------------------------------------------------------

  ROOT = File.expand_path('../../..', __dir__)

  def dispatcher_result(name, **inputs)
    # The agent-facing harness contract: a failed task surfaces as the
    # returned exception object (call_workflow rescues ScoutException
    # and returns $!), a successful run with return_path yields the
    # persisted job result path.
    LLM.call_workflow(Semantics, name, inputs.merge(return_path: true))
  end

  def info_result(file, **inputs)
    # tsv_info is a :json task: return_path yields the persisted result
    # path; parse it like any exported consumer would.
    require 'json'
    path = dispatcher_result(:tsv_info, **{file: file}.merge(inputs))
    JSON.parse(File.read(path.to_s), symbolize_names: true)
  end

  def test_read_and_save_crlf_list_fixture_preserves_every_logical_cell
    # Criterion 1: CRLF list input, 6 value fields, empty cells and a
    # literal multi-value separator inside values. Read-and-save yields a
    # correct logical TSV with the requested namespace; the source stays
    # byte-identical; reopening the saved product with the ordinary Scout
    # parser and NO overrides recovers the metadata and every cell; the
    # actual return_path and the authorized copy are exercised.
    source = File.join(@fixtures, 'navigation.tsv')
    source_bytes = File.binread(source)

    path = dispatcher_result(:tsv_read, file: source, type: 'list',
                             namespace: 'fit/navigation-check-ledger').to_s
    assert(File.file?(path), 'return_path yields the persisted job result path')

    # The authorized copy: the exported copy task, not a bare File.write.
    FileUtils.mkdir_p(File.join(ROOT, 'tmp'))
    copied = File.join(Dir.mktmpdir('semantics-tsv-copy', File.join(ROOT, 'tmp')), 'navigation.tsv')
    LLM.call_workflow(Workspace, :copy, {source: path, target: copied})
    assert_equal File.binread(path), File.binread(copied),
                 'metadata and content survive the authorized copy'

    table = TSV.open(copied, persist: false)
    assert_equal :list, table.type
    assert_equal 'Waypoint', table.key_field
    assert_equal %w[Speed Heading Status Checkpoint Note Crew], table.fields
    assert_equal 'fit/navigation-check-ledger', table.namespace
    assert_equal ['12.5', 'N', 'active', 'CP-1', 'first leg|calm seas', 'Alice'], table['WP01']
    assert_equal ['', 'NE', 'pending', '', '', 'Bob|Carol'], table['WP02']
    assert_equal ['9.5', 'S', 'delayed', 'CP-3', 'weather hold|awaiting window', ''], table['WP03']
    assert_equal ['', '', '', '', '', ''], table['WP04']

    assert_equal source_bytes, File.binread(source), 'the source is never rewritten by a read'
    assert source_bytes.include?("\r\n"), 'fixture keeps its CRLF line endings'
  ensure
    FileUtils.remove_entry(File.dirname(copied)) if copied && File.directory?(File.dirname(copied))
  end

  def test_read_and_save_example_invocation_with_relative_fixture_path
    # The documented example invocation, verbatim, including the relative
    # path: it resolves against the workflow root.
    assert_equal File.realpath(ROOT), Semantics::Collections.root,
                 'relative fixture paths resolve against the checkout root; run the suite from there'
    # Exercise a relative source with both a potentially reusable job and an
    # independent job, then verify repeated return_path calls for each.
    %w[fit/navigation-check-ledger fit/navigation-relative-ledger].each do |namespace|
      args = {'file' => File.join(File.basename(@fixtures), 'navigation.tsv'), 'type' => 'list',
              'namespace' => namespace, 'return_path' => true}
      result = LLM.call_workflow(Semantics, :tsv_read, args)
      assert_kind_of String, result, result.inspect
      path = result.to_s
      assert(File.file?(path), "return_path did not materialize #{path.inspect}")
      again = LLM.call_workflow(Semantics, :tsv_read, args)
      assert_equal path, again.to_s, again.inspect
      assert(File.file?(again.to_s))
      table = TSV.open(path, persist: false)
      assert_equal :list, table.type
      assert_equal namespace, table.namespace
      assert_equal %w[Speed Heading Status Checkpoint Note Crew], table.fields
    end
  end

  def test_wrongly_declared_single_read_as_list_is_lossless
    # Criterion 2: a wrongly-declared-:single source with multiple physical
    # fields, explicitly read as list, keeps every value and field; the
    # output declares list; the input is unchanged.
    source = File.join(@fixtures, 'declared-single-multi.tsv')
    before = File.binread(source)
    path = dispatcher_result(:tsv_read, file: source, source_type: 'list').to_s
    table = TSV.open(path, persist: false)
    assert_equal :list, table.type
    assert_equal %w[Gene Score Cohort], table.fields
    assert_equal ['TP53', '7.2', 'A'], table['S1']
    assert_equal ['MYC', '-1.8', 'B'], table['S2']
    assert_equal before, File.binread(source), 'the input is unchanged'
  end

  def test_explicit_single_field_projection_is_valid_and_multi_field_single_is_rejected
    # Criterion 3: an explicit single-field single projection is valid and
    # consistently serialized; an unintended multi-field-to-single
    # materialization is rejected with a diagnostic instead of silently
    # dropping fields or emitting an inconsistent header.
    source = File.join(@fixtures, 'declared-single-multi.tsv')
    before = File.binread(source)

    path = dispatcher_result(:tsv_read, file: source, type: 'single', fields: ['Score']).to_s
    table = TSV.open(path, persist: false)
    assert_equal :single, table.type
    assert_equal %w[Score], table.fields
    assert_equal '7.2', table['S1']
    assert_equal '-1.8', table['S2']
    rendered = File.binread(path)
    rendered.lines.each do |line|
      next if line.start_with?('#')
      assert_equal 2, line.chomp.split("\t", -1).length,
                   'every serialized row carries exactly the declared key and one value field'
    end

    # Unintended multi-field single: explicit type and inherited annotation.
    explicit = dispatcher_result(:tsv_read, file: source, type: 'single')
    assert_kind_of ParameterException, explicit
    assert_match(/type single keeps one scalar per key/, explicit.message)
    assert_match(/fields: \[\.\.\.\]/, explicit.message)

    inherited = dispatcher_result(:tsv_read, file: source)
    assert_kind_of ParameterException, inherited
    assert_match(/type single keeps one scalar per key/, inherited.message)

    # The convenience field option implies an explicit single-field
    # selection and stays valid.
    path = dispatcher_result(:tsv_read, file: source, field: 'Score').to_s
    assert_equal '7.2', TSV.open(path, persist: false)['S1']

    assert_equal before, File.binread(source), 'rejected reads never rewrite the source'
  end

  def test_lossy_single_guard_leaves_key_reindexing_and_single_field_sources_alone
    # The guard targets only multi-field-to-single materialization: a true
    # single source (one value field) and key reindexing stay valid.
    with_tsv("#: :type=:single\n#ID\tScore\nA\t12\n") do |file, _dir|
      table = TSV.open(dispatcher_result(:tsv_read, file: file).to_s, persist: false)
      assert_equal :single, table.type
      assert_equal '12', table['A']
    end

    with_tsv("#: :type=:double\n#ID\tGene\tScore\nA\tTP53\t7\n") do |file, _dir|
      path = dispatcher_result(:tsv_read, file: file, key_field: 'Gene').to_s
      table = TSV.open(path, persist: false)
      assert_equal 'Gene', table.key_field
      assert_includes table.keys, 'TP53'
    end
  end

  def test_existing_fixtures_read_without_type_override_and_keep_their_line_endings
    # Criterion 4: the existing list/double fixtures and a flat fixture
    # read without any type override; sources keep their line endings.
    {
      File.join(ROOT, 'doc/user/examples/tsv/signatures.tsv') => :list,
      File.join(ROOT, 'doc/user/examples/tsv/targets.tsv') => :double,
      File.join(@fixtures, 'flat-nav.tsv') => :flat
    }.each do |file, type|
      before = File.binread(file)
      path = dispatcher_result(:tsv_read, file: file).to_s
      table = TSV.open(path, persist: false)
      source = TSV.open(file, persist: false)
      assert_equal type, table.type, "#{File.basename(file)} keeps its annotated type"
      assert_equal source.fields, table.fields
      assert_equal source.keys, table.keys
      source.keys.each { |key| assert_equal source[key], table[key], "#{File.basename(file)}[#{key}]" }
      assert_equal before, File.binread(file)
      refute before.include?("\r\n"), "#{File.basename(file)} keeps its LF line endings"
    end

    table = TSV.open(dispatcher_result(:tsv_read, file: File.join(@fixtures, 'flat-nav.tsv')).to_s, persist: false)
    assert_equal %w[WP01 WP02], table['outbound']
    assert_equal %w[WP03 WP01], table['return']
  end

  def test_no_tsv_set_metadata_remains_at_the_export_surface
    # Criterion 5: the mutation interface is gone from the exported task
    # surface, and the dispatcher refuses to build a job for it.
    refute_includes Semantics.tasks.keys.map(&:to_sym), :tsv_set_metadata
    assert_raise(TaskNotFound) { Semantics.job(:tsv_set_metadata, nil, {}) }
    assert_raise(TaskNotFound) { Semantics.task_info(:tsv_set_metadata) }
    assert_raise(TaskNotFound) { LLM.call_workflow(Semantics, :tsv_set_metadata, {file: File.join(@fixtures.delete_prefix(ROOT + '/'), 'navigation.tsv')}) }
  end

  # ------------------------------------------------------------------
  # tsv_read
  # ------------------------------------------------------------------

  def test_read_returns_scout_tsv_text_and_supports_csv_empty_header_hash
    with_tsv("ID,Gene\nA,TP53\n", 'source.csv') do |file, _dir|
      read = read_job(:tsv_read, file, type: 'single', sep: ',', header_hash: '').run
      assert_kind_of String, read
      table = TSV.open(StringIO.new(read), persist: false)
      assert_equal :single, table.type
      assert_equal %w[Gene], table.fields
      assert_match(/#ID\tGene\nA\tTP53\n\z/, read)

      output = run_with_harness_return_path(:tsv_read, file: file, type: 'single', sep: ',', header_hash: '')
      assert_equal read, File.binread(output)
    end
  end

  def test_read_supports_scout_open_options_and_exact_key_subset
    with_tsv("#: :type=:single\n#ID\tScore\nA\t01\nB\t02\n") do |file, _dir|
      text = read_job(:tsv_read, file, type: 'single', keys: ['B'], cast: 'to_i').run
      subset = TSV.open(StringIO.new(text), persist: false)
      assert_equal ['B'], subset.keys
      # tsv_read forwards the cast to TSV.open, so the cast is parser metadata
      # recorded in the product header: a consumer reopening WITHOUT a second
      # cast gets integers (regression: cast used to be validated then dropped,
      # and this suite re-applied the cast manually to conceal it).
      assert_equal :to_i, subset.cast
      assert_equal 2, subset['B']
      # The product renders the cast values: no second cast is needed.
      assert_match(/^#: :cast=:to_i/, text)
    end
  end

  def test_read_renames_header_labels_without_touching_keys_or_the_source
    with_tsv("#: :type=:single\n#ID\tScore\nG2\t4\n") do |file, _dir|
      before = File.binread(file)
      out = run_with_harness_return_path(:tsv_read, file: file, type: 'single', new_key_field: 'Accession')
      table = TSV.open(out, persist: false)
      assert_equal 'Accession', table.key_field
      assert_equal ['G2'], table.keys
      assert_equal '4', table['G2']
      assert_equal before, File.binread(file), 'the source is never modified by tsv_read'
    end
  end

  def test_read_rejects_unsupported_casts
    with_tsv("#: :type=:single\n#ID\tScore\nA\t12\n") do |file, _dir|
      assert_raise(ParameterException) { read_job(:tsv_read, file, cast: 'to_s').run }
      assert_raise(ParameterException) { read_job(:tsv_read, file, sep: ',', cast: 'to_s').run }
    end
  end

  def test_prepared_tsv_is_consumed_by_query_using_canonical_defaults
    # CSV cells are scalar; repeated records provide native multiplicity.
    with_tsv("ID,Score\nA,12\nA,13\n", 'source.csv') do |csv, dir|
      prepared = read_job(:tsv_read, csv, type: 'double', sep: ',', header_hash: '').run
      canonical = File.join(dir, 'prepared.tsv')
      File.write(canonical, prepared)
      result = read_job(:tsv_lookup, canonical, keys: ['A']).run
      assert_equal 'ID', result[:key_field]
      assert_equal %w[Score], result[:fields]
      assert_equal [['12', '13']], result[:queries].first[:value]
    end
    with_tsv("ID,Score\nA,12|13\n", 'source.csv') do |csv, _|
      error = dispatcher_result(:tsv_read, file: csv, type: 'double', sep: ',')
      assert_kind_of ParameterException, error
      assert_match(/inner separator/, error.message)
    end
  end

  # ------------------------------------------------------------------
  # tsv_lookup field resolver
  # ------------------------------------------------------------------

  def test_query_returns_request_order_missing_keys_and_recursively_casts_without_column
    with_tsv("#: :type=:double\n#ID\tScore\nA\t12|13\nB\t20\n") do |file, _dir|
      result = read_job(:tsv_lookup, file, keys: %w[B missing A], cast: 'to_i').run
      assert_equal %w[B missing A], result[:queries].map { |entry| entry[:key] }
      assert_equal [[[20]], nil, [[12, 13]]], result[:queries].map { |entry| entry[:value] }
      assert_equal ['missing'], result[:missing_keys]

      selected = read_job(:tsv_lookup, file, keys: ['A'], column: 'key', cast: 'to_i').run
      assert_equal 'A', selected[:queries].first[:value]

      list_file = File.join(File.dirname(file), 'list.tsv')
      File.write(list_file, "#: :type=:list\n#ID\tGene\tScore\nA\tTP53\t7\n")
      list_query = read_job(:tsv_lookup, list_file, keys: ['A'], column: 'Score').run
      assert_equal ['7'], list_query[:queries].first[:value]
    end
  end

  def test_query_accepts_the_actual_key_label_the_key_alias_and_value_fields
    with_tsv("#Gene ID\tScore\nG2\t4\n", 'gene.tsv') do |file, _dir|
      by_label = read_job(:tsv_lookup, file, keys: ['G2'], column: 'Gene ID').run
      assert_equal 'G2', by_label[:queries].first[:value]
      by_alias = read_job(:tsv_lookup, file, keys: ['G2'], column: 'key').run
      assert_equal 'G2', by_alias[:queries].first[:value]
      by_value = read_job(:tsv_lookup, file, keys: ['G2'], column: 'Score').run
      assert_equal ['4'], by_value[:queries].first[:value]
    end
  end

  def test_query_lists_the_actual_key_label_and_value_fields_on_unknown_names
    with_tsv("#Gene ID\tScore\nG2\t4\n", 'gene.tsv') do |file, _dir|
      message = error_message(read_job(:tsv_lookup, file, keys: ['G2'], column: 'Other'))
      assert_not_nil message
      assert_match(/Unknown TSV column "Other"/, message)
      assert_match(/Key field: "Gene ID"/, message)
      assert_match(/Available value fields.*\["Score"\]/, message)
    end
  end

  def test_query_keeps_the_key_alias_working_when_a_value_field_is_named_key
    with_tsv("#Gene ID\tkey\tScore\nG2\tG\t4\n", 'alias.tsv') do |file, _dir|
      by_alias = read_job(:tsv_lookup, file, keys: ['G2'], column: 'key').run
      assert_equal 'G2', by_alias[:queries].first[:value], 'the alias still means the key column'
      escaped = read_job(:tsv_lookup, file, keys: ['G2'], column: '@key').run
      assert_equal ['G'], escaped[:queries].first[:value], '@key selects the literal value field'
    end
  end

  def test_query_rejects_invalid_cast_and_conflicting_field_column
    with_tsv("#: :type=:single\n#ID\tScore\nA\t12\n") do |file, _dir|
      assert_raise(ParameterException) { read_job(:tsv_lookup, file, keys: ['A'], cast: 'to_s').run }
      assert_raise(ParameterException) { read_job(:tsv_lookup, file, keys: ['A'], column: 'Other').run }
      assert_raise(ParameterException) { read_job(:tsv_lookup, file, keys: ['A'], column: 'Score', field: 'Score').run }
    end
  end

  def test_query_caps_the_number_of_requested_keys
    with_tsv("#: :type=:single\n#ID\tScore\nA\t12\n") do |file, _dir|
      many = (1..(Semantics::TSVTasks::QUERY_KEY_LIMIT + 1)).map(&:to_s)
      message = error_message(read_job(:tsv_lookup, file, keys: many))
      assert_not_nil message
      assert_match(/capped/, message)
      within = (1..Semantics::TSVTasks::QUERY_KEY_LIMIT).map(&:to_s)
      result = read_job(:tsv_lookup, file, keys: within).run
      assert_equal Semantics::TSVTasks::QUERY_KEY_LIMIT, result[:queries].length
    end
  end

  # ------------------------------------------------------------------
  # tsv_edit
  # ------------------------------------------------------------------

  # tsv_edit is export_exec (live on every call): the harness return_path
  # yields a temporary file carrying the task's text product, not a
  # persisted job path — the same contract write/patch/precise_edit have.
  def edit_return_path_result(**inputs)
    path = LLM.call_workflow(Semantics, :tsv_edit, inputs.merge(return_path: true)).to_s
    assert(File.file?(path), 'return_path yields a readable file for export_exec results')
    path
  end

  def test_edit_field_and_full_row_mutate_source_and_return_updated_output
    with_tsv("#: :type=:double\n#ID\tGene\tScore\nA\tTP53|BRCA1\t1|2\n") do |file, _dir|
      field_output = edit_return_path_result(file: file, key: 'A', field: 'Gene', value: 'MYC|ALK')
      assert_equal [%w[MYC ALK], %w[1 2]], TSV.open(file, persist: false)['A']
      assert_equal File.binread(file), File.binread(field_output)

      row_output = edit_return_path_result(file: file, key: 'A', row: '[["EGFR"], ["7", "8"]]')
      reopened = TSV.open(file, persist: false)
      assert_equal [%w[EGFR], %w[7 8]], reopened['A']
      assert_equal :double, reopened.type
      assert_equal %w[Gene Score], reopened.fields
      assert_equal File.binread(file), File.binread(row_output)
    end
  end

  def test_invalid_edit_never_changes_source_or_materializes_an_output
    with_tsv("#: :type=:list\n#ID\tGene\tScore\nA\tTP53\t7\n") do |file, _dir|
      before = File.binread(file)
      assert_raise(ParameterException) do
        read_job(:tsv_edit, file, key: 'A', row: '["bad"]').run
      end
      assert_equal before, File.binread(file)
    end
  end

  def test_edit_validates_row_shapes_missing_keys_fields_and_flat_field_edits
    with_tsv("#: :type=:list\n#ID\tGene\tScore\nA\tTP53\t7\n") do |file, _dir|
      before = File.binread(file)
      assert_raise(ParameterException) { read_job(:tsv_edit, file, key: 'A', row: '["only-one"]').run }
      assert_equal before, File.binread(file)
      assert_raise(ParameterException) { read_job(:tsv_edit, file, key: 'A', field: 'Missing', value: 'x').run }
      assert_equal before, File.binread(file)
      assert_raise(ParameterException) { read_job(:tsv_edit, file, key: 'absent', field: 'Gene', value: 'x').run }
      assert_equal before, File.binread(file)
    end
    with_tsv("#: :type=:flat\n#ID\tGene\nA\tTP53|BRCA1\n") do |file, _dir|
      assert_raise(ParameterException) { read_job(:tsv_edit, file, key: 'A', field: 'Gene', value: 'x').run }
      output = edit_return_path_result(file: file, key: 'A', row: '["EGFR", "MYC"]')
      assert_equal %w[EGFR MYC], TSV.open(output, persist: false)['A']
      assert_equal %w[EGFR MYC], TSV.open(file, persist: false)['A']
    end
  end

  def test_edit_row_branch_rejects_tabs_newlines_and_inner_separators
    with_tsv("#: :type=:list\n#ID\tGene\tScore\nA\tTP53\t7\n") do |file, _dir|
      before = File.binread(file)
      assert_raise(ParameterException) { read_job(:tsv_edit, file, key: 'A', row: '["EG\tFR", "7"]').run }
      assert_equal before, File.binread(file)
      assert_raise(ParameterException) { read_job(:tsv_edit, file, key: 'A', row: '["EG\nFR", "7"]').run }
      assert_equal before, File.binread(file)
      read_job(:tsv_edit, file, key: 'A', row: '["EG|FR", "7"]').run
      assert_equal ['EG|FR', '7'], TSV.open(file, persist: false)['A'], 'a list scalar can contain a literal pipe'
    end
    with_tsv("#: :type=:double\n#ID\tGene\nA\tTP53|BRCA1\n") do |file, _dir|
      before = File.binread(file)
      assert_raise(ParameterException) { read_job(:tsv_edit, file, key: 'A', row: '[["EG|FR"]]').run }
      assert_equal before, File.binread(file)
    end
  end

  def test_source_mutations_reject_read_only_files
    with_tsv("#: :type=:single\n#ID\tScore\nA\t12\n") do |file, _dir|
      original_mode = File.stat(file).mode & 0o777
      before = File.binread(file)
      File.chmod(0o444, file)
      assert_raise(ParameterException) { read_job(:tsv_edit, file, key: 'A', field: 'Score', value: '13').run }
      assert_equal before, File.binread(file)
    ensure
      File.chmod(original_mode, file) if original_mode
    end
  end

  def test_source_mutations_reject_symlink_inputs_without_touching_target
    with_tsv("#: :type=:single\n#ID\tScore\nA\t12\n", 'target.tsv') do |target, dir|
      link = File.join(dir, 'source-link.tsv')
      File.symlink(target, link)
      before = File.binread(target)
      error = assert_raise(ParameterException) { read_job(:tsv_edit, link, key: 'A', field: 'Score', value: '13').run }
      assert_match(/non-symlink/, error.message)
      assert_equal before, File.binread(target)
    end
  end

  def test_read_rejects_unusable_source_write_for_edit
    with_tsv("#: :type=:single\n#ID\tScore\nA\t12\n") do |file, dir|
      # Directory permissions are checked explicitly; simulate an unusable directory
      # through a symlink source, which is rejected consistently even when tests run as root.
      link = File.join(dir, 'source-link.tsv')
      File.symlink(file, link)
      error = assert_raise(ParameterException) { read_job(:tsv_edit, link, key: 'A', field: 'Score', value: '13').run }
      assert_match(/non-symlink/, error.message)
    end
  end

  # ------------------------------------------------------------------
  # tsv_merge / tsv_attach
  # ------------------------------------------------------------------

  def test_merge_replaces_entire_colliding_row_or_explicitly_zips_double_values
    with_tsv("#: :type=:double\n#ID\tGene\tScore\nA\tLEFT\t1\nB\tONLY_LEFT\t2\n", 'left.tsv') do |left, dir|
      right = File.join(dir, 'right.tsv')
      File.write(right, "#: :type=:double\n#ID\tGene\tScore\nA\tRIGHT\t3\nC\tONLY_RIGHT\t4\n")
      replace_path = run_with_harness_return_path(:tsv_merge, left: left, right: right, strategy: 'replace')
      replaced = TSV.open(replace_path, persist: false)
      assert_equal [%w[RIGHT], %w[3]], replaced['A']
      assert_equal [%w[ONLY_LEFT], %w[2]], replaced['B']
      assert_equal [%w[ONLY_RIGHT], %w[4]], replaced['C']

      zip_path = run_with_harness_return_path(:tsv_merge, left: left, right: right, strategy: 'zip')
      zipped = TSV.open(zip_path, persist: false)
      assert_equal [%w[LEFT RIGHT], %w[1 3]], zipped['A']
      assert_equal "#: :type=:double\n#ID\tGene\tScore\nA\tLEFT\t1\nB\tONLY_LEFT\t2\n", File.read(left)
    end
  end

  def test_attach_copies_source_and_harness_can_return_job_path
    with_tsv("#: :type=:double\n#ID\tGene\nA\tTP53\nB\tBRCA1\n", 'source.tsv') do |source, dir|
      other = File.join(dir, 'other.tsv')
      File.write(other, "#: :type=:double\n#ID\tGene\tRank\nX\tTP53\t1\n")
      before = File.binread(source)
      path = run_with_harness_return_path(:tsv_attach, source: source, other: other,
                                          match_key: 'Gene', other_key: 'Gene')
      attached = TSV.open(path, persist: false)
      assert_equal %w[Gene Rank], attached.fields
      assert_equal [%w[TP53], %w[1]], attached['A']
      assert_equal [%w[BRCA1], []], attached['B']
      assert_equal before, File.binread(source)
    end
  end

  # ------------------------------------------------------------------
  # tsv_translate
  # ------------------------------------------------------------------

  def test_translate_values_through_identifiers_and_harness_returns_job_path
    with_tsv("#: :type=:double\n#ID\tGene\nA\tTP53|BRCA1\n", 'source.tsv') do |file, dir|
      identifiers = File.join(dir, 'identifiers.tsv')
      File.write(identifiers, "#Gene\tAccession\nTP53\tP04637\nBRCA1\tP38398\n")
      before = File.binread(file)
      output = run_with_harness_return_path(:tsv_translate, file: file, field: 'Gene',
                                            target_format: 'Accession', identifiers: identifiers)
      translated = TSV.open(output, persist: false)
      assert_equal 'Accession', translated.fields.first
      assert_equal %w[P04637 P38398], translated['A'].first
      assert_equal before, File.binread(file)
    end
  end

  # ------------------------------------------------------------------
  # tsv_sort
  # ------------------------------------------------------------------

  def test_sort_by_numeric_field_returns_native_tsv_pages
    with_tsv("#: :type=:double\n#ID\tScore\tGene\nA\t10\tAlpha\nB\t2\tBeta\nC\t30\tGamma\n") do |file, _dir|
      keys = read_job(:tsv_sort, file, column: 'Score', cast: 'to_i', page: 1, page_size: 2).run
      assert_equal %w[B A], TSV.open(StringIO.new(keys), persist: false).keys

      floats = read_job(:tsv_sort, file, column: 'Score', cast: 'to_f', page: 1, page_size: 2).run
      assert_equal %w[B A], TSV.open(StringIO.new(floats), persist: false).keys

      page = read_job(:tsv_sort, file, column: 'Score', cast: 'to_i', direction: 'descending', page: 2, page_size: 2).run
      table = TSV.open(StringIO.new(page), persist: false)
      assert_equal ['B'], table.keys
      assert_equal %w[Score Gene], table.fields
      assert_equal ['2'], table['B'][0]

      all_keys = read_job(:tsv_sort, file, column: 'key').run
      assert_equal %w[A B C], TSV.open(StringIO.new(all_keys), persist: false).keys
    end
  end

  def test_sort_accepts_the_actual_key_label_and_matches_the_alias_order
    with_tsv("#Gene ID\tScore\nG2\t4\nG1\t9\n", 'gene.tsv') do |file, _dir|
      by_label = read_job(:tsv_sort, file, column: 'Gene ID').run
      by_alias = read_job(:tsv_sort, file, column: 'key').run
      assert_equal TSV.open(StringIO.new(by_alias), persist: false).keys, TSV.open(StringIO.new(by_label), persist: false).keys, 'sorting by the key label and by the alias agree'
      assert_equal %w[G1 G2], TSV.open(StringIO.new(by_label), persist: false).keys
    end
  end

  def test_sort_follows_the_resolved_field_when_key_and_field_orders_oppose
    # Row-key order (Row1 < Row2 < Row3) is OPPOSITE to the literal value
    # field "key" order (aaa < mmm < zzz). The column spellings:
    #   '@key' -> the VALUE field "key" (resolve_field -> index 0)
    #   'key'  -> the reserved alias     (resolve_field -> :key)
    # Regression: tsv_sort passed the caller's STRING to TSV#page; page()s
    # internal coercion turned "key" into the :key alias for BOTH spellings
    # (or crashed traverse on scout-gear 10.13.1), so @key sorted by the row
    # key. The RESOLVED field must be what reaches TSV#page.
    with_tsv("#: :type=:double\n#ID\tkey\nRow1\tzzz\nRow2\tmmm\nRow3\taaa\n", 'opposite.tsv') do |file, _dir|
      by_escape = read_job(:tsv_sort, file, column: '@key', page_size: 10).run
      assert_equal %w[Row3 Row2 Row1], TSV.open(StringIO.new(by_escape), persist: false).keys, 'sort by the literal "key" value field follows the FIELD order'

      by_alias = read_job(:tsv_sort, file, column: 'key', page_size: 10).run
      assert_equal %w[Row1 Row2 Row3], TSV.open(StringIO.new(by_alias), persist: false).keys, 'sort by the reserved alias follows the ROW-KEY order'

      by_label = read_job(:tsv_sort, file, column: 'ID', page_size: 10).run
      assert_equal TSV.open(StringIO.new(by_alias), persist: false).keys, TSV.open(StringIO.new(by_label), persist: false).keys, 'the key label and the alias agree'
    end
  end

  def test_sort_unknown_column_lists_the_actual_key_label_and_value_fields
    with_tsv("#Gene ID\tScore\nG2\t4\n", 'gene.tsv') do |file, _dir|
      message = error_message(read_job(:tsv_sort, file, column: 'Other'))
      assert_not_nil message
      assert_match(/Key field: "Gene ID"/, message)
      assert_match(/Available value fields.*\["Score"\]/, message)
    end
  end

  def test_sort_defaults_to_a_bounded_native_page
    count = Semantics::TSVTasks::DEFAULT_SORT_PAGE + 1
    rows = (1..count).map { |i| "K%04d\t%d\n" % [i, i] }.join
    with_tsv("#: :type=:single\n#ID\tScore\n" + rows) do |file, _dir|
      page = TSV.open(StringIO.new(read_job(:tsv_sort, file).run), persist: false)
      assert_equal count - 1, page.keys.length
      assert_equal 'K0001', page.keys.first
      assert_equal 'K0500', page.keys.last
      all = TSV.open(StringIO.new(read_job(:tsv_sort, file, page_size: count).run), persist: false)
      assert_equal count, all.keys.length
      assert_equal 'K0501', all.keys.last
    end
  end

  def test_sort_validates_column_cast_direction_and_pagination
    with_tsv("#: :type=:single\n#ID\tScore\nA\t12\n") do |file, _dir|
      assert_raise(ParameterException) { read_job(:tsv_sort, file, column: 'Other').run }
      assert_raise(ParameterException) { read_job(:tsv_sort, file, cast: 'to_s').run }
      assert_raise(ParameterException) { read_job(:tsv_sort, file, direction: 'sideways').run }
      assert_raise(ParameterException) { read_job(:tsv_sort, file, page: 0).run }
      assert_raise(ParameterException) { read_job(:tsv_sort, file, page_size: 0).run }
      empty_page = read_job(:tsv_sort, file, page: 3, page_size: 1).run
      assert_equal [], TSV.open(StringIO.new(empty_page), persist: false).keys
    end
  end

  def test_sort_float_cast_and_full_tsv_preserve_sorted_key_order
    with_tsv("#: :type=:double\n#ID\tScore\tTags\nA\t10.1\ta|b\nB\t2.2\tc\nC\t1.5\td\n") do |file, _dir|
      keys = read_job(:tsv_sort, file, column: 'Score', cast: 'to_f').run
      assert_equal %w[C B A], TSV.open(StringIO.new(keys), persist: false).keys

      page = read_job(:tsv_sort, file, column: 'Score', cast: 'to_f').run
      table = TSV.open(StringIO.new(page), persist: false)
      assert_equal %w[C B A], table.keys
      assert_equal ['d'], table['C'][1]
    end
  end
  def test_persisted_table_selection_and_sort_compose_without_json
    with_tsv("#: :type=:list#:namespace=study\n#ID\tScore\tNote\nA\t2\t\nB\t10\tpresent\nC\t1\tother\n") do |file, dir|
      subset = dispatcher_result(:tsv_read, file: file, keys: %w[B A X], fields: ['Score', 'Note']).to_s
      assert_match(/\.tsv\z/, subset)
      table = TSV.open(subset, persist: false)
      assert_equal %w[A B], table.keys
      assert_equal 'study', table.namespace
      assert_equal ['2', ''], table['A']
      sort_path = dispatcher_result(:tsv_sort, file: subset, column: 'Score', cast: 'to_f', direction: 'descending').to_s
      assert_match(/\.tsv\z/, sort_path)
      sorted = TSV.open(sort_path, persist: false)
      assert_equal %w[B A], sorted.keys
      assert_equal table['A'], sorted['A']
      assert_equal 'study', sorted.namespace
      saved = File.join(dir, 'sorted.tsv')
      args = {file: subset, column: 'Score', cast: 'to_f', direction: 'descending'}
      denied = LLM.call_workflow(Semantics, :tsv_sort, args.merge(save_as: saved))
      assert_kind_of ParameterException, denied
      assert_match(/project-relative filename/, denied.message)
      refute File.exist?(saved)
      published = LLM.call_workflow(Semantics, :tsv_sort,
        args.merge(save_as: File.join(File.basename(dir), 'sorted.tsv'), return_path: true))
      assert_kind_of String, published, published.inspect
      assert_equal File.expand_path(saved), File.expand_path(published.to_s)
      assert_equal File.binread(sort_path), File.binread(saved)
      assert_equal File.binread(sort_path + '.info'), File.binread(saved + '.info')
      reopened = dispatcher_result(:tsv_read, file: saved, keys: ['A']).to_s
      assert_equal ['A'], TSV.open(reopened, persist: false).keys
    end
  end

  def test_lookup_preserves_request_order_and_absent_vs_empty
    with_tsv("#: :type=:list\n#ID\tScore\nA\t0\nB\t\n") do |file, _dir|
      result = read_job(:tsv_lookup, file, keys: %w[B X A B]).run
      assert_equal %w[B X A B], result[:queries].map { |q| q[:key] }
      assert_equal [true, false, true, true], result[:queries].map { |q| q[:found] }
      assert_equal ['X'], result[:missing_keys]
      assert_equal 3, result[:count]
      assert_equal 4, result[:requested_count]
      assert_equal ['0'], result[:queries][2][:value]
      assert_nil result[:queries][1][:value]
    end
  end

  def test_default_read_preserves_annotated_source_type
    {'single' => "#ID\tValue\nA\t1\n", 'list' => "#ID\tValue\tOther\nA\tA|B\t\n", 'flat' => "#ID\tValue\nA\tA|B\n", 'double' => "#ID\tValue\tOther\nA\tA|B\t\n"}.each do |type, records|
      with_tsv("#: :type=:#{type}\n#{records}") do |file, _|
        source = TSV.open(file, persist: false)
        result = TSV.open(StringIO.new(read_job(:tsv_read, file).run), persist: false)
        assert_equal source.type, result.type
        assert_equal source.fields, result.fields
        assert_equal source['A'], result['A']
      end
    end
  end

  def test_info_reports_schema_ambiguity_and_row_width_for_a_declared_single_source
    # Cheap header diagnostics: a single interpretation over several value
    # fields projects them all onto one scalar slot. Reported, not
    # enforced; intentional single-field projections are not ambiguous.
    source = File.join(@fixtures, 'declared-single-multi.tsv')
    result = info_result(source)
    ambiguity = result[:schema_ambiguity]
    assert_not_nil ambiguity, 'the multi-field single projection is disclosed'
    assert_equal 'single', ambiguity[:materialized_type]
    assert_equal 3, ambiguity[:physical_value_fields]
    assert_equal 'Gene', ambiguity[:retained_field]
    assert_equal %w[Score Cohort], ambiguity[:dropped_fields]
    assert_equal({status: 'consistent', checked_lines: 2, header_columns: 4}, result[:row_width_check])

    projected = info_result(source, fields: ['Score'])
    assert_nil projected[:schema_ambiguity], 'an explicit single-field projection is not ambiguous'

    converted = info_result(source, type: 'list')
    assert_not_nil converted[:schema_ambiguity], 'conversion alone cannot recover discarded physical fields'
    listed = info_result(source, source_type: 'list')
    assert_nil listed[:schema_ambiguity], 'reinterpreting the source as list is not ambiguous'
    assert_equal %w[Gene Score Cohort], listed[:fields]
  end

  def test_info_row_width_check_reports_inconsistent_rows_and_unsupported_sources
    with_tsv("#: :type=:list\n#ID\tGene\tScore\nA\tTP53\t7\nB\tMYC\t2\textra\n") do |file, _|
      result = info_result(file)
      check = result[:row_width_check]
      assert_equal 'inconsistent', check[:status]
      assert_equal 2, check[:checked_lines]
      assert_equal 1, check[:mismatched_lines]
      example = check[:examples].first
      assert_equal 4, example[:line_number]
      assert_equal 4, example[:columns]
    end

    # Quoted newlines are part of a CSV record, not another record.
    with_tsv("ID,Gene\nA,\"TP53\nMYC\"\n", 'source.csv') do |file, _|
      result = info_result(file, sep: ',')
      assert_equal 'consistent', result[:row_width_check][:status]
      assert_equal 1, result[:physical_input_records]
    end
  end

  def test_info_physical_input_records_uses_native_decompression
    # Count logical records through Open.open, not compressed bytes.
    require 'zlib'
    content = "#: :type=:list\n#ID\tGene\tScore\nA\tTP53\t7\nB\tMYC\t2\n"
    with_tsv(nil, 'source.tsv.gz') do |file, _|
      Zlib::GzipWriter.open(file) { |gz| gz.write(content) }
      result = info_result(file)
      assert_equal 2, result[:source_rows], 'the parser decompresses on demand'
      assert_equal 2, result[:physical_input_records]
      assert_equal 'consistent', result[:row_width_check][:status]
      schema = info_result(file, schema_only: true)
      assert_equal %w[Gene Score], schema[:fields]
      assert_nil schema[:physical_input_records]
    end

    # CSV sources always carry their column names on the first physical
    # line (headers: true): that line is metadata, not a record, and must
    # not suggest a phantom duplicate-key merge.
    with_tsv("ID,Gene\nA,TP53\nA,MYC\n", 'source.csv') do |file, _|
      result = info_result(file, sep: ',')
      assert_equal 1, result[:source_rows], 'duplicate key A collapses'
      assert_equal 2, result[:physical_input_records], 'the column-name line is not a record'
    end
  end

  def test_info_schema_only_stays_scan_free_and_reports_ambiguity_from_the_header
    with_tsv("#: :type=:single\n#ID\tGene\tScore\nA\tTP53\t7\n") do |file, _|
      result = info_result(file, schema_only: true)
      assert_equal false, result[:counts_computed]
      assert_nil result[:unique_keys]
      assert_nil result[:physical_input_records]
      refute result.key?(:row_width_check), 'schema_only must not scan data records'
      assert_not_nil result[:schema_ambiguity], 'the ambiguity diagnostic comes from the physical header alone'
    end
  end

  def test_csv_single_field_projection_survives_the_read_and_save_contract
    # CSV sources carry no #: annotations; an explicit single-field single
    # projection must keep its value (single must not truncate at parse
    # time), and multi-field single is rejected with the same diagnostic.
    with_tsv("ID,Gene,Score\nA,TP53,7\n", 'source.csv') do |file, _|
      path = dispatcher_result(:tsv_read, file: file, type: 'single', sep: ',',
                               header_hash: '', fields: ['Score']).to_s
      table = TSV.open(path, persist: false)
      assert_equal :single, table.type
      assert_equal %w[Score], table.fields
      assert_equal '7', table['A']

      rejected = dispatcher_result(:tsv_read, file: file, type: 'single', sep: ',', header_hash: '')
      assert_kind_of ParameterException, rejected
      assert_match(/type single keeps one scalar per key/, rejected.message)
    end
  end

  def test_schema_only_returns_no_row_counts
    with_tsv("#: :type=:list\n#ID\tGene\tScore\nA\tTP53\t7\n") do |file, _|
      result = info_result(file, schema_only: true)
      assert_equal 'ID', result[:key_field]
      assert_equal %w[Gene Score], result[:fields]
      assert_equal 'list', result[:type]
      assert_equal false, result[:counts_computed]
      assert_nil result[:unique_keys]
    end
  end

  # Native grammar and interpretation. Do not repair malformed metadata.
  def test_invalid_space_separated_type_fails_without_rewriting
    with_tsv("#: :type=:single :cast=:to_f\n#Gene\tScore\nTP53\t2.4\nMYC\t-1.8\n") do |file, _|
      before = File.binread(file)
      %i[tsv_info tsv_read].each do |task|
        error = dispatcher_result(task, file: file)
        assert_kind_of ParameterException, error
        assert_match(/Invalid TSV .*type/, error.message)
      end
      assert_raise(ParameterException) { read_job(:tsv_lookup, file, keys: ['TP53']).run }
      assert_raise(ParameterException) { read_job(:tsv_edit, file, key: 'TP53', field: 'Score', value: '7').run }
      assert_equal before, File.binread(file)
    end
  end

  def test_native_options_with_spaces_in_values
    with_tsv("#: :type=:single#:cast=:to_f#:namespace=My Scientific Project\n#Gene\tScore\nTP53\t2.4\n") do |file, _|
      info = info_result(file)
      assert_equal 'single', info[:type]
      assert_equal 'to_f', info[:cast]
      assert_equal 'My Scientific Project', info[:namespace]
      path = dispatcher_result(:tsv_read, file: file).to_s
      table = TSV.open(path, persist: false)
      assert_equal 2.4, table['TP53']
      assert_equal 'My Scientific Project', table.namespace
      assert_nil info[:header_options_note]
    end
  end

  def test_source_type_is_distinct_from_result_type_across_exported_calls
    with_tsv("#: :type=:single#:namespace=study\n#Sample\tGene\tScore\nS1\tTP53\t7.2\n") do |file, _|
      before = File.binread(file)
      assert_kind_of ParameterException, dispatcher_result(:tsv_read, file: file, type: 'list')
      opts = {file: file, source_type: 'list', type: 'double'}
      info = info_result(file, source_type: 'list', type: 'double')
      assert_equal 'single', info[:declared_type]
      assert_equal 'list', info[:source_type]
      assert_equal 'double', info[:type]
      assert_equal %w[Gene Score], info[:fields]
      path = dispatcher_result(:tsv_read, **opts).to_s
      table = TSV.open(path, persist: false)
      assert_equal [['TP53'], ['7.2']], table['S1']
      query_path = dispatcher_result(:tsv_lookup, **opts.merge(keys: ['S1'])).to_s
      query = JSON.parse(File.read(query_path))
      assert_equal table['S1'], query['queries'].first['value']
      assert_equal before, File.binread(file)
    end
  end

  def test_literal_pipe_conversion_vs_reinterpretation
    with_tsv("#: :type=:list\n#ID\tNote\nA\tfirst|second\n") do |file, _|
      converted = read_job(:tsv_lookup, file, keys: ['A'], type: 'double').run
      assert_equal [['first|second']], converted[:queries].first[:value]
      # Native in-memory conversion is valid, but the canonical double TSV
      # format cannot encode a literal pipe inside a single sub-value.
      error = dispatcher_result(:tsv_read, file: file, type: 'double')
      assert_kind_of ParameterException, error
      path = dispatcher_result(:tsv_read, file: file, source_type: 'double').to_s
      assert_equal [%w[first second]], TSV.open(path, persist: false)['A']
    end
  end

  def test_native_declared_defaults_are_not_shadowed
    with_tsv("#: :type=:double#:sep2=;#:merge=false\n#ID\tScore\nA\t1;2\nA\t3;4\n") do |file, _|
      assert_equal [%w[3 4]], TSV.open(file, persist: false)['A']
      q = read_job(:tsv_lookup, file, keys: ['A']).run
      assert_equal [%w[3 4]], q[:queries].first[:value]
      path = dispatcher_result(:tsv_read, file: file).to_s
      assert_equal [%w[3 4]], TSV.open(path, persist: false)['A']
      q = read_job(:tsv_lookup, file, keys: ['A'], merge: 'true').run
      assert_equal [%w[1 2 3 4]], q[:queries].first[:value]
      q = read_job(:tsv_lookup, file, keys: ['A'], merge: 'false').run
      assert_equal [%w[3 4]], q[:queries].first[:value]
    end
    with_tsv("#: :type=:double#:sep2=;#:merge=true\n#ID\tScore\nA\t1;2\nA\t3;4\n") do |file, _|
      assert_equal [%w[1 2 3 4]], TSV.open(file, persist: false)['A']
      assert_equal [%w[3 4]], TSV.open(file, persist: false, merge: false)['A']
      q = read_job(:tsv_lookup, file, keys: ['A'], merge: 'false').run
      assert_equal [%w[3 4]], q[:queries].first[:value]
    end
  end

  def test_unmarked_header_and_bounded_width_examples
    with_tsv("ID\tValue\n" + (1..30).map { |i| "K#{i}\tv\textra\n" }.join) do |file, _|
      info = info_result(file, unmarked_header: true, source_type: 'list')
      assert_equal 'ID', info[:key_field]
      assert_equal 30, info[:physical_input_records]
      assert_equal 30, info[:row_width_check][:mismatched_lines]
      assert_equal 5, info[:row_width_check][:examples].length
      assert_equal 2, info[:row_width_check][:examples].first[:line_number]
    end
  end

  def test_gzip_native_type_override_and_canonical_metadata
    require 'zlib'
    with_tsv('', 'source.tsv.gz') do |file, _|
      Zlib::GzipWriter.open(file) { |gz| gz.write("#: :type=:single#:namespace=My Project\n#ID\tGene\tScore\nA\tTP53\t7\n") }
      before = File.binread(file)
      info = info_result(file, schema_only: true, source_type: 'list')
      assert_equal %w[Gene Score], info[:fields]
      assert_equal 'My Project', info[:namespace]
      path = dispatcher_result(:tsv_read, file: file, source_type: 'list').to_s
      assert_equal %w[TP53 7], TSV.open(path, persist: false)['A']
      assert_equal before, File.binread(file)
    end
  end

  def test_edit_refuses_ambiguous_duplicate_ragged_or_reinterpreted_sources
    ["#: :type=:single\n#ID\tGene\tScore\nA\tTP53\t7\n",
     "#: :type=:list\n#ID\tGene\nA\tTP53\nA\tMYC\n",
     "#: :type=:list\n#ID\tGene\tScore\nA\tTP53\nB\tMYC\t2\n"].each do |content|
      with_tsv(content) do |file, _|
        assert_raise(ParameterException) { read_job(:tsv_edit, file, key: 'A', field: 'Gene', value: 'MYC').run }
        assert_equal content, File.binread(file)
      end
    end
    with_tsv("#: :type=:list\n#ID\tGene\nA\tTP53\n") do |file, _|
      before = File.binread(file)
      assert_raise(ParameterException) { read_job(:tsv_edit, file, key: 'A', field: 'Gene', value: 'MYC', type: 'double').run }
      assert_equal before, File.binread(file)
    end
  end

  def test_native_csv_list_and_single_projection_and_multiline_refusal
    with_tsv("ID,Gene,Score\nA,TP53,7\n", 'source.csv') do |file, _|
      path = dispatcher_result(:tsv_read, file: file, sep: ',', type: 'list').to_s
      assert_equal %w[TP53 7], TSV.open(path, persist: false)['A']
      path = dispatcher_result(:tsv_read, file: file, sep: ',', field: 'Score').to_s
      assert_equal '7', TSV.open(path, persist: false)['A']
    end
    with_tsv("ID,Note\nA,\"first\nsecond\"\n", 'source.csv') do |file, _|
      assert_kind_of ParameterException, dispatcher_result(:tsv_read, file: file, sep: ',', type: 'list')
    end
  end

  def test_exported_info_observes_changed_content_with_stale_sidecar
    with_tsv("#: :type=:single\n#ID\tValue\nA\t1\n") do |file, _|
      require 'digest'
      File.write(file + '.md5', Digest::MD5.file(file).hexdigest)
      original_time = File.mtime(file)
      first = info_result(file)
      File.write(file, "#: :type=:list\n#ID\tValue\tOther\nA\t1\t2\n")
      File.utime(original_time, original_time, file)
      # Guarantee the sidecar is observably older even on coarse clocks.
      File.utime(original_time - 60, original_time - 60, file + '.md5')
      second = info_result(file)
      assert_equal 'single', first[:type]
      assert_equal 'list', second[:type]
      assert_equal %w[Value Other], second[:fields]
    end
  end

  # ------------------------------------------------------------------
  # tsv_edit liveness: it is export_exec, so an identical re-request after
  # an ordinary external operation restores the source bytes must re-apply
  # the write, not replay a done job from the job store.
  # ------------------------------------------------------------------

  def test_exported_edit_binds_current_path_and_rejects_symlink_alias
    bytes = "#: :type=:single\n#ID\tScore\nLIVE\t12\n"
    with_tsv(bytes) do |a, dir|
      b = File.join(dir, 'second.tsv')
      target = File.join(dir, 'target.tsv')
      link = File.join(dir, 'link.tsv')
      [b, target].each { |p| File.binwrite(p, bytes) }
      File.symlink(target, link)
      args = {key: 'LIVE', field: 'Score', value: '13'}
      assert_kind_of String, LLM.call_workflow(Semantics, :tsv_edit, args.merge(file: a))
      assert_equal bytes, File.binread(b)
      assert_kind_of String, LLM.call_workflow(Semantics, :tsv_edit, args.merge(file: b))
      assert_equal '13', TSV.open(a, persist: false)['LIVE']
      assert_equal '13', TSV.open(b, persist: false)['LIVE']
      error = LLM.call_workflow(Semantics, :tsv_edit, args.merge(file: link))
      assert_kind_of ParameterException, error
      assert_match(/non-symlink/, error.message)
      assert_equal bytes, File.binread(target)
    end
  end

  def test_exported_edit_rerun_after_external_revert_reapplies_the_write
    with_tsv("#: :type=:single\n#Gene\tScore\nTP53\t2.4\nMYC\t-1.8\n") do |file, _dir|
      original = File.binread(file)
      LLM.call_workflow(Semantics, :tsv_edit, {file: file, key: 'TP53', field: 'Score', value: '7'})
      assert_equal '7', TSV.open(file, persist: false)['TP53']

      File.binwrite(file, original)
      assert_equal '2.4', TSV.open(file, persist: false)['TP53']

      LLM.call_workflow(Semantics, :tsv_edit, {file: file, key: 'TP53', field: 'Score', value: '7'})
      assert_equal '7', TSV.open(file, persist: false)['TP53'],
                   'the identical re-request re-applies the write (export_exec runs live on every call)'
    end
  end

end
