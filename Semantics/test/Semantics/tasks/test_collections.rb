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
    selected = call(:entity_list_create, name: 'CollectionTestTF/high', file: map['path'],
                    where: '[{"field":"score","op":"gt","value":67}]')
    assert_equal ['B'], selected['preview']
    assert_equal first['annotations'], selected['annotations']
    assert_equal 4, call(:entity_lists)['count']
    assert_equal 1, call(:entity_list_info, name: shared['name'])['count']
  end

  def test_collection_evaluation_does_not_align_or_retry
    create('CollectionTestTF/start', %w[A B C])
    r = call(:entity_property_list, name: 'CollectionTestTF/two', list: 'CollectionTestTF/start', property: 'first_two')
    assert_equal %w[A B], r['preview']
    whole = call(:entity_list_evaluate, list: 'CollectionTestTF/start', property: 'total', mode: 'collection')
    assert_equal 3, whole['result']
    assert_equal 3, JSON.parse(File.read(whole['artifact']))['result']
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
