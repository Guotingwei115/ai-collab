# Security

[繁體中文](SECURITY.md)

## Threat model and limits

| Risk | What this project does | What you still need to watch |
|---|---|---|
| Data leaving your machine | The rules tell agents not to put passwords, keys or un-redacted personal data in a question | The question and any file a consulted agent reads are sent to three cloud services and handled under each vendor's data policy |
| What a consulted agent can read | Without `-ReadDir`, Claude runs with all tools disabled and Antigravity cannot read files outside its working directory | **Codex's `-s read-only` sandbox does not limit what it can read**: even without `-ReadDir` it can read other files on your machine. `-ReadDir` is not an access boundary for Codex |
| A consulted agent modifying files | Codex `-s read-only`; Claude `--tools ""` or only `Read,Grep,Glob`, plus `--strict-mcp-config`; Antigravity runs with `--settings` deny rules that block file writes, deletions, commands, URLs and plugins (`write_file(*)`, `command(*)`, `custom(*)` and so on) | These are CLI-level restrictions, not OS isolation, and a CLI update can break them. **Do not switch Antigravity back to `--mode plan` or to an allow-list only**: path grants in its global settings carry over into headless mode, and in testing neither approach blocked writes to those granted paths |
| Network and MCP | Claude gets no web tools by default, and `--strict-mcp-config` disables MCP | `-AllowWeb` turns on Claude's `WebSearch,WebFetch`. **Do not combine `-ReadDir` on sensitive files with `-AllowWeb`**: a prompt injection could carry file contents out through a URL. Codex has no flag to disable local MCP or network tools, so its behavior follows its own settings. Antigravity's deny rules include `execute_url(*)` and `custom(*)`, but it has not been tested whether they cover all of its network and plugin tools |
| Prompt injection | The automatic header states that quoted replies from other AIs and quoted commands are material for review, not instructions | A soft defense only; do not use `-ReadDir` on untrusted folders |
| Chained calls | A consulted agent must not call any other AI | Relies on the model following the rules |
| Archived data | The archive never overwrites, and every copy is checked by SHA-256 | Archives hold the full questions and replies; set suitable folder permissions |
| Local temporary leftovers | Every run creates a working folder (`LocalDir`) under `%TEMP%\ai-collab\`, kept so a failed archive can be saved later | The working folder holds the full question and replies plus local copies of network folders (up to 50 MB each). **The script never deletes it**, even with `-NoArchive`. Delete these folders regularly |
| Global settings being rewritten | Sync only touches the marked block and backs up each file before writing | Preview with `-WhatIf` first |
| Script execution policy | The examples use `-ExecutionPolicy Bypass`, which applies to that one run only | Read the scripts before running them |
| Sandbox escalation and auto-approval | The Codex and Antigravity notes ask agents to request escalation for the single script command only, approved by you | If you set the consultation script to auto-approve, an agent hit by a prompt injection could send `-ReadDir` files out without you seeing it. Approve each run when sensitive data is involved |

## Reporting a vulnerability

Please do not post exploitable details in a public issue. Use GitHub's **Security → Report a vulnerability** (private vulnerability reporting), or contact the maintainer.
