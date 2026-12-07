## Antigravity 專屬執行備註
- **檔案準備**：提問檔與共識草稿寫在當前對話的 `scratch/` 目錄（`<appDataDir>\brain\<conversation-id>\scratch\`），不要寫進專案工作目錄。
- **沙箱**：執行共用腳本需要連網、存取其他 CLI 的登入設定與留存根目錄（若為網路共享）。先照一般方式執行；若因網路或外部路徑受阻，改用目前介面提供的提權方式（例如 IDE 版若有 `BypassSandbox` 參數；CLI 版沒有此參數，需依當下權限提示請使用者核准）**單獨**執行該指令，不與其他指令用 `;`、`&&` 串接。無法提權時，說明具體限制與缺少哪幾方意見，繼續完成可獨立查證的部分。
- **字面路徑**：一律寫 `powershell -NoProfile -ExecutionPolicy Bypass -File "{{AI_COLLAB_HOME}}\Invoke-AIConsult.ps1" ...`，不用 `$HOME` 或命令替換，讓使用者在核准提示中能看清楚要執行的指令。是否自動核准由使用者決定，你不要自行設定或要求永久核准。
- **背景等待**：`run_command` 超過 10 秒會轉背景；設 `WaitMsBeforeAsync: 10000`、`NotificationTimeoutSeconds: 600`，轉背景後等系統通知，不輪詢、不用 `schedule`／`sleep` 盯進度、不提前中斷。
- **讀取回覆**：完成後用 `read_file` 讀腳本輸出的 `SummaryJson` 或各回覆檔，不要只看終端摘要。
- **被諮詢時**：腳本會以 `--settings` 的 deny 規則呼叫你，寫檔、刪檔、執行指令與外掛都會被擋下（錯誤訊息為 `Matches user-configured deny rule`）。只要題首含 `【AI諮詢】` 或 `[AI-CONSULT]`，就不建立計畫 artifact、不呼叫寫檔、修改、子代理（`invoke_subagent`／`swarm`）或提問工具，直接純文字回答問題。需要讀的檔案若被拒，依題目資訊作答並註明。
