require_relative 'collections'
require_relative 'tsv_tasks'

module Semantics
  module Collections
    module_function

    def map_source(name)
      type = qualified_type!(name)
      ref = source(named_path(name, 'map'))
      identity = Entity::List.tsv_identity(ref['path'], kind: :map)
      facts = SemanticsTSV::TSVTasks.header_facts(ref['path'], {})
      unless identity && identity['entity_type'] == type && identity['format'] == facts[:key_field]
        raise ParameterException, "Map #{name} has no matching stored entity identity"
      end
      ref
    end

    def map_info(name, offset, limit)
      unless Integer === offset && offset >= 0 && Integer === limit && (0..100).include?(limit)
        raise ParameterException, 'offset must be nonnegative and limit between 0 and 100'
      end
      ref = map_source(name)
      path = ref['path']
      meta = Entity::List.tsv_identity(path, kind: :map)
      table = SemanticsTSV::TSVTasks.open_table(path)
      keys = table.keys
      preview = table.with_unnamed do
        (keys.slice(offset, limit) || []).map { |key| {'key' => key, 'value' => table[key]} }
      end
      result = meta.merge('name' => name, 'path' => present(path), 'count' => keys.size,
        'fields' => table.fields || [], 'type' => table.type, 'offset' => offset,
        'next_offset' => (limit > 0 && offset + limit < keys.size ? offset + limit : nil))
      begin
        result['preview'] = preview if JSON.generate(preview).bytesize <= 8000
      rescue JSON::GeneratorError
        # Keep schema and counts available even for a non-JSON numeric cell.
      end
      checked_source(ref)
      result
    end

    def collection_source(name, kind)
      case kind
      when 'list' then list_source(name)
      when 'map' then map_source(name)
      else raise ParameterException, 'kind must be list or map'
      end
    end

    # These are working names, not native jobs. Never clean a producing Step
    # or edit a Research evidence object. The cooperative lock also covers
    # ordinary Workspace mutations; external writers are not locked.
    def manage(kind, operation, name, destination)
      unless %w[rename copy remove replace].include?(operation)
        raise ParameterException, 'operation must be rename, copy, remove or replace'
      end
      if operation == 'remove'
        raise ParameterException, 'remove does not take destination' unless optional(destination)
      elsif optional(destination) || destination == name
        raise ParameterException, 'Supply a distinct qualified destination name'
      end
      AgentSuiteFileMutation.synchronize do
        ref = collection_source(name, kind)
        input = checked_source(ref)
        if operation == 'remove'
          named_path(name, kind, :write)
          File.unlink(input)
          return {'operation' => operation, 'kind' => kind, 'name' => name, 'removed' => true}
        end
        type = qualified_type!(name)
        raise ParameterException, 'Destination must have the same registered entity type' unless qualified_type!(destination) == type
        target = named_path(destination, kind, :write)
        named_path(name, kind, :write) if operation == 'rename'
        replace = operation == 'replace'
        collection_source(destination, kind) if replace # explicit replacement requires an existing valid target
        Entity::List.publish(target, replace: replace) do |candidate|
          FileUtils.copy_file(checked_source(ref), candidate)
          checked_source(ref)
        end
        # A rename is copy-then-remove: no temporary shared writable inode,
        # and a failed removal leaves the original and the complete copy.
        if operation == 'rename'
          named_path(name, kind, :write)
          File.unlink(checked_source(ref))
        end
        {'operation' => operation, 'kind' => kind, 'name' => name,
         'destination' => destination, 'path' => present(target), 'sha256' => ref['sha256']}
      end
    end

    # Restrict a native table on its key, projecting only the requested value
    # fields. The list is an explicit identity/context for a plain source TSV;
    # never silently translate formats or override a stored typed identity.
    def restrict(name, list, file, map, fields)
      type = qualified_type!(name)
      raise ParameterException, 'Choose exactly one of file or map' if optional(file) == optional(map)
      ref = list_source(list)
      raise ParameterException, 'Output map must have the list entity type' unless type == Entity::List.new(ref['path']).entity_type
      if !fields.nil? && (!(Array === fields) || fields.empty? || fields.uniq != fields)
        raise ParameterException, 'fields must be a nonempty array of unique value-field names when supplied'
      end
      spec = {'operation' => 'restrict', 'source' => (optional(map) ? source(file) : map_source(map)),
              'list' => ref, 'fields' => fields}
      publish(spec, name, 'map')
    end

    def compute_restriction(job, spec)
      list = Entity::List.new(checked_source(spec.fetch('list')))
      path = checked_source(spec.fetch('source'))
      tools = SemanticsTSV::TSVTasks
      opts = tools.open_options(fields: spec['fields'])
      table = tools.open_table(path, opts)
      if spec['fields'] && Array(table.fields).map(&:to_s) != spec['fields']
        raise ParameterException, 'Requested value fields do not match the native TSV projection'
      end
      unless table.key_field.to_s == list.format
        raise ParameterException, "TSV key format #{table.key_field.inspect} differs from list format #{list.format.inspect}; translate or rekey explicitly"
      end
      meta = Entity::List.tsv_identity(path)
      if meta.nil?
        # Ordinary TSVs do not declare a contextual entity role. The list
        # supplies it explicitly; the header supplies the identifier format.
        annotations = {}
        mod = Entity::List.entity_module(list.entity_type)
        if !optional(table.namespace) && mod.annotations.map(&:to_s).include?('namespace')
          annotations['namespace'] = table.namespace.to_s
        end
        meta = Entity::List.identity(list.entity_type, format: table.key_field, annotations: annotations)
      elsif table.namespace && meta['annotations']['namespace'] && table.namespace.to_s != meta['annotations']['namespace'].to_s
        raise ParameterException, 'Native TSV namespace disagrees with stored collection identity'
      end
      unless meta == list.metadata
        raise ParameterException, "Incompatible map and list identities: map=#{JSON.generate(meta)}, list=#{JSON.generate(list.metadata)}"
      end
      # Iterate the file-backed set; never send its members through the model.
      # Native TSV materialization and serialization are unchanged. Only the
      # matching keys are accumulated, not an additional full copy of the list.
      keys = list.each_id.select { |id| table.key?(id) }
      rendered = tools.canonical_render(table, keys: keys)
      unless rendered.start_with?('#:') && rendered.include?("\n")
        raise ScoutException, 'Native TSV rendering did not include its preamble'
      end
      # Preserve native header annotations, including casts/namespace/type.
      text = rendered.sub(/\A(#:[^\n]*\n)/) { |header| header + Entity::List::MAP_METADATA + JSON.generate(list.metadata) + "\n" }
      filename = 'map.tsv'
      Entity::List.publish(job.file(filename).to_s, replace: true) { |candidate| File.binwrite(candidate, text) }
      preview = table.with_unnamed { keys.first(5).map { |key| {'key' => key, 'value' => table[key]} } }
      response = list.metadata.merge('kind' => 'entity_map', 'count' => keys.size,
        'missing_keys_count' => list.count - keys.size, 'fields' => table.fields || [],
        'type' => table.type, 'file' => filename)
      begin
        response['preview'] = preview if JSON.generate(preview).bytesize <= 2000
      rescue JSON::GeneratorError
      end
      response
    end
  end
end
