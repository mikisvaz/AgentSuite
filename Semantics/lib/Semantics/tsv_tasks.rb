require 'json'
require 'tempfile'
require 'scout'
require 'csv'
require_relative '../../../lib/agent_suite/file_mutation'

module SemanticsTSV
  module TSVTasks
    TYPES = %w(single list flat double).freeze
    MERGES = %w(true false concat).freeze
    # Bounded interactive default for tsv_sort paging. The task has no way to
    # distinguish "interactive page" from "persisted product" (the harness
    # persists whatever the task returns), so the page itself is bounded; a
    # caller that needs the whole table supplies an explicit page_size.
    DEFAULT_SORT_PAGE = 500
    # Upper bound on the number of keys a single tsv_lookup call materializes,
    # so a single tool call cannot ingest an unbounded amount of a table.
    QUERY_KEY_LIMIT = 5000
    # The string a caller can use to address the key column even when a value
    # field is literally named "key": a leading '@' forces value-field lookup.
    FIELD_ESCAPE_PREFIX = '@'
    KEY_ALIAS = 'key'
    module_function

    def optional(value)
      value.nil? || value == false || (value.respond_to?(:empty?) && value.empty?)
    end

    # Existence-only check. Grant checks happen through the shared read policy
    # (normalize) in each task body before any file is opened.
    def file!(path)
      raise ParameterException, "TSV file not found: #{path}" unless File.file?(path.to_s)
    end

    def type!(type)
      raise ParameterException, 'type must be single, list, flat, or double' unless optional(type) || TYPES.include?(type.to_s)
    end

    def merge_absent?(value)
      value.nil? || (value.respond_to?(:empty?) && value.empty?)
    end

    def merge_option(value)
      return nil if merge_absent?(value)
      raise ParameterException, 'merge must be true, false, or concat' unless MERGES.include?(value.to_s)
      {'true' => true, 'false' => false, 'concat' => :concat}.fetch(value.to_s)
    end

    # Omitted options are omitted from the native call, not materialized as
    # Workspace defaults. Empty header_hash is meaningful to the native parser.
    def open_options(type: nil, source_type: nil, key_field: nil, fields: nil,
                     sep: nil, sep2: nil, header_hash: nil, merge: nil,
                     one2one: nil, field: nil, cast: nil, unmarked_header: false)
      type!(type); type!(source_type)
      options = {persist: false}
      if !optional(field)
        raise ParameterException, 'Use field or fields, not both' unless optional(fields)
        fields = [field]
        type = :single if optional(type)
      end
      options[:type] = type.to_sym unless optional(type)
      options[:source_type] = source_type.to_sym unless optional(source_type)
      options[:key_field] = key_field unless optional(key_field)
      options[:fields] = fields unless optional(fields)
      options[:sep] = sep unless optional(sep)
      options[:sep2] = sep2 unless optional(sep2)
      options[:header_hash] = unmarked_header ? '' : header_hash unless header_hash.nil? && !unmarked_header
      options[:merge] = merge_option(merge) unless merge_absent?(merge)
      options[:one2one] = one2one unless one2one.nil?
      options[:cast] = cast!(cast) unless optional(cast)
      options
    end

    def cast!(cast)
      return nil if optional(cast)
      # Native reads and CSV reads share this allowlist so both entry points
      # accept exactly the same casts.
      raise ParameterException, 'cast must be to_i or to_f' unless %w[to_i to_f].include?(cast.to_s)
      cast.to_sym
    end

    # ---------------------------------------------------------------
    # Shared field resolver (tsv_lookup / tsv_sort / anywhere a column
    # name must become :key or a value-field index).
    #
    # Accepted spellings:
    #   * the table's CURRENT key field label  -> :key
    #   * the alias "key"                      -> :key
    #   * "@key"                               -> the value field "key"
    #   * "@" + any label                      -> that value field only
    #   * any other string                     -> that value field
    #
    # Unknown names raise listing the actual key label and the available
    # value fields.
    # ---------------------------------------------------------------
    def resolve_field(table, name)
      requested = name.to_s
      raise ParameterException, 'column cannot be empty' if requested.empty?
      key_label = table.key_field.to_s
      value_fields = Array(table.fields).map(&:to_s)

      if requested.start_with?(FIELD_ESCAPE_PREFIX)
        label = requested[1..]
        index = value_fields.index(label)
        raise unknown_field(name, key_label, value_fields) if index.nil?
        return index
      end

      return :key if requested == KEY_ALIAS || requested == key_label

      index = value_fields.index(requested)
      raise unknown_field(name, key_label, value_fields) if index.nil?
      index
    end

    def unknown_field(name, key_label, value_fields)
      hint = if Array(value_fields).include?(KEY_ALIAS)
               " (a value field is literally named \"key\": use \"#{FIELD_ESCAPE_PREFIX}key\" to select it and \"#{KEY_ALIAS}\" or the key label for the key column)"
             else
               ''
             end
      sample = value_fields.first(12).map { |v| v.to_s.byteslice(0, 80).to_s.force_encoding(Encoding::UTF_8).scrub }
      short = ->(v) { v.to_s.byteslice(0, 160).to_s.force_encoding(Encoding::UTF_8).scrub }
      ParameterException.new("Unknown TSV column #{short.call(name).inspect}. Key field: #{short.call(key_label).inspect}. Available value fields (#{value_fields.length} total; first #{sample.length}): #{sample.inspect}#{hint}. Inspect tsv_info for the schema.")
    end

    # An optional column selection that may legitimately be absent.
    def resolve_optional_field(table, name)
      return nil if optional(name)
      resolve_field(table, name)
    end

    def rename_metadata!(table, key_name: nil, field_names: nil, namespace: nil, identifiers: nil)
      unless optional(key_name)
        raise ParameterException, 'key field name cannot be empty' if key_name.to_s.empty?
        raise duplicate_label_error(key_name.to_s, Array(table.fields).map(&:to_s)) if Array(table.fields).map(&:to_s).include?(key_name.to_s)
        table.key_field = key_name.to_s
      end
      unless optional(field_names)
        names = Array(field_names).map(&:to_s)
        raise ParameterException, "expected #{Array(table.fields).length} field names" unless names.length == Array(table.fields).length
        raise ParameterException, 'field names must be nonempty and unique' if names.any?(&:empty?) || names.uniq.length != names.length
        raise duplicate_label_error(table.key_field, names) if names.include?(table.key_field.to_s)
        table.fields = names
      end
      table.namespace = namespace unless optional(namespace)
      table.identifiers = identifiers unless optional(identifiers)
      table
    end

    def duplicate_label_error(key_label, field_names)
      ParameterException.new("Duplicate labels are not allowed: value fields collide with key field #{key_label.to_s.byteslice(0, 160).to_s.force_encoding(Encoding::UTF_8).scrub.inspect}")
    end

    def copy(value)
      value.is_a?(Array) ? value.map { |item| copy(item) } : value
    end

    # Tables opened here are task-local. Native serialization takes annotation
    # overrides without copying all rows or mutating the source object.
    def canonical_render(table, keys: nil, check_values: true)
      [table.key_field, *Array(table.fields)].compact.each { |name| check_cell_text(name, multivalue: false) }
      validate_renderable!(table, keys: keys) if check_values
      options = {preamble: true, sep: "\t", sep2: '|', header_hash: '#', filename: nil}
      options[:keys] = keys unless keys.nil?
      table.to_s(options).to_s
    end

    # Native TSV has no CSV-style escaping for embedded column delimiters or
    # inner separators. Check only inputs/transformations that can introduce
    # such values; never silently serialize them into a different shape.
    def validate_renderable!(table, keys: nil)
      multi = %i[flat double].include?(table.type.to_sym)
      validate = lambda do |key, values|
        check_cell_text(key, multivalue: false)
        Array(values).flatten.each { |value| check_cell_text(value, multivalue: multi) }
      end
      table.with_unnamed do
        if keys
          keys.each { |key| validate.call(key, table[key]) }
        else
          table.each { |key, values| validate.call(key, values) }
        end
      end
    end

    def replace_source!(path, text)
      source = path.to_s
      raise ParameterException, 'Compressed TSV mutation is unsupported; decompress first' if Open.compressed?(source)
      raise ParameterException, "TSV source must be a regular non-symlink file: #{path}" unless File.file?(source) && !File.symlink?(source)
      directory = File.dirname(source)
      raise ParameterException, "TSV source is hard-linked: #{path}" if File.stat(source).nlink > 1
      source_mode = File.stat(source).mode & 0o7777
      directory_mode = File.stat(directory).mode & 0o7777
      writable = (source_mode & 0o222) != 0 && (directory_mode & 0o222) != 0 && File.writable?(source) && File.writable?(directory)
      raise ParameterException, "TSV source is not writable: #{path}" unless writable
      tempfile = Tempfile.new(['.workspace-tsv-', '.tmp'], directory)
      begin
        tempfile.binmode
        tempfile.write(text)
        tempfile.flush
        tempfile.fsync
        tempfile.close
        File.chmod(source_mode, tempfile.path)
        File.rename(tempfile.path, source)
      ensure
        tempfile.close! if tempfile
      end
      source
    rescue SystemCallError => e
      raise ParameterException, "Could not atomically update TSV source #{path}: #{e.message}"
    end

    # In-place editing is limited to already canonical, uncompressed TSVs.
    def reject_csv_mutation!(file, sep = nil)
      raise ParameterException, 'In-place CSV mutation is unsupported; normalize with tsv_read first' if sep == ',' || file.to_s.match?(/\.csv(?:\.(?:gz|bgz|zip))?\z/i)
      raise ParameterException, 'Compressed TSV mutation is unsupported; normalize with tsv_read first' if Open.compressed?(file.to_s)
    end

    def scalar?(value)
      value.nil? || value.is_a?(String) || value.is_a?(Numeric) || value == true || value == false
    end

    def stringify(values)
      values.map do |value|
        raise ParameterException, 'row values must be JSON scalars' unless scalar?(value)
        value.nil? ? nil : value.to_s
      end
    end

    # Row values in the JSON branch must round-trip through the physical
    # rendering: tabs and newlines cannot be stored, and the inner separator
    # would silently change the row's shape, so they are rejected.
    def check_cell_text(value, multivalue: true)
      raise ParameterException, 'row values cannot contain tabs or newlines' if value.to_s.match?(/[\t\r\n]/)
      raise ParameterException, "row values cannot contain the inner separator '|'" if multivalue && value.to_s.include?('|')
    end

    def json_row(text)
      JSON.parse(text.to_s)
    rescue JSON::ParserError => e
      raise ParameterException, "row must be valid JSON: #{e.message}"
    end

    def validate_row(type, row, fields, sep2: '|')
      case type.to_sym
      when :single
        raise ParameterException, 'single TSV row must be one scalar' unless scalar?(row)
        check_cell_text(row, multivalue: false)
        row.nil? ? nil : row.to_s
      when :list
        raise ParameterException, "list row must contain #{fields} scalar fields" unless row.is_a?(Array) && row.length == fields && row.all? { |v| scalar?(v) }
        row.each { |v| check_cell_text(v, multivalue: false) }
        stringify(row)
      when :flat
        raise ParameterException, 'flat row must be an array of scalar values' unless row.is_a?(Array) && row.all? { |v| scalar?(v) }
        row.each { |v| check_cell_text(v) }
        stringify(row)
      when :double
        valid = row.is_a?(Array) && row.length == fields && row.all? { |cell| cell.is_a?(Array) && cell.all? { |v| scalar?(v) } }
        raise ParameterException, "double row must contain #{fields} arrays of scalars" unless valid
        row.map { |cell| cell.each { |v| check_cell_text(v) }; stringify(cell) }
      else
        raise ParameterException, "unsupported TSV type: #{type}"
      end
    end

    def bounded_keys(keys)
      keys = Array(keys).map(&:to_s)
      raise ParameterException, "query is capped at #{QUERY_KEY_LIMIT} keys; request a subset" if keys.length > QUERY_KEY_LIMIT
      keys
    end

    # Native header parsing reads only the leading header and first record.
    # Compression and metadata grammar belong to Open/TSV, not Workspace.
    def header_facts(path, options)
      if options[:sep] == ','
        names = Open.open(path) { |io| CSV.new(io, col_sep: ',').shift }
        return {annotation_type: nil, key_field: names&.first, value_fields: names&.drop(1),
                sep: ',', header_hash: '', csv: true}
      end
      header = TSV.parse_header(path, **options.slice(:sep, :header_hash))
      declared = header[:options] || {}
      if options[:sep] && declared[:sep] && options[:sep] != declared[:sep]
        raise ParameterException, 'Explicit sep conflicts with the native header separator; use the declared separator'
      end
      {annotation_type: declared[:type], key_field: header[:key_field],
       value_fields: header[:fields] && Array(header[:fields]).map(&:to_s),
       sep: declared[:sep] || options[:sep] || "\t", sep2: options[:sep2] || declared[:sep2] || '|',
       header_hash: options.fetch(:header_hash, '#'), declared_options: declared}
    end

    def effective_types(facts, options)
      result = [options[:type], options[:source_type], facts[:annotation_type], :double].find { |v| !v.nil? }
      source = [options[:source_type], facts[:annotation_type], result].find { |v| !v.nil? }
      [TSV.validate_parse_type(source, source: true), TSV.validate_parse_type(result)]
    end

    def effective_value_fields(facts, options)
      return Array(options[:fields]).map(&:to_s) if options.key?(:fields)
      fields = facts[:value_fields]
      return nil unless fields
      key = options[:key_field]
      return fields if optional(key) || key.to_s == 'key' || key.to_s == facts[:key_field].to_s
      [facts[:key_field], *fields].reject { |name| name.to_s == key.to_s }
    end

    # Detect loss caused by EITHER physical interpretation or output shape.
    # A legitimate native conversion of a real scalar table remains valid.
    def single_ambiguity(facts, options)
      source, result = effective_types(facts, options)
      fields = effective_value_fields(facts, options)
      return nil unless fields && fields.length > 1 && [source, result].include?(:single)
      {source_type: source, materialized_type: result, physical_value_fields: facts[:value_fields]&.length,
       effective_value_fields: fields.length, retained_field: fields.first,
       dropped_fields: fields.drop(1).first(12), dropped_field_count: fields.length - 1,
       note: 'type single keeps one scalar per key; select exactly one field, or use source_type: list to reinterpret a wrongly declared source'}
    end

    def reject_lossy_single!(facts, options)
      ambiguity = single_ambiguity(facts, options)
      return unless ambiguity
      raise ParameterException, "type single keeps one scalar per key, but this interpretation selects #{ambiguity[:effective_value_fields]} fields. Select exactly one value field (fields: [...]) or use source_type: list for an incorrectly declared source."
    end

    # All TSV readers share the native contract. Inspectors can describe a
    # suspicious single projection instead of refusing it. Native parsing
    # validates types and performs selection, casting, conversion and merge.
    def open_table(path, options = {}, facts: nil, inspect_only: false, schema_only: false)
      facts ||= header_facts(path, options)
      source_kind, = effective_types(facts, options)
      if source_kind == :flat && (options[:fields] || options[:key_field]) && options[:sep] != ','
        raise ParameterException, 'Named-field selection or rekeying is unsupported for a flat source; reinterpret with source_type if physical columns are meaningful'
      end
      reject_lossy_single!(facts, options) unless inspect_only
      if options[:sep] == ','
        raise ParameterException, 'schema_only is for TSV headers; CSV requires native CSV inspection' if schema_only
        return open_csv(path, options, facts)
      end
      opts = {persist: false}.merge(options)
      opts[:head] = 0 if schema_only
      TSV.open(path, opts)
    end

    # Native CSV ingest is separate from the TSV grammar. Keep the small
    # adapter for native CSV's lack of merge:false, single-field projection
    # before scalar conversion, and nil-safe cast metadata. Do not parse CSV
    # with line.split or apply an inner separator to physical CSV cells.
    def open_csv(path, options, facts)
      raise ParameterException, 'source_type applies to TSV, not CSV; use type for the CSV result' if options[:source_type]
      raise ParameterException, 'merge=false is unsupported for CSV input by TSV.csv' if options[:merge] == false
      raise ParameterException, 'sep2 applies to TSV, not CSV' if options[:sep2]
      target = options[:type] || :double
      selected_fields = effective_value_fields(facts, options) || []
      requested_key = options[:key_field] || facts[:key_field]
      projection = requested_key != facts[:key_field] || options.key?(:fields)
      if projection && options[:one2one]
        raise ParameterException, 'one2one CSV field/key reordering is unsupported'
      end
      # Native CSV :flat uses zip_new (nested values); use the native
      # double container and flatten through the ordinary conversion instead.
      # For single, a list parse preserves last-wins scalar duplicate policy.
      parse_type = case target
                   when :single then :list
                   when :flat then :double
                   else target
                   end
      parsed = Open.open(path) { |io| TSV.csv(io, headers: true, type: parse_type, col_sep: ',') }
      table = projection ? parsed.reorder(requested_key, selected_fields, merge: options.fetch(:merge, true), type: parse_type) : parsed
      if table.type != target
        table = table.public_send("to_#{target}")
        table.fields = selected_fields.first(1) if target == :single || target == :flat
      end
      if options[:cast]
        # TSV.csv casts with value.send and does not preserve cast annotation;
        # native cast_value handles nil and nested values consistently.
        table.with_unnamed do
          table.keys.each { |key| table[key] = TSV.cast_value(table[key], options[:cast]) }
        end
        table.cast = options[:cast]
      end
      table
    end

    # One streaming diagnostic pass. For compressed TSV, count decompressed
    # records, not compressed byte newlines. For CSV, use the actual CSV
    # record iterator (quoted newlines are part of a field). Only retain a
    # bounded number of examples, even on entirely ragged input.
    def record_profile(path, facts, example_limit: 5)
      expected = facts[:value_fields] && facts[:value_fields].length + 1
      count = mismatches = blank_lines = 0
      examples = []
      check_width = expected && facts[:annotation_type].to_s != 'flat'
      add = lambda do |width, position|
        count += 1
        if check_width && width != expected
          mismatches += 1
          examples << position.merge(columns: width) if examples.length < example_limit
        end
      end
      Open.open(path) do |io|
        if facts[:csv]
          csv = CSV.new(io, col_sep: ',')
          csv.shift
          csv.each { |row| add.call(row.length, {record_number: count + 1}) }
        else
          leading = true
          io.each_line.with_index(1) do |line, number|
            if leading
              if facts[:header_hash] == ''
                leading = false
                next
              elsif line.start_with?(facts[:header_hash])
                next
              end
              leading = false
            end
            line = line.chomp
            if line.empty?
              blank_lines += 1
              next
            end
            add.call(line.split(facts[:sep], -1).length, {line_number: number})
          end
        end
      end
      width = if !check_width
                {status: 'unsupported', reason: expected ? 'flat values have variable physical width' : 'no column header for a width reference'}
              elsif mismatches.zero?
                {status: 'consistent', checked_lines: count, header_columns: expected}
              else
                {status: 'inconsistent', checked_lines: count, header_columns: expected,
                 mismatched_lines: mismatches, examples: examples}
              end
      {physical_input_records: count, row_width_check: width, blank_lines: blank_lines}
    end

    def assert_editable!(file, facts, expected_type)
      reject_csv_mutation!(file)
      source, = effective_types(facts, {})
      unless optional(expected_type) || expected_type.to_sym == source
        raise ParameterException, 'tsv_edit type asserts the existing type; normalize with tsv_read before editing a different representation'
      end
      unless facts[:key_field] && facts[:value_fields] && facts[:sep] == "\t" && facts[:sep2] == '|'
        raise ParameterException, 'tsv_edit requires a canonical #-headed TSV; normalize with tsv_read first'
      end
      reject_lossy_single!(facts, {})
      profile = record_profile(file, facts)
      if profile[:blank_lines] > 0 || profile[:row_width_check][:status] == 'inconsistent'
        raise ParameterException, 'tsv_edit refuses blank or inconsistent-width records; normalize with tsv_read first'
      end
      profile[:physical_input_records]
    end

  end

  # Register native table operations in Semantics only. The workflow supplies
  # its normalize helper and sandbox authorization.
  def self.install(workflow)
    workflow.module_eval(&TASKS)
  end

  TASKS = proc do
  input :file, :file, 'TSV or CSV file path', nil, required: true
  input :key_field, :string, 'Source column to index by', nil
  input :fields, :array, 'Select value fields', nil
  input :type, :string, 'Result type: single, list, flat or double; omit to preserve the interpreted source type', nil
  input :sep, :string, 'Column separator (comma selects CSV); omit for native defaults', nil
  input :sep2, :string, 'Multi-value separator; omit for native defaults', nil
  input :header_hash, :string, 'Header marker; omit for native #', nil
  input :merge, :select, 'Duplicate-key merge: true, false, concat; omit for native policy', nil, select_options: %w(true false concat)
  input :one2one, :boolean, 'Use Scout one2one behavior; omit for native policy', nil
  input :schema_only, :boolean, 'Inspect native TSV header and interpreted schema, without row counts (not CSV)', false
  input :registered_formats, :boolean, 'Include full entity-format registry (otherwise only relevant field candidates)', false
  input :source_type, :string, 'Override physical TSV interpretation (e.g. list for wrongly declared single)', nil
  input :field, :string, 'Convenience single-field selection; do not combine with fields', nil
  input :cast, :string, 'Cast values: to_i or to_f', nil
  input :unmarked_header, :boolean, 'Use first ordinary TSV line as column header', false
  task tsv_info: :json do |file, key_field, fields, type, sep, sep2, header_hash, merge, one2one, schema_only, registered_formats, source_type, field, cast, unmarked_header|
    file = normalize(file, :read)
    TSVTasks.file!(file)
    opts = TSVTasks.open_options(type: type, source_type: source_type, key_field: key_field, fields: fields,
      sep: sep, sep2: sep2, header_hash: header_hash, merge: merge, one2one: one2one, field: field, cast: cast, unmarked_header: unmarked_header)
    facts = TSVTasks.header_facts(file, opts)
    table = TSVTasks.open_table(file, opts, facts: facts, inspect_only: true, schema_only: schema_only)
    source_kind, = TSVTasks.effective_types(facts, opts)
    keys = schema_only ? nil : table.keys.length
    value_fields = table.fields || []
    result = {key_field: table.key_field, fields: value_fields, type: table.type, cast: table.cast,
      namespace: table.namespace, identifiers: table.identifiers, declared_type: facts[:annotation_type],
      source_type: facts[:csv] ? nil : source_kind, physical_key_field: facts[:key_field], physical_value_fields: facts[:value_fields],
      counts_computed: !schema_only, source_rows: keys, unique_keys: keys,
      physical_input_records: nil, entity_field_candidates: value_fields.select { |name| Entity.formats.include?(name) }}
    result[:key_entity_format] = table.key_field if Entity.formats.include?(table.key_field)
    result[:entity_formats] = [table.key_field, *value_fields].filter_map do |label|
      mod = Entity.formats[label]
      [label, mod.name] if mod && mod.name
    end.to_h
    result[:counts_note] = 'unique_keys (legacy source_rows) counts materialized keys; physical_input_records counts physical records, not necessarily distinct scientific observations.'
    unless schema_only
      preview = table.with_unnamed do
        table.keys.first(3).map { |key| {key: key, value: table[key]} }
      end
      begin
        result[:preview] = preview if JSON.generate(preview).bytesize <= 2000
      rescue JSON::GeneratorError
        # A non-JSON numeric value must not prevent schema inspection.
      end
    end
    ambiguity = TSVTasks.single_ambiguity(facts, opts)
    result[:schema_ambiguity] = ambiguity if ambiguity
    result.merge!(TSVTasks.record_profile(file, facts)) unless schema_only
    result[:registered_entity_formats] = Entity.formats.keys if registered_formats
    result
  end
  export :tsv_info

  desc 'Normalize, project or subset a TSV/CSV source and return a native Scout TSV product. Missing requested keys are omitted; use tsv_lookup only for explicit lookup diagnostics. Omitted or empty keys mean all.'
  input :file, :file, 'TSV or CSV source (never modified)', nil, required: true
  input :keys, :array, 'Exact keys to retain, empty means all', []
  input :key_field, :string, 'Source column to index by (does not rename)', nil
  input :fields, :array, 'Select value fields', nil
  input :type, :string, 'Result type: single, list, flat or double; omit to preserve the interpreted source type', nil
  input :sep, :string, 'Column separator (comma selects CSV); omit for native defaults', nil
  input :sep2, :string, 'Multi-value separator; omit for native defaults', nil
  input :header_hash, :string, 'Header marker; omit for native #', nil
  input :cast, :string, 'Cast parsed values: to_i or to_f', nil
  input :select, :string, 'Scout selection option', nil
  input :grep, :string, 'Regex on the interpreted key and projected value fields, after rekeying/projection; not raw lines. Include the field to be matched. No match returns a header-only TSV', nil
  input :merge, :select, 'Duplicate-key merge: true, false, concat; omit for native policy', nil, select_options: %w(true false concat)
  input :one2one, :boolean, 'Use Scout one2one behavior; omit for native policy', nil
  input :field, :string, 'Convenience single-field selection; do not combine with fields', nil
  input :identifiers, :file, 'Identifier mapping path metadata (recorded only; not opened by this task)', nil
  input :namespace, :string, 'Output TSV namespace metadata', nil
  input :new_key_field, :string, 'Output label for the key column (renames the header, never the keys)', nil
  input :rename_fields, :array, 'Output labels for the value fields, in order', nil
  input :persist, :boolean, 'Use native parser persistence for large TSVs (not CSV)', false
  input :source_type, :string, 'Override physical TSV interpretation (e.g. list for wrongly declared single)', nil
  input :unmarked_header, :boolean, 'Use first ordinary TSV line as column header', false
  extension :tsv
  task tsv_read: :string do |file, keys, key_field, fields, type, sep, sep2, header_hash, cast, select, grep, merge, one2one, field, identifiers, namespace, new_key_field, rename_fields, persist, source_type, unmarked_header|
    file = normalize(file, :read)
    TSVTasks.file!(file)
    opts = TSVTasks.open_options(type: type, source_type: source_type, key_field: key_field, fields: fields, sep: sep,
      sep2: sep2, header_hash: header_hash, merge: merge, one2one: one2one, field: field, cast: cast, unmarked_header: unmarked_header)
    facts = TSVTasks.header_facts(file, opts)
    if persist
      raise ParameterException, 'Native TSV parser persistence is not supported for CSV' if sep == ','
      opts[:persist] = true
      opts[:persist_engine] = 'HDB'
      opts[:persist_path] = File.join(self.files_dir, 'source.hdb')
    end
    table = TSVTasks.open_table(file, opts, facts: facts)
    table = table.select(select) unless TSVTasks.optional(select)
    unless TSVTasks.optional(grep)
      # Native select accepts a regexp against keys and values. Avoid raw
      # line grep before TSV header parsing or before CSV unquoting.
      begin
        pattern = Regexp.new(grep.to_s)
      rescue RegexpError => e
        raise ParameterException, "Invalid grep pattern: #{e.message}"
      end
      table = table.select(pattern)
    end
    wanted = Array(keys).map(&:to_s)
    selected = wanted.empty? ? nil : wanted.uniq.select { |key| table.key?(key) }.sort
    TSVTasks.rename_metadata!(table, key_name: new_key_field, field_names: rename_fields, namespace: namespace, identifiers: identifiers)
    source_kind, result_kind = TSVTasks.effective_types(facts, opts)
    check_values = sep == ',' || facts[:sep] != "\t" || facts[:sep2] != '|' || source_kind != result_kind
    TSVTasks.canonical_render(table, keys: selected, check_values: check_values)
  end
  export :tsv_read

  desc 'Inspect exact requested keys in request order. Returns JSON lookup records including found, value and missing_keys, NOT a TSV. For a reusable native table subset use tsv_read with keys and fields.'
  input :file, :file, 'Prepared Scout TSV file', nil, required: true
  input :keys, :array, 'Keys to fetch', [], required: true
  input :key_field, :string, 'Source column to index by', nil
  input :fields, :array, 'Select fields', nil
  input :type, :string, 'Result TSV type; omit to preserve the interpreted source type', nil
  input :cast, :string, 'to_i or to_f', nil
  input :column, :string, 'Value field name, actual key label, or alias key; prefix @ to select a value field literally named key', nil
  input :merge, :select, 'Duplicate-key merge: true, false, concat; omit for native policy', nil, select_options: %w(true false concat)
  input :one2one, :boolean, 'Use Scout one2one behavior; omit for native policy', nil
  input :field, :string, 'Convenience single-field selection; do not combine with fields or column', nil
  input :source_type, :string, 'Override physical TSV interpretation', nil
  task tsv_lookup: :json do |file, keys, key_field, fields, type, cast, column, merge, one2one, field, source_type|
    file = normalize(file, :read)
    TSVTasks.file!(file)
    requested_keys = TSVTasks.bounded_keys(keys)
    raise ParameterException, 'field and column cannot both be used' unless TSVTasks.optional(field) || TSVTasks.optional(column)
    opts = TSVTasks.open_options(type: type, source_type: source_type, key_field: key_field, fields: fields, merge: merge,
      one2one: one2one, field: field, cast: cast)
    table = TSVTasks.open_table(file, opts)
    selected = TSVTasks.optional(column) ? nil : column.to_s
    index = TSVTasks.resolve_optional_field(table, selected)
    raise ParameterException, 'Named-column queries are unsupported for flat TSVs' if index.is_a?(Integer) && table.type.to_sym == :flat
    queries = requested_keys.map do |key|
      found = table.key?(key)
      value = if !found then nil
              elsif index == :key then key
              elsif index.nil? then table[key]
              else table.type.to_sym == :single ? table[key] : (table.type.to_sym == :list ? [table[key][index]] : (table.type.to_sym == :double ? table[key][index] : nil))
              end
      {key: key, found: found, value: value}
    end
    {key_field: table.key_field, fields: table.fields || [], type: table.type, column: selected,
     count: queries.count { |q| q[:found] }, requested_count: queries.size,
     queries: queries, missing_keys: queries.reject { |q| q[:found] }.map { |q| q[:key] }}
  end
  export :tsv_lookup

  input :file, :file, 'TSV file path', nil, required: true
  input :key, :string, 'Existing key', nil, required: true
  input :field, :string, 'Field for scalar edit; omit for row replacement', nil
  input :value, :text, 'Replacement value', nil
  input :row, :json, 'Full row JSON replacement', nil, nofile: true
  input :type, :string, 'Expected existing TSV type (assertion only; does not reinterpret)', nil
  extension :tsv
  task tsv_edit: :string do |file, key, field, value, row, type|
    AgentSuiteFileMutation.synchronize do
      TSVTasks.type!(type)
      file = normalize(file, :read)
      TSVTasks.file!(file)
      normalize(file, :write)
      row = nil if row == ''
      raise ParameterException, 'specify either row or field/value, not both' if row && field
      raise ParameterException, 'provide a row or both field and value' if !row && (!field || value.nil?)
      TSVTasks.reject_csv_mutation!(file)
      facts = TSVTasks.header_facts(file, {})
      records = TSVTasks.assert_editable!(file, facts, type)
      table = TSVTasks.open_table(file, {persist: false}, facts: facts)
      if records != table.keys.length
        raise ParameterException, 'tsv_edit refuses duplicate or collapsed source records; normalize with tsv_read first'
      end
      kind = table.type.to_sym
      raise ParameterException, "Unknown TSV key: #{key}" unless table.key?(key.to_s)
      names = Array(table.fields).map(&:to_s)
      if row
        table[key.to_s] = TSVTasks.validate_row(kind, TSVTasks.json_row(row), names.length)
      else
        raise ParameterException, 'Named-field edit is unsafe for flat TSV' if kind == :flat
        idx = names.index(field.to_s)
        raise ParameterException, "Unknown TSV field: #{field}" if idx.nil?
        raise ParameterException, 'replacement value cannot contain tabs/newlines' if value.to_s.match?(/[\t\r\n]/)
        case kind
        when :single
          raise ParameterException, 'single TSV requires exactly one value field' unless names.length == 1 && idx.zero?
          table[key.to_s] = value.to_s
        when :list
          current = table[key.to_s]
          raise ParameterException, 'malformed list row' unless current.is_a?(Array) && current.length == names.length
          updated = current.dup; updated[idx] = value.to_s; table[key.to_s] = updated
        when :double
          current = table[key.to_s]
          raise ParameterException, 'malformed double row' unless current.is_a?(Array) && current.length == names.length && current.all? { |cell| cell.is_a?(Array) }
          updated = TSVTasks.copy(current); updated[idx] = value.to_s.empty? ? [] : value.to_s.split('|', -1); table[key.to_s] = updated
        end
      end
      text = TSVTasks.canonical_render(table, check_values: false)
      # Mutations are authorized BEFORE the source is opened for rewrite.
      normalize(file, :write)
      TSVTasks.replace_source!(file, text)
      text
    end
  end

  # tsv_edit mutates its source on every call, so it must run live on
  # every call. A plain `export` dispatches through the job store with
  # content-keyed file inputs: an identical re-request arriving after the
  # source was externally restored to the previous bytes REPLAYS the done
  # job — skipping the write while the receipt still reports the stored
  # success. `export_exec` runs the job in-process on each call, without
  # persisting a Step (the same live contract `write`, `patch` and
  # `precise_edit` have): no persisted job record or `refresh` for new
  # calls, and `return_path` yields a temporary file rather than a job
  # path. Every other Workspace mutation is already export_exec; tsv_edit
  # was the single inconsistent one.
  export_exec :tsv_edit

  input :left, :file, 'Left TSV', nil, required: true
  input :right, :file, 'Right TSV', nil, required: true
  input :strategy, :string, 'replace or zip', 'replace'
  extension :tsv
  task tsv_merge: :string do |left, right, strategy|
    left = normalize(left, :read); right = normalize(right, :read)
    TSVTasks.file!(left); TSVTasks.file!(right)
    raise ParameterException, 'strategy must be replace or zip' unless %w[replace zip].include?(strategy.to_s)
    l = TSVTasks.open_table(left); r = TSVTasks.open_table(right)
    %i[key_field fields type].each { |attr| raise ParameterException, "TSV #{attr} conflict" unless l.public_send(attr) == r.public_send(attr) }
    metadata = %i[namespace identifiers serializer entity_options]
    conflicts = metadata.select { |name| l.public_send(name) != r.public_send(name) }
    raise ParameterException, "TSV annotation metadata conflict: #{conflicts.join(', ')}" unless conflicts.empty?
    raise ParameterException, 'zip is supported only for double TSVs' if strategy.to_s == 'zip' && l.type.to_sym != :double
    l.with_unnamed do
      r.with_unnamed do
        r.each do |key, value|
          if strategy.to_s == 'replace'
            l[key] = value
          else
            l.zip_new(key, value)
          end
        end
      end
    end
    TSVTasks.canonical_render(l)
  end
  export :tsv_merge

  input :source, :file, 'Source TSV', nil, required: true
  input :other, :file, 'Right TSV', nil, required: true
  input :match_key, :string, 'Source key or field', nil, required: true
  input :other_key, :string, 'Right key or field', nil, required: true
  input :fields, :array, 'Right-side value fields (default non-key fields)', nil
  input :one2one, :boolean, 'Use Scout one-to-one pairing when interpreting matched values', true
  extension :tsv
  task tsv_attach: :string do |source, other, match_key, other_key, fields, one2one|
    source = normalize(source, :read); other = normalize(other, :read)
    TSVTasks.file!(source); TSVTasks.file!(other)
    src = TSVTasks.open_table(source); rhs = TSVTasks.open_table(other)
    raise ParameterException, 'flat TSVs cannot be attached' if [src, rhs].any? { |table| table.type.to_sym == :flat }
    sp = src.identify_field(match_key.to_s); rp = rhs.identify_field(other_key.to_s)
    raise ParameterException, "Unknown source match field: #{match_key}" if sp.nil?
    raise ParameterException, "Unknown right match field: #{other_key}" if rp.nil?
    source_name = sp == :key ? src.key_field : src.fields[sp]
    right_name = rp == :key ? rhs.key_field : rhs.fields[rp]
    raise ParameterException, 'right value matching requires list/double TSV' if rp != :key && %i[single flat].include?(rhs.type.to_sym)
    chosen = TSVTasks.optional(fields) ? (rhs.fields || []).map(&:to_s) - [right_name.to_s] : Array(fields).map(&:to_s)
    raise ParameterException, 'No right fields selected' if chosen.empty?
    chosen.each { |name| raise ParameterException, "Unknown right field: #{name}" if rhs.identify_field(name).nil? || rhs.identify_field(name) == :key }
    collisions = chosen & Array(src.fields).map(&:to_s)
    raise ParameterException, "Attached fields conflict with source fields: #{collisions.join(', ')}" unless collisions.empty?
    matches = rp == :key ? rhs.keys : rhs.values.flat_map { |record| value = record[rp]; value.is_a?(Array) ? value : [value] }
    raise ParameterException, 'Repeated right-side match values are unsupported' unless matches.compact.uniq.length == matches.compact.length
    reordered = rhs.reorder(other_key.to_s, chosen, one2one: one2one, type: :double)
    reordered.key_field = source_name
    result = TSV.attach(src, reordered, match_key: source_name, other_key: :key, fields: chosen,
      one2one: one2one, complete: false, insitu: false)
    TSVTasks.canonical_render(result)
  end
  export :tsv_attach

  input :file, :file, 'TSV file', nil, required: true
  input :field, :string, 'Key or value field', nil, required: true
  input :target_format, :string, 'Target identifier format', nil, required: true
  input :identifiers, :file, 'Identifier mapping TSV (this path IS opened)', nil, required: true
  input :type, :string, 'Result TSV type; omit to preserve the interpreted source type', nil
  input :key_field, :string, 'Key-field override', nil
  input :fields, :array, 'Value-field selection', nil
  input :one2one, :boolean, 'Use Scout one-to-one pairing when interpreting matched values', false
  input :source_type, :string, 'Override physical TSV interpretation', nil
  extension :tsv
  task tsv_translate: :string do |file, field, target_format, identifiers, type, key_field, fields, one2one, source_type|
    TSVTasks.type!(type)
    file = normalize(file, :read)
    identifiers = normalize(identifiers, :read)
    TSVTasks.file!(file); TSVTasks.file!(identifiers)
    opts = TSVTasks.open_options(type: type, source_type: source_type, key_field: key_field, fields: fields)
    table = TSVTasks.open_table(file, opts)
    translated = TSV.translate(table, field.to_s, target_format.to_s,
      identifiers: identifiers, one2one: one2one, persist_index: false)
    TSVTasks.canonical_render(translated)
  end
  export :tsv_translate

  desc 'Return one sorted page as a native Scout TSV, preserving the table schema and ordered rows. Default page_size is 500; use tsv_info for total key count and pass an explicit size for the whole table.'
  input :file, :file, 'Prepared Scout TSV file', nil, required: true
  input :column, :string, 'Value field name, the exact current key field label, or the reserved alias "key" (default); prefix with @ to select a value field literally named "key"', 'key'
  input :direction, :select, 'Sort direction', 'ascending', select_options: %w[ascending descending]
  input :page, :integer, '1-based page number', 1
  input :page_size, :integer, "Rows per page; omitted uses the bounded default #{TSVTasks::DEFAULT_SORT_PAGE}. Pass an explicit size at least as large as the key count for the whole table.", nil
  input :cast, :select, 'Cast sort values numerically', nil, select_options: %w[to_i to_f]
  extension :tsv
  task tsv_sort: :string do |file, column, direction, page, page_size, cast|
    file = normalize(file, :read)
    TSVTasks.file!(file)
    raise ParameterException, 'direction must be ascending or descending' unless %w[ascending descending].include?(direction.to_s)
    raise ParameterException, 'page must be a positive integer' unless page.to_i.positive?
    raise ParameterException, 'page_size must be a positive integer' unless TSVTasks.optional(page_size) || page_size.to_i.positive?
    TSVTasks.cast!(cast)

    table = TSVTasks.open_table(file)
    selected = column.to_s
    resolved = if selected.empty?
                 :key
               else
                 TSVTasks.resolve_field(table, selected)
               end
    # Pass the RESOLVED field to TSV#page, never the caller's string. The
    # string form relies on page()'s internal coercion: a value field named
    # "key" (selected via @key) would be coerced to the :key alias and sort by
    # the row key — or crash traverse (fields["key"] on an Array) on
    # scout-gear 10.13.1. resolve_field yields :key or a value-field index.
    sort_field = resolved
    raise ParameterException, 'Sorting by named columns is unsupported for flat TSVs' if sort_field != :key && table.type.to_sym == :flat

    sorter = if !TSVTasks.optional(cast) && sort_field != :key
               proc do |_key, value|
                 # TSV#sort_by supplies the selected cell, which may be nested
                 # or multi-valued for list/double rows. Match TSV's ordinary
                 # field sort semantics by comparing the first value only.
                 value = value.first while value.is_a?(Array)
                 value.nil? ? 0 : value.public_send(cast.to_sym)
               end
             end
    per_page = TSVTasks.optional(page_size) ? TSVTasks::DEFAULT_SORT_PAGE : page_size.to_i
    page_keys = table.page(page.to_i, per_page, sort_field, true, direction.to_s == 'descending', &sorter) || []
    TSVTasks.canonical_render(table, keys: page_keys)
  end
  export :tsv_sort
  end # TASKS
end
