# Development Plan — Local Deep Research Agent (Claude Code)

> Status: **Planned** · Created: 2026-12-02 · Owner: you
> Companion doc: [ARCHITECTURE.md](./ARCHITECTURE.md) (HLD + LLD)

## 1. Goal

A deep research agent that runs entirely inside **Claude Code on a Claude subscription** (no Anthropic API key, no paid search APIs). Given a topic, it plans the research, has several agents research in parallel on the web, merges what they find into a research library that grows over time, writes a cited report, has it reviewed and revised, and exports it to `.md` and `.pdf`.

Based on the architecture from the AI Engineer talk *"Build Your Own Deep Research Agent + Technical Writer"*. Each external service in the talk is swapped for a built-in Claude Code feature:

| Talk | This project |
|---|---|
| Gemini grounded search, Firecrawl | Claude Code `WebSearch` + `WebFetch` |
| FastMCP server + workflow prompt | Claude Code **skill** (`/deep-research`) |
| Separate agents/LLM calls | Claude Code **subagents** (`.claude/agents/*.md`) |
| `.memory/`, `research.md` | Files in `research-library/<topic>/` |
| Opik tracing | Claude Code session transcripts + a per-run `run-log.md` |
| Pydantic review objects | Structured Markdown review format |

### Non-goals (for now)
- Running the model locally. Inference still happens on Anthropic's servers; only the outputs stay local.
- YouTube/video analysis (possible later through `yt-dlp` transcripts; see Backlog).
- A UI. Everything is run from the CLI.
- The full LLM-as-judge evaluation pipeline from the talk (a lightweight version is in Phase 8).

## 2. Constraints & principles

1. **Billing:** `ANTHROPIC_API_KEY` must **not** be set, otherwise Claude Code bills the API instead of the subscription.
2. **Quota is the budget.** Each subagent uses up subscription quota, so every design choice should save tokens (see ARCHITECTURE §LLD-8).
3. **Use the least autonomy that works** (from the talk): only the orchestrator makes plans; workers do bounded tasks and hand results over in files.
4. **Agents hand off through files, never through conversation.** Every intermediate artifact can be inspected.
5. **Never destroy research.** Drafts are versioned; `research.md` is merged into, never overwritten.
6. **The engine and the library are separate:** `.claude/` is the engine and `research-library/` is the data, inside one project folder.

## 3. Target folder layout

```
research-agent/
├─ CLAUDE.md                         # lean project rules (kept short: loaded every session)
├─ .claude/
│  ├─ settings.json                  # permissions allowlist
│  ├─ skills/deep-research/SKILL.md  # orchestrator workflow
│  └─ agents/
│     ├─ researcher.md
│     ├─ compiler.md
│     ├─ writer.md
│     └─ reviewer.md
├─ profiles/                         # writing style inputs
│  ├─ structure.md
│  ├─ terminology.md
│  └─ voice.md
├─ templates/                        # file skeletons the agents copy
│  ├─ guideline.md
│  ├─ research.md
│  └─ sources.md
├─ scripts/
│  ├─ research.ps1                   # headless runner
│  └─ export-pdf.ps1
├─ docs/
│  ├─ DEVELOPMENT_PLAN.md            # this file
│  └─ ARCHITECTURE.md
└─ research-library/
   ├─ INDEX.md
   └─ <topic-slug>/
      ├─ guideline.md
      ├─ research.md                 # consolidated, living
      ├─ sources.md                  # stable source registry (S1, S2, …)
      ├─ report.md
      ├─ report.pdf
      └─ _work/<run-id>/             # disposable scratch per run
         ├─ plan.md
         ├─ memory/q1.md …
         ├─ drafts/v0.md …
         ├─ reviews/r1.md …
         └─ run-log.md
```

## 4. Phases

Each phase ends in a working state that can be demoed. Don't start a phase until the previous phase's exit criteria pass.

---

### Phase 0 — Foundations
**Goal:** project skeleton with permissions set and the environment checked.

Tasks
- [x] Create the folder layout from §3 (templates, library index).
- [x] Write a lean `CLAUDE.md` (≤ 40 lines): project purpose, folder rules, "never overwrite research.md".
- [x] `.claude/settings.json`: allow `WebSearch`, `WebFetch`, `Read`, `Edit` (covers Write) in `research-library/`, `Bash(npx md-to-pdf:*)`.
- [x] `scripts/check-env.ps1` (`npm run check-env`): `ANTHROPIC_API_KEY` unset, `claude`/`node`/`npx` present, PDF smoke test.
- [x] `md-to-pdf` pinned as a devDependency in `package.json`.
- [x] `git init`; `research-library/` committed, `_work/` ignored.
- [ ] Manual: confirm `/status` in Claude Code shows subscription login (not API).

Exit criteria
- `claude` starts in the project with no permission prompts for web search/fetch.
- `npx md-to-pdf` converts a sample `.md` to `.pdf`.

Estimated quota: negligible.

---

### Phase 1 — Single-agent MVP (one researcher, no writing)
**Goal:** prove the core loop: topic → research → `research.md` + `sources.md` in the library.

Tasks
- [x] `researcher` subagent (model: haiku): search → fetch → write evidence note in the defined format (ARCHITECTURE LLD-3.2).
- [x] Minimal `/deep-research` skill: make the slug, create the topic folder, start **one** researcher, copy its note into `research.md`, create `sources.md`.
- [x] Get today's date at the start of each run and pass it to the researcher (avoids the freshness bug from the talk).
- [x] Create `INDEX.md` and add one row per topic.
- [x] Mark quotes as `verbatim` or `paraphrase` (WebFetch returns a processed page view, so exact wording isn't guaranteed).

Findings from the first test run (MCP topic: 1 researcher, 4 searches, 6 fetches, 21 claims, 8 sources)
- Headless runs ignore `.claude/settings.json` until the workspace is trusted (run `claude` here interactively once and accept the trust dialog). `--allowedTools` works regardless.
- Git Bash rewrites `/deep-research` into a file path (MSYS path conversion). Run from PowerShell, or set `MSYS_NO_PATHCONV=1`.

Exit criteria
- `/deep-research "test topic"` produces `research-library/test-topic/research.md` in which every claim has a source URL.
- Researcher hard caps (searches/fetches) are respected (check `run-log.md`).

---

### Phase 2 — Multi-agent parallel research + compiler
**Goal:** real "deep" research. The orchestrator splits the topic and runs researchers in parallel, and a compiler merges the results.

Tasks
- [x] Orchestrator planning step: guideline → 3–6 sub-questions → `_work/<run-id>/plan.md`.
- [x] Start N researchers **in a single message** so they run in parallel, each with its own `memory/qN.md`.
- [x] Researchers return a summary of at most 5 lines (claims found, gaps, confidence). Details stay in files.
- [x] Gap round: the orchestrator reads the summaries and optionally sends one follow-up round for unanswered questions (number of rounds capped by the depth preset).
- [x] `compiler` subagent (model: sonnet): merges memory notes → `research.md`, removes duplicate sources → `sources.md` with stable IDs `S1…`, flags contradictions.
- [x] Depth presets `quick | standard | deep` (ARCHITECTURE LLD-6), selected with `--depth`. They fix the number of researchers, research rounds, per-researcher search/fetch limits and review rounds, so the model never decides how much work to do.
- [x] Per-run stats in `run-log.md`: depth, agents started, rounds, searches, fetches, claims, sources. These are the baseline numbers for measuring cost in every later phase.
- [x] Separate limit on follow-ups per gap round (quick 0 · standard 2 · deep 3), with priority for gaps in must-cover points.

Baseline from test runs (2026-12-02)

| Topic | Depth | Researchers | Rounds | Searches | Fetches | Claims | Sources | Conflicts |
|---|---|---|---|---|---|---|---|---|
| Solid-state batteries for EVs | quick | 2 | 1 | 5 | 6 | 18 | 10 | 3 |
| Small language models on-device | standard | 8 (4 + 4 follow-ups) | 2 | 37 | 46 | 78 | 72 | 11 |

The standard run started a follow-up for every researcher, because "partial" is the usual status. That led to the separate follow-up limit, which brings a standard run to at most 6 researchers.

Exit criteria
- A `standard` run uses 4 parallel researchers and ≤ 2 research rounds.
- `research.md` has no duplicate sources; contradictions appear in an "Open questions / Conflicts" section.
- A `quick` run starts exactly 2 researchers and 1 round; the stats in `run-log.md` match the preset.

---

### Phase 3 — Writer + profiles → `report.md`
**Goal:** turn the evidence into a readable, cited report.

Tasks
- [ ] Write `profiles/structure.md`, `terminology.md` (banned words list), `voice.md`.
- [ ] `guideline.md` template (topic, audience, angle, must-cover points, length, seed links). The orchestrator fills it in automatically when only a topic string is given.
- [ ] `writer` subagent (model: sonnet): reads only `guideline.md`, `research.md`, `sources.md`, profiles → `drafts/v0.md`.
- [ ] Citation rule: every factual sentence carries `[S#]`; the report ends with a References section generated from `sources.md`.

Exit criteria
- `v0.md` cites only IDs that exist in `sources.md` (check with a grep script).
- The writer never reads `_work/*/memory/` (enforced in its instructions; verify with the transcript).

---

### Phase 4 — Reviewer loop (evaluator–optimizer)
**Goal:** improve quality with a critic that runs in a separate context.

Tasks
- [ ] `reviewer` subagent (model: sonnet): checks the draft against guideline, research and profiles → `reviews/rN.md` in the structured format (LLD-3.5).
- [ ] Writer-as-editor: copies `vN` → `vN+1` and applies the review items with targeted `Edit`s (no full rewrite).
- [ ] Fixed number of rounds per depth preset (no score-based stopping). When feedback conflicts, the order of priority is guideline > research > profiles.
- [ ] Final draft → `report.md`.

Exit criteria
- All drafts and reviews are kept.
- Every "must"-severity item in the last review is resolved, or listed in `run-log.md` with a reason.

---

### Phase 5 — PDF export
**Goal:** a `.pdf` next to every `report.md`.

Tasks
- [ ] `scripts/export-pdf.ps1` that wraps `npx md-to-pdf` with a simple stylesheet (readable fonts, page margins, clickable links).
- [ ] The orchestrator calls it as the final step; a failure is non-fatal (the report is still saved as `.md`).

Exit criteria
- `report.pdf` renders headings, tables and links correctly on Windows.

---

### Phase 6 — Living library (update mode)
**Goal:** researching an existing topic again **adds to** the consolidated research instead of starting over.

Tasks
- [ ] The orchestrator checks `INDEX.md` and the topic folder first. If the topic exists → **update mode**.
- [ ] Gap analysis: compare the new guideline with the existing `research.md`, then research only what's missing or stale (older than N months).
- [ ] The compiler merges new evidence: adds or updates sections, marks superseded claims (struck through, with the date and new source), and adds a Changelog entry.
- [ ] `sources.md` keeps its existing IDs; new sources continue the numbering.
- [ ] `_work/` retention: keep the last run, delete older ones (`--clean` flag).

Exit criteria
- A second run on the same topic adds findings, keeps the old ones, and shows the change in the Changelog.
- An update run costs noticeably less than the first run (compare `/usage` before/after).

---

### Phase 7 — Headless runner & cost tuning
**Goal:** unattended runs and quota use tuned from measurements. (Depth presets, hard caps and run stats are built in Phase 2.)

Tasks
- [ ] Compare the run stats across several topics and tune the preset limits (researchers, rounds, searches, fetches).
- [ ] `scripts/research.ps1 -Topic "…" -Depth standard`, wrapping `claude -p` with an explicit `--allowedTools` and `--strict-mcp-config` (no MCP servers loaded).
- [ ] **Verify** that `--strict-mcp-config` also leaves out claude.ai connectors (Notion, Slack, …) in headless runs; if it doesn't, disable them for this project.
- [ ] Add run duration to the run stats.

Exit criteria
- `quick` run finishes in a few minutes and uses clearly less quota than `standard`.
- `/context` in a run shows no unnecessary MCP tool definitions.

---

### Phase 8 — Evaluation & hardening
**Goal:** know whether it's actually good, and catch regressions.

Tasks
- [ ] 5–10 benchmark topics with handwritten "must mention" checklists.
- [ ] Checklist script/agent: citation validity (all `[S#]` resolve), URL reachability sample, coverage of must-mention points, banned-word scan.
- [ ] Record pass/fail per topic in `docs/eval-log.md`; feed failures back into agent instructions.
- [ ] Failure handling: paywalls/blocked sites (log and skip), a researcher that returns nothing (retry once with reworded query), and a slug collision.

Exit criteria
- At least 80% of benchmark topics pass the checklist.
- No hallucinated citations in the benchmark set.

## 5. Milestones

| Milestone | Phases | What you can do |
|---|---|---|
| M1 — "It researches" | 0–2 | Get a consolidated, cited `research.md` from parallel agents |
| M2 — "It writes" | 3–5 | Get a reviewed `report.md` + `report.pdf` |
| M3 — "It remembers & is cheap" | 6–7 | Update topics incrementally; run headless; tuned presets |
| M4 — "It's trustworthy" | 8 | Measured quality, robust to failures |

## 6. Risks & mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Subscription quota exhausted mid-run | Run stops partway | Depth presets; each step writes files so a run can be resumed from `_work/<run-id>/` |
| Hallucinated or unsupported citations | Report can't be trusted | Researchers record a verbatim quote per claim; writer may cite only `S#`; citation-check script |
| Stale info (model assumes old dates) | Outdated report | Inject today's date; researchers prefer sources from the last 12 months when the topic changes over time |
| Parallel researchers duplicate each other | Wasted quota | Non-overlapping sub-questions in `plan.md`; each researcher is told what the others cover |
| Sites block WebFetch / paywalls | Missing evidence | Log as unreachable, fall back to other sources; minimum sources per claim |
| Accidentally billed via API key | Unexpected cost | Phase 0 check; the runner script refuses to start if `ANTHROPIC_API_KEY` is set |
| Context bloat from connectors/skills | Higher cost per agent | `--strict-mcp-config`; lean `CLAUDE.md`; check with `/context` |
| `research.md` corrupted by a bad merge | Loss of research | Compiler writes `research.next.md`, the orchestrator swaps it in after a sanity check; optional git |

## 7. Open decisions

1. **Commit `research-library/` to git?** Recommended: yes (gives you history of how research changed); ignore `_work/`.
2. **Orchestrator model:** inherit the session model (default) or pin Sonnet to save quota.
3. **PDF tool:** `md-to-pdf` (default; Node is already installed) vs. pandoc (better typesetting, extra install).
4. **Default depth:** `standard` proposed.

## 8. Backlog (post-M4)
- YouTube sources through `yt-dlp --write-auto-subs` transcripts.
- Local file/PDF sources as seed inputs (`seeds/` folder in a topic).
- Cross-topic search over the library (a "what do I already know about X" command).
- Obsidian-friendly links between topics.
- Scheduled refresh of selected topics.
