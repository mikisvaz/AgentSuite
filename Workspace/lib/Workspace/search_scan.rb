require 'json'
require 'digest'

# Bounded literal scan of a regular text file. One hit per matching line;
# context is a bounded excerpt near the match, not necessarily a whole line.
# The caller authorizes the path and determines binary-file policy.
module WorkspaceSearchScan
  module_function
  CHUNK = 64 * 1024
  MAX_QUERY = 4096
  MAX_SNIPPET = 512

  def scan(path, query, max_bytes:, max_results:, continuation: nil)
    q = query.to_s.b
    raise ArgumentError, 'search query must be 1..4096 bytes on one line' if q.empty? || q.bytesize > MAX_QUERY || q.include?("\n")
    raise ArgumentError, 'max_bytes and max_results must be positive' unless max_bytes > 0 && max_results > 0
    stat = File.stat(path)
    identity = [File.realpath(path), stat.dev, stat.ino, stat.size, stat.mtime.to_i, stat.mtime.nsec, Digest::SHA256.hexdigest(q)]
    offset = 0
    line = 1
    matched = false
    if continuation && !continuation.to_s.empty?
      state = JSON.parse(continuation)
      raise ArgumentError, 'Search continuation is stale or belongs to another file/query' unless state.is_a?(Hash) && state['identity'] == identity
      offset = state['offset']
      line = state['line']
      matched = state['matched']
      unless offset.is_a?(Integer) && offset.between?(0, stat.size) && line.is_a?(Integer) && line > 0 && [true, false].include?(matched)
        raise ArgumentError, 'Invalid search continuation'
      end
    end
    hits = []
    initial = offset
    # Reconstruct only the small boundary overlap. Discard bytes from a
    # preceding line. A query crossing the previous scan boundary is found
    # exactly once; a hit already reported on this line stays suppressed.
    File.open(path, 'rb') do |io|
      overlap = [q.bytesize - 1, offset].min
      io.seek(offset - overlap)
      carry = io.read(overlap).to_s.b
      carry = carry.byteslice((carry.rindex("\n") || -1) + 1..) || ''.b
      io.seek(offset)
      while offset - initial < max_bytes && offset < stat.size && hits.length < max_results
        data = io.read([CHUNK, max_bytes - (offset - initial)].min)
        break if data.nil? || data.empty?
        # Split a fixed-size chunk, not an unbounded line. Every completed
        # segment except the last ends in a newline.
        segments = data.b.split("\n", -1)
        segments.each_with_index do |segment, i|
          joined = carry + segment
          if !matched && (pos = joined.index(q))
            lo = [pos - 80, 0].max
            snippet = joined.byteslice(lo, MAX_SNIPPET).to_s.force_encoding(Encoding::UTF_8).scrub
            hits << {line: line, byte_offset: offset - carry.bytesize + pos, snippet: snippet}
            matched = true
          end
          offset += segment.bytesize
          if i < segments.length - 1
            offset += 1
            line += 1
            carry = ''.b
            matched = false
          else
            carry = joined.byteslice([joined.bytesize - q.bytesize + 1, 0].max..).to_s.b
          end
          break if hits.length >= max_results
        end
      end
    end
    more = offset < stat.size
    cursor = more ? JSON.generate(identity: identity, offset: offset, line: line, matched: matched) : nil
    {matches: hits, bytes_scanned: offset - initial, continuation: cursor,
     complete: !more, reason: more ? (hits.length >= max_results ? :max_results : :max_bytes_per_file) : nil}
  rescue JSON::ParserError
    raise ArgumentError, 'Invalid search continuation JSON'
  end
end
