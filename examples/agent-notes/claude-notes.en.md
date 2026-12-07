## Claude execution notes
- Run the shared script with the PowerShell tool and `run_in_background: true` (add `-OutputJson`), then read the result when notified. Do not poll and do not sleep.
- Write question files and consensus drafts in your scratchpad (or the system temp folder); save the consensus to the archive with `-ConsensusFile`.
- When another AI consults you through `claude -p`: all tools are disabled by default; if the initiator added `-ReadDir`, use only Read / Grep / Glob on the named folders. Answer in plain text.
- When consulted, do not write memory and do not change CLAUDE.md, hooks or other settings: per §2 of the shared section, create or modify no files.
