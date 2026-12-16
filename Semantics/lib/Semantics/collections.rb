require 'scout/entity/list'
require 'json'
require 'digest'
require 'fileutils'
require_relative '../../../lib/agent_suite/file_mutation'

module Semantics
  # Tool-facing adapter. The scientific object/algorithms live in scout-gear;
  # only this boundary knows about an agent project and its sandbox grants.
  module Collections
    module_function

    def root
      File.realpath(Dir.pwd)
    end

    def present(path)
      path = File.expand_path(path.to_s)
      path.start_with?(root + '/') ? path.delete_prefix(root + '/') : path
    end

    def optional(value)
      value.nil? || value == ''
    end

    def json(value, kind)
      value = kind.new if optional(value)
      value = JSON.parse(value) if String === value
      raise ParameterException, "Expected JSON #{kind}" unless kind === value
      value
    rescue JSON::ParserError => e
      raise ParameterException, "Invalid JSON: #{e.message}"
    end

    def authorize(path, mode)
      decision = LLM::Sandbox.authorize_path(path.to_s, root: root,
        writable_paths: LLM::Sandbox.writable_grants(scope: 'Semantics'),
        read_paths: LLM::Sandbox.readable_grants(scope: 'Semantics'), mode: mode, base_path: root)
      unless decision.allowed
        raise ParameterException, "Path #{path.inspect} is not #{mode} authorized (#{decision.reason})"
      end
      decision.canonical_path
    end

    def named_path(name, kind = 'list', mode = :read)
      raise ParameterException, 'Collection kind must be list or map' unless %w[list map].include?(kind)
      # No path-map fallback or arbitrary writable external namespace. A name
      # always addresses this project's own collection. Reject symlink aliases.
      path = Entity::List.path(File.join(root, 'var', "entity_#{kind}"), name)
      prefix = root
      path.delete_prefix(root + '/').split('/').each do |part|
        prefix = File.join(prefix, part)
        raise ParameterException, "Symlink in collection path #{present(prefix)}" if File.symlink?(prefix)
      end
      authorized = authorize(path, mode)
      raise ParameterException, 'Collection must be inside the current project' unless authorized == path
      path
    end

    def source(path)
      path = authorize(path, :read)
      raise ParameterException, "Source is not a regular file: #{present(path)}" unless File.file?(path)
      {'path' => path, 'sha256' => Digest::SHA256.file(path).hexdigest}
    end

    def qualified_type!(name)
      type, = Entity::List.address!(name)
      begin
        Entity::List.entity_module(type)
      rescue ParameterException
        known = EntityQuery.entity_modules.map(&:name).sort
        raise ParameterException, "Unknown registered entity type #{type.inspect}. Registered types: #{known.join(', ')}. Use list_entities; names are QualifiedEntityType/name."
      end
      type
    end

    def list_source(name)
      type = qualified_type!(name)
      ref = source(named_path(name))
      list = Entity::List.new(ref['path'])
      raise ParameterException, 'Name does not match stored entity type' unless type == list.entity_type
      ref
    end

    def checked_source(ref)
      current = source(ref.fetch('path'))
      raise ParameterException, "Input changed: #{present(current['path'])}" unless current == ref
      current['path']
    end

    def list_info(name, offset = 0, limit = 20)
      ref = list_source(name)
      Entity::List.new(ref['path']).info(offset: offset, limit: limit).merge('name' => name, 'path' => present(ref['path']))
    end

    def catalog(prefix, offset, limit, kind = 'list')
      unless Integer === offset && offset >= 0 && Integer === limit && (1..200).include?(limit)
        raise ParameterException, 'offset must be nonnegative and limit between 1 and 200'
      end
      base = File.join(root, 'var', "entity_#{kind}")
      # Check the directory itself before globbing; do not enumerate a symlinked external store.
      named_path('CollectionProbe/catalog-check', kind)
      return {names: [], count: 0, next_offset: nil} unless File.directory?(base)
      names = Dir.glob(File.join(base, '**', '*.tsv')).filter_map do |path|
        name = path.delete_prefix(base + '/').delete_suffix('.tsv')
        next unless optional(prefix) || name.start_with?(prefix)
        begin
          named_path(name, kind)
          name if File.file?(path)
        rescue ParameterException
          nil
        end
      end.sort
      {names: names.slice(offset, limit) || [], count: names.size,
       next_offset: (offset + limit < names.size ? offset + limit : nil)}
    end

    def create(name, entities, file, field, where, source_type, format, entity_options, map = nil)
      type = qualified_type!(name)
      options = json(entity_options, Hash)
      predicates = json(where, Array)
      # nil means omitted; [] is an intentionally empty scientific set.
      sources = [!entities.nil?, !optional(file), !optional(map)].count(true)
      raise ParameterException, 'Choose exactly one of entities, file or map' unless sources == 1
      if !optional(file) || !optional(map)
        ref = optional(map) ? source(file) : map_source(map)
        spec = {'operation' => 'extract', 'type' => type, 'source' => ref,
                'field' => (optional(field) ? ':key' : field), 'where' => predicates,
                'source_type' => (optional(source_type) ? nil : source_type), 'format' => (optional(format) ? nil : format), 'annotations' => options}
      else
        raise ParameterException, 'entities must be an array, possibly empty' unless Array === entities
        raise ParameterException, 'TSV options require file or map' if !optional(field) || predicates.any? || !optional(source_type)
        spec = {'operation' => 'create', 'type' => type, 'entities' => entities,
                'format' => (optional(format) ? nil : format), 'annotations' => options}
      end
      publish(spec, name, 'list')
    end

    def combine(name, left, right, operation)
      raise ParameterException, 'Choose union, intersection or difference' unless Entity::List::OPERATIONS.include?(operation)
      spec = {'operation' => operation, 'left' => list_source(left), 'right' => list_source(right)}
      publish(spec, name, 'list')
    end

    def property_spec(entity_type, entity, list, property, arguments)
      if optional(list)
        raise ParameterException, 'Supply entity_type and entity, or list' if optional(entity_type) || optional(entity)
        mod, prop = EntityQuery.resolve_property!(entity_type, property)
        receiver = {'entity_type' => mod.name, 'entity' => entity}
      else
        raise ParameterException, 'Choose list or entity_type/entity, not both' unless optional(entity_type) && optional(entity)
        ref = list_source(list)
        mod, prop = EntityQuery.resolve_property!(Entity::List.new(ref['path']).entity_type, property)
        receiver = {'entity_type' => mod.name, 'list' => ref}
      end
      args = json(arguments, Hash)
      # output_dir is owned by the producing job, not the model.
      raise ParameterException, 'output_dir is supplied by the property job' if args.key?('output_dir') || args.key?(:output_dir)
      receiver.merge('property' => prop.to_s, 'arguments' => args)
    end

    def property_list(name, entity_type, entity, list, property, arguments, format, entity_options, recompute)
      type = qualified_type!(name)
      spec = property_spec(entity_type, entity, list, property, arguments).merge(
        'operation' => 'property_list', 'type' => type, 'format' => (optional(format) ? nil : format),
        'annotations' => json(entity_options, Hash))
      publish(spec, name, 'list', recompute: recompute)
    end

    def evaluate(list, property, arguments, mode, map, field, recompute)
      raise ParameterException, 'mode must be members or collection' unless %w[members collection].include?(mode)
      spec = property_spec(nil, nil, list, property, arguments).merge('operation' => 'evaluate', 'mode' => mode)
      if !optional(map)
        raise ParameterException, 'A map requires members mode' unless mode == 'members'
        type, = Entity::List.address!(map)
        raise ParameterException, 'Map name must have the receiver entity type' unless type == spec['entity_type']
        spec['operation'] = 'map'
        spec['field'] = optional(field) ? property : field
        return publish(spec, map, 'map', recompute: recompute)
      end
      raise ParameterException, 'field requires map' unless optional(field)
      _, receipt = produce(spec, recompute: recompute)
      receipt
    end

    # Live naming is intentionally separate from persisted computation. The
    # private task produces the exact artifact plus an ordinary native .info.
    # The source byte digests are native inputs, not an alternative job log.
    def produce(spec, recompute: false)
      spec = spec.merge('project' => root)
      job = Semantics.job(:entity_collection_product, spec: JSON.generate(spec))
      job.clean if recompute && job.done?
      job.produce
      job.join
      unless job.done? && !job.error?
        error = job.exception
        raise error if Exception === error
        raise ScoutException, "Collection computation did not complete: #{error || job.short_path}"
      end
      Chat.allow_read_job(job)
      response = JSON.parse(File.read(job.path.to_s))
      path = job.file(response.fetch('file')).to_s
      raise ScoutException, 'Collection job artifact missing' unless File.file?(path)
      %w[source left right list].filter_map { |k| spec[k] }.each { |ref| checked_source(ref) }
      receipt = response.reject { |key, _| key == 'file' }.merge(
        'artifact' => present(path), 'job' => job.short_path.to_s, 'job_result' => present(job.path))
      [path, receipt]
    end

    def publish(spec, name, kind, recompute: false)
      type = qualified_type!(name)
      target = named_path(name, kind, :write)
      if File.exist?(target)
        raise ParameterException, "Collection #{name} already exists; choose a fresh name or use entity_collection_manage to replace it explicitly"
      end
      path, receipt = produce(spec, recompute: recompute)
      identity = kind == 'list' ? Entity::List.new(path).metadata : Entity::List.tsv_identity(path, kind: :map)
      raise ParameterException, 'Output type does not match name' unless identity && identity['entity_type'] == type
      AgentSuiteFileMutation.synchronize do
        target = named_path(name, kind, :write) # recheck immediately before publication
        refs = %w[source left right list].filter_map { |key| spec[key] }
        refs.each { |ref| checked_source(ref) }
        Entity::List.publish(target) do |candidate|
          FileUtils.copy_file(path, candidate)
          refs.each { |ref| checked_source(ref) }
        end
      end
      receipt.merge('name' => name, 'path' => present(target))
    end

    # Private task body. Source identities are checked both before and after
    # processing, so an input edited while the job runs is not published.
    def compute(job, spec)
      raise ParameterException, 'Collection job must execute in its original project' unless spec['project'] == root
      refs = %w[source left right list].filter_map { |k| spec[k] }
      refs.each { |ref| checked_source(ref) }
      filename = 'list.tsv'
      target = job.file(filename).to_s
      operation = spec.fetch('operation')
      case operation
      when 'create'
        list = Entity::List.write(target, spec.fetch('entities'), type: spec.fetch('type'),
          format: spec['format'], annotations: spec.fetch('annotations'), replace: true)
      when 'extract'
        list = Entity::List.from_tsv(target, checked_source(spec.fetch('source')), field: spec['field'],
          type: spec.fetch('type'), format: spec['format'], annotations: spec.fetch('annotations'),
          where: spec.fetch('where'), source_type: spec['source_type'], replace: true)
      when *Entity::List::OPERATIONS
        left, right = %w[left right].map { |key| Entity::List.new(checked_source(spec.fetch(key))) }
        list = Entity::List.set_operation(target, left, right, operation, replace: true)
      when 'property_list'
        value, = property_value(job, spec)
        list = materialize_result_list(target, value, spec)
      when 'evaluate', 'map'
        response = evaluate_property(job, spec)
      when 'restrict'
        response = compute_restriction(job, spec)
      else
        raise ParameterException, "Unknown collection operation #{operation.inspect}"
      end
      refs.each { |ref| checked_source(ref) }
      if list
        list.info(limit: 10).merge('kind' => 'entity_list', 'file' => filename)
      else
        response
      end
    end

    def receiver(spec)
      mod, prop = EntityQuery.resolve_property!(spec.fetch('entity_type'), spec.fetch('property'))
      if spec['list']
        list = Entity::List.new(checked_source(spec.fetch('list')))
        raise ParameterException, 'List receiver type changed' unless list.entity_type == mod.name
        [list.load, mod, prop, list]
      else
        [mod.setup(spec.fetch('entity').dup), mod, prop, nil]
      end
    end

    def property_value(job, spec)
      object, mod, prop, list = receiver(spec)
      args = EntityQuery.parse_arguments(spec.fetch('arguments'))
      positional, keywords = EntityQuery.prepare_call(job, mod, prop, args)
      value = object.public_send(prop, *positional, **keywords)
      [value, list]
    end

    def materialize_result_list(target, value, spec)
      raise ParameterException, 'Property must return an array of entity identifiers' unless Array === value
      type = spec.fetch('type')
      options = spec.fetch('annotations')
      format = spec['format']
      if value.respond_to?(:base_entity) && (mod = value.base_entity)
        raise ParameterException, "Property returns #{mod.name}, not #{type}" unless mod.name == type
        declared = value.annotation_hash.transform_keys(&:to_s).reject { |_, v| v.nil? }
        options.each do |key, val|
          if declared.key?(key.to_s) && declared[key.to_s] != val
            raise ParameterException, "Output annotation #{key} disagrees with returned entities"
          end
        end
        if format && declared['format'] && format != declared['format']
          raise ParameterException, 'Output format disagrees with returned entities'
        end
        options = declared.merge(options)
      elsif value.any? { |id| id.respond_to?(:base_entity) && id.base_entity }
        raise ParameterException, 'Return a homogeneous annotated array, not individually annotated members'
      end
      # Explicit name type also allows existing properties returning plain
      # strings. No inference from lengths, names, or JSON serialization.
      Entity::List.write(target, value, type: type, format: format, annotations: options, replace: true)
    end

    def evaluate_property(job, spec)
      object, mod, prop, list = receiver(spec)
      args = EntityQuery.parse_arguments(spec.fetch('arguments'))
      positional, keywords = EntityQuery.prepare_call(job, mod, prop, args)
      mode = spec.fetch('mode')
      if mode == 'collection'
        value = object.public_send(prop, *positional, **keywords)
        # A collection-level property is evaluated once; never fall back to
        # scalar evaluations just because a result has a different length.
        result = {'status' => 'done', 'result' => value}
        if value.respond_to?(:base_entity) && (returned = value.base_entity)
          result['result_entity_type'] = returned.name
          result['result_annotations'] = value.annotation_hash
        end
      else
        dispatch = EntityQuery.effective_dispatch(mod, prop)
        ids = list.each_id.to_a
        if %w[array multiple].include?(dispatch)
          records = EntityQuery.align_records(ids, object.public_send(prop, *positional, **keywords))
        else
          records = ids.map do |id|
            scalar = list.annotate(id.dup)
            {entity: id, status: :done, result: scalar.public_send(prop, *positional, **keywords)}
          end
        end
        raise ScoutException, 'Property returned missing member records' unless records.all? { |r| r[:status] == :done }
        result = {'status' => 'done', 'count' => records.size, 'records' => records}
      end
      if spec['operation'] == 'map'
        filename = 'map.tsv'
        field = spec.fetch('field')
        unless String === field && !field.empty? && !field.match?(/[\r\n\t\x00]/) && field != list.format
          raise ParameterException, 'Invalid or duplicate map field name'
        end
        Entity::List.publish(job.file(filename).to_s, replace: true) do |candidate|
          File.open(candidate, 'w:UTF-8') do |out|
            out.write(Entity::List::PREAMBLE + Entity::List::MAP_METADATA + JSON.generate(list.metadata) + "\n##{list.format}\t#{field}\n")
            records.each do |record|
              value = record[:result]
              unless value.nil? || String === value || Integer === value || (Float === value && value.finite?) || value == true || value == false
                raise ParameterException, 'Map requires scalar values; omit map for structured JSON results'
              end
              text = value.nil? ? '' : value.to_s
              raise ParameterException, 'Map values cannot contain tabs, newlines or NUL' if text.match?(/[\r\n\t\x00]/)
              out.write("#{record[:entity]}\t#{text}\n")
            end
          end
        end
        response = {'kind' => 'entity_map', 'entity_type' => list.entity_type, 'format' => list.format,
         'count' => records.size, 'fields' => [field], 'file' => filename}
        preview = records.first(5)
        response['preview'] = preview if JSON.generate(preview).bytesize <= 2000
        response
      else
        filename = 'property.json'
        Entity::List.publish(job.file(filename).to_s, replace: true) do |candidate|
          File.write(candidate, JSON.generate(result))
        end
        receipt = {'kind' => 'property_result', 'mode' => mode, 'count' => list.count, 'file' => filename}
        if mode == 'collection' && Array === value && result['result_entity_type']
          receipt['result_entity_type'] = result['result_entity_type']
          receipt['result_count'] = value.size
          receipt['retain_hint'] = 'Use entity_property_list with the same list and property to retain this collection under a new name.'
        end
        if mode == 'collection' && JSON.generate(result).bytesize <= 2000
          receipt['result'] = result['result']
        elsif mode == 'members'
          preview = records.first(5)
          receipt['preview'] = preview if JSON.generate(preview).bytesize <= 2000
        end
        receipt
      end
    end
  end
end
