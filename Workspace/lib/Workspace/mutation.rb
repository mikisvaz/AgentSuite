# Compatibility for existing Workspace callers. Both scientific collections
# and ordinary Workspace mutations use the same cooperative lock identity.
require_relative '../../../lib/agent_suite/file_mutation'
WorkspaceMutation = AgentSuiteFileMutation unless defined?(WorkspaceMutation)
