# 變更紀錄

## [1.0.0] - 2026-12-07

首次公開，對應協作規則 v4。

### 新增
- `Update-AICollab.ps1`：一行更新（`git pull`、列出新版說明、預覽規則同步，`-Apply` 才寫入）；協作規則 §8 讓 AI 依使用者要求代為執行。
- `Sync-AIRules.ps1 -Install`／`-Uninstall`／`-Targets`／`-NoLog`。
- 規則主檔支援 `{{AI_COLLAB_HOME}}`、`{{ARCHIVE_ROOT}}` 佔位符，同步時換成實際路徑。
- 以 `AI_COLLAB_*` 環境變數覆寫留存位置、模型與 CLI 執行檔路徑。
- `examples/`：範例提問、三方專屬執行備註。
- 英文模式（`AI_COLLAB_LANG=en` 或 `-Lang en`）：英文規則 `rules/collab-rules.en.md`、英文專屬執行備註、英文提問標頭 `[AI-CONSULT]`、預設英文回覆、英文訊息與紀錄檔。兩種語言的規則都認得兩種標記，`-Retry` 可跨語言比對。
- `tests/Test-Smoke.ps1`：不呼叫任何 AI 的離線測試，含以假 CLI 走完整諮詢流程。

### 變更
- 留存根目錄預設改為 `%USERPROFILE%\.ai-collab\archive`。
- 規則主檔改名為 `rules/collab-rules.md`。
