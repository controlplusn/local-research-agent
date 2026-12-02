---
name: deep-research
description: Research a topic on the web with researcher subagents and store the consolidated, cited evidence in research-library/<slug>/ (research.md, sources.md). Use when the user runs /deep-research or asks to research a topic into the research library.
argument-hint: "<topic or path/to/guideline.md>"
disable-model-invocation: true
allowed-tools: Read, Write, Edit, Glob, Agent, Bash(date:*)
---

# /deep-research orchestrator

You are the orchestrator. You are the only agent that plans. You start researcher subagents, then turn their evidence notes into the topic's consolidated research files. Keep your own context small: read files only when a step needs them, and never paste their full content into your replies.

Input: `$ARGUMENTS` (a topic string, or a path to an existing guideline file).

All paths below are relative to the project root. `LIB` = `research-library`.

## 1. Setup
1. Get dates with Bash: `date +%Y-%m-%d` → `today`, `date +%Y%m%d-%H%M` → `run_id`.
2. Work out the topic. If the input is a path to an existing `.md` file, read it and take `topic` from its frontmatter. Otherwise the input is the topic itself.
3. `slug` = kebab-case of the topic: lowercase ASCII, words joined by `-`, punctuation removed, at most 60 characters, cut at a word boundary.
4. If `LIB/<slug>/research.md` already exists, stop and tell the user: "Topic `<slug>` already exists in the library; updating existing topics is not supported yet." Do nothing else.
5. `RUN` = `LIB/<slug>/_work/<run_id>`. Write `RUN/run-log.md`:
   ```markdown
   ---
   run_id: <run_id>
   slug: <slug>
   mode: new
   status: incomplete
   last_stage: setup
   ---
   | stage | agent | result |
   |---|---|---|
   ```
   Append a row to the table after every stage below, and update `last_stage`.

## 2. Guideline
- If the input was a file: copy its content to `LIB/<slug>/guideline.md`.
- Otherwise fill in `templates/guideline.md` → `LIB/<slug>/guideline.md`: `audience` = "informed non-specialist" unless the topic implies otherwise; `length` = "1500-2500 words"; `depth` = standard; an Angle sentence; 3–6 Must cover points that a solid overview of this topic needs; Out of scope; no seed links.

## 3. Plan
Write `RUN/plan.md` with one sub-question:
```markdown
# Plan — <topic> (<run_id>)
## q1
- question: <the topic phrased as one research question, covering the Must cover points>
- scope: <Must cover points>
- out_of_scope: <from guideline>
- seed_links: <from guideline or "none">
```

## 4. Research
Start one `researcher` subagent with this prompt (fill in the values):
```
today: <today>
question_id: q1
question: <question>
scope: <scope>
out_of_scope: <out_of_scope>
others_cover: none
seed_links: <seed_links>
caps: max 5 searches, max 6 fetches, note ≤ 800 words
out_path: research-library/<slug>/_work/<run_id>/memory/q1.md
```
Record its ≤ 5-line reply in the run log. If `memory/q1.md` doesn't exist or has `status: failed`, mark the run `status: incomplete`, tell the user and stop.

## 5. Consolidate
Read `RUN/memory/q1.md`, then:

**`LIB/<slug>/sources.md`** (start from `templates/sources.md`)
- One row per unique source. Normalise URLs before comparing: lowercase host, remove `utm_*` parameters, `#fragments` and trailing `/`.
- Give IDs `S1, S2, …` in order of first appearance. Fill in Title, Publisher, URL, Published (`n.d.` if unknown), Accessed = `today`, Type = `primary` (official/original source) or `secondary`.

**`LIB/<slug>/research.md`** (start from `templates/research.md`; frontmatter `created`/`updated` = today, `runs: 1`)
- **Executive summary**: 3–5 bullets, each ending with its `[S#]` citations.
- **Findings**: group the claims under `###` theme headings. Each claim becomes:
  ```
  - <claim> [S2]
    > "<quote>" — S2
  ```
  Claims that say the same thing are merged, with all their citations listed.
  If the note marks a quote `quote_type: paraphrase`, write it as `> ~ "<quote>" — S2 (paraphrase)` so readers can tell it isn't verbatim.
- **Conflicts & open questions**: conflicting claims (both sides with citations), plus the note's Gaps. Write "None identified." if there are none.
- **Changelog**: `- <today> (run <run_id>): initial research, <n> sources.`
- Use only claims that are in the note. Don't add facts from your own knowledge.

## 6. Index
Add a row to `LIB/INDEX.md`:
`| <Topic> | [<slug>](<slug>/research.md) | <today> | <today> | 1 | <n sources> | current |`

## 7. Finish
- In `run-log.md`, set `status: complete`, `last_stage: index`, and add:
  ```
  ## Stats
  agents started: 1 · searches: <n> · fetches: <n> · claims: <n> · sources: <n>
  ```
- Reply to the user in at most 4 lines: the path of `research.md`, the number of claims and sources, and the main gap.
