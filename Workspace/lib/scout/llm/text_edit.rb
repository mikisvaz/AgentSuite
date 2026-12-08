require 'digest'

module ScoutTextEdit
  module_function

  # Returns [candidate content, verification record]. No IO or workflow state.
  # Selectors and replacements are literal bytes, including newlines and backslashes.
  def apply(original, operation:, selector:, replacement: nil, expect_matches: 1, expected_hash: nil)
    operation = operation.to_s
    raise ArgumentError, 'operation must be replace, insert_before, insert_after or delete' unless %w[replace insert insert_before insert_after delete].include?(operation)
    raise ArgumentError, 'selector must be nonempty text' unless selector.is_a?(String) && !selector.empty?
    replacement = '' if operation == 'delete' && replacement.nil?
    raise ArgumentError, 'replacement must be text' unless replacement.is_a?(String)
    unless expect_matches.is_a?(Integer) && expect_matches >= 0
      raise ArgumentError, 'expect_matches must be a non-negative integer'
    end

    digest = Digest::SHA256.hexdigest(original)
    receipt = {
      status: 'precondition_failed', matches: 0,
      precondition: {expected_matches: expect_matches, expected_hash: expected_hash, actual_hash: digest}
    }
    if expected_hash && !expected_hash.empty? && expected_hash != digest
      receipt[:verification] = {changed: false, reason: 'hash_mismatch'}
      return original, receipt
    end

    bytes = original.b
    needle = selector.b
    matches = 0
    bytes.scan(Regexp.new(Regexp.escape(needle))) { matches += 1 }
    receipt[:matches] = matches
    if matches != expect_matches
      receipt[:verification] = {changed: false, reason: 'match_count_mismatch'}
      return original, receipt
    end

    value = case operation
            when 'insert', 'insert_after' then needle + replacement.b
            when 'insert_before' then replacement.b + needle
            when 'delete' then ''.b
            else replacement.b
            end
    updated = bytes.gsub(needle) { value }.force_encoding(original.encoding)
    changed = updated != original
    receipt[:status] = 'updated'
    receipt[:verification] = {changed: changed, hash: Digest::SHA256.hexdigest(updated),
                              bytes_before: original.bytesize, bytes_after: updated.bytesize}
    [updated, receipt]
  end

  # Replace the body of an ATX Markdown heading, selected by its full
  # heading path. Fenced code is opaque. No newline or whitespace is added.
  # This is deliberately not a complete Markdown parser (no Setext headings).
  def replace_section(original, section:, replacement:, expected_hash: nil)
    unless section.is_a?(Array) && !section.empty? && section.all? { |h| h.is_a?(String) && !h.empty? }
      raise ArgumentError, 'section must be a nonempty array of exact heading titles'
    end
    raise ArgumentError, 'replacement must be text' unless replacement.is_a?(String)
    digest = Digest::SHA256.hexdigest(original)
    if expected_hash && !expected_hash.empty? && expected_hash != digest
      return original, {status: 'precondition_failed', verification: {changed: false, reason: 'hash_mismatch'}}
    end
    headings = []
    parents = []
    offset = 0
    fence = nil
    original.b.each_line do |line|
      bare = line.sub(/\r?\n\z/, '')
      if fence
        marker = bare.match(/\A {0,3}([`~]+)[ \t]*\z/)
        fence = nil if marker && marker[1].start_with?(fence[0]) && marker[1].chars.all? { |c| c == fence[0] } && marker[1].length >= fence[1]
      elsif (marker = bare.match(/\A {0,3}(`{3,}|~{3,})/))
        fence = [marker[1][0], marker[1].length]
      elsif (h = bare.match(/\A {0,3}([#]{1,6})[ \t]+(.*)\z/))
        level = h[1].length
        title = h[2].sub(/[ \t]+[#]+[ \t]*\z/, '').strip
        parents.pop while !parents.empty? && parents.last[0] >= level
        parents << [level, title]
        headings << {level: level, path: parents.map(&:last), start: offset, body: offset + line.bytesize}
      end
      offset += line.bytesize
    end
    wanted = section.map(&:b)
    matches = headings.each_index.select { |i| headings[i][:path] == wanted }
    if matches.length != 1
      return original, {status: 'precondition_failed', matches: matches.length,
                        verification: {changed: false, reason: 'section_match_count_mismatch'}}
    end
    index = matches.first
    h = headings[index]
    following = headings[(index + 1)..].find { |other| other[:level] <= h[:level] }
    ending = following ? following[:start] : original.bytesize
    updated = (original.b.byteslice(0, h[:body]) + replacement.b + original.b.byteslice(ending..).to_s.b).force_encoding(original.encoding)
    changed = updated != original
    [updated, {status: changed ? 'updated' : 'unchanged', matches: 1,
               verification: {changed: changed, hash: Digest::SHA256.hexdigest(updated),
                              bytes_before: original.bytesize, bytes_after: updated.bytesize}}]
  end

  # Ordered edits are evaluated against a private candidate. On any failed
  # precondition return the original, not the partially edited candidate.
  def apply_batch(original, edits:, expected_hash: nil)
    raise ArgumentError, 'edits must be a nonempty array' unless edits.is_a?(Array) && !edits.empty?
    if expected_hash && !expected_hash.empty? && Digest::SHA256.hexdigest(original) != expected_hash
      return original, {status: 'precondition_failed', verification: {changed: false, reason: 'hash_mismatch'}}
    end
    candidate = original
    receipts = []
    edits.each_with_index do |edit, i|
      raise ArgumentError, "Edit #{i + 1} must be an object" unless edit.is_a?(Hash)
      begin
        args = edit.transform_keys(&:to_sym)
        if args[:operation].to_s == 'replace_section'
          args.delete(:operation)
          candidate, receipt = replace_section(candidate, **args)
        else
          candidate, receipt = apply(candidate, **args)
        end
      rescue ArgumentError => e
        raise ArgumentError, "Edit #{i + 1}: #{e.message}"
      end
      receipts << receipt
      if receipt[:status] == 'precondition_failed'
        return original, {status: 'precondition_failed', failed_edit: i + 1,
                          edits: receipts, verification: {changed: false, reason: receipt[:verification][:reason]}}
      end
    end
    changed = candidate != original
    [candidate, {status: changed ? 'updated' : 'unchanged', edits: receipts,
                 verification: {changed: changed, hash: Digest::SHA256.hexdigest(candidate),
                                bytes_before: original.bytesize, bytes_after: candidate.bytesize}}]
  end

  # A bounded, byte-exact change preview, not a patch. The shared prefix and
  # suffix are omitted. Scrub only the presentation, never the edited bytes.
  def change_preview(original, updated, limit: 512)
    return nil if original == updated
    a, b = original.b, updated.b
    prefix = 0
    max = [a.bytesize, b.bytesize].min
    prefix += 1 while prefix < max && a.getbyte(prefix) == b.getbyte(prefix)
    suffix = 0
    suffix += 1 while suffix < max - prefix && a.getbyte(a.bytesize - 1 - suffix) == b.getbyte(b.bytesize - 1 - suffix)
    removed = a.bytesize - prefix - suffix
    added = b.bytesize - prefix - suffix
    preview = ->(str, n) { str.byteslice(prefix, [limit, n].min).to_s.force_encoding(Encoding::UTF_8).scrub }
    {byte_offset: prefix, removed_bytes: removed, added_bytes: added,
     before: preview.call(a, removed), after: preview.call(b, added), truncated: removed > limit || added > limit}
  end
end
