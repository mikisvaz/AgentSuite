require 'scout/llm/text_edit'
require 'Workspace/mutation'
require 'json'

module Workspace
  input :path, :file, 'Existing file to edit', nil, required: true
  input :operation, :select, 'Single edit: replace, delete, insert_before or insert_after (insert is legacy insert_after); exact bytes, no automatic newline; omitted (nil) means replace. Do not combine with edits', nil, select_options: %w(replace insert_before insert_after delete insert)
  input :selector, :text, 'Exact nonempty literal text (single edit)'
  input :replacement, :text, 'Replacement or inserted bytes; omit for delete'
  input :expect_matches, :integer, 'Required exact number of selector matches (default 1)', 1
  input :expected_hash, :string, 'Optional SHA-256 hash of the original file'
  input :edits, :text, 'Optional JSON array of ordered edit objects: literal operation/selector/replacement/expect_matches, or replace_section/section (heading path array)/replacement; instead of single-edit inputs'
  extension :json
  task :precise_edit => :json do |path, operation, selector, replacement, expect_matches, expected_hash, edits|
    WorkspaceMutation.synchronize do
      file = normalize(path, :write)
      raise ParameterException, "File not found: #{file}" unless File.exist?(file)
      raise ParameterException, "Not a regular file: #{file}" unless File.file?(file)
      raise ParameterException, 'precise_edit requires uncompressed text; decompress or use a script' if Open.compressed?(file)
      original = File.binread(file)
      edits_json = if edits && !edits.to_s.empty?
                     begin
                       JSON.parse(edits)
                     rescue
                       raise ParameterException, "Error parsing edits"
                     end
                   end
      begin
        if edits && !edits.to_s.empty?
          # operation, selector and replacement all default to nil, so any
          # non-empty value here is genuinely caller-supplied single-edit
          # intent, not a materialized default. expect_matches keeps its
          # shared default of 1 and cannot signal intent.
          conflicting = {operation: operation, selector: selector, replacement: replacement}.select { |_name, value| value && !value.to_s.empty? }
          raise ArgumentError, "Use edits or single-edit inputs, not both (got edits together with: #{conflicting.keys.join(', ')})" unless conflicting.empty?
          updated, result = ScoutTextEdit.apply_batch(original, edits: edits_json, expected_hash: expected_hash)
        else
          # Omitted operation means the historical default, replace.
          operation = 'replace' if operation.nil? || operation.to_s.empty?
          updated, result = ScoutTextEdit.apply(original, operation: operation, selector: selector,
            replacement: replacement.to_s, expect_matches: expect_matches || 1, expected_hash: expected_hash)
        end
      rescue ArgumentError, JSON::ParserError => e
        raise ParameterException, e.message
      end
      if result[:verification][:changed]
        WorkspaceMutation.replace_file(file, updated)
        result[:change_preview] = ScoutTextEdit.change_preview(original, updated)
      end
      result.merge(resolved_path: file, existence: true)
    end
  end

  export_exec :precise_edit
end
