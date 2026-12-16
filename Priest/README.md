Priest: belief-corpus reflection agent

A belief-maintenance and reflection workflow over a `Document::Corpus` of
belief statements: beliefs are added and listed from a persistent corpus
(`Scout.var.corpus.Priest`), and reflection runs `Decider` decision
queries over the corpus to score each belief for and against. All four
tasks are `export_exec`'d, so other agents can call them as tools; the
`reflect`/`ponder` chat tasks answer with the stance JSON as an assistant
message.

# Tasks

## add_belief

Add a belief

The `belief` input is the one-sentence belief statement (required); the
`code` input is a belief identification code with no ":" allowed,
defaulting to a digest of the statement. The belief is stored as a
document in the `Belief` corpus under `Scout.var.corpus.Priest`, and the
document id is returned.

## list_beliefs

List current beliefs

Returns the current `Belief` corpus as a TSV of its belief documents.

## reflect

Take a moment to reflect on the current belief system

A chat task over the whole belief corpus: every belief is pondered (scored
for and against via a `Decider` request) and the resulting stance is
answered as a JSON assistant message.

## ponder

Take a moment to reflect on an stated belief

A chat task for one stated belief (required `belief` input): scores it for
and against via a `Decider` request and answers with the stance JSON as
an assistant message.
