# Transitional task registrations for old agent definitions and callers.
# Implementation and scientific documentation are owned by Semantics.
require_relative '../../../../Semantics/lib/Semantics/tsv_tasks'
Workspace::TSVTasks = SemanticsTSV::TSVTasks unless defined?(Workspace::TSVTasks)
SemanticsTSV.install(Workspace)
