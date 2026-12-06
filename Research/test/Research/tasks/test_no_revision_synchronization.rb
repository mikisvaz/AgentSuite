require 'test/unit'
require_relative '../../../workflow'
require_relative '../../../test/support/dossier_fixtures'

# Regression test for the revision-synchronization loop observed in
# AGS.research.Nov2026.v4: the agent kept refreshing cross-dossier
# "reviewed@N" references to the current revision number, which advanced
# revisions, which made every other reference stale, which never
# converged. The contract under test: a reviewed revision is a
# HISTORICAL FACT. Documentary changes do not invalidate it, scientific
# changes after it are flagged for review (nothing more), ordinary
# links never require revision pinning, and no mechanical operation
# (backlinks, check, history reads) mutates a dossier.
class TestNoRevisionSynchronization < Test::Unit::TestCase
  def setup
    @project = DossierFixtures.scaffold_project('no_rev_sync')
  end

  def dispatch(task, **inputs)
    result = DossierFixtures.in_project(@project) { LLM.call_workflow(Research, task, inputs.transform_keys(&:to_s)) }
    raise result if result.is_a?(Exception)
    result
  end

  def build_question_claim_hypothesis_with_reviewed_links
    q = dispatch(:dossier_create, type: 'question', title: 'What does the intervention change?')['id']
    c = dispatch(:dossier_create, type: 'claim', title: 'Panel response',
                 content: "# Panel response\n\nPremise: [question](#{q}/README.md \"reviewed@1\").\n")['id']
    h = dispatch(:dossier_create, type: 'hypothesis', title: 'Mechanism via P',
                 content: "# Mechanism via P\n\nDepends on [premise](#{q}/README.md \"reviewed@1\") and [claim](#{c}/README.md \"reviewed@1\").\n")['id']
    # the QUESTION's links to its derived claim and hypothesis are
    # ORDINARY dossier links (identify, not pin)
    qlink = dispatch(:dossier_read, id: q, overview: true)['link']
    clink = dispatch(:dossier_read, id: c, overview: true)['link']
    hlink = dispatch(:dossier_read, id: h, overview: true)['link']
    dispatch(:dossier_update, id: q, expected_revision: 1, mode: 'append',
             content: "\n## Current answer\n\nDerived claim: #{clink}\nWorking hypothesis: #{hlink}\n\nBack to my own dossier: #{qlink}\n",
             change_kind: 'documentary', change_note: 'link derived records')
    [q, c, h]
  end

  def revisions_of(ids)
    ids.map { |id| dispatch(:dossier_read, id: id, overview: true)['revision'] }
  end

  def test_documentary_question_change_needs_no_claim_or_hypothesis_edit
    q, c, h = build_question_claim_hypothesis_with_reviewed_links
    before = revisions_of([q, c, h])

    dispatch(:dossier_update, id: q, expected_revision: 2, mode: 'append',
             content: "\nFormatting note: see store conventions.\n",
             change_kind: 'documentary', change_note: 'documentary note')

    links = dispatch(:dossier_backlinks, id: q)['links']
    premise = links.find { |l| l['relation'] == 'reviewed_premise' }
    assert_equal 'current', premise['review_status'],
                 'documentary change after a review leaves the review current'
    assert premise['changes'].empty?

    # neither the claim nor the hypothesis needed any edit
    assert_equal [before[1], before[2]], revisions_of([c, h]),
                 'a documentary change on a reviewed premise must not cascade edits'
  end

  def test_scientific_question_change_flags_review_without_cascading
    q, c, h = build_question_claim_hypothesis_with_reviewed_links
    dispatch(:dossier_update, id: q, expected_revision: 2, mode: 'append',
             content: "\n## Refined premise\n\nEndpoint is now the doubled measure, not the raw score.\n",
             change_kind: 'scientific', change_note: 'endpoint redefined')

    links = dispatch(:dossier_backlinks, id: q)['links']
    premise = links.find { |l| l['relation'] == 'reviewed_premise' }
    assert_equal 'review_suggested', premise['review_status'],
                 'scientific change after a review suggests review'
    assert premise['changes'].any? { |ch| ch['change_kind'] == 'scientific' }

    # the flag itself advances NO revision anywhere: reporting is read-only
    assert_equal 3, dispatch(:dossier_read, id: q, overview: true)['revision']
    assert_equal 1, dispatch(:dossier_read, id: c, overview: true)['revision']
    assert_equal 1, dispatch(:dossier_read, id: h, overview: true)['revision']
  end

  def test_fixing_a_link_in_the_claim_leaves_the_question_current
    q, c, h = build_question_claim_hypothesis_with_reviewed_links
    dispatch(:dossier_update, id: c, expected_revision: 1, mode: 'append',
             content: "\nReference correction.\n", change_kind: 'documentary',
             change_note: 'fix link path')

    # question's own reviewed relationships remain current; the claim
    # simply moved a revision without any scientific change
    links = dispatch(:dossier_backlinks, id: q)['links']
    premise = links.find { |l| l['relation'] == 'reviewed_premise' }
    assert_equal 'current', premise['review_status']
    assert_equal 2, dispatch(:dossier_read, id: q, overview: true)['revision'],
                 'question unchanged by a documentary edit in the claim'
  end

  def test_reassessment_advances_the_reviewed_revision_only_on_re_review
    q, c, h = build_question_claim_hypothesis_with_reviewed_links
    dispatch(:dossier_update, id: q, expected_revision: 2, mode: 'append',
             content: "\n## Refined premise\n\nDoubled measure.\n",
             change_kind: 'scientific', change_note: 'endpoint redefined')

    # genuine re-review: the claim author re-reads and rewrites the
    # reference to the version actually re-examined (revision 3)
    doc = dispatch(:dossier_read, id: c)
    dispatch(:dossier_update, id: c, expected_revision: doc['revision'], mode: 'replace_text',
             old_text: "[question](#{q}/README.md \"reviewed@1\")",
             new_text: "[question](#{q}/README.md \"reviewed@3\")",
             change_kind: 'scientific', change_note: 'reassessed against refined premise')

    links = dispatch(:dossier_backlinks, id: q)['links']
    premise = links.find { |l| l['relation'] == 'reviewed_premise' }
    assert_equal 3, premise['reviewed_revision']
    assert_equal 'current', premise['review_status'],
                 'after genuine reassessment the new baseline is current'
    assert_equal 3, dispatch(:dossier_read, id: q, overview: true)['revision'],
                 'question revision untouched by the claim re-review'
    assert_equal 1, dispatch(:dossier_read, id: h, overview: true)['revision'],
                 'hypothesis kept its older baseline: it was not re-reviewed'
  end

  def test_ordinary_links_to_derived_claims_never_pin_revisions
    q, c, h = build_question_claim_hypothesis_with_reviewed_links
    # the question's link to the claim is ORDINARY: identify, not pin
    links = dispatch(:dossier_backlinks, id: c)['links']
    from_question = links.find { |l| l['id'] == q }
    assert from_question, 'question-to-claim ordinary link discovered'
    assert_equal 'mention', from_question['relation'],
                 'ordinary dossier links identify the dossier, independent of revision'
    assert_nil from_question['review_status']

    # every scientific change to the claim leaves the question untouched
    dispatch(:dossier_update, id: c, expected_revision: 1, mode: 'append',
             content: "\nBounded to the measured window.\n",
             change_kind: 'scientific', change_note: 'scope narrowed')
    assert_equal 2, dispatch(:dossier_read, id: q, overview: true)['revision'],
                 'a newer scientific revision of a derived claim does not require an edit to the question'
  end

  def test_historical_evidence_citation_stays_resolvable_across_revisions
    q, c, h = build_question_claim_hypothesis_with_reviewed_links
    source = File.join(@project, 'tbl.tsv')
    File.binwrite(source, "x\t1\n")
    receipt = dispatch(:evidence_attach, id: q, expected_revision: 2,
                       items: [{ source: source, slot: 'tables' }].to_json)['items'].first

    # documentary + scientific churn afterwards, attachment replaced once
    dispatch(:dossier_update, id: q, expected_revision: 3, mode: 'append',
             content: "\nNote.\n", change_kind: 'documentary')
    File.binwrite(source, "x\t2\n")
    dispatch(:evidence_attach, id: q, expected_revision: 4,
             items: [{ source: source, slot: 'tables', replace: true }].to_json)

    # the ORIGINAL retained evidence remains resolvable at the pinned
    # revision, byte-identical
    old = dispatch(:evidence_read, **receipt['evidence_read'])
    assert_equal "x\t1\n", old['content']
    assert_equal 3, old['revision']
    new = dispatch(:evidence_read, id: q, attachment: 'tables/tbl.tsv')
    assert_equal "x\t2\n", new['content']
  end

  def test_integrity_operations_never_mutate_dossiers
    q, c, h = build_question_claim_hypothesis_with_reviewed_links
    source = File.join(@project, 'tbl.tsv')
    File.binwrite(source, "x\t1\n")
    dispatch(:evidence_attach, id: q, expected_revision: 2,
             items: [{ source: source, slot: 'tables' }].to_json)

    before = revisions_of([q, c, h])

    3.times { dispatch(:dossier_check, id: q) }
    3.times { dispatch(:dossier_check) }
    dispatch(:dossier_backlinks, id: q)
    dispatch(:dossier_backlinks, id: c)
    dispatch(:dossier_history, id: q)
    dispatch(:dossier_history, id: q, detail: 'full')
    dispatch(:dossier_read, id: q, revision: 1)
    dispatch(:dossier_read, id: c, outline: true)
    dispatch(:evidence_read, id: q, attachment: 'tables/tbl.tsv')

    assert_equal before, revisions_of([q, c, h]),
                 'checks, backlinks, history and reads must create no revisions'
    chk = dispatch(:dossier_check, id: q)
    assert_equal 'ok', chk['dossiers'].first['status']
  end

  def test_syncing_all_references_to_current_revisions_is_not_forced
    q, c, h = build_question_claim_hypothesis_with_reviewed_links
    # a wave of documentary edits (the shape that triggered the loop)
    4.times do |i|
      dispatch(:dossier_update, id: q, expected_revision: 2 + i, mode: 'append',
               content: "\nNote #{i}.\n", change_kind: 'documentary',
               change_note: "note #{i}")
    end
    # the old baselines are STILL current: every intervening change is
    # documentary, so no tool output suggests an edit, and the numbers
    # are larger without any scientific reason to refresh them
    [q, c, h].each do |id|
      dispatch(:dossier_check, id: id)['dossiers'].each do |d|
        assert_equal 'ok', d['status'],
                     'a larger revision number on a linked dossier is not a finding'
        assert_empty d['findings']
      end
    end
    links = dispatch(:dossier_backlinks, id: q)['links']
    premise = links.find { |l| l['relation'] == 'reviewed_premise' }
    assert_equal 'current', premise['review_status']
  end
end
