# Strict text-only unified diff parser for target planning. It does NOT repair
# hunks or apply them; the system patch executable performs the preflight and
# application. Parsing counts avoids interpreting hunk content as headers.
module WorkspaceUnifiedPatch
  module_function

  HEADER = /\A(?:---|\+\+\+) ([^\t\s]+)(?:\t[^\r\n]*)?\r?\n?\z/
  HUNK = /\A@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@[^\r\n]*\r?\n?\z/

  def header(line)
    m = HEADER.match(line.to_s)
    raise ArgumentError, 'Unsupported or malformed patch header (use unquoted root-relative paths)' unless m
    name = m[1]
    return name if name == '/dev/null'
    if name.start_with?('/', '"', "'") || name.include?("\\") || name.split('/').any? { |part| part == '..' || part.empty? } || name.end_with?('/')
      raise ArgumentError, "Unsafe patch target: #{name.byteslice(0, 256)}"
    end
    name
  end

  def plan(text, root:, strip: nil)
    raise ArgumentError, 'Patch must be nonempty text' unless text.is_a?(String) && !text.empty?
    lines = text.lines
    pairs = []
    payload = []
    i = 0
    while i < lines.length
      # Recognize ordinary Git diff metadata, but never silently ignore
      # binary, rename, copy, executable-mode or other structural changes.
      if lines[i].match?(/\A(?:diff --git [^\r\n]+|index [0-9a-f]+\.\.[0-9a-f]+(?: 100644)?|(?:new|deleted) file mode 100644)\r?\n?\z/)
        i += 1
        next
      end
      raise ArgumentError, "Expected ---/+++ file headers at patch line #{i + 1}" unless lines[i].start_with?('--- ') && lines[i + 1].to_s.start_with?('+++ ')
      old_name, new_name = header(lines[i]), header(lines[i + 1])
      raise ArgumentError, 'Both patch headers name /dev/null' if old_name == '/dev/null' && new_name == '/dev/null'
      pairs << [old_name, new_name]
      payload.concat(lines[i, 2])
      i += 2
      hunks = 0
      while i < lines.length && lines[i].start_with?('@@ ')
        m = HUNK.match(lines[i])
        raise ArgumentError, "Malformed hunk header at patch line #{i + 1}" unless m
        old_count, new_count = (m[2] || '1').to_i, (m[4] || '1').to_i
        hunks += 1
        payload << lines[i]
        i += 1
        previous_content = false
        while old_count > 0 || new_count > 0
          line = lines[i]
          raise ArgumentError, "Incomplete hunk at patch line #{i + 1}" unless line
          if line.chomp == '\ No newline at end of file' && previous_content
            previous_content = false
            payload << line
            i += 1
            next
          end
          case line[0]
          when ' ' then old_count -= 1; new_count -= 1
          when '-' then old_count -= 1
          when '+' then new_count -= 1
          else raise ArgumentError, "Malformed hunk body at patch line #{i + 1}"
          end
          raise ArgumentError, "Hunk count mismatch at patch line #{i + 1}" if old_count < 0 || new_count < 0
          previous_content = true
          payload << line
          i += 1
        end
        if previous_content && lines[i].to_s.chomp == '\ No newline at end of file'
          payload << lines[i]
          i += 1
        end
      end
      raise ArgumentError, 'File headers must be followed by at least one hunk' if hunks.zero?
    end
    raise ArgumentError, 'No unified diff file headers' if pairs.empty?
    if strip.nil?
      styles = pairs.map { |a, b| (a == '/dev/null' || a.start_with?('a/')) && (b == '/dev/null' || b.start_with?('b/')) ? 1 : 0 }.uniq
      raise ArgumentError, 'Mixed Git-prefixed and unprefixed paths; specify strip explicitly' unless styles.length == 1
      strip = styles.first
    else
      strip = Integer(strip)
      raise ArgumentError, 'strip must be nonnegative' if strip < 0
    end
    paths = pairs.map do |a, b|
      names = [a, b].reject { |n| n == '/dev/null' }.map do |n|
        parts = n.split('/').drop(strip).reject { |part| part == '.' }
        raise ArgumentError, 'strip removes the entire target path' if parts.empty?
        parts.join('/')
      end
      raise ArgumentError, 'Rename/copy patches are unsupported; old and new paths must match' unless names.uniq.length == 1
      rel = names.first
      {rel: rel, abs: File.join(root, rel), action: b == '/dev/null' ? :delete : a == '/dev/null' ? :add : :update}
    end
    raise ArgumentError, 'Duplicate file headers; combine hunks under one header pair' unless paths.map { |p| p[:rel] }.uniq.length == paths.length
    [strip, paths, payload.join]
  end
end
