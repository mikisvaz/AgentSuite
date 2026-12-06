# dossier_history: revision inventory browser plus optional text diff
# of one authored document between two revisions.
#
# Contract: the DEFAULT view is a compact revision summary — revision
# number, timestamp, change_kind, change_note, counts of documents and
# attachments. Attachment inventories (keys, digests) are returned only
# with detail: full or when a revision changes them; historical
# document content and attachment bytes are NEVER returned here — read
# them through dossier_read / evidence_read. The diff is a
# clearly-labeled line diff with one-based line references consistent
# with dossier_read/update.
#
# No mutations; uses the store's immutable revision records only.

require 'json'
require_relative 'common'
require_relative '../evidence'
require_relative '../evidence_identity'

module Research
  HISTORY_DIFF_MAX_LINES = 2000

  input :id, :string, 'Dossier id, e.g. Q-001'
  input :limit, :integer, 'Maximum revisions per page (default 100)', 100
  input :continuation, :string, 'Continuation token from a previous page'
  input :detail, :select, "Revision detail: summary (default) shows revision, timestamp, change_kind, change_note, document and attachment counts; full additionally lists document names and attachment identities (keys, digests) for every revision; changes lists attachment identities only for revisions that change them", 'summary', select_options: %w[summary full changes]
  input :diff_document, :string, "When set, produce a line diff of this document between from_revision and to_revision ('README.md' or 'supplements/<name>')", nil, nofile: true
  input :from_revision, :integer, 'Diff start revision (default: first revision)'
  input :to_revision, :integer, 'Diff end revision (default: current revision)'
  desc 'Browse the immutable revision inventory of a dossier: compact revision summaries by default (revisions, timestamps, change kinds, change notes, document and attachment counts), full attachment identities with detail=full; optional line diff of one document between two revisions.'
  task :dossier_history do |id, limit, continuation, detail, diff_document, from_revision, to_revision|
    root = Tasks.store_root
    type, = Tasks.parse_id!(id)
    dir = Layout.dossier_dir(root, type, id)
    limit = Tasks.int!(limit, 'limit')
    raise ParameterException, 'limit must be positive' unless limit >= 1

    limit = 1000 if limit > 1000

    current = Store.current_revision(root, type, id)

    revision_files = Dir.glob(File.join(Layout.history_dir(dir), 'r*.json'))
    all = revision_files.map { |p| File.basename(p)[/\d+/].to_i }.sort
    offset = continuation.to_s.match?(/\A\d+\z/) ? continuation.to_i : 0
    page = all.reverse[offset, limit] || []

    entries = page.map { |n| Research.describe_revision(root, type, id, n, current, detail) }

    out = { 'id' => id, 'current_revision' => current['revision'],
            'total_revisions' => all.length,
            'revisions' => entries }

    if diff_document
      out.merge!(Research.history_diff_block(dir, all, current, diff_document,
                                    from_revision, to_revision))
    end
    out['has_more'] = (offset + page.length) < all.length
    out['continuation'] = out['has_more'] ?
                            (offset + page.length).to_s : nil
    out
  end

# internal helpers (module functions reached from the task body as Research.<name>)

  def Research.describe_revision(root, type, id, number, current, detail = 'summary')
    record = Store.read_revision(Layout.dossier_dir(root, type, id), number)
    docs = record['documents'] || {}
    atts = record['attachments'] || {}
    prefixes = EvidenceIdentity.prefixes(atts.values.map { |entry| EvidenceIdentity.digest(entry) })

    entry = { 'revision' => number,
              'is_current' => number == current['revision'],
              'timestamp' => record['timestamp'] || record['committed_at'],
              'change_note' => record['change_note'],
              'change_kind' => record.fetch('change_kind', 'unclassified'),
              'document_count' => docs.length,
              'attachment_count' => atts.length }

    if detail == 'full' || detail == 'changes'
      include_atts = detail == 'full' ||
                     attachment_set_changed?(root, type, id, number, atts)
      if include_atts
        entry['attachments'] = atts.map { |key, info|
          e = info.is_a?(Hash) ? info : { 'digest' => info }
          { 'key' => key, 'digest' => e['digest'],
            'digest_prefix' => prefixes.fetch(e['digest']),
            'mode' => e['mode'] || 'copy' }.merge(e.slice('size'))
        }.sort_by { |a| a['key'] }
        entry['attachments_changed'] = true
      end
      entry['documents'] = docs.keys.sort if detail == 'full'
    end
    entry
  rescue Store::Missing, Store::Corrupt => e
    { 'revision' => number,
      'unreadable' => "revision record r#{number} unreadable: #{e.message}" }
  end

  # Whether this revision's attachment inventory differs from the
  # previous revision's (new key, dropped key or changed digest).
  def Research.attachment_set_changed?(root, type, id, number, atts)
    return true if number == 1
    prev = Store.read_revision(Layout.dossier_dir(root, type, id), number - 1)
    prev_atts = prev['attachments'] || {}
    return true if prev_atts.empty? != atts.empty?
    return true unless prev_atts.keys.sort == atts.keys.sort
    atts.any? do |key, info|
      old = prev_atts[key]
      old = old['digest'] if old.is_a?(Hash)
      digest = EvidenceIdentity.digest(info)
      old != digest
    end
  end

  def Research.decode_history_document(bytes)
    text = bytes.to_s.dup.force_encoding('UTF-8')
    unless text.valid_encoding?
      raise ParameterException,
            'document bytes are not valid UTF-8; authored documents ' \
            'are text — diff is unavailable (use evidence_read for ' \
            'binary attachments)'
    end
    text
  end

  def Research.history_diff_block(dir, all, current, document, from_revision, to_revision)
    Tasks.store_document_name!(document)
    from = from_revision ? Tasks.int!(from_revision, 'from_revision') : 1
    to = to_revision ? Tasks.int!(to_revision, 'to_revision') : current['revision']

    unless all.include?(from)
      raise ParameterException,
            "from_revision #{from} not found for this dossier " \
            "(available: #{all.first}..#{all.last})"
    end
    unless all.include?(to)
      raise ParameterException,
            "to_revision #{to} not found for this dossier " \
            "(available: #{all.first}..#{all.last})"
    end
    if from > to
      raise ParameterException,
            "from_revision #{from} must be <= to_revision #{to}"
    end

    old_rec = Store.read_revision(dir, from)
    new_rec = Store.read_revision(dir, to)
    old = old_rec['documents'][document]
    new = new_rec['documents'][document]
    if old.nil? && new.nil?
      raise ParameterException,
            "document #{document.inspect} exists in neither r#{from} " \
            'nor r#{to}'
    end

    old_text = Research.decode_history_document(old ? Store.object_bytes(dir, old) : '')
    new_text = Research.decode_history_document(new ? Store.object_bytes(dir, new) : '')

    hunks = LineEdit.diff(old_text, new_text,
                          max_lines: HISTORY_DIFF_MAX_LINES)

    { 'diff' => { 'document' => document,
                  'from_revision' => from, 'to_revision' => to,
                  'line_semantics' =>
                    'one-based, half-open [start, end) like ' \
                    'dossier_read/dossier_update',
                  'from_existed' => !old.nil?,
                  'to_existed' => !new.nil?,
                  'hunks' => hunks } }
  end
  export_exec :dossier_history
end
