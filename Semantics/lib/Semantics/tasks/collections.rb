require_relative '../collections'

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

  desc 'Create an immutable named entity set from identifiers or a native TSV field. Names are QualifiedEntityType/name. Use where for scalar field filters; empty sets are valid. For property results use entity_property_list instead of transcribing identifiers.'
  input :name, :string, 'New qualified entity-list name', nil, required: true, nofile: true
  input :entities, :array, 'Small array of identifiers; omit when using file', nil, nofile: true
  input :file, :string, 'Native header-marked TSV path; omit when using entities', nil, nofile: true
  input :field, :string, 'Exact field name or :key (default: key field)', nil, nofile: true
  input :where, :text, 'JSON array of AND predicates: {field,op,value}; op present/missing (no value), gt/ge/lt/le (number), eq/ne (string). Missing is not zero. Scalar tables only.', nil, nofile: true
  input :source_type, :select, 'Override TSV physical type only if necessary', nil, select_options: %w[single list flat double]
  input :format, :string, 'Identifier format; default is the source field or entity type', nil, nofile: true
  input :entity_options, :text, 'JSON object of declared collection-wide annotations (e.g. namespace)', nil, nofile: true
  task :entity_list_create => :json do |name, entities, file, field, where, source_type, format, entity_options|
    Collections.create(name, entities, file, field, where, source_type, format, entity_options)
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
  input :property_arguments, :text, 'JSON object of property arguments', nil, nofile: true
  input :format, :string, 'Optional returned identifier format', nil, nofile: true
  input :entity_options, :text, 'Optional returned collection annotations (JSON object)', nil, nofile: true
  input :recompute, :boolean, 'Recompute the native property job (e.g. after changing definitions/data)', false
  task :entity_property_list => :json do |name, entity_type, entity, list, property, arguments, format, entity_options, recompute|
    Collections.property_list(name, entity_type, entity, list, property, arguments, format, entity_options, recompute)
  end
  export_exec :entity_property_list

  desc 'Evaluate a property using a named list as receiver. members mode requests aligned per-entity records; collection mode calls the whole-list property once. Returns a compact receipt for exact JSON results; optionally materialize scalar member results as a native entity map TSV. Use entity_property_list for a returned entity collection.'
  input :list, :string, 'Named receiver list', nil, required: true, nofile: true
  input :property, :string, 'Registered property', nil, required: true, nofile: true
  input :property_arguments, :text, 'JSON object of property arguments', nil, nofile: true
  input :mode, :select, 'members (aligned) or collection (whole list)', 'members', select_options: %w[members collection]
  input :map, :string, 'Optional fresh map name, same entity type as receiver; scalar members only', nil, nofile: true
  input :field, :string, 'Optional map column label (default: property)', nil, nofile: true
  input :recompute, :boolean, 'Recompute the native property job after definition/data changes', false
  task :entity_list_evaluate => :json do |list, property, arguments, mode, map, field, recompute|
    Collections.evaluate(list, property, arguments, mode, map, field, recompute)
  end
  export_exec :entity_list_evaluate
end
