# 三方 AI 協作參考手冊（腳本參數與手動備援）

本檔供發起方於腳本故障或需要調整進階參數時按需查閱，**不隨規則同步至三方常駐系統提示詞**。模型名稱、思考強度與保護逾時等預設值，一律以 `<安裝目錄>\Invoke-AIConsult.ps1` 的參數預設值為準（可用 `AI_COLLAB_*` 環境變數覆寫，見腳本開頭說明）。下文 `<安裝目錄>` 指本專案所在資料夾。

---

## 一、共用腳本進階參數說明

主指令（字面路徑）：
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "<安裝目錄>\Invoke-AIConsult.ps1" -From <gpt|claude|antigravity> -Project "<專案名稱>" -Topic "<主題簡稱>" -QuestionFile "<提問檔絕對路徑>" -OutputJson
```

- `-To <gpt|claude|antigravity>`：預設詢問另外兩方；只問一方或 `-Retry` 補跑時指定。
- `-AllowWeb`：預設關閉（遵循 §2 預設收斂）；加此參數時開放 Claude 的 `WebSearch,WebFetch` 工具，並將自動標頭改為允許上網查證（各 CLI 仍受其本機網路或沙箱政策限制）。
- `-ReadDir "<資料夾>"`：被諮詢方需要唯讀查閱專案檔時使用；多個資料夾用逗號分隔寫在同一組雙引號內（例如 `-ReadDir "C:\a,C:\b"`，因 `powershell -File` 無法傳陣列）。**限制**：資料夾名稱本身不可含逗號或分號（兩者都會被當成分隔符號）。沒有加 `-ReadDir` 時，Claude 與 Antigravity 讀不到工作目錄外的檔案；GPT 的唯讀沙箱可讀本機檔案，但**讀不到 NAS**（沙箱帳號 `CodexSandboxUsers` 沒有 NAS 憑證，回 Access is denied，2026-12-07 實測）。因此 NAS 檔案也要加 `-ReadDir`：諮詢對象含 GPT 時，腳本會把每個 NAS 資料夾複製到三方共用工作資料夾 `clean\staged\`，並在【AI諮詢】標頭附「【本機副本】原路徑 → 副本路徑」對照表（三方題目仍逐字相同）；上限**每個資料夾** 50 MB／200 個檔案，超過整包不複製並於對照表註明「未提供副本」（檔案全部無法讀取時亦同）。複製在送出提問前進行，不計入 `-TimeoutSec`；掃描逐層進行，不進入排除的資料夾，達上限即停止。不複製隱藏檔、`.git`、資源回收筒（`#recycle`、`@eaDir`、`$RECYCLE.BIN`）與 Office 暫存鎖定檔（`~$*`），也不計入上限；無權限的子資料夾略過；個別被鎖定的檔案略過並在對照表註明略過數；資料夾為空時註明。手動備援時同理：先把 NAS 檔案複製到 `$cleanDir` 再問 GPT。
- `-TimeoutSec <秒>`：單方保護逾時上限（預設 `1200` 秒／20 分鐘，範圍 `60–7200`）。自各方實際啟動起算，超時僅以 `taskkill /T /F /PID` 終止卡住的一方並標為 `TIMEOUT`，已完成另一方結果與部分輸出仍會保留歸檔。
- `-Round 2 -RoundDir "<ArchiveDir>"`：第 2 輪互評時指定第 1 輪的 `ArchiveDir`；若第 1 輪有帶 `-ReadDir`，第 2 輪也須帶上。共享區無法連線（第 1 輪無 `ArchiveDir`）時，第 2 輪改加 `-NoArchive`，事後一併補存。
- `-Retry -Round <N> -RoundDir "<ArchiveDir>" -To <對象> -QuestionFile "<同一提問檔>"`：僅補跑失敗一方，檔名自動加 `_retryN`（同時檢查 `_response.md`、`_raw_stdout.txt`、`_raw_stderr.txt` 三檔空號），並核對正文與既有提問一致。
- `-ConsensusFile "<共識檔路徑>" -Round <N> -RoundDir "<ArchiveDir>"`：將共識檔以不覆寫方式存入（已存在時存成 `_v2`、`_v3`…）。
- 覆寫預設模型：`-GptModel`、`-ClaudeModel`、`-AgyModel`、`-AgyEffort`（依協定不可未經使用者同意自行降級）。

---

## 二、手動備援指令與已驗證事實（Windows PowerShell 5.1）

僅在 `Invoke-AIConsult.ps1` 本身故障時使用（使用時請在共識檔註明）：

- **PowerShell 版本**：本專案以 Windows 內建的 PowerShell 5.1 為準（不需安裝 PowerShell 7）。部分 AI 的指令殼是自帶的 PowerShell 7（例如 Codex 內建 `pwsh`），但共用腳本與下列指令一律以 `powershell.exe`（5.1）執行，以確保行為一致。
- **沙箱權限**：共用腳本需要連網、啟動其他 CLI、讀取各 CLI 的登入資料與留存根目錄（若設為網路共享）；在沙箱內執行的 AI 須對該指令申請在沙箱外執行，詳見各家全域規則檔後的「專屬執行備註」。

共同前置：
```powershell
$OutputEncoding = [Text.UTF8Encoding]::new($false); [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$q = Get-Content $promptFile -Raw -Encoding UTF8
```
- 在**新建的空暫存資料夾**內執行（`agy` 沒有 `-C`，會往上層找 `.git` 載入專案規則）。stderr 導到檔案；成敗看 `$LASTEXITCODE` 與輸出內容，不看 `$?`（5.1 會把 stderr 包成 NativeCommandError）。平行時不用 `Start-Job`（會重設編碼與目錄）。
- **執行檔定位**：先找 `PATH`；找不到用萬用字元取 `LastWriteTime` 最新者，不寫死版本號。

### GPT（Codex CLI）
- 常見路徑：`%LOCALAPPDATA%\OpenAI\Codex\bin\*\codex.exe`，其次 `C:\Program Files\WindowsApps\OpenAI.Codex_*\app\resources\codex.exe`
- 指令（模型參數見 `Invoke-AIConsult.ps1` 預設值）：
  `$q | & $codex exec --skip-git-repo-check --ephemeral -s read-only -m <GptModel> -c model_reasoning_effort=high -C $cleanDir -o $outFile - 2> $errFile`
- 確認：stderr 檔頭 `model:`、`reasoning effort:`；回覆在 `$outFile`。

### Claude（Claude Code CLI）
- 常見路徑：`%LOCALAPPDATA%\Claude-Data\claude_*\claude-code\*\*\claude.exe`、`%USERPROFILE%\.local\bin\claude.exe`
- 指令（模型參數見 `Invoke-AIConsult.ps1` 預設值）：
  `$q | & $claude -p --model <ClaudeModel> --effort high --tools "" --strict-mcp-config --no-session-persistence --output-format json 2> $errFile`
- 需唯讀讀檔：`--tools ""` 換成 `--tools "Read,Grep,Glob" --add-dir <資料夾>`（不加 `--add-dir` 會被拒讀；此工具組無法寫入）。
- 確認：JSON `is_error` 為 false、`modelUsage` 的模型 ID；回覆在 `result`。

### Antigravity（agy）
- 目前腳本萬用搜尋路徑含 `%LOCALAPPDATA%\Programs\*\agy.exe`、`%USERPROFILE%\.local\bin\agy.exe`（建議將 `agy.exe` 放在固定位置並加入 `PATH`）。
- **用 stdin 的 stream-json 傳提問**（無引號跳脫問題、無命令列長度上限）：每行一筆 `{"event":"user","message":{"content":"<提問>"}}`，存成 UTF-8 檔後導入 stdin：
  `Start-Process $agy -ArgumentList '--model <AgyModel> --effort <AgyEffort> --settings <settings檔> --input-format stream-json --output-format stream-json' -RedirectStandardInput <ndjson檔> -RedirectStandardOutput <out> -RedirectStandardError <err> -WorkingDirectory $cleanDir -NoNewWindow -Wait`
- settings 檔（UTF-8 無 BOM）：`{"permissions":{"deny":["write_file(*)","delete_file(*)","command(*)","run_command(*)","execute_url(*)","custom(*)"]}}`
- 輸出為多行事件：`init` 事件含實際 `model`；最後的 `result` 事件含 `status`（須為 `SUCCESS`）與 `response`。
- **唯讀要靠 deny 規則，且要寫成「工具(*)」**：全域設定 `~\.gemini\config\config.json` 的預授權路徑（`globalPermissionGrants`）與自動執行政策會帶進 headless 模式。實測：預設模式、`--sandbox`、只給讀檔工具的 allow 白名單都會實際寫檔；`--mode plan` 擋得住工作目錄內的寫入，但擋不住預授權路徑。deny 規則可擋下包含預授權路徑在內的寫檔與指令（錯誤訊息為 `Matches user-configured deny rule`）；不帶 `(*)` 的寫法無效。
- 讀工作目錄外的檔案在 headless 模式會被自動拒絕，且常導致**空白結束**；需要讀的資料夾用 `--add-dir <資料夾>` 加入（實測可讀、寫入仍被 deny 規則擋下）。
- `-p -` 不會讀 stdin（只送出字元 `-`）；以 `-p <參數>` 傳入時 5.1 會吃掉雙引號，須跳脫：`($q -replace '(\\*)"','$1$1\"') -replace '(\\+)\z','$1$1'`，且受約 32K 命令列上限限制，故優先用 stream-json。
- `gemini-4-neon-xhigh` 模型 ID 已綁定 xhigh，不可搭配其他 effort。
