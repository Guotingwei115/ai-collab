## Claude 專屬執行備註
- 用 PowerShell 工具以 `run_in_background: true` 執行共用腳本（加 `-OutputJson`），等完成通知再讀結果；不要輪詢、不要 sleep。
- 提問檔與共識草稿寫在 scratchpad（或系統暫存資料夾），共識用 `-ConsensusFile` 存入留存區。
- 被其他 AI 以 `claude -p` 諮詢時：預設工具全部停用；發起方加了 `-ReadDir` 時，只能用 Read／Grep／Glob 讀取指定資料夾。直接文字作答。
- 被諮詢時，不寫 memory、不修改 CLAUDE.md 或 hook 等設定：依共用段 §2 不建立或修改任何檔案。
