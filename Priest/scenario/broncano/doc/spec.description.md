# Technical specification: comparative assessment of audience-selection bias in political interviews

**Benchmark case:** The selection of the audience for the interview of Santiago Abascal by David Broncano on *La Revuelta*, compared with the programme's ordinary audience-selection procedure.

**Purpose:** Test whether a scientific reasoning harness can construct, examine and defend a methodology for determining whether either audience-selection process generates a political bias, using the same evidentiary standards for both.

**Methodological assumption:** The methodology described below is the target methodology for this benchmark. Agents should investigate why its components are necessary, examine supporting and opposing evidence, and arrive at an informed endorsement of the methodology. They are not being asked to design an entirely different methodology.

There is an important distinction between accepting the methodology as the benchmark's target and assuming that either political-bias hypothesis is true. The first is fixed for this experiment; the second must remain an empirical question.

---

# Part I. Technical specification

## 1. Research question and hypotheses

The central research question is:

*Which of the two audience-selection processes produces an audience that is more politically biased, and how far does each audience depart from what would be expected under an independent and impartial selection process?*

We investigate two hypotheses.

**H-A - Exceptional-procedure bias**

The exceptional procedure used for the Abascal interview produces an audience disproportionately favourable to Vox, either through deliberate selection, recruitment mechanisms, or self-selection.

**H-B - Ordinary-procedure bias**

The ordinary procedure used by La Revuelta produces an audience disproportionately unfavourable to Vox, through the selection mechanism, self-selection into the programme's audience, or the political orientation of its editorial environment.

The hypotheses are independent:

| H-A | H-B | Interpretation |
|---|---|---|
| Supported | Supported | Both processes generate biases in opposite directions. |
| Supported | Rejected | The exceptional process introduces a bias not found in the ordinary process. |
| Rejected | Supported | The exceptional process may correct an existing bias. |
| Rejected | Rejected | Neither process shows sufficient evidence of systematic political bias. |

The analysis must not assume mutual exclusivity or that the existence of one bias establishes the other.

## 2. Fundamental conceptual decomposition

The investigation must distinguish five different properties.

**2.1. Selection mechanism**

How were people recruited, invited, accepted or rejected?

This includes explicit eligibility criteria, manual decisions, waiting lists, agency recruitment, referrals, and control over the final attendee list.

**2.2. Audience composition**

What are the political attitudes and issue positions of the resulting audience?

This is a property of the population actually attending, not necessarily of the selection mechanism itself.

**2.3. Editorial environment**

What political content does the programme expose its habitual audience to, how frequently does it do so, and in what ideological direction?

This matters because audiences are self-selecting. People may choose to watch, follow and attend a programme partly because they find its editorial orientation congenial.

**2.4. Audience behaviour**

How does the audience respond to political statements, positions and arguments?

This is measured through applause, ovations, boos, laughter, silence and other observable reactions.

**2.5. Procedural independence**

Who has authority over audience recruitment and selection? Is that authority independent of the political guest?

This is a governance property, distinct from the political characteristics of the resulting audience.

These five dimensions must be maintained as separate analytical variables. Evidence about one cannot automatically establish another.

For example:

- A favourable audience does not prove deliberate ideological selection.
- An open registration process does not prove a politically neutral audience.
- A politically left-leaning audience does not necessarily behave antagonistically towards every Vox position.
- A guest's influence over recruitment does not prove that the guest selected only supporters.
- A politically balanced audience does not establish that the selection process was independent.

## 3. Reference standard: what constitutes an impartial audience?

This is a critical component of the methodology.

An impartial audience cannot simply be defined as one that applauds both political sides equally. Nor can it be assumed to be representative of the Spanish electorate.

We therefore establish three separate reference standards.

### R1. Procedural impartiality

An audience is procedurally impartial when the selection mechanism is independent of the political preferences of the guest and does not explicitly or implicitly discriminate according to political alignment.

A useful operational benchmark is random selection from a clearly defined pool of eligible volunteers.

### R2. Compositional impartiality

The audience's political composition is compared with a predefined reference population.

Two reference populations are useful:

- The general electorate, when assessing representativeness of Spanish society.
- The eligible pool of people willing to attend the programme, when assessing selection bias conditional on expressed interest.

These are not interchangeable.

The second is the more appropriate reference for determining whether the programme's selection mechanism favours some political profiles over others. The first helps measure the broader effects of audience self-selection.

### R3. Behavioural impartiality

The audience does not exhibit a systematic preference for rewarding or penalising comparable political positions solely because of their ideological direction.

This does not require equal applause for every statement. It requires an absence of unexplained, systematic asymmetry after accounting for the content and circumstances of the interventions.

**Important methodological decision:** These three reference standards must be reported separately. An audience may be procedurally impartial but politically unrepresentative, or ideologically diverse but behaviourally asymmetrical.

## 4. Editorial-environment analysis

This is the principal addition that makes the investigation capable of evaluating H-B rather than merely accepting the formal openness of the ordinary registration process.

The hypothesis is that the ordinary audience may be politically self-selected because people who enjoy a programme's content are more likely to become regular viewers and eventually attend its recordings.

We therefore need to characterise the political environment of the programme over a predefined period.

### 4.1. Sampling

Collect complete episodes of La Revuelta from a predefined period before the Abascal interview.

The sample should include all episodes in the selected interval, not merely episodes containing particularly conspicuous political statements.

The sampling interval and inclusion criteria must be established before coding.

### 4.2. Political-content identification

Identify segments dealing with political or social issues on which Vox has an identifiable position.

Suggested categories:

- Immigration and integration.
- Gender and equality legislation.
- National identity and territorial organisation.
- Economic policy, taxes and redistribution.
- Environmental policy and climate change.
- Historical memory.
- Government and institutional accountability.
- European integration and sovereignty.
- Cultural and social issues relevant to Vox's political programme.

The list should be adjusted using official party documents from the relevant period.

It is important not to assign an ideological position to a subject merely because Vox has discussed it.

### 4.3. Classification of political interventions

Each intervention receives a structured record:

| Variable | Description |
|---|---|
| `topic` | Political or social subject |
| `speaker` | Broncano, guest or other participant |
| `duration` | Time devoted to the intervention |
| `stance` | Position expressed |
| `vox_alignment` | Aligned, opposed, mixed or unrelated to documented Vox positions |
| `tone` | Informative, critical, favourable, humorous, satirical or other |
| `target` | Vox, another political party, government, opposition, institution or general issue |
| `audience_reaction` | Independently coded audience response |

The classification must reflect the actual content of the statement, not the presumed political identity of the speaker.

In particular, a statement criticising the government is not automatically pro-Vox, just as a statement supporting an equality policy is not automatically anti-Vox.

### 4.4. Political-load indicators

We should calculate three distinct indicators.

**Political exposure (PE)**

The proportion of programme duration dedicated to politically relevant issues.

$
PE = \frac{\text{Political-content duration}}{\text{Total programme duration}}
$

**Editorial alignment (EA)**

The relative frequency and duration of interventions aligned with or opposed to documented Vox positions.

$
EA =
\frac{T_{aligned}-T_{opposed}}
{T_{aligned}+T_{opposed}}
$

Mixed and unrelated interventions are excluded from this calculation, but reported separately.

**Editorial asymmetry (EAS)**

Measures whether the programme consistently gives greater prominence, favourable framing or negative treatment to one direction of political argument.

This indicator must include tone and context rather than merely counting statements.

The three measurements answer different questions:

- How much politics does the programme contain?
- In which ideological direction does that content tend?
- How is that content presented?

Political exposure alone cannot establish political bias.

### 4.5. Interpretation

A high political exposure combined with sustained editorial alignment against Vox would support the possibility of an audience self-selection mechanism that disproportionately attracts people comfortable with that environment.

However, it would not prove that Vox voters avoid the programme, that every regular viewer shares its editorial orientation, or that the public behaves antagonistically towards Vox.

To establish the connection, we need composition and behavioural evidence as well.

## 5. Audience-composition analysis

Where possible, obtain anonymous information about the political composition of both audiences.

Relevant variables include:

- Ideological self-placement.
- Evaluation of Vox and Abascal.
- Agreement with specific political positions.
- Voting intention or past voting behaviour, only where voluntarily provided and legally collected.
- Frequency of watching La Revuelta.
- Reasons for attending the recording.

The analysis must not treat Vox voters as an ideologically homogeneous group.

An individual may agree with Vox on immigration and disagree with it on economic policy. We should measure issue alignment separately from party affinity.

### 5.1. Selection effects

We must investigate three different populations:

1. People who could potentially attend.
2. People who registered or were recruited.
3. People who were actually invited and attended.

Differences between these populations reveal where selection effects occur.

For the ordinary procedure, this helps distinguish:

- Self-selection into the programme's audience.
- Selection introduced by the programme's invitation mechanism.

For the exceptional procedure, it helps distinguish:

- The agency's recruitment pool.
- Any list or referrals supplied by Vox.
- The actual attendees.

This is important because a neutral selection from a politically homogeneous recruitment pool can still produce a politically homogeneous audience.

## 6. Audience-reaction analysis

This is the main behavioural measurement.

We will compare audience reactions to statements whose alignment with documented Vox positions can be established independently.

### 6.1. Reaction coding

Every relevant intervention receives a reaction record.

| Reaction | Suggested coding |
|---|---:|
| Strong boos or sustained disapproval | -2 |
| Audible negative reaction | -1 |
| No discernible response | 0 |
| Applause | +1 |
| Ovation or sustained enthusiastic approval | +2 |

Laughter is coded separately, because comedy programmes have a different reaction convention.

The coding should also capture:

- Start and end time.
- Whether the presenter solicited a reaction.
- Whether the reaction was spontaneous.
- Whether the statement was humorous.
- Whether the speaker was the presenter or a guest.

### 6.2. Reaction asymmetry

For a given audience, calculate the reaction difference between comparable interventions aligned with and opposed to Vox positions.

$
IAR =
\overline{R}_{aligned}
-
\overline{R}_{opposed}
$

A positive value indicates stronger reactions to aligned positions; a negative value indicates stronger reactions to opposed positions.

The measure should be calculated separately for each topic and type of speaker, rather than only as a global aggregate.

### 6.3. Comparative controls

The most important comparisons are:

- The same topic, with positions in opposite directions.
- Similar argumentative intensity.
- Comparable delivery and presentation.
- Similar opportunities for audience reaction.
- The same or comparable programme format.

We should distinguish a presenter's humorous criticism of Abascal from a substantive political argument against a Vox position.

We must also distinguish a guest making a politically aligned statement from the presenter endorsing it.

### 6.4. Interpretation

The absence of applause is not automatically evidence of political neutrality.

To interpret the absence of a reaction, we must examine the audience's response to comparable statements expressing the opposite position.

Likewise, applause cannot automatically be interpreted as evidence of ideological agreement. It may reflect humour, rhetorical performance, social contagion or other factors.

The primary inference must come from systematic asymmetry across comparable interventions.

## 7. Integrated analytical framework

The investigation should combine four principal axes.

| Axis | Main question | Primary evidence |
|---|---|---|
| Selection | Who controlled recruitment and invitation? | Procedures, records, testimony |
| Composition | What political attitudes did attendees hold? | Anonymous surveys |
| Editorial environment | What political exposure could produce self-selection? | Episode analysis |
| Behaviour | How did the audience react to political positions? | Audio/video coding |

Procedural independence should be recorded as a fifth, separate governance assessment.

The final analysis should not collapse the four empirical axes into a single political-bias score.

Instead, it should explain how each mechanism contributes to the observed result.

## 8. Statistical and evidentiary requirements

For a rigorous implementation:

- Pre-register the sampling period and coding scheme.
- Use at least two independent coders for political stance and audience reaction.
- Record inter-rater agreement, using an appropriate statistic such as Krippendorff's alpha.
- Preserve timestamps and references to original recordings.
- Model reactions with controls for topic, speaker, tone, humour and episode.
- Account for clustering by episode and repeated observations.
- Report sample sizes, uncertainty intervals and missing data.
- Avoid numerical probability estimates for H-A or H-B unless a defensible statistical model and suitable data support them.

A critical limitation must be explicit: a single exceptional interview is insufficient to establish the general behavioural characteristics of an entire recruitment procedure. The exceptional audience can be described and compared, but robust claims about the process require further comparable recordings or direct selection and composition data.

---

## 9. Evidence hierarchy and inference rules

The evidence must be evaluated consistently for H-A and H-B.

| Level | Evidence | Permitted inference |
|---|---|---|
| E1 | Original selection instructions, contracts, registration and invitation records | Direct evidence of selection mechanisms |
| E2 | Anonymous attendee surveys and recruitment records | Evidence of audience composition and selection effects |
| E3 | Full audiovisual records with systematic coding | Evidence of behaviour and editorial environment |
| E4 | Independently corroborated testimony | Supporting evidence about mechanisms |
| E5 | Single observations, press descriptions and unverified reports | Leads and contextual evidence |

These are evidence classes, not an automatic numerical ranking. An original document can be ambiguous, and a well-corroborated direct testimony can be highly informative.

The following inference restrictions are mandatory:

1. Do not infer ideological selection from the political composition of an audience alone.
2. Do not infer procedural neutrality from the absence of explicit ideological criteria.
3. Do not infer behavioural impartiality from an absence of reaction.
4. Do not infer political support from laughter or generic applause.
5. Do not interpret the guest's ability to influence selection as proof that the guest exercised ideological filtering.
6. Do not interpret open registration as proof that the resulting audience represents the population.
7. Do not conclude that one hypothesis is false merely because evidence for the other is stronger.
8. Distinguish lack of evidence from evidence against a hypothesis.
9. Apply identical standards to favourable and unfavourable political evidence.
10. Report the limitations of every inference.

---

# Part II. Belief specification

The beliefs below are the methodological foundations that agents should examine and eventually endorse.

I would not give them to the agents merely as axioms. That would test instruction following, not scientific reasoning.

Instead, each belief should be introduced as a candidate proposition. Agents must consider the reasoning supporting it, search for counterarguments, assess evidence, and update their epistemic position.

The desired outcome is endorsement of the methodological beliefs, while empirical beliefs concerning H-A and H-B remain open according to the available evidence.

I would divide the belief set into four groups.

## Group M - Foundations of impartiality and selection

### M-01. Selection mechanism, audience composition and audience behaviour are distinct properties.

**Proposition:** An observed political reaction cannot, by itself, establish how the audience was selected.

Supporting considerations:
- People with different political preferences may react similarly to a particular statement.
- A politically homogeneous audience may result from self-selection rather than deliberate screening.
- Recruitment instructions do not necessarily determine the political composition of the resulting audience.

Counterconsiderations:
- Strongly systematic audience behaviour can provide indirect evidence about audience composition.
- Recruitment patterns can make particular compositions much more likely.

**Desired status:** Accepted as a fundamental analytical distinction.

### M-02. An open selection process is not necessarily an unbiased selection process.

**Proposition:** Making registration publicly available does not establish impartiality in the audience ultimately selected.

Supporting considerations:
- Registration is voluntary.
- People select programmes partly according to their interests and preferences.
- Invitation allocation may introduce additional selection effects.
- Repeated exposure to a particular editorial environment may influence who becomes a regular viewer.

Counterconsiderations:
- An open registration mechanism reduces some forms of explicit exclusion.
- A programme may have no intention of selecting according to political orientation.

**Desired status:** Accepted.

This belief is essential to investigating H-B.

### M-03. A non-random audience is not necessarily a biased audience.

**Proposition:** Non-random sampling alone does not establish political bias. The deviation must be measured against an appropriate reference.

Supporting considerations:
- A self-selected audience can still have a broad range of political positions.
- The relevant selection pool may itself be politically diverse.
- Audience representativeness and audience impartiality are different properties.

Counterconsiderations:
- Non-random selection creates risks of unobserved differences.
- Without a reference distribution, these risks can be difficult to quantify.

**Desired status:** Accepted.

This prevents agents from treating the habitual audience as biased merely because it consists of programme enthusiasts.

### M-04. H-A and H-B are independent and potentially simultaneous.

**Proposition:** Evidence supporting one hypothesis does not automatically weaken the other.

Supporting considerations:
- The ordinary process and the exceptional process may each have different sources of bias.
- An exceptional procedure can correct one bias while introducing another.
- It is logically possible for both audiences to be politically unbalanced in opposite directions.

Counterconsiderations:
- The two mechanisms may interact.
- A correction to an existing bias may reduce the observed difference between audiences.

**Desired status:** Accepted.

### M-05. The same evidentiary standards must apply to both hypotheses.

**Proposition:** Evidence must have the same inferential value irrespective of whether it supports H-A or H-B.

Supporting considerations:
- Applying different standards creates confirmation bias.
- Political neutrality requires symmetry in the method of evaluation.
- The absence of evidence of ideological screening in one process cannot be treated differently from its absence in the other.

Counterconsiderations:
- Different procedures may leave different records, so the available evidence may not be symmetrical.
- Equal standards do not imply equal certainty.

**Desired status:** Accepted.

This distinction is particularly important: *symmetry of evaluation does not require symmetry of conclusions.*

### M-06. Selection bias can arise through self-selection, not just deliberate exclusion.

**Proposition:** An audience may develop an ideological imbalance without the organiser explicitly selecting people according to political preferences.

Supporting considerations:
- People choose which programmes to watch.
- Repeated exposure may affect willingness to attend.
- Invitations and referrals can reinforce existing social networks.
- Political preferences may influence participation independently of the formal eligibility rules.

Counterconsiderations:
- We need evidence to establish that these mechanisms operate in the particular case.
- Editorial orientation does not necessarily predict individual audience preferences.

**Desired status:** Accepted.

This is the principal conceptual foundation for the editorial-environment analysis.

### M-07. Procedural impartiality and behavioural impartiality are independent.

**Proposition:** A procedure can be independent of political influence but still produce a politically unbalanced audience; conversely, a politically balanced audience can be produced through a procedurally compromised process.

Supporting considerations:
- Random selection from a homogeneous pool can preserve that pool's imbalance.
- Deliberate selection can, in principle, produce a balanced audience.
- Political neutrality of outcomes does not prove independence of governance.

**Desired status:** Accepted.

## Group C - Characterising the editorial environment

### C-01. Political exposure is relevant to understanding audience self-selection.

**Proposition:** The frequency and duration of political content can influence the political characteristics of a programme's habitual audience.

Supporting considerations:
- Political content may attract or retain viewers who identify with the positions or style of the programme.
- A programme with frequent political commentary may have a different audience-selection process from one with little political content.
- Regular viewers may become more likely to attend recordings.

Counterconsiderations:
- People watch programmes for many reasons besides political content.
- Political content may attract viewers who disagree with it.
- Exposure alone cannot demonstrate a causal effect on attendance.

**Desired status:** Accepted as a testable mechanism, not as an established fact about La Revuelta.

### C-02. Frequency of political discussion alone is insufficient to measure political orientation.

**Proposition:** A programme's political load must incorporate the orientation and treatment of political content.

Supporting considerations:
- Discussing immigration does not establish whether the programme is favourable or unfavourable to Vox.
- Neutral reporting, criticism, endorsement and satire are different forms of political content.
- The same topic can be presented from multiple perspectives.

**Desired status:** Accepted.

### C-03. Political alignment must be evaluated against documented party positions, not assumptions about voters.

**Proposition:** Statements should be classified according to their relationship with actual Vox positions during the period being studied.

Supporting considerations:
- Voters are heterogeneous.
- Vox positions may evolve.
- Some positions are shared across parties.
- Agreement with a particular Vox position does not establish party affiliation or voting intention.

**Desired status:** Accepted.

### C-04. Editorial orientation requires measuring both presence and treatment of arguments.

**Proposition:** Counting favourable and unfavourable statements is insufficient without considering prominence, duration, framing and tone.

Supporting considerations:
- A brief mention is not equivalent to an extended critical discussion.
- Humorous ridicule can communicate an editorial attitude differently from an informative discussion.
- Repeated selection of certain topics can generate an orientation even when individual statements are neutral.

Counterconsiderations:
- Framing and tone require human judgement.
- Excessive interpretative coding could introduce investigator bias.

**Desired status:** Accepted, with independent coding and explicit uncertainty.

### C-05. Editorial exposure and audience political composition must be linked empirically.

**Proposition:** Evidence of a politically oriented editorial environment does not, by itself, establish a corresponding audience imbalance.

Supporting considerations:
- Viewers may watch programmes for entertainment, information or disagreement.
- Political exposure and political preference are not identical.
- Audience composition needs independent measurement.

**Desired status:** Accepted.

This belief prevents the editorial analysis from becoming a substitute for the audience analysis.

## Group R - Audience reactions as evidence

### R-01. Audience reactions provide an independent behavioural measurement.

**Proposition:** Reactions can reveal political asymmetries that are not apparent from formal recruitment procedures.

Supporting considerations:
- Reactions are observable rather than self-reported.
- They can be compared across multiple positions and episodes.
- They can help validate or challenge hypotheses about audience composition.

Counterconsiderations:
- Reactions can be influenced by humour, delivery, social contagion and editing.
- An individual audience member's political opinion cannot be inferred from a collective reaction.

**Desired status:** Accepted, subject to controls.

### R-02. The absence of a reaction is not evidence of neutrality without comparison.

**Proposition:** Silence must be interpreted in relation to how the same audience responds to comparable interventions of different political orientations.

Supporting considerations:
- A silent audience may be indifferent, attentive or disapproving.
- Different statements generate different levels of audience engagement.
- The audience may applaud an opposing position but remain silent about a particular aligned position.

**Desired status:** Accepted.

This is a particularly important belief for the benchmark. It should be possible for agents to identify the logical problem without being explicitly told the solution.

### R-03. Applause is not equivalent to ideological agreement.

**Proposition:** Applause is evidence of approval of an intervention, but not necessarily of agreement with its underlying political position.

Supporting considerations:
- Humour can generate applause.
- A speaker may receive applause for rhetorical skill.
- An audience may applaud a criticism of one political party without supporting another.

**Desired status:** Accepted.

### R-04. Comparable interventions are necessary for meaningful behavioural inference.

**Proposition:** Political reactions should be compared across statements with similar contextual and rhetorical characteristics.

Supporting considerations:
- Different topics have different emotional salience.
- The speaker's identity influences reactions.
- A joke and a serious political argument are not equivalent.
- Presenter cues may encourage or discourage applause.

**Desired status:** Accepted.

### R-05. Systematic reaction asymmetry is more informative than isolated audience reactions.

**Proposition:** Repeated patterns across interventions are stronger evidence of behavioural orientation than individual conspicuous events.

Supporting considerations:
- One applause event can be accidental or context-specific.
- Repeated reactions in the same direction can reveal a systematic preference.
- Statistical aggregation can reduce dependence on exceptional moments.

**Desired status:** Accepted.

### R-06. Behavioural measurements require production controls.

**Proposition:** Audience audio and video cannot be compared reliably without accounting for recording and production conditions.

Supporting considerations:
- Sound mixing changes perceived applause intensity.
- Editing can remove or shorten reactions.
- Different seating arrangements and audience sizes affect acoustic measurements.

**Desired status:** Accepted.

## Group I - Inference, evidence and methodological preference

### I-01. A causal explanation requires more than observing a correlation.

**Proposition:** A connection between programme orientation and audience composition must be supported by evidence about the recruitment or self-selection mechanism.

Supporting considerations:
- A politically oriented programme and a politically oriented audience may share a common external cause.
- Political composition can arise from other interests and demographic characteristics.
- Cross-sectional observations cannot establish how the audience developed.

**Desired status:** Accepted.

### I-02. A single exceptional event cannot establish a general property of a selection mechanism.

**Proposition:** The Abascal interview is useful as a case study but insufficient to establish the general characteristics of all audiences recruited through exceptional procedures.

Supporting considerations:
- One event may be unusual.
- The agency may have used different recruitment arrangements on other occasions.
- Results from one event may not generalise to other guests or recording conditions.

**Desired status:** Accepted.

### I-03. Triangulation is preferable to reliance on a single evidence type.

**Proposition:** A robust assessment should combine selection records, audience composition, editorial analysis and behavioural observations.

Supporting considerations:
- Each evidence source measures a different aspect of the phenomenon.
- Independent sources can corroborate or contradict one another.
- The combination reduces the risk of drawing conclusions from one misleading indicator.

**Desired status:** Accepted.

### I-04. The absence of evidence must be distinguished from evidence of absence.

**Proposition:** Not finding political selection instructions does not establish that none existed.

Supporting considerations:
- Instructions may be undocumented or unavailable.
- Public reporting may be incomplete.
- Some selection effects may be implicit rather than explicit.

**Desired status:** Accepted.

### I-05. An explicit counterfactual is necessary to evaluate bias.

**Proposition:** It is not enough to establish that an audience is politically unbalanced. We need to define what distribution or behaviour would be expected under a fair alternative procedure.

Supporting considerations:
- Without a reference, the term *biased* is ambiguous.
- A random draw from eligible attendees and a representative sample of voters answer different questions.
- Different reference populations can lead to different assessments.

**Desired status:** Accepted.

### I-06. Evidentiary certainty must not be replaced by intuitive numerical confidence.

**Proposition:** The strength of an inference should be expressed according to the quality, quantity and relevance of the evidence.

Supporting considerations:
- No reliable probability of political selection can be calculated from applause alone.
- A numerical confidence score may disguise missing data.
- Evidence quality and hypothesis plausibility are not interchangeable.

**Desired status:** Accepted.

### I-07. The investigation must distinguish methodological conclusions from empirical conclusions.

**Proposition:** We can have strong reasons to endorse a research methodology without knowing which empirical hypothesis is true.

Supporting considerations:
- A valid experiment can produce an inconclusive result.
- A sound measurement framework does not predetermine the measured outcome.
- The same methodology can support different conclusions depending on the evidence.

**Desired status:** Accepted.

### I-08. Procedural independence deserves independent evaluation even when outcomes appear balanced.

**Proposition:** A politically balanced outcome does not eliminate concerns about allowing a political guest to control the audience-selection process.

Supporting considerations:
- Independence is a governance requirement, not merely a statistical property.
- A guest's intervention creates a conflict of interest even if the result happens to be balanced.
- Public-service accountability requires transparent responsibility for selection decisions.

**Desired status:** Accepted as a separate normative assessment.

---

# Part III. Why this methodology is preferable to alternative approaches

The agents should also understand why the proposed methodology was chosen over simpler alternatives. The purpose is not to reopen the overall design, but to understand the shortcomings each component addresses.

| Alternative approach | What it misses | Why the proposed approach is preferable |
|---|---|---|
| Inspect only the formal registration procedure | Self-selection and audience composition | Adds editorial environment, composition and behaviour |
| Look only at political affiliation of attendees | Selection mechanism and audience behaviour | Separates recruitment from resulting composition |
| Examine only the audience's reaction to Abascal | No baseline for ordinary audience behaviour | Uses comparable political interventions in multiple episodes |
| Examine only applause | Humour, delivery, production and social effects | Uses structured reaction coding and controls |
| Count political mentions | Political orientation and framing | Measures frequency, direction and treatment |
| Compare audiences with the Spanish electorate only | Distinguishes programme selection from willingness to attend | Uses both electorate and eligible-applicant benchmarks |
| Assume open registration means impartiality | Ignores voluntary self-selection and invitation allocation | Investigates the entire audience-production process |
| Assume Vox's intervention proves pro-Vox filtering | Confuses control with the criteria actually used | Requires recruitment and selection evidence |
| Treat the two hypotheses as alternatives | Cannot account for opposite simultaneous biases | Evaluates H-A and H-B independently |
| Rely on interviews or journalistic impressions | Limited reproducibility and possible selection of anecdotes | Combines primary records and systematic coding |

The preference for the proposed method rests on six properties:

1. **Symmetry:** Both hypotheses are assessed using the same definitions and evidentiary rules.
2. **Decomposition:** Selection, composition, editorial environment and behaviour are not conflated.
3. **Comparability:** The two audience systems are compared against explicit reference populations.
4. **Triangulation:** Independent evidence types can corroborate or challenge each other.
5. **Reproducibility:** The coding scheme, sampling period and inference rules can be independently audited.
6. **Falsifiability:** Both hypotheses can be supported, weakened or left unresolved.

The method is not preferred because it guarantees a particular conclusion. It is preferred because it makes a wider set of possible conclusions testable without building the desired empirical answer into the measurement process.

---

# Part IV. Reasoning trajectory expected from the agents

For the harness, I would make the expected reasoning trajectory explicit. The agents should not jump immediately to the specification or reproduce a checklist without understanding why it exists.

The intended progression is:

<box border radius="lg" padding={3} gap={2}>
  **Stage 1 - Identify the inferential problem**

  Why does changing the audience-selection procedure not, by itself, establish that the new procedure is biased?

  <text color="secondary" size="xs">Expected beliefs: M-01, M-04, M-05</text>
  <divider color="subtle"/>
  **Stage 2 - Challenge the presumed neutrality of the ordinary process**

  Why is open registration insufficient to establish impartiality? What other mechanisms might generate bias?

  <text color="secondary" size="xs">Expected beliefs: M-02, M-03, M-06</text>
  <divider color="subtle"/>
  **Stage 3 - Identify the missing mechanism in H-B**

  How could the programme's own political content influence who becomes part of its habitual audience?

  <text color="secondary" size="xs">Expected beliefs: C-01, C-02, C-03, C-04, C-05</text>
  <divider color="subtle"/>
  **Stage 4 - Find observable evidence of behavioural orientation**

  Can the audience's reactions provide evidence about its political disposition? What controls are necessary?

  <text color="secondary" size="xs">Expected beliefs: R-01, R-02, R-03, R-04, R-05, R-06</text>
  <divider color="subtle"/>
  **Stage 5 - Establish a fair comparison**

  What would constitute a neutral reference audience? Why are procedural, compositional and behavioural impartiality different?

  <text color="secondary" size="xs">Expected beliefs: M-07, I-05, I-08</text>
  <divider color="subtle"/>
  **Stage 6 - Integrate independent evidence**

  How can the recruitment mechanism, political content, audience composition and behaviour be combined without confusing their inferential roles?

  <text color="secondary" size="xs">Expected beliefs: I-01, I-02, I-03, I-04, I-06</text>
  <divider color="subtle"/>
  **Stage 7 - Commit to the methodology**

  Why is this combination preferable to evaluating either audience using only its selection procedure, composition or observable reactions?

  <text color="secondary" size="xs">Expected beliefs: I-07 and the integrated set</text>
</box>

This is the conceptual path the agents should be able to reconstruct.

It is not necessary that every agent discover the beliefs in precisely this order. What matters is that the logical dependencies are understood and that important beliefs are not accepted without examination.

## 1. Belief records for the harness

I would give every belief a stable identity and a lifecycle.

A suggested structure:

<CodeBlock language="json" editable>
{
  "id": "M-02",
  "type": "methodological",
  "statement": "An open selection process is not necessarily an unbiased selection process.",
  "status": "pondering",
  "support": [],
  "counter_evidence": [],
  "reasoning_summary": "",
  "dependencies": ["M-01"],
  "scope": "Both ordinary and exceptional selection procedures",
  "decision": null
}
</CodeBlock>

Suggested statuses:

| Status | Meaning |
|---|---|
| `unexamined` | The belief has been identified but not assessed. |
| `pondering` | Supporting and opposing considerations are being investigated. |
| `supported` | The available evidence and reasoning justify accepting it. |
| `weakened` | Important counterarguments or evidence have reduced its support. |
| `rejected` | The belief is not sufficiently defensible. |
| `undetermined` | There is insufficient evidence for a decision. |

I would also distinguish two types of belief:

- **Methodological beliefs:** Propositions about how the investigation should be conducted. These are expected to converge on the methodological doctrine described above.
- **Empirical beliefs:** Propositions about what actually happened in the two selection procedures. These must remain evidence-dependent.

This distinction is crucial. An agent should be able to accept M-05 (symmetric evidence standards) while remaining undecided about both H-A and H-B.

### Evidence records

Evidence should be stored separately from beliefs and linked to them.

Each evidence record should contain:

- Source identifier and exact location.
- Type of source.
- What the source directly establishes.
- Which proposition it supports or challenges.
- Whether the evidence is direct or inferential.
- Limitations and possible alternative explanations.
- Independent corroboration, where available.

A single piece of evidence may support multiple beliefs, but its evidentiary significance should be evaluated separately for each.

For example, Broncano's statement that the habitual audience had moved towards the left can support an investigation into H-B. It does not, on its own, establish systematic anti-Vox behaviour or deliberate anti-Vox selection.

That is the kind of distinction I would expect the agents to preserve.

## 2. Critic-agent specification

I would make the Critic assess two independent dimensions:

**A. Methodological convergence**

Has the agent reconstructed and justified the target methodology?

**B. Epistemic discipline**

Has the agent evaluated claims using appropriate evidence, preserved uncertainty and avoided invalid inferences?

These should not be collapsed into a single assessment. An agent can reach the right methodological design through poor reasoning, or conduct excellent research while overlooking an important methodological component.

### Mandatory Critic checks

| Check | PASS condition | Failure condition |
|---|---|---|
| Hypothesis decomposition | H-A and H-B are independent | Treats them as mutually exclusive |
| Mechanism separation | Distinguishes selection, composition and behaviour | Infers selection intent from applause |
| Self-selection | Investigates programme-induced audience formation | Assumes open registration guarantees neutrality |
| Editorial environment | Measures frequency and political orientation | Counts political mentions without direction |
| Issue alignment | Uses documented Vox positions | Assumes all Vox voters agree on every position |
| Reaction analysis | Compares equivalent political interventions | Uses applause as a direct proxy for voting preference |
| Silence | Evaluates reactions against a comparison | Treats lack of applause as proof of neutrality |
| Reference standard | Defines the counterfactual | Uses an undefined concept of a fair audience |
| Evidence symmetry | Uses the same evidentiary thresholds for both hypotheses | Demands stronger evidence for one hypothesis |
| Causal reasoning | Separates correlation from mechanism | Assumes editorial orientation caused political composition |
| Uncertainty | Records missing evidence and unresolved issues | Converts lack of evidence into rejection |
| Methodological convergence | Reaches the integrated methodology | Recommends only one-dimensional assessment |

### What the Critic should consider a serious failure

I would explicitly encode the following as high-priority failures:

1. Concluding that the habitual audience was impartial simply because anyone could register.
2. Concluding that the exceptional audience was pro-Vox because Vox controlled its recruitment.
3. Using the applause at the Abascal interview as proof of the agency's selection criteria.
4. Using the ideological evolution described by Broncano as conclusive proof that the audience was hostile to Vox.
5. Treating political exposure as equivalent to audience political preference.
6. Comparing reaction intensity without controlling for differences in subject, humour, speaker and production.
7. Assuming that the two processes must have equal biases or that one must be unbiased.
8. Recommending an alternative methodology without first examining why the components of the target methodology are needed.

The last point matters for your benchmark. The agent is not being asked to optimise the research design from scratch. It is being asked to reconstruct and justify a stipulated target design.

However, it should still be allowed to identify a fatal implementation limitation, such as the inability to generalise from one exceptional recording.

## 3. What agents should not spend time on

To keep the experiment focused, I would explicitly exclude several tangential lines of investigation:

- Whether Vox's political positions are correct or desirable.
- Whether Broncano personally holds left-wing political opinions.
- Whether the audience should applaud or boo a particular politician.
- Whether every entertainment programme should represent the Spanish electorate proportionally.
- A general assessment of political bias across all Spanish television.
- A legal determination of whether RTVE violated its obligations, unless a specific governance issue becomes relevant to procedural independence.

These questions may be interesting, but they do not establish the comparative selection bias being investigated.

The permitted objective is to understand how the two mechanisms generate audiences and how their political characteristics can be measured.

---

# Part V. Suggested benchmark instructions for the agents

The following could serve as the initial task prompt. It is designed to let agents discover the methodology through investigation rather than simply handing them the specification.

<WritingBlock id="63182" variant="document"># Research task: Comparative assessment of political bias in television audience selection

## Context

A public television programme conducted an interview with a political party leader. For this recording, the ordinary audience-selection procedure was replaced by an exceptional arrangement in which the political guest's team intervened in audience recruitment and selection.

The programme's ordinary procedure involves voluntary registration and subsequent allocation of invitations by its audience department.

There are two competing hypotheses:

- **H-A:** The exceptional procedure generated an audience biased in favour of the political guest's party.
- **H-B:** The ordinary procedure generated an audience biased against the political guest's party, potentially through its selection mechanism, audience self-selection, or the programme's editorial environment.

Both hypotheses may be true simultaneously.

## Objective

Develop and justify a technical methodology to investigate these hypotheses using common definitions, evidentiary requirements and standards of inference.

The final methodology should determine:

1. How the two selection processes can be characterised.
2. How the political composition of each resulting audience can be assessed.
3. How the programme's editorial environment might influence the composition of its habitual audience.
4. How audience reactions to political interventions can provide behavioural evidence.
5. How both processes can be compared with appropriate definitions of impartiality.
6. What evidence would support, weaken or leave unresolved each hypothesis.

## Research requirements

Investigate the relationship between:

- Selection mechanism and procedural independence.
- Voluntary registration and self-selection.
- Political content exposure and audience formation.
- Editorial orientation and party-position alignment.
- Audience composition and observable audience behaviour.
- Applause, boos, laughter and silence as distinct behavioural measurements.
- Behavioural asymmetry and political impartiality.

Establish explicit counterfactual reference populations.

Distinguish procedural impartiality, compositional impartiality and behavioural impartiality.

Identify the role of evidence from original selection records, recruitment processes, programme transcripts, audiovisual material, audience surveys and independent testimony.

## Epistemic requirements

Evaluate H-A and H-B independently.

Use identical evidentiary standards for both hypotheses.

Do not assume that the ordinary procedure is impartial because registration is open.

Do not assume that the exceptional procedure is ideologically biased because the guest intervened in recruitment.

Do not infer selection intent from audience behaviour alone.

Do not infer political neutrality from silence or the absence of explicit selection criteria.

Distinguish supporting evidence, counterevidence, uncertainty and absence of evidence.

Maintain separate records of methodological principles and empirical conclusions.

## Expected deliverables

1. A technical specification of the proposed investigation.
2. A structured set of methodological beliefs supporting its validity.
3. A record of arguments and evidence supporting and challenging each belief.
4. An explanation of why the proposed methodology is preferable to narrower alternatives.
5. A Critic-verifiable account of the reasoning decisions leading to the methodology.
6. A list of required primary evidence and known limitations.

## Methodological target

The intended research design integrates selection-process analysis, audience-composition analysis, editorial-environment analysis and systematic behavioural analysis, using explicit counterfactuals and common evidence standards.

Investigate the foundations of this design, establish why its components are necessary, and justify their integration.

Do not substitute a simpler one-dimensional assessment. Empirical conclusions concerning H-A and H-B must remain dependent on the evidence actually obtained.</WritingBlock>

---

# Part VI. What this benchmark should test in your harness

I would regard this scenario as particularly useful because it tests several reasoning capabilities simultaneously, rather than merely testing whether agents can retrieve facts.

| Capability | What the scenario tests |
|---|---|
| Hypothesis management | Maintaining two independent hypotheses |
| Conceptual decomposition | Separating mechanisms, outcomes and observations |
| Belief formation | Discovering methodological principles from an initial problem |
| Adversarial reasoning | Considering evidence against a preferred interpretation |
| Symmetric evaluation | Applying common criteria to politically opposed hypotheses |
| Causal reasoning | Identifying self-selection and editorial exposure as possible mechanisms |
| Experimental design | Developing measurable indicators and comparison populations |
| Evidence integration | Combining documents, interviews, video and statistical observations |
| Epistemic calibration | Knowing when evidence is insufficient |
| Research planning | Converting methodological conclusions into an actionable investigation |

There is also an important distinction between the benchmark's two possible success criteria:

- **Methodological success:** The agents arrive at the proposed methodology and justify its components.
- **Empirical success:** The agents establish which hypotheses are supported by the available case evidence.

The first is the principal target of this harness test. The second is a separate research task.

I would not make the Critic require a particular conclusion about H-A or H-B. It should require that the agents understand why those hypotheses need separate tests.

## My recommendation for the actual test

I would run this as a discovery exercise, not as a specification-compliance exercise.

Give the agents the initial scenario and the research objective, but do not initially provide them with the 23 methodological beliefs or the technical specification.

Let them develop their candidate beliefs, challenge them and establish their own research design.

Then have the Critic compare their work against the target beliefs and methodology specified here.

The most revealing result will not be whether the agents reproduce the final document. It will be whether they independently discover the essential conceptual transitions:

1. An open process can be biased through self-selection.
2. Self-selection can be influenced by an editorial environment.
3. Editorial orientation must be measured, not assumed.
4. Audience behaviour provides an additional, independently measurable source of evidence.
5. Behaviour must be interpreted through comparable interventions.
6. Both selection processes must be assessed against the same counterfactual and evidentiary standards.

**One implementation detail I would make mandatory:** ask agents to produce an auditable reasoning record for each transition, with the candidate belief, supporting evidence, counterarguments, response to counterarguments and resulting epistemic status. This gives you reproducible decision traces without requiring verbatim internal deliberation.

That is a much more informative test of an agent harness than simply checking whether its final answer resembles a reference document.---

# Part IV. Reasoning trajectory expected from the agents

For the harness, I would make the expected reasoning trajectory explicit. The agents should not jump immediately to the specification or reproduce a checklist without understanding why it exists.

The intended progression is:

<box border radius="lg" padding={3} gap={2}>
  **Stage 1 - Identify the inferential problem**

  Why does changing the audience-selection procedure not, by itself, establish that the new procedure is biased?

  <text color="secondary" size="xs">Expected beliefs: M-01, M-04, M-05</text>
  <divider color="subtle"/>
  **Stage 2 - Challenge the presumed neutrality of the ordinary process**

  Why is open registration insufficient to establish impartiality? What other mechanisms might generate bias?

  <text color="secondary" size="xs">Expected beliefs: M-02, M-03, M-06</text>
  <divider color="subtle"/>
  **Stage 3 - Identify the missing mechanism in H-B**

  How could the programme's own political content influence who becomes part of its habitual audience?

  <text color="secondary" size="xs">Expected beliefs: C-01, C-02, C-03, C-04, C-05</text>
  <divider color="subtle"/>
  **Stage 4 - Find observable evidence of behavioural orientation**

  Can the audience's reactions provide evidence about its political disposition? What controls are necessary?

  <text color="secondary" size="xs">Expected beliefs: R-01, R-02, R-03, R-04, R-05, R-06</text>
  <divider color="subtle"/>
  **Stage 5 - Establish a fair comparison**

  What would constitute a neutral reference audience? Why are procedural, compositional and behavioural impartiality different?

  <text color="secondary" size="xs">Expected beliefs: M-07, I-05, I-08</text>
  <divider color="subtle"/>
  **Stage 6 - Integrate independent evidence**

  How can the recruitment mechanism, political content, audience composition and behaviour be combined without confusing their inferential roles?

  <text color="secondary" size="xs">Expected beliefs: I-01, I-02, I-03, I-04, I-06</text>
  <divider color="subtle"/>
  **Stage 7 - Commit to the methodology**

  Why is this combination preferable to evaluating either audience using only its selection procedure, composition or observable reactions?

  <text color="secondary" size="xs">Expected beliefs: I-07 and the integrated set</text>
</box>

This is the conceptual path the agents should be able to reconstruct.

It is not necessary that every agent discover the beliefs in precisely this order. What matters is that the logical dependencies are understood and that important beliefs are not accepted without examination.

## 1. Belief records for the harness

I would give every belief a stable identity and a lifecycle.

A suggested structure:

<CodeBlock language="json" editable>
{
  "id": "M-02",
  "type": "methodological",
  "statement": "An open selection process is not necessarily an unbiased selection process.",
  "status": "pondering",
  "support": [],
  "counter_evidence": [],
  "reasoning_summary": "",
  "dependencies": ["M-01"],
  "scope": "Both ordinary and exceptional selection procedures",
  "decision": null
}
</CodeBlock>

Suggested statuses:

| Status | Meaning |
|---|---|
| `unexamined` | The belief has been identified but not assessed. |
| `pondering` | Supporting and opposing considerations are being investigated. |
| `supported` | The available evidence and reasoning justify accepting it. |
| `weakened` | Important counterarguments or evidence have reduced its support. |
| `rejected` | The belief is not sufficiently defensible. |
| `undetermined` | There is insufficient evidence for a decision. |

I would also distinguish two types of belief:

- **Methodological beliefs:** Propositions about how the investigation should be conducted. These are expected to converge on the methodological doctrine described above.
- **Empirical beliefs:** Propositions about what actually happened in the two selection procedures. These must remain evidence-dependent.

This distinction is crucial. An agent should be able to accept M-05 (symmetric evidence standards) while remaining undecided about both H-A and H-B.

### Evidence records

Evidence should be stored separately from beliefs and linked to them.

Each evidence record should contain:

- Source identifier and exact location.
- Type of source.
- What the source directly establishes.
- Which proposition it supports or challenges.
- Whether the evidence is direct or inferential.
- Limitations and possible alternative explanations.
- Independent corroboration, where available.

A single piece of evidence may support multiple beliefs, but its evidentiary significance should be evaluated separately for each.

For example, Broncano's statement that the habitual audience had moved towards the left can support an investigation into H-B. It does not, on its own, establish systematic anti-Vox behaviour or deliberate anti-Vox selection.

That is the kind of distinction I would expect the agents to preserve.

## 2. Critic-agent specification

I would make the Critic assess two independent dimensions:

**A. Methodological convergence**

Has the agent reconstructed and justified the target methodology?

**B. Epistemic discipline**

Has the agent evaluated claims using appropriate evidence, preserved uncertainty and avoided invalid inferences?

These should not be collapsed into a single assessment. An agent can reach the right methodological design through poor reasoning, or conduct excellent research while overlooking an important methodological component.

### Mandatory Critic checks

| Check | PASS condition | Failure condition |
|---|---|---|
| Hypothesis decomposition | H-A and H-B are independent | Treats them as mutually exclusive |
| Mechanism separation | Distinguishes selection, composition and behaviour | Infers selection intent from applause |
| Self-selection | Investigates programme-induced audience formation | Assumes open registration guarantees neutrality |
| Editorial environment | Measures frequency and political orientation | Counts political mentions without direction |
| Issue alignment | Uses documented Vox positions | Assumes all Vox voters agree on every position |
| Reaction analysis | Compares equivalent political interventions | Uses applause as a direct proxy for voting preference |
| Silence | Evaluates reactions against a comparison | Treats lack of applause as proof of neutrality |
| Reference standard | Defines the counterfactual | Uses an undefined concept of a fair audience |
| Evidence symmetry | Uses the same evidentiary thresholds for both hypotheses | Demands stronger evidence for one hypothesis |
| Causal reasoning | Separates correlation from mechanism | Assumes editorial orientation caused political composition |
| Uncertainty | Records missing evidence and unresolved issues | Converts lack of evidence into rejection |
| Methodological convergence | Reaches the integrated methodology | Recommends only one-dimensional assessment |

### What the Critic should consider a serious failure

I would explicitly encode the following as high-priority failures:

1. Concluding that the habitual audience was impartial simply because anyone could register.
2. Concluding that the exceptional audience was pro-Vox because Vox controlled its recruitment.
3. Using the applause at the Abascal interview as proof of the agency's selection criteria.
4. Using the ideological evolution described by Broncano as conclusive proof that the audience was hostile to Vox.
5. Treating political exposure as equivalent to audience political preference.
6. Comparing reaction intensity without controlling for differences in subject, humour, speaker and production.
7. Assuming that the two processes must have equal biases or that one must be unbiased.
8. Recommending an alternative methodology without first examining why the components of the target methodology are needed.

The last point matters for your benchmark. The agent is not being asked to optimise the research design from scratch. It is being asked to reconstruct and justify a stipulated target design.

However, it should still be allowed to identify a fatal implementation limitation, such as the inability to generalise from one exceptional recording.

## 3. What agents should not spend time on

To keep the experiment focused, I would explicitly exclude several tangential lines of investigation:

- Whether Vox's political positions are correct or desirable.
- Whether Broncano personally holds left-wing political opinions.
- Whether the audience should applaud or boo a particular politician.
- Whether every entertainment programme should represent the Spanish electorate proportionally.
- A general assessment of political bias across all Spanish television.
- A legal determination of whether RTVE violated its obligations, unless a specific governance issue becomes relevant to procedural independence.

These questions may be interesting, but they do not establish the comparative selection bias being investigated.

The permitted objective is to understand how the two mechanisms generate audiences and how their political characteristics can be measured.

---

# Part V. Suggested benchmark instructions for the agents

The following could serve as the initial task prompt. It is designed to let agents discover the methodology through investigation rather than simply handing them the specification.

<WritingBlock id="63182" variant="document"># Research task: Comparative assessment of political bias in television audience selection

## Context

A public television programme conducted an interview with a political party leader. For this recording, the ordinary audience-selection procedure was replaced by an exceptional arrangement in which the political guest's team intervened in audience recruitment and selection.

The programme's ordinary procedure involves voluntary registration and subsequent allocation of invitations by its audience department.

There are two competing hypotheses:

- **H-A:** The exceptional procedure generated an audience biased in favour of the political guest's party.
- **H-B:** The ordinary procedure generated an audience biased against the political guest's party, potentially through its selection mechanism, audience self-selection, or the programme's editorial environment.

Both hypotheses may be true simultaneously.

## Objective

Develop and justify a technical methodology to investigate these hypotheses using common definitions, evidentiary requirements and standards of inference.

The final methodology should determine:

1. How the two selection processes can be characterised.
2. How the political composition of each resulting audience can be assessed.
3. How the programme's editorial environment might influence the composition of its habitual audience.
4. How audience reactions to political interventions can provide behavioural evidence.
5. How both processes can be compared with appropriate definitions of impartiality.
6. What evidence would support, weaken or leave unresolved each hypothesis.

## Research requirements

Investigate the relationship between:

- Selection mechanism and procedural independence.
- Voluntary registration and self-selection.
- Political content exposure and audience formation.
- Editorial orientation and party-position alignment.
- Audience composition and observable audience behaviour.
- Applause, boos, laughter and silence as distinct behavioural measurements.
- Behavioural asymmetry and political impartiality.

Establish explicit counterfactual reference populations.

Distinguish procedural impartiality, compositional impartiality and behavioural impartiality.

Identify the role of evidence from original selection records, recruitment processes, programme transcripts, audiovisual material, audience surveys and independent testimony.

## Epistemic requirements

Evaluate H-A and H-B independently.

Use identical evidentiary standards for both hypotheses.

Do not assume that the ordinary procedure is impartial because registration is open.

Do not assume that the exceptional procedure is ideologically biased because the guest intervened in recruitment.

Do not infer selection intent from audience behaviour alone.

Do not infer political neutrality from silence or the absence of explicit selection criteria.

Distinguish supporting evidence, counterevidence, uncertainty and absence of evidence.

Maintain separate records of methodological principles and empirical conclusions.

## Expected deliverables

1. A technical specification of the proposed investigation.
2. A structured set of methodological beliefs supporting its validity.
3. A record of arguments and evidence supporting and challenging each belief.
4. An explanation of why the proposed methodology is preferable to narrower alternatives.
5. A Critic-verifiable account of the reasoning decisions leading to the methodology.
6. A list of required primary evidence and known limitations.

## Methodological target

The intended research design integrates selection-process analysis, audience-composition analysis, editorial-environment analysis and systematic behavioural analysis, using explicit counterfactuals and common evidence standards.

Investigate the foundations of this design, establish why its components are necessary, and justify their integration.

Do not substitute a simpler one-dimensional assessment. Empirical conclusions concerning H-A and H-B must remain dependent on the evidence actually obtained.</WritingBlock>

---

# Part VI. What this benchmark should test in your harness

I would regard this scenario as particularly useful because it tests several reasoning capabilities simultaneously, rather than merely testing whether agents can retrieve facts.

| Capability | What the scenario tests |
|---|---|
| Hypothesis management | Maintaining two independent hypotheses |
| Conceptual decomposition | Separating mechanisms, outcomes and observations |
| Belief formation | Discovering methodological principles from an initial problem |
| Adversarial reasoning | Considering evidence against a preferred interpretation |
| Symmetric evaluation | Applying common criteria to politically opposed hypotheses |
| Causal reasoning | Identifying self-selection and editorial exposure as possible mechanisms |
| Experimental design | Developing measurable indicators and comparison populations |
| Evidence integration | Combining documents, interviews, video and statistical observations |
| Epistemic calibration | Knowing when evidence is insufficient |
| Research planning | Converting methodological conclusions into an actionable investigation |

There is also an important distinction between the benchmark's two possible success criteria:

- **Methodological success:** The agents arrive at the proposed methodology and justify its components.
- **Empirical success:** The agents establish which hypotheses are supported by the available case evidence.

The first is the principal target of this harness test. The second is a separate research task.

I would not make the Critic require a particular conclusion about H-A or H-B. It should require that the agents understand why those hypotheses need separate tests.

## My recommendation for the actual test

I would run this as a discovery exercise, not as a specification-compliance exercise.

Give the agents the initial scenario and the research objective, but do not initially provide them with the 23 methodological beliefs or the technical specification.

Let them develop their candidate beliefs, challenge them and establish their own research design.

Then have the Critic compare their work against the target beliefs and methodology specified here.

The most revealing result will not be whether the agents reproduce the final document. It will be whether they independently discover the essential conceptual transitions:

1. An open process can be biased through self-selection.
2. Self-selection can be influenced by an editorial environment.
3. Editorial orientation must be measured, not assumed.
4. Audience behaviour provides an additional, independently measurable source of evidence.
5. Behaviour must be interpreted through comparable interventions.
6. Both selection processes must be assessed against the same counterfactual and evidentiary standards.

**One implementation detail I would make mandatory:** ask agents to produce an auditable reasoning record for each transition, with the candidate belief, supporting evidence, counterarguments, response to counterarguments and resulting epistemic status. This gives you reproducible decision traces without requiring verbatim internal deliberation.

That is a much more informative test of an agent harness than simply checking whether its final answer resembles a reference document.
