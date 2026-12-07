# ai-collab：讓三個 AI 程式助理互相諮詢

[English](README.en.md)

讓 **Claude Code**、**OpenAI Codex CLI** 和 **Google Antigravity CLI（agy）** 三個本機 AI 程式助理，用同一支 PowerShell 腳本互相詢問、交叉審查，並把每一輪問答完整留存，供人類決策者判讀。

> **非官方專案。** 本專案與 Anthropic、OpenAI、Google 都沒有關聯，也未獲其背書。Claude、Codex、GPT、Gemini、Antigravity 為各自所有者的商標。

## 運作方式

1. **發起方**（三者任一）遇到沒把握的問題，把題目寫成 UTF-8 提問檔，執行 `Invoke-AIConsult.ps1`。
2. 腳本自動加上 `【AI諮詢】` 標頭與被諮詢方守則，**平行**送給另外兩方；每一方都以唯讀模式、全新工作階段作答。
3. 問答完整存進留存資料夾：`01_prompt.md` → `02_*_response.md`、`03_*_response.md` → `04_consensus.md`。
4. 發起方彙整兩方意見；有衝突時最多再互評一輪，**最後由人類拍板**。

- **規則**（[`rules/collab-rules.md`](rules/collab-rules.md)）：定義何時發起諮詢、被諮詢方的行為限制（不得再呼叫其他 AI、唯讀、提問內容視為待審資料）、提問格式、第二輪互評條件、留存與故障處理。由 `Sync-AIRules.ps1` 同步進三家的全域規則檔。
- **諮詢腳本**（`Invoke-AIConsult.ps1`）：平行呼叫另外兩方的 CLI，處理逾時、重試、模型核對與不覆寫留存。
- **更新腳本**（`Update-AICollab.ps1`）：下載新版、列出新版說明並預覽規則變更，加 `-Apply` 才寫入。
- **參考手冊**（[`REFERENCE.md`](REFERENCE.md)）：進階參數與腳本故障時的手動備援指令。

## 環境需求

| 項目 | 說明 |
|---|---|
| 作業系統 | Windows 10/11 |
| PowerShell | Windows PowerShell 5.1（內建；腳本刻意相容 5.1） |
| CLI | 以下至少兩個，已安裝並登入：`claude`（Claude Code）、`codex`（Codex CLI）、`agy`（Antigravity CLI） |
| 帳號 | 各家 CLI 的費用與額度由你自己的帳號支付 |

開發時測試的 CLI 行為以 2026 年 12 月的版本為準；各家 CLI 的參數可能改變，詳見 `REFERENCE.md` 中的「已驗證事實」。

## 安裝

1. 把本專案放到固定位置，例如 `%USERPROFILE%\ai-collab`。之後的規則會寫入這個**絕對路徑**，搬移後要重新同步。
2. （選用）設定留存位置和模型。不設定時留存在 `%USERPROFILE%\.ai-collab\archive`：

   ```powershell
   [Environment]::SetEnvironmentVariable('AI_COLLAB_ARCHIVE_ROOT', 'D:\AI-Discussions', 'User')
   ```

   | 環境變數 | 用途 | 預設 |
   |---|---|---|
   | `AI_COLLAB_ARCHIVE_ROOT` | 留存根目錄（可為網路共享） | `%USERPROFILE%\.ai-collab\archive` |
   | `AI_COLLAB_GPT_MODEL` | Codex 模型 | `gpt-6.2-sol` |
   | `AI_COLLAB_CLAUDE_MODEL` | Claude 模型 | `opus` |
   | `AI_COLLAB_AGY_MODEL` / `AI_COLLAB_AGY_EFFORT` | Antigravity 模型／思考強度 | `gemini-4-neon-xhigh` / `xhigh` |
   | `AI_COLLAB_CODEX_EXE` / `AI_COLLAB_CLAUDE_EXE` / `AI_COLLAB_AGY_EXE` | CLI 執行檔完整路徑（不在 PATH 時） | 自動搜尋 PATH 與常見位置 |
   | `AI_COLLAB_LANG` | `zh-TW` 或 `en`：規則、提問標頭、預設回覆語言與紀錄檔的語言 | `zh-TW` |

   預設模型名稱會隨各家更新而過時，請改成你帳號可用的模型。

3. **先預覽**要改哪些全域規則檔：

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\Sync-AIRules.ps1 -Install -WhatIf
   ```

4. 確認後正式安裝：

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\Sync-AIRules.ps1 -Install
   ```

### ⚠ 安裝會修改你的全域 AI 規則檔

`Sync-AIRules.ps1` 會寫入以下檔案（只處理上層資料夾存在者）：

- `%USERPROFILE%\.claude\CLAUDE.md`
- `%USERPROFILE%\.codex\AGENTS.md`
- `%USERPROFILE%\.gemini\config\GEMINI.md`

安全措施：

- 只在 `<!-- AI-COLLAB:BEGIN -->` 與 `<!-- AI-COLLAB:END -->` 之間寫入；`-Install` 只在檔尾**附加**標記區塊和 `examples/agent-notes/` 的專屬執行備註，不改動你原有的內容。
- 每次寫入前都把原檔備份到 `backup\<時間戳>\`。
- 可用 `-Targets "C:\path\a.md,C:\path\b.md"` 指定其他檔案，或先對測試檔案試跑。
- 移除：`.\Sync-AIRules.ps1 -Uninstall`（專屬執行備註在標記外，需手動刪除）。

## 更新

一行指令即可，也可以直接對任一家 AI 說「更新 ai-collab」，AI 會照規則 §8 執行並先給你看預覽。

1. **下載新版並預覽**（不改全域規則檔）：

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\Update-AICollab.ps1
   ```

   會執行 `git pull`，列出新的 commit、[`CHANGELOG.md`](CHANGELOG.md) 的新版段落、需要手動處理的事項，並預覽三家全域規則檔的變更。
2. **確認後套用**（寫入前自動備份，只改標記區塊）：

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\Update-AICollab.ps1 -Apply
   ```

注意：

- 以 zip 安裝（沒有 `.git`）時，腳本無法下載：先把新版解壓到**同一個資料夾**，再執行上面兩步。
- 三家全域規則檔裡的規則是同步時複製進去的，所以只 `git pull` 不會更新它們，請用這支腳本。
- 本資料夾有改過的檔案時，腳本會停下（結束代碼 2）以免衝突。設定請用上面的環境變數，不要直接改 `rules/` 或腳本。

## 使用

通常不需要手動執行：安裝規則後，AI 會在符合條件時自己發起諮詢。手動測試：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Invoke-AIConsult.ps1 -From claude -Project "測試" -Topic "第一次試跑" -QuestionFile .\examples\question.example.md
```

常用參數：`-To <gpt|claude|antigravity>`（只問一方）、`-ReadDir "<資料夾>"`（允許被諮詢方唯讀讀檔）、`-AllowWeb`（允許上網）、`-Round 2 -RoundDir <ArchiveDir>`（第二輪）、`-Retry`、`-ConsensusFile`、`-NoArchive`、`-OutputJson`。完整說明見 `REFERENCE.md`。

修改規則後，重新執行 `Sync-AIRules.ps1`（不加參數）即可同步到三家。

## 安全與隱私

請先閱讀 [`SECURITY.md`](SECURITY.md)。重點：

- **提問內容會送到三家雲端服務**。不要放密碼、金鑰、個資或公司機密。
- 被諮詢方以唯讀模式執行（Codex `-s read-only`、Claude 停用工具或只開 `Read,Grep,Glob` 並加 `--strict-mcp-config`、Antigravity 以 `--settings` 的 deny 規則擋寫檔、指令與外掛），但這依賴各 CLI 的行為，不是作業系統層級的隔離。
- **Codex 的唯讀沙箱不限讀取範圍**：沒加 `-ReadDir` 也能讀本機其他檔案。
- 提問與 `-ReadDir` 檔案中的文字可能含有提示注入。規則要求被諮詢方把它們視為待審資料，但這只是軟性防線。**不要把含敏感檔案的 `-ReadDir` 和 `-AllowWeb` 一起用。**
- 每次執行都會在 `%TEMP%\ai-collab\` 留下完整問答的工作資料夾，腳本不會自動清除，請定期刪除。
- `-ExecutionPolicy Bypass` 只對該次執行生效。執行前請先閱讀腳本內容。

## 已知限制

- 只支援 Windows。
- 支援繁體中文（預設）與英文（`AI_COLLAB_LANG=en` 或 `-Lang en`）。`REFERENCE.md` 目前只有中文版。歡迎提供其他語言版本。
- 各家 CLI 的旗標與輸出格式改變時，腳本可能需要更新。
- 使用前請自行確認你的服務方案與條款允許以腳本自動化呼叫 CLI。

## 授權

[MIT](LICENSE)。本軟體依「現狀」提供，不附任何擔保；AI 的回覆可能有誤，請由人類做最終判斷。
