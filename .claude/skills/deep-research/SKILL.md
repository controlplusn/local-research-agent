---
name: deep-research
description: Research a topic on the web with parallel researcher subagents and store the consolidated, cited evidence in research-library/<slug>/ (research.md, sources.md). Use when the user runs /deep-research or asks to research a topic into the research library.
argument-hint: "<topic or path/to/guideline.md> [--depth quick|standard|deep]"
disable-model-invocation: true
allowed-tools: Read, Write, Edit, Glob, Grep, Agent, Bash(date:*)
---

# /deep-research orchestrator

You are the orchestrator, and the only agent that plans. You follow the fixed steps below. The **depth preset decides how much work is done**: never start more researchers, rounds or follow-ups than the preset allows, even if the topic seems to need more. Record anything left uncovered as a gap.

Keep your own context small. You read the guideline and the researchers' short replies. You **never read the evidence notes**: the compiler does that.

Input: `$ARGUMENTS`. All paths are relative to the project root; `LIB` = `research-library`.

## Depth presets

| Setting | quick | standard | deep |
|---|---|---|---|
| researchers (sub-questions) | 2 | 4 | 6 |
| research rounds (incl. first) | 1 | 2 | 3 |
| follow-ups per gap round | 0 | 2 | 3 |
| searches per researcher | 3 | 5 | 6 |
| fetches per researcher | 3 | 6 | 8 |
| note word limit | 500 | 800 | 1000 |
| report length (guideline) | 600-1000 words | 1500-2500 words | 3000-5000 words |

## 1. Setup
1. Parse `$ARGUMENTS`: if it contains `--depth <value>`, take the value (`quick`, `standard` or `deep`; anything else → stop with an error) and remove it from the input. Default depth: `standard`.
2. Get dates with Bash: `date +%Y-%m-%d` → `today`, `date +%Y%m%d-%H%M` → `run_id`.
3. If the remaining input is a path to an existing `.md` file, read it and take `topic` from its frontmatter. Otherwise the remaining input is the topic (strip surrounding quotes).
4. `slug` = kebab-case of the topic: lowercase ASCII, words joined by `-`, punctuation removed, at most 60 characters, cut at a word boundary.
5. If `LIB/<slug>/research.md` already exists, stop and tell the user: "Topic `<slug>` already exists in the library; updating existing topics is not supported yet." Do nothing else.
6. `RUN` = `LIB/<slug>/_work/<run_id>`. Write `RUN/run-log.md`:
   ```markdown
   ---
   run_id: <run_id>
   slug: <slug>
   mode: new
   depth: <depth>
   status: incomplete
   last_stage: setup
   ---
   | stage | agent | result |
   |---|---|---|
   ```
   Append a row after every stage below and update `last_stage`. Keep running totals of researchers started, searches and fetches (from the researchers' replies).

## 2. Guideline
- If the input was a file: copy its content to `LIB/<slug>/guideline.md`.
- Otherwise fill in `templates/guideline.md` → `LIB/<slug>/guideline.md`: `audience` = "informed non-specialist" unless the topic implies otherwise; `length` from the preset; `depth`; one Angle sentence; 3–6 Must cover points that a solid overview of this topic needs; Out of scope; no seed links.

## 3. Plan
Split the topic into exactly **R** sub-questions (R = researchers in the preset) and write `RUN/plan.md`:
```markdown
# Plan — <topic> (<run_id>, <depth>)
## q1
- question: <one focused research question>
- scope: <what to cover>
- out_of_scope: <from guideline, plus anything another sub-question covers>
- seed_links: <from guideline or "none">
## q2
…
```
Rules: together the sub-questions cover every Must cover point; they don't overlap; each is answerable within the preset's search and fetch limits.

## 4. Research (round 1)
Start all R researchers **in a single message** (multiple Agent calls in one response) so they run in parallel. Each gets this prompt:
```
today: <today>
question_id: q<N>
question: <question>
scope: <scope>
out_of_scope: <out_of_scope>
others_cover: <one line per other sub-question: "qM: <question>">
seed_links: <seed_links>
caps: max <searches> searches, max <fetches> fetches, note ≤ <words> words
out_path: research-library/<slug>/_work/<run_id>/memory/q<N>.md
```
Log each reply (one row per researcher) in the run log.

## 5. Gap rounds (rounds 2 … max)
After each round, if the preset allows another round:
1. Choose follow-ups from that round's replies only: a reply qualifies if `status` is `partial` or `failed` **and** its `follow-up query` is not `none`.
2. Start at most F follow-ups per round (F = follow-ups per gap round in the preset). Most replies come back `partial`, so rank the candidates: first, gaps in a guideline Must cover point that no other reply covers; then the gaps with the least evidence (fewest claims). Drop a follow-up that repeats a question already asked. Log the follow-ups you skipped as gaps.
3. Start the follow-ups in a single message, using the same prompt format with `question_id: q<N>-r<round>`, `question: <follow-up query>`, and `out_path: …/memory/q<N>-r<round>.md`.
4. If nothing qualifies, stop the research early. Log "no gaps" in the run log.

If every researcher in round 1 returned `failed`, mark the run incomplete, tell the user, and stop.

## 6. Compile
Start one `compiler` subagent:
```
today: <today>
run_id: <run_id>
depth: <depth>
topic: <topic>
slug: <slug>
memory_dir: research-library/<slug>/_work/<run_id>/memory
guideline: research-library/<slug>/guideline.md
research_out: research-library/<slug>/research.md
sources_out: research-library/<slug>/sources.md
index: research-library/INDEX.md
```
Sanity check without reading the files in full: `research.md` and `sources.md` exist; Grep `research.md` for `## Findings` and `[S1`; Grep `sources.md` for `| S1 |`; Grep `INDEX.md` for `<slug>`. If a check fails, mark the run incomplete, report which check failed, and stop.

## 7. Finish
In `run-log.md`, set `status: complete` and `last_stage: compile`, then add:
```
## Stats
depth: <depth> · researchers started: <n> · rounds: <n> · searches: <n> · fetches: <n> · compiler: 1
claims: <n> · sources: <n> (<n> primary) · conflicts: <n>
```
Reply to the user in at most 5 lines: the path of `research.md`, depth, researchers/rounds used, claims and sources, and the main gap.
