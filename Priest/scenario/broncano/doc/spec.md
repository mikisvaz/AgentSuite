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

