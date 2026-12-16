require_relative '../collection_tools'

module Semantics
  # Deliberately not exported: all agent calls use the live, authorized
  # naming/query surface below, which also supplies input content digests.
  input :spec, :text, 'Internal collection operation specification', nil, required: true, nofile: true
  task :entity_collection_product => :json do |spec|
    Collections.compute(self, JSON.parse(spec))
  end

  desc 'List named entity sets in this project. Results are names, not members. Use entity_list_info for bounded inspection.'
  input :prefix, :string, 'Optional name prefix, e.g. AGSTF/', nil, nofile: true
  input :offset, :integer, 'Skip this many names', 0
  input :limit, :integer, 'Maximum names (1-200)', 50
  task :entity_lists => :json do |prefix, offset, limit|
    Collections.catalog(prefix, offset, limit)
  end
  export_exec :entity_lists

  desc 'Create a named entity set from identifiers, a native TSV or a named map. To select rows according to measurements, use where and keep identifier_field at its default :key. Names are QualifiedEntityType/name; discover types using list_entities. Empty sets are valid. For property results use entity_property_list instead of transcribing identifiers.'
  input :name, :string, 'New qualified entity-list name', nil, required: true, nofile: true
  input :entities, :array, 'Small array of identifiers; omit when using file or map', nil, nofile: true
  input :file, :string, 'Native header-marked TSV path; omit when using entities or map', nil, nofile: true
  input :identifier_field, :string, 'Column CONTAINING IDENTIFIERS to retain; defaults to :key. To select by a score use where, not this argument.', nil, nofile: true
  input :where, :json, 'AND predicates, e.g. [{"field":"Score","op":"gt","value":0}]. Use singular value (scalar). present/missing omit value; eq/ne/gt/ge/lt/le: finite JSON number for numeric comparison, nonempty string for exact equality or lexical ordering. Use 0, not "0", for numeric zero. Missing never matches a comparison. Scalar tables only.', nil, nofile: true
  input :source_type, :select, 'Override TSV physical type only if necessary', nil, select_options: %w[single list flat double]
  input :format, :string, 'Identifier format; default is the source field or entity type', nil, nofile: true
  input :entity_options, :json, 'Object of declared collection-wide annotations (e.g. namespace)', nil, nofile: true
  input :map, :string, 'Named entity map instead of file or entities', nil, nofile: true
  input :field, :string, 'Deprecated alias of identifier_field for older calls; do not use for row filtering', nil, nofile: true
  task :entity_list_create => :json do |name, entities, file, identifier_field, where, source_type, format, entity_options, map, field|
    if !Collections.optional(identifier_field) && !Collections.optional(field) && identifier_field != field
      raise ParameterException, 'Use identifier_field or its legacy field alias, not conflicting values'
    end
    chosen = Collections.optional(identifier_field) ? field : identifier_field
    Collections.create(name, entities, file, chosen, where, source_type, format, entity_options, map)
  end
  export_exec :entity_list_create

  desc 'Inspect one named entity set: identity, exact unique count and bounded preview. Does not load the complete set into the model.'
  input :name, :string, 'Qualified entity-list name', nil, required: true, nofile: true
  input :offset, :integer, 'Skip this many members', 0
  input :limit, :integer, 'Maximum preview members (0-500)', 20
  task :entity_list_info => :json do |name, offset, limit|
    Collections.list_info(name, offset, limit)
  end
  export_exec :entity_list_info

  desc 'Compute a named set union, intersection or left-minus-right difference without transcribing members. Operands must have the same entity type, format and annotations. Returns count, preview and retained native artifact.'
  input :name, :string, 'Fresh output list name', nil, required: true, nofile: true
  input :left, :string, 'Left list name', nil, required: true, nofile: true
  input :right, :string, 'Right list name', nil, required: true, nofile: true
  input :operation, :select, 'Set operation (difference is left minus right)', nil, required: true, select_options: %w[union intersection difference]
  task :entity_list_operation => :json do |name, left, right, operation|
    Collections.combine(name, left, right, operation)
  end
  export_exec :entity_list_operation

  desc 'Evaluate a property and retain its returned entity collection directly as a named list, without sending all identifiers to the model. Supply a single entity_type/entity pair OR a named list as receiver. The output name declares the returned type when the property returns plain strings; annotated results are checked and preserved. A list receiver is evaluated once as a collection.'
  input :name, :string, 'Fresh output list name, QualifiedEntityType/name', nil, required: true, nofile: true
  input :entity_type, :string, 'Registered receiver type (omit for named list)', nil, nofile: true
  input :entity, :string, 'Receiver identifier (omit for named list)', nil, nofile: true
  input :list, :string, 'Named receiver list (instead of entity_type/entity)', nil, nofile: true
  input :property, :string, 'Registered property', nil, required: true, nofile: true
  input :property_arguments, :json, 'JSON object of property arguments', nil, nofile: true
  input :format, :string, 'Optional returned identifier format', nil, nofile: true
  input :entity_options, :json, 'Optional returned collection annotations (JSON object)', nil, nofile: true
  input :recompute, :boolean, 'Recompute the native property job (e.g. after changing definitions/data)', false
  task :entity_property_list => :json do |name, entity_type, entity, list, property, arguments, format, entity_options, recompute|
    Collections.property_list(name, entity_type, entity, list, property, arguments, format, entity_options, recompute)
  end
  export_exec :entity_property_list

  desc 'Evaluate a property using a named list as receiver. members mode requests aligned per-entity records; collection mode calls the whole-list property once. Returns a compact receipt for exact JSON results; optionally materialize scalar member results as a native entity map TSV. Use entity_property_list for a returned entity collection.'
  input :list, :string, 'Named receiver list', nil, required: true, nofile: true
  input :property, :string, 'Registered property', nil, required: true, nofile: true
  input :property_arguments, :json, 'JSON object of property arguments', nil, nofile: true
  input :mode, :select, 'members (aligned) or collection (whole list)', 'members', select_options: %w[members collection]
  input :map, :string, 'Optional fresh map name, same entity type as receiver; scalar members only', nil, nofile: true
  input :field, :string, 'Optional map column label (default: property)', nil, nofile: true
  input :recompute, :boolean, 'Recompute the native property job after definition/data changes', false
  task :entity_list_evaluate => :json do |list, property, arguments, mode, map, field, recompute|
    Collections.evaluate(list, property, arguments, mode, map, field, recompute)
  end
  export_exec :entity_list_evaluate

  desc 'List named entity maps in the current project; use entity_map_info for a bounded preview.'
  input :prefix, :string, 'Optional qualified name prefix', nil, nofile: true
  input :offset, :integer, 'Skip this many names', 0
  input :limit, :integer, 'Maximum names (1-200)', 50
  task :entity_maps => :json do |prefix, offset, limit|
    Collections.catalog(prefix, offset, limit, 'map')
  end
  export_exec :entity_maps

  desc 'Inspect one named entity map: typed identity, materialized key count, fields and bounded preview.'
  input :name, :string, 'Qualified entity-map name', nil, required: true, nofile: true
  input :offset, :integer, 'Skip this many keys', 0
  input :limit, :integer, 'Maximum preview keys (0-100)', 10
  task :entity_map_info => :json do |name, offset, limit|
    Collections.map_info(name, offset, limit)
  end
  export_exec :entity_map_info

  desc 'Restrict a native TSV or named map by the exact key membership of a named entity list, optionally projecting value fields. Publish a typed map and return a compact receipt; do not transcribe list members.'
  input :name, :string, 'Fresh output map name, same entity type as list', nil, required: true, nofile: true
  input :list, :string, 'Named list providing keys and identity', nil, required: true, nofile: true
  input :file, :string, 'Native source TSV, or supply map instead', nil, nofile: true
  input :map, :string, 'Named source entity map, or supply file instead', nil, nofile: true
  input :fields, :array, 'Optional nonempty array of value fields to retain; omit for all', nil, nofile: true
  task :entity_map_select => :json do |name, list, file, map, fields|
    Collections.restrict(name, list, file, map, fields)
  end
  export_exec :entity_map_select

  desc 'Manage published working collection names, never producing jobs or retained Research evidence. Copy and rename require a fresh destination; replace explicitly copies to an existing destination; remove deletes only the specified name.'
  input :kind, :select, 'list or map', nil, required: true, select_options: %w[list map]
  input :operation, :select, 'rename, copy, remove or replace', nil, required: true, select_options: %w[rename copy remove replace]
  input :name, :string, 'Existing source name (for remove, the name to delete)', nil, required: true, nofile: true
  input :destination, :string, 'Destination name for copy, rename or replace; omit for remove', nil, nofile: true
  task :entity_collection_manage => :json do |kind, operation, name, destination|
    Collections.manage(kind, operation, name, destination)
  end
  export_exec :entity_collection_manage
end
