require 'test/unit'
require 'tmpdir'
require 'stringio'
require File.expand_path('../../../workflow.rb', __dir__)

class TestSemanticsTSVInstallation < Test::Unit::TestCase
  def test_native_tsv_tasks_in_semantics_scope
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        File.write('scores.tsv', "#: :type=:list\n#ID\tScore\nA\t1\nB\t\n")
        info = Semantics.job(:tsv_info, file: 'scores.tsv').exec
        assert_equal 2, info[:unique_keys]
        assert_equal 2, info[:physical_input_records]
        assert_equal 'ID', info[:key_field]
        assert_equal 2, info[:preview].size
        result = Semantics.job(:tsv_lookup, file: 'scores.tsv', keys: %w[A X]).exec
        assert_equal 1, result[:count]
        assert_equal ['X'], result[:missing_keys]
        subset = Semantics.job(:tsv_read, file: 'scores.tsv', keys: %w[B X]).exec
        selected = TSV.open(StringIO.new(subset), persist: false)
        assert_equal ['B'], selected.keys
        assert_equal ['Score'], selected.fields
        sorted = Semantics.job(:tsv_sort, file: 'scores.tsv', direction: 'descending').exec
        assert_equal %w[B A], TSV.open(StringIO.new(sorted), persist: false).keys
        assert Semantics.exec_exports.include?(:tsv_edit)
        Semantics.job(:tsv_edit, file: 'scores.tsv', key: 'A', field: 'Score', value: '2').exec
        assert_equal '2', TSV.open('scores.tsv', persist: false)['A']['Score']
      end
    end
  end
end
