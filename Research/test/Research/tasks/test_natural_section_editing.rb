# Regression tests for the section-editing failures observed in the
# AGS.research.Nov2026.v4 review (log 20261126-133513): add_section
# succeeded 2/16 and replace_section 0/2 in that run. The agent's
# natural interpretations — several sibling sections at once, an
# unrestricted document append, replacing a complete section including
# its heading, appending to a document that already has an H1 title —
# are now the documented semantics these tests pin.
require 'test/unit'
require_relative '../../../workflow'
require_relative '../../../test/support/dossier_fixtures'

class TestNaturalSectionEditing < Test::Unit::TestCase
  def setup
    @project = DossierFixtures.scaffold_project('natural_sections')
  end

  def dispatch(task, **inputs)
    result = DossierFixtures.in_project(@project) { LLM.call_workflow(Research, task, inputs.transform_keys(&:to_s)) }
    raise result if result.is_a?(Exception)
    result
  end

  # ---- append: unrestricted Markdown at document end ----------

  def test_append_plain_markdown_without_any_heading
    id = dispatch(:dossier_create, type: 'question', title: 'Q',
                                   content: "# Q\n\nintro paragraph\n")['id']
    out = dispatch(:dossier_update, id: id, expected_revision: 1, mode: 'append',
                                    content: "new findings\n- bullet\n- bullet\n")
    assert_equal 2, out['revision']
    assert_equal "# Q\n\nintro paragraph\n\nnew findings\n- bullet\n- bullet\n",
                 dispatch(:dossier_read, id: id)['content']
  end

  def test_append_to_document_with_existing_h1_title
    id = dispatch(:dossier_create, type: 'question', title: 'Q', content: "# Q\n\nintro\n")['id']
    dispatch(:dossier_update, id: id, expected_revision: 1, mode: 'append',
                              content: "## Evidence and reproduction\n\ntable 1\n")
    assert_equal "# Q\n\nintro\n\n## Evidence and reproduction\n\ntable 1\n",
                 dispatch(:dossier_read, id: id)['content']
  end

  def test_append_multiple_sibling_sections_at_once
    id = dispatch(:dossier_create, type: 'claim', title: 'C', content: "# C\n\nintro\n")['id']
    dispatch(:dossier_update, id: id, expected_revision: 1, mode: 'append',
                              content: "## Methods\n\nm\n\n## Results\n\nr\n\n## Caveats\n\nc\n")
    content = dispatch(:dossier_read, id: id)['content']
    assert_equal "# C\n\nintro\n\n## Methods\n\nm\n\n## Results\n\nr\n\n## Caveats\n\nc\n", content
    rows = dispatch(:dossier_read, id: id, outline: true)['outline']
    assert_equal %w[L1 L5 L9 L13], rows.map { |r| r['selector'] }
  end

  def test_append_is_a_noop_for_empty_content
    id = dispatch(:dossier_create, type: 'claim', title: 'C', content: "# C\n\nintro\n")['id']
    # Scout normalizes an explicitly empty string input to nil, so a
    # blank-only content becomes nil; a nil append is a no-op and must
    # not create a revision
    out = nil
    DossierFixtures.in_project(@project) do
      out = Research.job(:dossier_update, nil, id: id, expected_revision: 1,
                             mode: 'append', content: nil).exec
    end
    assert_equal false, out['changed']
    assert_equal 1, out['revision']
  end
  def test_append_rejects_section_and_line_inputs
    id = dispatch(:dossier_create, type: 'claim', title: 'C', content: "# C\n\nintro\n")['id']
    assert_raise(ParameterException) do
      dispatch(:dossier_update, id: id, expected_revision: 1, mode: 'append',
                                content: 'x', section: 'L1')
    end
  end

  # ---- add_section: natural Markdown subtrees ------------------

  def test_add_section_accepts_multiple_sibling_sections
    id = dispatch(:dossier_create, type: 'question', title: 'Q',
                                   content: "# Q\n\nintro\n\n## A\n\na\n")['id']
    dispatch(:dossier_update, id: id, expected_revision: 1, mode: 'add_section',
                              section: 'L1',
                              content: "## B\n\nb\n\n## C\n\nc\n\n## D\n\nd\n")
    content = dispatch(:dossier_read, id: id)['content']
    assert content.end_with?("## B\n\nb\n\n## C\n\nc\n\n## D\n\nd\n")
    rows = dispatch(:dossier_read, id: id, outline: true)['outline']
    assert_equal 5, rows.length
  end

  def test_add_section_accepts_a_nested_subtree
    id = dispatch(:dossier_create, type: 'question', title: 'Q',
                                   content: "# Q\n\nintro\n")['id']
    dispatch(:dossier_update, id: id, expected_revision: 1, mode: 'add_section',
                              section: 'L1',
                              content: "## Methods\n\nm\n\n### Design\n\nd\n\n### Data\n\ndd\n")
    rows = dispatch(:dossier_read, id: id, outline: true)['outline']
    assert_equal ['Methods', 'Design', 'Data'], rows.map { |r| r['title'] }.drop(1)
  end

  # ---- replace_section: whole sections, including the heading --

  def test_replace_section_accepts_complete_section_including_heading
    id = dispatch(:dossier_create, type: 'hypothesis', title: 'H',
                                   content: "# H\n\nintro\n\n## Old\n\nold body\n\n## Keep\n\nk\n")['id']
    dispatch(:dossier_update, id: id, expected_revision: 1, mode: 'replace_section',
                              section: 'L5',
                              content: "## New\n\nnew body\n\nextra para\n")
    content = dispatch(:dossier_read, id: id)['content']
    assert content.include?('## New'), 'heading is replaced'
    refute content.include?('## Old'), 'old heading is gone'
    assert content.include?('## Keep'), 'sibling section survives'
    rows = dispatch(:dossier_read, id: id, outline: true)['outline']
    assert_equal ['H', 'New', 'Keep'], rows.map { |r| r['title'] }
  end

  def test_replace_section_heading_form_replaces_descendants
    id = dispatch(:dossier_create, type: 'hypothesis', title: 'H',
                                   content: "# H\n\n## Old\n\nold\n\n### Child\n\nchild\n\n## Keep\n\nk\n")['id']
    dispatch(:dossier_update, id: id, expected_revision: 1, mode: 'replace_section',
                              section: 'L3',
                              content: "## New\n\nnew\n\n### Kid\n\nkid\n")
    content = dispatch(:dossier_read, id: id)['content']
    refute content.include?('### Child'), 'descendant is replaced'
    assert content.include?('### Kid')
  end

  def test_replace_section_body_form_still_round_trips_body_only
    text = "# R\n\nbody one\n\nbody two\n\n## Child\n\nc\n"
    id = dispatch(:dossier_create, type: 'question', title: 'R', content: text)['id']
    page = dispatch(:dossier_read, id: id, section: 'L1', body_only: true)
    body = page['content']
    dispatch(:dossier_update, id: id, expected_revision: 1, mode: 'replace_section',
                              section: 'L1', content: body.sub('one', 'changed'))
    assert_equal text.sub('one', 'changed'), dispatch(:dossier_read, id: id)['content']
  end

  # ---- diagnostics: the exact rejection shapes from the run ----

  def test_add_section_wrong_level_message_reports_the_mismatch
    id = dispatch(:dossier_create, type: 'question', title: 'Q',
                                   content: "# Q\n\nintro\n\n## A\n\na\n")['id']
    error = assert_raise(ParameterException) do
      dispatch(:dossier_update, id: id, expected_revision: 1, mode: 'add_section',
                                section: 'L5', content: "## B\n\nb\n")
    end
    message = error.message
    assert message.include?('parent L5 ("A", level-2 heading)'), message
    assert message.include?('level-3 heading'), message
    assert message.include?('level-2 heading'), message
    assert message.include?('append'), 'the message offers the append alternative'
  end

  def test_add_section_prose_first_message_reports_first_heading_line
    id = dispatch(:dossier_create, type: 'question', title: 'Q', content: "# Q\n\nintro\n")['id']
    error = assert_raise(ParameterException) do
      dispatch(:dossier_update, id: id, expected_revision: 1, mode: 'add_section',
                                section: 'L1', content: "pre prose\n\n## X\n\nx\n")
    end
    assert error.message.include?('content begins with prose; its first heading is on line 3'),
           error.message
  end

  def test_replace_section_wrong_level_message_explains_both_forms
    id = dispatch(:dossier_create, type: 'claim', title: 'C', content: "# C\n\n## A\n\na\n")['id']
    error = assert_raise(ParameterException) do
      dispatch(:dossier_update, id: id, expected_revision: 1, mode: 'replace_section',
                                section: 'L3', content: "### Deep\n\nx\n")
    end
    message = error.message
    assert message.include?('level 2 like "L3" ("A")'), message
    assert message.include?('direct body'), message
  end

  def test_nested_root_message_names_the_needed_parent
    id = dispatch(:dossier_create, type: 'claim', title: 'C', content: "# C\n\nintro\n")['id']
    error = assert_raise(ParameterException) do
      dispatch(:dossier_update, id: id, expected_revision: 1, mode: 'add_section',
                                content: "## X\n\nx\n")
    end
    # without a section the block root level is H2 while the document
    # starts at H1: the tool demands a parent selector, not a rewrite
    assert error.message.include?('outline selector as section'), error.message
    assert error.message.include?('append'), error.message
  end
end
