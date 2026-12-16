require 'test/unit'
require 'tmpdir'
require 'json'
require File.expand_path('../../../workflow.rb', __dir__)

module CollectionTestTF
  extend Entity
  annotation :namespace
  annotation :format
  self.format = 'Collection test TF'

  property :score => :single do |offset: 0|
    raise 'missing namespace' unless namespace == 'test'
    to_s.ord + offset
  end

  property :total do
    size
  end

  property :first_two => :array do
    CollectionTestTF.setup(Array.new(self).first(2), namespace: namespace, format: format)
  end
end

module CollectionTestCondition
  extend Entity
  property :members do
    CollectionTestTF.setup(%w[C A B A], namespace: 'test', format: 'Collection test TF')
  end
  property :plain do
    %w[B D]
  end
end

class TestSemanticsCollections < Test::Unit::TestCase
  def setup
    @old = Dir.pwd
    @dir = Dir.mktmpdir('semantics-collection-test')
    Dir.chdir @dir
  end

  def teardown
    Dir.chdir @old
    FileUtils.remove_entry @dir
  end

  def call(task, **inputs)
    job = Semantics.job(task, inputs)
    # Tool tasks are export_exec: execute even when a prior invocation exists.
    result = job.exec
    JSON.parse(JSON.generate(result))
  end

  def create(name, entities, namespace: 'test')
    call(:entity_list_create, name: name, entities: entities,
         format: 'Collection test TF', entity_options: JSON.generate(namespace: namespace))
  end

  def test_property_to_list_then_compose_and_map
    first = call(:entity_property_list, name: 'CollectionTestTF/first', entity_type: 'CollectionTestCondition',
                 entity: 'X', property: 'members')
    assert_equal 3, first['count']
    assert_equal 'Collection test TF', first['format']
    assert_equal 'test', first['annotations']['namespace']
    second = call(:entity_property_list, name: 'CollectionTestTF/second', entity_type: 'CollectionTestCondition',
                  entity: 'Y', property: 'plain', format: 'Collection test TF', entity_options: '{"namespace":"test"}')
    assert_equal 2, second['count']
    shared = call(:entity_list_operation, left: first['name'], right: second['name'],
                  operation: 'intersection', name: 'CollectionTestTF/shared')
    assert_equal ['B'], shared['preview']
    assert_equal File.binread(shared['artifact']), File.binread(shared['path'])
    assert File.file?(shared['job_result'] + '.info'), 'native job metadata missing'
    map = call(:entity_list_evaluate, list: shared['name'], property: 'score',
               property_arguments: '{"offset":2}', map: 'CollectionTestTF/score')
    assert_equal 1, map['count']
    assert_equal '68', TSV.open(map['path'], persist: false)['B']['score'].to_s
    selected = call(:entity_list_create, name: 'CollectionTestTF/high', map: map['name'],
                    where: '[{"field":"score","op":"gt","value":67}]')
    assert_equal ['B'], selected['preview']
    assert_equal first['annotations'], selected['annotations']
    assert_equal 4, call(:entity_lists)['count']
    assert_equal 1, call(:entity_list_info, name: shared['name'])['count']
  end

  def test_type_driven_comparison_on_a_named_map
    all = create('CollectionTestTF/all', %w[A B C D E F])
    File.write('numeric-scores.tsv', "#: :type=:list#:cast=:to_f#:namespace=test\n#Collection test TF\tScore\nA\t0\nB\t0.0\nC\t\nD\t-1.0\nE\t2\nF\t10\n")
    map = call(:entity_map_select, name: 'CollectionTestTF/numeric-scores',
               list: all['name'], file: 'numeric-scores.tsv', fields: ['Score'])
    cases = [
      ['eq', 0, %w[A B]], ['ne', 0, %w[D E F]],
      ['gt', 2, %w[F]], ['ge', 2, %w[E F]],
      ['lt', 2, %w[A B D]], ['le', 2, %w[A B D E]],
      ['gt', '3', []], ['lt', '3', %w[A B D E F]],
      ['missing', nil, %w[C]]
    ]
    cases.each_with_index do |(op, value, members), i|
      predicate = {field: 'Score', op: op}
      predicate[:value] = value unless op == 'missing'
      result = call(:entity_list_create, name: "CollectionTestTF/comparison-#{i}",
                    map: map['name'], where: JSON.generate([predicate]))
      assert_equal members, result['preview'], "#{op} #{value.inspect}"
      assert_equal all['annotations'], result['annotations']
      assert_equal File.binread(result['artifact']), File.binread(result['path'])
    end
  end

  def test_named_map_restriction_and_working_name_management
    a = create('CollectionTestTF/a', %w[A B X])
    create('CollectionTestTF/b', %w[B])
    File.write('scores.tsv', "#: :type=:list#:cast=:to_f#:namespace=test\n#Collection test TF\tScore\tOther\nA\t2\t5\nB\t\t3\nC\t0\t4\n")
    out = call(:entity_map_select, name: 'CollectionTestTF/selected', list: 'CollectionTestTF/a',
               file: 'scores.tsv', fields: ['Score'])
    assert_equal 2, out['count']
    assert_equal 1, out['missing_keys_count']
    assert_equal ['Score'], out['fields']
    assert_equal File.binread(out['artifact']), File.binread(out['path'])
    table = TSV.open(out['path'], persist: false)
    assert_equal %w[A B], table.keys.sort
    assert_equal 2.0, table['A']['Score']
    assert_nil table['B']['Score']
    assert_equal a['annotations'], call(:entity_map_info, name: out['name'])['annotations']
    assert_equal 1, call(:entity_maps)['count']
    filtered = call(:entity_list_create, name: 'CollectionTestTF/positive', map: out['name'],
                    identifier_field: ':key', where: '[{"field":"Score","op":"gt","value":0}]')
    assert_equal ['A'], filtered['preview']
    create('CollectionTestTF/empty', [])
    empty = call(:entity_map_select, name: 'CollectionTestTF/empty-map', list: 'CollectionTestTF/empty', map: out['name'])
    assert_equal 0, empty['count']
    assert_equal [], TSV.open(empty['path'], persist: false).keys
    assert_raise(ParameterException) do
      call(:entity_list_create, name: 'CollectionTestTF/conflicting-alias', map: out['name'], identifier_field: ':key', field: 'Score')
    end
    call(:entity_collection_manage, kind: 'map', operation: 'copy', name: out['name'], destination: 'CollectionTestTF/copy')
    call(:entity_collection_manage, kind: 'map', operation: 'rename', name: 'CollectionTestTF/copy', destination: 'CollectionTestTF/renamed')
    assert_equal 3, call(:entity_maps)['count']
    call(:entity_collection_manage, kind: 'map', operation: 'remove', name: 'CollectionTestTF/renamed')
    assert_equal 2, call(:entity_maps)['count']
    old_artifact = File.binread(a['artifact'])
    call(:entity_collection_manage, kind: 'list', operation: 'replace', name: 'CollectionTestTF/b', destination: 'CollectionTestTF/a')
    assert_equal ['B'], call(:entity_list_info, name: 'CollectionTestTF/a')['preview']
    assert_equal old_artifact, File.binread(a['artifact'])
    again = call(:entity_map_select, name: 'CollectionTestTF/changed', list: 'CollectionTestTF/a', file: 'scores.tsv', fields: ['Score'])
    assert_not_equal out['job'], again['job']
    assert_equal 1, again['count']
    assert_equal %w[A B], TSV.open(out['artifact'], persist: false).keys.sort
  end

  def test_collection_evaluation_does_not_align_or_retry
    create('CollectionTestTF/start', %w[A B C])
    r = call(:entity_property_list, name: 'CollectionTestTF/two', list: 'CollectionTestTF/start', property: 'first_two')
    assert_equal %w[A B], r['preview']
    whole = call(:entity_list_evaluate, list: 'CollectionTestTF/start', property: 'total', mode: 'collection')
    assert_equal 3, whole['result']
    assert_equal 3, JSON.parse(File.read(whole['artifact']))['result']
    returned = call(:entity_list_evaluate, list: 'CollectionTestTF/start', property: 'first_two', mode: 'collection')
    assert_equal 2, returned['result_count']
    assert_equal 'CollectionTestTF', returned['result_entity_type']
    assert_match(/entity_property_list/, returned['retain_hint'])
  end

  def test_mutations_are_live_and_incompatible_identity_rejected
    create('CollectionTestTF/a', %w[A B])
    create('CollectionTestTF/b', %w[B C], namespace: 'other')
    assert_raise(ParameterException) do
      call(:entity_list_operation, name: 'CollectionTestTF/bad', left: 'CollectionTestTF/a',
           right: 'CollectionTestTF/b', operation: 'union')
    end
    assert_raise(ParameterException) { create('CollectionTestTF/a', %w[X]) }
    assert_equal %w[A B], call(:entity_list_info, name: 'CollectionTestTF/a')['preview']
    assert_raise(ParameterException) { create('CollectionTestTF/../escape', %w[X]) }
    assert_raise(ParameterException) do
      call(:entity_property_list, name: 'CollectionTestCondition/wrong-type', entity_type: 'CollectionTestCondition',
           entity: 'X', property: 'members')
    end
  end

  def test_content_changes_produce_new_native_job_identity
    source = File.join(@dir, 'scores.tsv')
    File.write(source, "#: :type=:list\n#Collection test TF\tScore\nA\t1\nB\t\n")
    options = {file: source, where: '[{"field":"Score","op":"present"}]', entity_options: '{"namespace":"test"}'}
    a = call(:entity_list_create, name: 'CollectionTestTF/a', **options)
    File.write(source, "#: :type=:list\n#Collection test TF\tScore\nA\t\nB\t1\n")
    b = call(:entity_list_create, name: 'CollectionTestTF/b', **options)
    assert_not_equal a['job'], b['job']
    assert_equal ['A'], a['preview']
    assert_equal ['B'], b['preview']
    assert_equal ['A'], call(:entity_list_info, name: a['name'])['preview']
  end

  def test_symlinked_named_store_is_rejected
    Dir.mktmpdir do |external|
      FileUtils.mkdir_p 'var'
      File.symlink(external, 'var/entity_list')
      assert_raise(ParameterException) { create('CollectionTestTF/escape', %w[A]) }
      assert_raise(ParameterException) { call(:entity_lists) }
      assert_equal [], Dir.children(external)
    end
  end
end
