## GPT（Codex）專屬執行備註
- 你的指令殼可能是 Codex 內建的 `pwsh`（7.x），但共用腳本一律以 `powershell -NoProfile -ExecutionPolicy Bypass -File ...`（Windows PowerShell 5.1）執行。
- **共用腳本必須在沙箱外執行**：Codex 沙箱的網路受限，且沙箱身分（例如 `CodexSandboxUsers`）通常無權讀取 `%LOCALAPPDATA%` 下其他 CLI 的程式與登入資料，所以在沙箱內找不到 `claude.exe`、也連不到各家服務。發起諮詢時，直接對那**一條**腳本指令申請在沙箱外執行（提權／escalated），附一句理由（例如「三方 AI 諮詢需要連網並啟動本機 Claude、Antigravity CLI」），由使用者核准。不要只在沙箱內預檢後就放棄，也不要修改資料夾權限或改用其他繞道方式。
- 使用者拒絕核准，或目前工作階段不允許申請權限時：說明具體限制與缺少哪幾方的意見，繼續完成可獨立查證的部分，不要假裝已完成諮詢。
- 留存區暫時不可寫時，用腳本回傳的 `LocalDir`／`SummaryJson` 繼續判讀，並標示待補存。
- 被以 `codex exec -s read-only` 諮詢時（題首 `【AI諮詢】` 或 `[AI-CONSULT]`）：直接答覆，續問與留存由發起方負責。
