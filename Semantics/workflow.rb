require 'scout-ai'
require 'scout/workflow/live'

Misc.add_libdir if __FILE__ == $PROGRAM_NAME

#require 'scout/sources/Semantics'

if File.expand_path(__FILE__) != File.expand_path('./workflow.rb')
  Workflow.require_workflow './workflow.rb', silent: true if File.exist?('./workflow.rb') 
end

module Semantics
  extend Workflow


end
Semantics.extend LiveWorkflow

require_relative 'lib/Semantics/tasks/entity_query'
require_relative 'lib/Semantics/tasks/entity_property'
require_relative 'lib/Semantics/tasks/entity_list_property'
require_relative 'lib/Semantics/tasks/collections'
require_relative 'lib/Semantics/tsv_tasks'

module Semantics
  TSVTasks = SemanticsTSV::TSVTasks unless defined?(Semantics::TSVTasks)

  helper :normalize do |path, type = :read|
    raise ParameterException, 'Path is missing' if path.nil?
    path = path.find(:current) if Path === path && !path.located?
    path = File.expand_path(path) if path.to_s.start_with?('~')
    path = File.join(Collections.root, path.to_s) unless path.to_s.start_with?('/')
    Collections.authorize(path, type.to_s == 'read' ? :read : :write)
    # Keep the original spelling so TSV mutation checks still reject symlinks.
    path
  end
end
SemanticsTSV.install(Semantics)

#require 'scout/knowledge_base/Semantics'
#require 'scout/entity/Semantics'

