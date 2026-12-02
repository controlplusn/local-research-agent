# research-agent

Local deep research agent built on Claude Code (subscription only, no API key).
Design: `docs/ARCHITECTURE.md` · Plan: `docs/DEVELOPMENT_PLAN.md`.

## Layout
- `.claude/` — engine: skills (orchestrator) and agents (researcher, compiler, writer, reviewer).
- `research-library/` — durable research data, one folder per topic slug; `INDEX.md` is the catalog.
- `research-library/<slug>/_work/<run-id>/` — per-run scratch (memory notes, drafts, reviews, run log). Git-ignored.
- `templates/` — skeletons copied when a topic is created.
- `profiles/` — writing style inputs for writer and reviewer.
- `scripts/` — PowerShell helpers (environment check, PDF export, headless runner).

## Invariants
- Never overwrite `research.md` or `sources.md` wholesale; merge into them. Source IDs (`S1`, `S2`, …) are never renumbered or reused.
- Reports cite only `S#` IDs that exist in the topic's `sources.md`.
- Agents hand off through files; subagent replies are short summaries (≤ 5 lines), never full content.
- Always use today's date (from `date`) when judging how recent a source is.
- `ANTHROPIC_API_KEY` must stay unset (it would bill the API instead of the subscription).

## Commits
Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`, `refactor:`), describing the feature changed. No co-author trailers, no phase names.
