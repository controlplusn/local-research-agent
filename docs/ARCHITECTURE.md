# Architecture — Local Deep Research Agent (Claude Code)

> Status: **Draft v1** · 2026-12-02
> Related: [DEVELOPMENT_PLAN.md](./DEVELOPMENT_PLAN.md)
>
> Part I is the **High-Level Design (HLD)**: the system's context, components, data flow and key decisions.
> Part II is the **Low-Level Design (LLD)**: agent specs, file formats, algorithms, configuration and error handling.

---

# Part I — High-Level Design

## HLD-1. System context

```mermaid
flowchart LR
    U([User]) -- "/deep-research topic" or research.ps1 --> CC[Claude Code CLI<br/>runs locally]
    CC -- prompts / tool calls --> AN[(Anthropic models<br/>via subscription)]
    CC -- WebSearch / WebFetch --> WEB[(Public web)]
    CC -- read / write --> FS[(Local disk<br/>research-agent/)]
    FS --> OUT[report.md / report.pdf<br/>research-library/]
```

- **Runs locally:** the Claude Code process, all files, PDF rendering.
- **Remote:** model inference (Anthropic, billed against the subscription), web search/fetch.
- **No other services:** no API keys, databases, vector stores or MCP servers.

## HLD-2. Components

| # | Component | Implemented as | Responsibility | Model |
|---|---|---|---|---|
| C1 | **Orchestrator** | Skill `.claude/skills/deep-research/SKILL.md`, running in the main session | The only planner: run setup, decides whether this is a new run or an update, planning, starting subagents, gap rounds, deciding when research is complete, export | Session model (or pinned Sonnet) |
| C2 | **Researcher** ×N | Subagent `.claude/agents/researcher.md` | Answers ONE sub-question: search, fetch, extract claims with quotes → memory note | Haiku |
| C3 | **Compiler** | Subagent `compiler.md` | Merges memory notes into `research.md` / `sources.md`, removes duplicates, flags conflicts, updates `INDEX.md` | Sonnet |
| C4 | **Writer** | Subagent `writer.md` | Drafts the report from research + guideline + profiles; applies review edits | Sonnet |
| C5 | **Reviewer** | Subagent `reviewer.md` | Independent critique in its own context → structured review | Sonnet |
| C6 | **Exporter** | `scripts/export-pdf.ps1` (`md-to-pdf`) | Markdown → PDF | — |
| C7 | **Runner** | `scripts/research.ps1` | Headless entry point: `claude -p` with locked-down tools | — |
| C8 | **Research library** | `research-library/` folder | Stores all research over time; one folder per topic | — |

## HLD-3. Pipeline

```mermaid
flowchart TD
    A[Start: topic or guideline.md] --> B{Topic exists in INDEX.md?}
    B -- no --> C[NEW mode: create topic folder,<br/>generate guideline.md]
    B -- yes --> D[UPDATE mode: gap analysis<br/>vs existing research.md]
    C --> E[Plan: 3-6 non-overlapping<br/>sub-questions → plan.md]
    D --> E
    E --> F[[Parallel researchers<br/>one per sub-question]]
    F --> G{Gaps remain AND<br/>rounds < max?}
    G -- yes --> F
    G -- no --> H[Compiler: merge → research.md,<br/>sources.md, INDEX.md]
    H --> I[Writer: draft v0]
    I --> J[Reviewer: rN.md]
    J --> K[Writer edits → v N+1]
    K --> L{review rounds done?}
    L -- no --> J
    L -- yes --> M[report.md → export → report.pdf]
    M --> N[run-log.md + short summary to user]
```

Research is **exploratory**: the orchestrator decides the gap rounds, bounded by caps. Writing is **deterministic**: a fixed number of review rounds. This split is the same as in the talk.

## HLD-4. Communication model

- **Hub-and-spoke.** Only the orchestrator starts agents. Subagents can't start subagents (a Claude Code limit), and that matches the "few planners" principle.
- **Agents hand off through files.** Every agent gets the *paths* it needs and writes its output to a *given path*. What an agent returns to the orchestrator is a short summary (≤ 5 lines), never the content itself.
- **Context isolation.** Each subagent starts with a fresh context, so the reviewer can't see the writer's reasoning and researchers can't see each other's pages.

## HLD-5. Data architecture

```
research-library/
├─ INDEX.md                          # catalog (one row per topic)
└─ <slug>/                           # DURABLE (kept forever)
   ├─ guideline.md                   #   input / intent
   ├─ research.md                    #   consolidated evidence (living)
   ├─ sources.md                     #   source registry, stable IDs
   ├─ report.md, report.pdf          #   latest deliverable
   └─ _work/<run-id>/                # EPHEMERAL (per run, can be deleted)
      ├─ plan.md, run-log.md
      ├─ memory/qN.md                #   raw researcher evidence
      ├─ drafts/vN.md
      └─ reviews/rN.md
```

| Data | Owner (writes) | Readers | Lifetime |
|---|---|---|---|
| `INDEX.md` | Compiler | Orchestrator | Permanent |
| `guideline.md` | Orchestrator / user | Writer, Reviewer | Permanent |
| `memory/qN.md` | Researcher N (only its own file) | Compiler | Per run |
| `research.md`, `sources.md` | Compiler | Writer, Reviewer, Orchestrator | Permanent, merged |
| `drafts/vN.md` | Writer | Reviewer | Per run |
| `reviews/rN.md` | Reviewer | Writer | Per run |
| `report.md/.pdf` | Orchestrator (promotes the last draft) | User | Overwritten per run (older versions stay in `_work`/git) |

## HLD-6. Key design decisions

| ID | Decision | Alternatives considered | Rationale |
|---|---|---|---|
| D1 | Claude Code subscription, no API | Agent SDK + API key | User's requirement: no per-token cost |
| D2 | Skill as orchestrator | MCP server (talk), slash command | No extra runtime; loads instructions only when used; the talk used MCP mainly for distribution, which we don't need |
| D3 | Built-in WebSearch/WebFetch | Gemini grounding, Firecrawl, SearXNG | Included in the subscription, no keys |
| D4 | Hub-and-spoke subagents | Agent teams / peer-to-peer | Few planners; simpler; cheaper |
| D5 | Files as the only hand-off | Returning full content in subagent results | Keeps the orchestrator's context small (cost), can be inspected, can resume |
| D6 | Haiku researchers | All on one model | Researchers do most of the token-heavy reading; extraction doesn't need a top model |
| D7 | Fixed review rounds | Score-threshold stopping | The talk found scores noisy; predictable cost |
| D8 | Stable source IDs in `sources.md` | Inline URLs | Citations stay valid across update runs; easy to check |
| D9 | Library inside the project (`research-library/`) | External folder | User's choice; no `additionalDirectories` needed |

## HLD-7. Non-functional requirements

- **Cost:** a `quick` run should use roughly a third or less of the quota of a `standard` run; update runs cost less than new runs.
- **Traceability:** every claim in a report → `S#` → URL + verbatim quote in `research.md`.
- **Resilience:** each stage persists its outputs; a run interrupted by quota limits can resume from the last completed stage.
- **Privacy:** outputs stay local, but topics and page content are processed by Anthropic. Don't research confidential material without accepting that.
- **Portability:** Windows (PowerShell) first; nothing OS-specific apart from the `.ps1` scripts.

---

# Part II — Low-Level Design

## LLD-1. File inventory

| Path | Purpose |
|---|---|
| `CLAUDE.md` | ≤ 40 lines. Project purpose, folder rules, invariants (never overwrite `research.md`, cite only `S#`) |
| `.claude/settings.json` | Permissions allowlist (LLD-7) |
| `.claude/skills/deep-research/SKILL.md` | Orchestrator algorithm (LLD-2) + presets (LLD-6) |
| `.claude/agents/{researcher,compiler,writer,reviewer}.md` | Subagent definitions (LLD-3) |
| `profiles/{structure,terminology,voice}.md` | Style inputs for writer/reviewer |
| `templates/{guideline,research,sources}.md` | Skeletons copied on topic creation |
| `scripts/research.ps1` | Headless runner (LLD-7.2) |
| `scripts/export-pdf.ps1` | PDF export (LLD-7.3) |

## LLD-2. Orchestrator algorithm (`/deep-research`)

**Invocation:** `/deep-research <topic | path/to/guideline.md> [--depth quick|standard|deep] [--clean]`

```
1. SETUP
   today  ← `date +%Y-%m-%d` (Bash)
   slug   ← kebab-case(topic), max 60 chars
   run_id ← YYYYMMDD-HHMM
   preset ← DEPTH[--depth or "standard"]
   mode   ← "update" if research-library/<slug>/research.md exists else "new"
   create _work/<run_id>/{memory,drafts,reviews}; start run-log.md

2. GUIDELINE
   if input is a file → copy to <slug>/guideline.md
   elif mode == new   → fill templates/guideline.md from topic (audience, angle,
                         must-cover points, length from preset)
   else               → reuse existing guideline.md (merge any new instructions)

3. PLAN
   if mode == update → read research.md headings + Changelog; list gaps and
                        claims older than STALE_MONTHS for fast-changing topics
   write plan.md: preset.researchers sub-questions, each with
                  {id, question, scope, out-of-scope, seed links}
   sub-questions MUST NOT overlap; each lists what the others cover

4. RESEARCH  (round r = 1..preset.max_rounds)
   start, IN ONE MESSAGE, one researcher per open sub-question with:
       {today, question, scope, others_cover, out_path=memory/qN.md (rN suffix if r>1), caps}
   collect ≤5-line summaries → append to run-log.md
   open ← sub-questions whose summary says status=partial|failed AND useful follow-up exists
   if open is empty → break

5. COMPILE
   start compiler with {memory dir, research.md, sources.md, INDEX.md, today, mode}
   compiler writes research.next.md / sources.next.md
   sanity check: next files exist, are non-empty, keep every existing S# ID
   → replace originals (rename); keep previous copy in _work/<run_id>/backup/

6. WRITE + REVIEW
   writer → drafts/v0.md
   for i in 1..preset.review_rounds:
       reviewer(v{i-1}) → reviews/r{i}.md
       if r{i} has zero "must" items and i ≥ 1 → break early
       writer-as-editor: copy v{i-1} → v{i}, apply items via Edit
   copy last draft → <slug>/report.md

7. EXPORT   scripts/export-pdf.ps1 report.md   (failure is logged, not fatal)

8. FINISH   append stats to run-log.md; if --clean delete older _work runs;
            reply to user: paths + 3-line summary (no report content)
```

**Resume rule:** on start, if the newest `_work/<run_id>/run-log.md` has `status: incomplete` and the same slug, offer to resume from the last stage it recorded as done.

## LLD-3. Agent specifications

### LLD-3.1 Frontmatter (all agents)

```yaml
---
name: researcher
description: Answers ONE research sub-question from the web and writes an evidence note to a given path. Use only when started by /deep-research.
tools: WebSearch, WebFetch, Read, Write
model: haiku
---
```

| Agent | tools | model | May write |
|---|---|---|---|
| researcher | WebSearch, WebFetch, Read, Write | haiku | only its given `out_path` |
| compiler | Read, Write, Edit, Glob | sonnet | `research.next.md`, `sources.next.md`, `INDEX.md` |
| writer | Read, Write, Edit | sonnet | `drafts/*` |
| reviewer | Read, Write | sonnet | `reviews/*` |

Restrictions on which paths an agent may write are enforced by its instructions (Claude Code tool permissions can't restrict paths per subagent). The checks in Phase 8 catch violations.

### LLD-3.2 Researcher

**Input (prompt from orchestrator):** today, question, scope, out-of-scope, `others_cover`, seed links, caps, `out_path`.

**Procedure**
1. Write 2–3 search queries, including the current year when the topic changes over time.
2. `WebSearch`; choose the most authoritative results: primary sources (official docs, papers, vendor pages, standards) before secondary ones (news, blogs).
3. `WebFetch` with a **targeted prompt** ("Extract X, Y, Z with exact quotes and publication date"), never "summarise the page".
4. Record each claim with a verbatim quote. Stop when the question is answered with ≥ 2 independent sources, or a cap is hit.

**Caps (default, overridden by the preset):** ≤ 5 searches, ≤ 6 fetches, note ≤ 800 words.

**Output file `memory/qN.md`:**

```markdown
---
question_id: q2
question: "…"
status: complete | partial | failed
searches: 4
fetches: 5
date: 2026-12-02
---
## Claims
- C1: <claim in one sentence>
  - source: <url> | <title> | <publisher> | published <date or "n.d.">
  - quote: "<≤ 40 words>"
  - quote_type: verbatim | paraphrase
  - confidence: high | medium | low
## Gaps
- <what could not be answered and why>
## Unreachable
- <url> — <reason (paywall, 403, …)>
```

**Return value (≤ 5 lines):** `status | #claims | key finding | main gap | suggested follow-up query`.

### LLD-3.3 Compiler

**Input:** memory dir, current `research.md` / `sources.md` (may be empty), `INDEX.md`, today, mode.

**Procedure**
1. Parse all claims from the memory notes.
2. **Source dedup:** normalise URLs (lowercase host, strip `utm_*`, trailing `/`, `#…`). If the URL is already in `sources.md`, reuse its `S#`; otherwise assign the next ID.
3. **Claim merge:** group claims that say the same thing (same subject + same fact) and attach all their sources. If claims contradict, put them under **Conflicts**.
4. In **update mode:** a new claim that replaces an old one → strike through the old text, add `(superseded <date>, see S#)`, and keep it in the file.
5. Write `research.next.md` and `sources.next.md`, then add or update the topic row in `INDEX.md`.

**Return:** `#new claims | #updated | #conflicts | #new sources`.

### LLD-3.4 Writer

**Reads only:** `guideline.md`, `research.md`, `sources.md`, `profiles/*`, and (in edit mode) the current draft + review. **Never** reads `memory/`.

**Rules**
- Every factual sentence ends with one or more citations `[S3]` / `[S3, S7]`; only IDs that exist in `sources.md` may be cited.
- Don't add facts that aren't in `research.md`; anything the evidence doesn't support goes under "Limitations".
- Conflicts from `research.md` must be presented as conflicts, not resolved silently.
- Ends with `## References` listing the cited `S#` → title, publisher, URL, accessed date.
- **Edit mode:** copy `vN` to `vN+1` and apply each review item with `Edit`; record unapplied items with a reason at the bottom under a hidden comment.

### LLD-3.5 Reviewer

**Reads:** draft, `guideline.md`, `research.md`, `sources.md`, profiles.

**Output `reviews/rN.md`:**

```markdown
---
draft: v1
must: 2
should: 3
---
| id | severity | basis | location | issue | fix |
|----|----------|-------|----------|-------|-----|
| R1 | must | research | §2 ¶3 | Claim "X grew 40%" not in research.md | Remove or replace with S5 figure (32%) |
| R2 | must | guideline | — | Must-cover point "pricing" missing | Add short section using S8, S9 |
| R3 | should | profile | intro | Uses banned word "delve" | Rephrase |
```

**Checks, in priority order:**
1. Unsupported or miscited claims (research)
2. Missing must-cover points / wrong audience or length (guideline)
3. Conflicts hidden or misrepresented
4. Structure / terminology / voice (profiles)

The basis column decides conflicts: **guideline > research > profile**. At most 10 items per review.

## LLD-4. Library file formats

### `INDEX.md`
```markdown
# Research Library Index
| Topic | Slug | Created | Updated | Runs | Sources | Status |
|---|---|---|---|---|---|---|
| Solid-state batteries | [solid-state-batteries](solid-state-batteries/research.md) | 2026-12-02 | 2026-12-02 | 1 | 23 | current |
```
Status: `current` | `stale` (older than the staleness threshold) | `draft` (run incomplete).

### `research.md`
```markdown
---
topic: "…"
slug: …
created: 2026-12-02
updated: 2026-12-02
runs: 1
---
# <Topic>
## Executive summary
## Findings
### <Sub-question / theme 1>
- <claim> [S1, S4]
  > "<supporting quote>" — S1
## Conflicts & open questions
## Changelog
- 2026-12-02 (run 20261202-1015, standard): initial research, 23 sources.
```

### `sources.md`
```markdown
| ID | Title | Publisher | URL | Published | Accessed | Type |
|----|-------|-----------|-----|-----------|----------|------|
| S1 | … | … | https://… | 2026-10-01 | 2026-12-02 | primary |
```
IDs are **never renumbered or reused**.

### `guideline.md`
```markdown
---
topic: "…"
audience: "technical decision-maker"
length: "1500-2500 words"
depth: standard
---
## Angle
## Must cover
- …
## Out of scope
## Seed links
```

### `run-log.md`
```markdown
---
run_id: 20261202-1015
slug: …
mode: new
depth: standard
status: complete | incomplete
last_stage: export
---
| stage | agent | started | result |
|---|---|---|---|
| research r1 | researcher q1 | 10:16 | complete, 6 claims |
…
## Stats
agents started: 7 · searches: 18 · fetches: 21 · review rounds: 1
```

## LLD-5. Naming & IDs

| Item | Format | Example |
|---|---|---|
| slug | kebab-case, ASCII, ≤ 60 chars; if it collides with a *different* topic, add `-2` | `solid-state-batteries` |
| run_id | `YYYYMMDD-HHMM` | `20261202-1015` |
| sub-question | `q<N>`, follow-up rounds `q<N>-r<R>` | `q3-r2` |
| source | `S<N>`, global per topic | `S17` |
| claim (memory) | `C<N>` local per note | `C4` |
| draft / review | `v<N>` / `r<N>` | `v2`, `r2` |

## LLD-6. Depth presets & caps

| Setting | quick | standard | deep |
|---|---|---|---|
| researchers (sub-questions) | 2 | 4 | 6 |
| max research rounds | 1 | 2 | 3 |
| follow-ups per gap round | 0 | 2 | 3 |
| searches / researcher | 3 | 5 | 6 |
| fetches / researcher | 3 | 6 | 8 |
| review rounds | 0 | 1 | 2 |
| report length | 600–1000 words | 1500–2500 | 3000–5000 |
| PDF | yes | yes | yes |

Staleness threshold (`STALE_MONTHS`): 6 for fast-changing topics (tech, markets), 24 otherwise. The orchestrator decides which applies and records the choice in `plan.md`.

## LLD-7. Configuration

### LLD-7.1 `.claude/settings.json`
```json
{
  "permissions": {
    "allow": [
      "WebSearch",
      "WebFetch",
      "Read(./**)",
      "Edit(./research-library/**)",
      "Bash(date:*)",
      "Bash(npx md-to-pdf:*)",
      "Bash(powershell -NoProfile -File scripts/export-pdf.ps1:*)",
      "Bash(powershell -NoProfile -File scripts/check-env.ps1:*)",
      "Bash(npm run check-env:*)"
    ]
  }
}
```
- `Edit(...)` rules apply to every built-in file-editing tool, Write included, so no separate `Write(...)` rule is needed.
- No project-wide `deny` on `.claude/**`: it would also block developing the agents. Instead, the headless runner passes `--disallowedTools "Edit(./.claude/**)"` so agents can't change their own definitions during a run.

### LLD-7.2 Headless runner `scripts/research.ps1`
```powershell
param(
  [Parameter(Mandatory)][string]$Topic,
  [ValidateSet('quick','standard','deep')][string]$Depth = 'standard'
)
if ($env:ANTHROPIC_API_KEY) { throw "ANTHROPIC_API_KEY is set: this would bill the API. Unset it first." }
claude -p "/deep-research `"$Topic`" --depth $Depth" `
  --strict-mcp-config `
  --allowedTools "WebSearch,WebFetch,Read,Write,Edit,Glob,Agent,Bash(date:*),Bash(npx md-to-pdf:*)" `
  --disallowedTools "Edit(./.claude/**)"
```

### LLD-7.3 PDF export `scripts/export-pdf.ps1`
`npx md-to-pdf <report.md> --stylesheet templates/pdf.css` (md-to-pdf is a pinned devDependency in `package.json`) → writes `report.pdf` next to the input. Non-zero exit → orchestrator logs `export: failed` and continues.

## LLD-8. Token-efficiency mechanisms

| Mechanism | Where | Effect |
|---|---|---|
| Haiku for researchers | researcher frontmatter | Cheapest model handles the heaviest reading |
| Targeted WebFetch prompts | researcher procedure | Pages arrive pre-extracted, not as full text |
| ≤ 5-line returns | all subagents | Orchestrator context grows by lines, not pages |
| Writer never reads `memory/` | writer rules | Reads one compiled file instead of N raw notes |
| Edit-based revisions | writer edit mode | Changes only the sections a review flagged; no full rewrite |
| Fixed caps + presets | LLD-6 | Upper limit on quota per run |
| Update mode + gap analysis | LLD-2 step 3 | Re-runs research only what's missing |
| `--strict-mcp-config`, lean `CLAUDE.md` | runner, project | Cuts fixed context overhead from tool definitions |
| Fresh session per run | runner (`claude -p`) | No conversation history from earlier topics |

## LLD-9. Error handling

| Failure | Detection | Handling |
|---|---|---|
| Fetch blocked / paywall / 403 | WebFetch error | Researcher logs under *Unreachable* and tries the next result |
| Researcher returns `failed` | summary status | One retry with reworded query in the next round (if rounds left); otherwise recorded as a gap |
| No sources at all for a sub-question | compiler | Section says "No reliable sources found" and goes to Conflicts & open questions |
| Citation to unknown `S#` | reviewer + Phase 8 script | `must` item; writer fixes |
| Compiler output missing/short or drops IDs | orchestrator sanity check | Keep originals, mark run `incomplete`, report to user |
| Quota exhausted mid-run | session stops | `run-log.md` shows `incomplete` + last stage → resume on next run |
| PDF export fails | non-zero exit | Logged; `report.md` is still delivered |
| Slug collides with a different topic | `guideline.md` topic mismatch | Add `-2` suffix |

## LLD-10. Sequence: one `standard` run (new topic)

```mermaid
sequenceDiagram
    participant U as User
    participant O as Orchestrator (skill)
    participant R as Researchers ×4
    participant C as Compiler
    participant W as Writer
    participant V as Reviewer
    participant FS as research-library/
    U->>O: /deep-research "topic"
    O->>FS: create <slug>/, guideline.md, _work/<run>/plan.md
    par parallel
        O->>R: q1..q4 (paths, caps, today)
        R->>FS: memory/q1..q4.md
        R-->>O: ≤5-line summaries
    end
    O->>R: round 2 for gaps (optional)
    O->>C: compile
    C->>FS: research.md, sources.md, INDEX.md
    C-->>O: counts
    O->>W: draft
    W->>FS: drafts/v0.md
    O->>V: review v0
    V->>FS: reviews/r1.md
    O->>W: apply r1
    W->>FS: drafts/v1.md
    O->>FS: report.md → report.pdf, run-log.md
    O-->>U: paths + 3-line summary
```
