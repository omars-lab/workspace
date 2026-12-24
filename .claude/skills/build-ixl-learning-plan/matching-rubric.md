# Matching rubric — teacher lesson-plan topic → IXL skills

Read this at run time when filling each lesson-plan entry's `matched[]` with
2–4 IXL skill codes from `teaching-aids/ixl/catalog/grade-<N>.json`. The codes
below are **grade-4 examples**; for another grade, re-derive from that grade's
catalog using the same procedure. The catalog is the source of truth for which
codes exist — never invent a code; grep the catalog and copy the real one.

## Procedure

1. **Subject first.** Map the portal subject heading onto an IXL subject:
   `Mathematics → math`, `Language Arts → ela`. Only match within that subject.
2. **Pull keywords** from the entry's `topic` (and `body` when the topic is
   terse). Ignore process words (notes, guided/independent practice, page
   numbers, quiz, graded assessment) — match the *concept*.
3. **Prefer the most specific skill** whose name covers the concept, then add
   1–2 adjacent skills (a model/visual variant, a word-problem variant, the
   next step in the sequence). 2–4 codes per entry.
4. **A recurring routine matches its skill, not the lesson.** Daily Oral
   Language (DOL) = grammar/mechanics conventions; a spelling routine =
   the affix/spelling skills; Word of the Week / vocabulary sketches =
   synonyms/antonyms or context clues — regardless of that day's reading text.
4a. **Ignore other subjects riding inside the ELA block.** "Reading across
   the content areas" that is really Social Studies or Science (e.g. Texas
   geography, conservation of mass, mixtures and solutions) must NOT inform
   the ELA match — do not pull domain/content vocabulary skills from it. Match
   only the genuine ELA routines/skills present that day (DOL, spelling, Word
   of the Week / vocabulary, dialogue, comprehension of the ELA text). If the
   day is *only* content-area reading with no ELA skill, leave `matched: []`.
5. **Assessment/review days** match the whole unit: pick a spread across the
   unit's skills (a compare, an order, a convert), not one narrow skill.
6. **Skip a topic** only when nothing in-subject is close (e.g. a pure
   read-aloud reflection with no comprehension skill practiced) — leave
   `matched: []` rather than force an unrelated code.

## Grade-4 keyword → skill map (examples)

### Math — decimals (Module 2, "CC"/"BB" families)
- model tenths/hundredths, base-10 blocks, place-value models → `CC.1`, `BB.1`, `CC.2`
- place value is 10×/÷10 the neighbor → `A.4`
- value of a digit in tenths/hundredths → `CC.2`
- standard / word / expanded form of a decimal → `CC.4`, `CC.5`
- decimal written as a numeral **and a fraction** → `BB.1`, `BB.7`, `BB.2`
- convert fraction↔decimal (denoms 10 & 100) → `BB.6`, `BB.7`, `BB.8`
- decimals as **money** → `CC.3`
- compare decimals (greater/less, to hundredths) → `CC.6`, `CC.8`, `CC.7`
- order decimals least↔greatest → `CC.10`, `CC.11`, `CC.8`
- decimals unit review / Module 2 assessment → spread: `CC.8`, `CC.10`, `CC.4`, `BB.7`

### Math — fractions ("T" family) & problem solving ("P"/"I")
- equivalent fractions using **models** (area / number line) → `T.3`, `T.4`, `T.7`
- generate equivalent fractions using **multiplication** → `T.6`, `T.8`, `T.9`
- simplest form / lowest terms via division / **GCF** → `T.6`, `T.11`
- UPSE / problem-solving model, multi-step word problems → `P.8`, `P.1`, `I.7`

### Language Arts
- DOL: subject-verb agreement → `QQ.1`; commas → `XX.1`; capitalization → `YY.1`
- dialogue tags / punctuating dialogue → `AAA.6`, `G.1`
- suffix spelling (-ed/-ing/-s/-er/-est), affixes → `BB.1`, `BB.10`, `LL.3`
- synonyms / antonyms, vocabulary sketches, Word of the Week → `FF.1`, `FF.4`
- context clues for an ELA vocabulary word (not content-area/domain terms) → `JJ.1`, `JJ.5`
- author's purpose & message → `F.2`, `F.1`
- text evidence / R.A.C.E / cite + explain, inferences → `E.3`, `E.2`
- main idea → `D.2`, `D.1`; summarize a story / reflection → `U.1`

## Notes
- Codes are stable per grade but **re-verify against the catalog** each run —
  IXL occasionally renumbers a tree. `grep '"code": "CC.8"'` the catalog to
  confirm the code still maps to the intended skill name before writing it.
- When the user pastes an ad-hoc snippet in chat, run the same procedure and
  append one entry to `lesson-plans/<student>.json` with its `matched[]` filled.
