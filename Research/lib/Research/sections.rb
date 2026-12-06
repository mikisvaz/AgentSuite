module Research
  module Sections
    module_function

    # One-based half-open spans, matching LineEdit. Selectors are local to
    # the document revision. Heading text is display data and may repeat.
    def prose_lines(lines)
      fence = nil
      lines.each_with_index do |line, index|
        if fence
          fence = nil if line.chomp.match?(/\A {0,3}#{Regexp.escape(fence[0])}{#{fence.size},}[ \t]*\z/)
          next
        end
        if (opening = line.match(/\A {0,3}(`{3,}|~{3,})(.*)$/))
          fence = opening[1] unless opening[1][0] == '`' && opening[2].include?('`')
          next
        end
        yield line, index
      end
    end

    def outline(text)
      lines = LineEdit.lines(text)
      entries = []
      parents = []
      prose_lines(lines) do |line, index|
        heading = line.chomp.match(/\A {0,3}(\#{1,6})(?:[ \t]+(.*)|$)/)
        next unless heading

        depth = heading[1].size
        title = heading[2].to_s.sub(/(?:\A|[ \t]+)\#+[ \t]*\z/, '').strip
        number = index + 1
        while parents.last && parents.last['depth'] >= depth
          parents.pop['end_line'] = number
        end
        entry = { 'selector' => "L#{number}", 'title' => title, 'depth' => depth,
                  'path' => parents.map { |p| p['title'] } + [title],
                  'start_line' => number, 'end_line' => lines.size + 1 }
        entries << entry
        parents << entry
      end
      entries
    end

    def select!(entries, selector)
      entries.find { |e| e['selector'] == selector } ||
        raise(ParameterException, "Unknown section #{selector.inspect}; read the document outline")
    end

    # One-based, half-open. The direct body ends at the next heading,
    # whether it opens a child or closes the selected section.
    def body_span(rows, section)
      heading = section.fetch('start_line')
      following = rows.find { |row| row['start_line'] > heading }
      [heading + 1, following ? following['start_line'] : section.fetch('end_line')]
    end

    # --------------------------------------------------------------
    # Section blocks (add_section / heading-form replace_section)
    #
    # A block is the Markdown supplied for one insertion or replacement
    # operation: it must BEGIN with an ATX heading (line 1); sibling
    # sections at the block's root level and any nested descendants are
    # free; no heading in the block may be shallower than the root
    # level (a shallower heading would restructure outside the
    # addressed parent, not add under it).
    # --------------------------------------------------------------

    # add_section block: under a parent the first heading must be
    # exactly one level below it; at the document root the first
    # heading fixes the block's level (the separate nested-root rule in
    # edit then requires a parent when that level is deeper than the
    # document's shallowest existing heading).
    def valid_addition_block?(additions, section)
      first = additions.first
      return false unless first && first['start_line'] == 1
      return false if section && first['depth'] != section['depth'] + 1

      level = section ? section['depth'] + 1 : first['depth']
      additions.none? { |a| a['depth'] < level }
    end

    # replace_section block: the first heading must be exactly at the
    # selected section's own level — the heading, body and descendants
    # are all replaced.
    def valid_replacement_block?(additions, section)
      first = additions.first
      return false unless first && first['start_line'] == 1
      return false unless first['depth'] == section['depth']

      additions.none? { |a| a['depth'] < section['depth'] }
    end

    # edit(text, 'add_section'|'replace_section', selector, content):
    #
    # add_section inserts the block under the selected parent (or at the
    # document root); one or more sibling sections may be supplied.
    #
    # replace_section accepts BOTH shapes, chosen by the content itself:
    #   - heading-free content replaces the selected section's direct
    #     body, preserving the heading and all child sections (this
    #     round-trips dossier_read with body_only: true);
    #   - content beginning with a heading at the section's level
    #     replaces the WHOLE section — heading, direct body and all
    #     descendants.
    def edit(text, mode, selector, content)
      rows = outline(text)
      section = select!(rows, selector) if selector
      lines = LineEdit.lines(text)
      # Scout can normalize an explicitly empty string to nil. Accept that
      # form only when it leaves an already empty body untouched.
      if content.nil? && mode == 'replace_section' && section
        first, last = body_span(rows, section)
        return text if first == last
        raise ParameterException, 'replace_section requires content for a nonempty body; use delete_lines to clear it'
      end
      additions = outline(content)
      if mode == 'add_section'
        unless valid_addition_block?(additions, section)
          raise ParameterException, addition_block_message(section, additions)
        end
        at = section ? section['end_line'] - 1 : lines.length
        if !section && rows.any? && additions.first['depth'] > rows.map { |row| row['depth'] }.min
          raise ParameterException, nested_root_message(rows, additions.first)
        end
        finish = at
      else
        raise ParameterException, 'replace_section requires a section selector' unless section
        if additions.empty?
          first, last = body_span(rows, section)
          at = first - 1
          finish = last - 1
          return text if lines[at...finish].join == content
        else
          unless valid_replacement_block?(additions, section)
            raise ParameterException, replacement_block_message(section, additions)
          end
          at = section['start_line'] - 1
          finish = section['end_line'] - 1
          return text if lines[at...finish].join == content
        end
      end

      exact = mode == 'replace_section'
      before = lines.take(at).join
      after = lines.drop(finish).join
      newline = before.scan(/\r?\n/).last || text[/\r?\n/] || content[/\r?\n/] || "\n"
      before << newline unless before.empty? || before.end_with?("\n")
      insert = content.dup
      # add_section separates the new block from both neighbours with one
      # blank line; replace_section replaces the span EXACTLY so the
      # round-trip with dossier_read(body_only: true) and section reads
      # stays byte-precise — the caller owns the interior blank lines.
      if !exact && !before.empty? && !before.lines.last.strip.empty?
        before << newline
      end
      insert << newline unless after.empty? || insert.empty? || insert.end_with?("\n")
      if !exact && !after.empty? && !insert.empty? &&
         !after.lines.first.strip.empty? && !insert.lines.last.strip.empty?
        insert << newline
      end
      result = before + insert + after
      # A dangling fence could hide following headings, or hide a new section.
      replaced = rows.count { |r| r['start_line'] > at && r['start_line'] <= finish }
      unless outline(result).size == rows.size - replaced + additions.size
        raise ParameterException, 'section boundary is inside an unclosed Markdown fence'
      end
      result
    end

    # append(text, content): unrestricted Markdown at the end of the
    # document — the ordinary way to record new findings. No heading
    # structure is required, inspected or repaired; nothing about the
    # document's outline matters. Existing bytes are preserved exactly;
    # a final line that lacks its terminator is terminated with the
    # document's own terminator (the appended material must not join
    # the last line); exactly one blank line separates the existing
    # text from the appended material (unless the document already
    # ends with blank line(s)); the appended block is
    # newline-terminated with the document's own terminator. Empty
    # content is a no-op. A heading that would land inside an unclosed
    # Markdown fence is rejected (a dangling fence would hide it).
    def append(text, content)
      return text if content.to_s.empty?

      rows = outline(text)
      added = outline(content)
      newline = text[/\r?\n\z/] || text[/\r?\n/] || content[/\r?\n/] || "\n"
      insert = content.dup
      insert = insert + newline unless insert.empty? || insert.end_with?("\n")
      lines = LineEdit.lines(text)
      return insert if lines.empty?

      head = lines.join
      head = head + newline unless head.end_with?("\n")
      trailing_blank = lines.reverse.take_while { |line| line.strip.empty? }.length
      head = head + newline if trailing_blank.zero?
      result = head + insert
      unless outline(result).size == rows.size + added.size
        raise ParameterException,
              'append would place a heading inside an unclosed Markdown ' \
              'fence; close the fence before appending'
      end
      result
    end

    # ---- block diagnostics ------------------------------------------
    # Every message reports the selected parent (selector, title,
    # heading level), the expected level, what the content actually
    # begins with, sibling/shallower-heading facts, and the append
    # alternative — so one rejection teaches the whole shape.

    def addition_block_message(section, additions)
      first = additions.first
      where = if section
                "parent #{section['selector']} (#{section['title'].inspect}, " \
                "level-#{section['depth']} heading)"
              else
                'the document root'
              end
      expected = section ? "a level-#{section['depth'] + 1} heading" : 'an ATX heading'
      observed = if additions.empty?
                   'content contains no ATX heading'
                 elsif first['start_line'] != 1
                   "content begins with prose; its first heading is on line #{first['start_line']}"
                 else
                   "content begins with a level-#{first['depth']} heading"
                 end
      level = section ? section['depth'] + 1 : (first && first['depth'])
      shallow = additions.select { |a| a['depth'] < level }.map { |a| a['depth'] }.uniq
      siblings = additions.count { |a| a['depth'] == level }
      message = "add_section content must be a section block under #{where}: it " \
                "must begin with #{expected}; observed: #{observed}"
      message << "; #{siblings} sibling section(s) at that level are allowed" if siblings > 1
      unless shallow.empty?
        message << "; headings at shallower level(s) #{shallow.join(', ')} are not"
      end
      message << '; use mode append to add unrestricted Markdown at the end of the document'
      message
    end

    def nested_root_message(rows, first)
      shallowest = rows.map { |row| row['depth'] }.min
      'choose a parent to append a nested section: the document already has a ' \
        "level-#{shallowest} heading, so a level-#{first['depth']} section needs its " \
        'outline selector as section (read the outline first); use mode append for ' \
        'unrestricted Markdown at the end of the document'
    end

    def replacement_block_message(section, additions)
      first = additions.first
      observed = if additions.empty? || first['start_line'] != 1
                   'content does not begin with an ATX heading'
                 else
                   "content begins with a level-#{first['depth']} heading"
                 end
      shallow = additions.select { |a| a['depth'] < section['depth'] }.map { |a| a['depth'] }.uniq
      message = 'replace_section with heading content replaces the whole section: ' \
        "replacement headings must be at level #{section['depth']} like " \
        "#{section['selector'].inspect} (#{section['title'].inspect}); observed: #{observed}"
      unless shallow.empty?
        message << "; headings at shallower level(s) #{shallow.join(', ')} are not allowed"
      end
      message << '; content without headings replaces only the direct body ' \
        '(dossier_read with body_only: true) and preserves the heading and child sections'
      message
    end
  end
end
