# ai-collab: let three AI coding agents consult each other

[繁體中文](README.md)

A PowerShell toolkit that lets **Claude Code**, **OpenAI Codex CLI** and **Google Antigravity CLI (`agy`)** ask each other for second opinions, run read-only parallel cross-reviews, and archive every round so a human can make the final call.

> **Unofficial project.** Not affiliated with or endorsed by Anthropic, OpenAI or Google. Claude, Codex, GPT, Gemini and Antigravity are trademarks of their respective owners.

## How it works

1. The **initiator** (any of the three agents) hits a question it is unsure about, writes it to a UTF-8 question file, and runs `Invoke-AIConsult.ps1`.
2. The script adds an `[AI-CONSULT]` header with rules for the consulted party and sends the question **in parallel** to the other two. Each answers read-only, in a fresh session.
3. Every exchange is archived: `01_prompt.md` → `02_*_response.md`, `03_*_response.md` → `04_consensus.md`.
4. The initiator summarizes both opinions. If they conflict there can be one more cross-review round, and **a human makes the final decision**.

## What's inside

| File | Purpose |
|---|---|
| `rules/collab-rules.en.md` | The shared protocol (when to consult, what consulted agents may not do, prompt format, round 2, archiving, failure handling). Synced into each agent's global instructions. Chinese version: `rules/collab-rules.md`. |
| `Invoke-AIConsult.ps1` | Sends a question file to the other two CLIs in parallel, with timeouts, retries, model checks and write-once archiving. |
| `Sync-AIRules.ps1` | Installs and syncs the protocol between `<!-- AI-COLLAB:BEGIN/END -->` markers in the global instruction files. |
| `Update-AICollab.ps1` | Pulls the new version, shows what changed and previews the rule sync; writes only with `-Apply`. |
| `REFERENCE.md` | Advanced parameters and manual fallback commands (Traditional Chinese only for now). |
| `examples/` | A sample question and per-agent execution notes (`*-notes.en.md`). |
| `tests/Test-Smoke.ps1` | Offline tests, including a full consultation run against a fake CLI. No AI is called. |

## Requirements

Windows 10/11, Windows PowerShell 5.1, and at least two of `claude`, `codex` and `agy`, installed and signed in. Usage is billed to your own accounts.

## Install (English mode)

```powershell
# use English for the rules, the consultation header, default replies, messages and archive files
[Environment]::SetEnvironmentVariable('AI_COLLAB_LANG', 'en', 'User')

# optional: where discussions are archived (default %USERPROFILE%\.ai-collab\archive)
[Environment]::SetEnvironmentVariable('AI_COLLAB_ARCHIVE_ROOT', 'D:\AI-Discussions', 'User')
```

Open a new terminal so the variables take effect, then preview and install:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Sync-AIRules.ps1 -Lang en -Install -WhatIf
powershell -NoProfile -ExecutionPolicy Bypass -File .\Sync-AIRules.ps1 -Lang en -Install
```

Put the project in a fixed folder first (e.g. `%USERPROFILE%\ai-collab`): the rules record its **absolute path**, so re-sync after moving it.

### ⚠ Installing modifies your global agent instruction files

`Sync-AIRules.ps1` writes to `%USERPROFILE%\.claude\CLAUDE.md`, `%USERPROFILE%\.codex\AGENTS.md` and `%USERPROFILE%\.gemini\config\GEMINI.md` (only where the parent folder exists). It:

- only writes between `<!-- AI-COLLAB:BEGIN -->` and `<!-- AI-COLLAB:END -->`; `-Install` only **appends** that block and the matching execution notes, and never touches your existing content;
- backs up each file to `backup\<timestamp>\` before writing;
- can target other files with `-Targets "C:\path\a.md,C:\path\b.md"` for a dry run;
- can be reverted with `-Uninstall` (remove the execution notes outside the markers by hand).

## Configuration

| Variable | Purpose | Default |
|---|---|---|
| `AI_COLLAB_LANG` | `zh-TW` or `en` | `zh-TW` |
| `AI_COLLAB_ARCHIVE_ROOT` | Archive root (can be a network share) | `%USERPROFILE%\.ai-collab\archive` |
| `AI_COLLAB_GPT_MODEL` | Codex model | `gpt-6.2-sol` |
| `AI_COLLAB_CLAUDE_MODEL` | Claude model | `opus` |
| `AI_COLLAB_AGY_MODEL` / `AI_COLLAB_AGY_EFFORT` | Antigravity model / reasoning effort | `gemini-4-neon-xhigh` / `xhigh` |
| `AI_COLLAB_CODEX_EXE` / `AI_COLLAB_CLAUDE_EXE` / `AI_COLLAB_AGY_EXE` | Full path to a CLI that is not on `PATH` | searches `PATH` and common locations |

Model defaults will go stale as vendors ship new models. Set them to models your accounts can use.

## Updating

One command does it, or just tell any of the agents "update ai-collab": the rules (§8) have it run the same script and show you the preview first.

1. **Download the new version and preview** (your global instruction files are not changed):

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\Update-AICollab.ps1 -Lang en
   ```

   It runs `git pull`, then lists the new commits, the new entries in [`CHANGELOG.md`](CHANGELOG.md) (Traditional Chinese) and anything to do by hand, and previews the changes to the three global instruction files.
2. **Apply after checking** (backs up each file first and only touches the marked block):

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\Update-AICollab.ps1 -Lang en -Apply
   ```

Notes:

- For a zip install (no `.git`), the script cannot download anything: extract the new version over the **same folder** first, then run the two steps above.
- The rules in the three global instruction files are copies made at sync time, so `git pull` alone does not update them; use this script.
- If tracked files in this folder were modified, the script stops (exit code 2) to avoid conflicts. Use the environment variables above for settings rather than editing `rules/` or the scripts.

## Usage

Usually you do not run anything by hand: once the rules are installed, agents start consultations on their own when the protocol says so. To try it manually:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Invoke-AIConsult.ps1 -Lang en -From claude -Project "test" -Topic "first-run" -QuestionFile .\examples\question.example.md
```

Common options: `-To <gpt|claude|antigravity>` (ask one party only), `-ReadDir "<folder>"` (let consulted agents read files, read-only), `-AllowWeb` (allow web lookups), `-Round 2 -RoundDir <ArchiveDir>`, `-Retry`, `-ConsensusFile`, `-NoArchive`, `-OutputJson`.

After editing the rules, run `Sync-AIRules.ps1 -Lang en` again (no other options) to sync all three.

Status values always start with `SUCCESS`, `ERROR` or `TIMEOUT`. The marker is `[AI-CONSULT]` in English mode and `【AI諮詢】` in Chinese mode, and both rule sets recognize both markers.

## Security

Read [SECURITY.en.md](SECURITY.en.md). Key points:

- Questions are sent to three cloud services: never include secrets or personal data.
- Consulted agents run read-only via each CLI's own flags (Codex `-s read-only`; Claude with no tools, or only `Read,Grep,Glob`, plus `--strict-mcp-config`; Antigravity with `--settings` deny rules that block file writes, commands and plugins). This is not OS-level isolation.
- **Codex's `read-only` sandbox can still read any local file**, with or without `-ReadDir`.
- Content in questions and in the `-ReadDir` files may carry prompt injection. **Never combine a sensitive `-ReadDir` with `-AllowWeb`.**
- Each run leaves the full Q&A in `%TEMP%\ai-collab\`, which is never cleaned up automatically.
- `-ExecutionPolicy Bypass` applies to that one run only. Read the scripts before running them.
- Check that your plans and terms of service allow scripted use of each CLI.

## License

[MIT](LICENSE). Provided as-is. AI answers can be wrong; a human decides.
