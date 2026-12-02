# research-agent

A local deep research agent that runs inside [Claude Code](https://claude.com/claude-code) on a Claude subscription. It needs no API key and no paid search APIs. It plans the research, runs parallel research agents on the web, merges their findings into a research library that grows over time, and writes a cited report as Markdown and PDF.

## Requirements
- Claude Code, logged in with a Claude Pro/Max subscription
- Node.js 18+ (for PDF export)
- `ANTHROPIC_API_KEY` **unset**, otherwise Claude Code bills the API instead of your subscription

## Setup
```powershell
npm install
npm run check-env
```

## Project layout
| Path | Contents |
|---|---|
| `.claude/` | Agent engine: orchestrator skill and subagents |
| `research-library/` | Research data, one folder per topic; `INDEX.md` lists all topics |
| `templates/` | Skeletons for guideline, research and sources files |
| `scripts/` | PowerShell helpers |
| `docs/` | [Development plan](docs/DEVELOPMENT_PLAN.md) and [architecture (HLD/LLD)](docs/ARCHITECTURE.md) |
