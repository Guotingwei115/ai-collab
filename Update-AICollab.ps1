<#
.SYNOPSIS
  一行更新 ai-collab：下載新版、列出新版說明、預覽規則變更；加 -Apply 才寫入全域規則檔。
  Updates ai-collab in one command: pulls the new version, shows what changed and previews the rule sync; writes only with -Apply.

.DESCRIPTION
  不加 -Apply（預設）：
   1. 檢查本資料夾沒有改過的追蹤檔（有的話停下，避免 git pull 衝突）。
   2. git pull --ff-only 取得新版（以 zip 安裝、沒有 .git 時略過這步，請先自行下載新版解壓到同一資料夾）。
   3. 列出新的 commit、CHANGELOG 的新版段落，以及需要手動處理的事項（例如專屬執行備註有改）。
   4. 以 Sync-AIRules.ps1 -WhatIf 預覽三家全域規則檔會怎麼變，不寫入。
  加 -Apply：同樣先取得新版，然後實際執行 Sync-AIRules.ps1（寫入前自動備份，只改標記區塊）。

  Without -Apply (default): checks for local edits to tracked files, runs git pull --ff-only (skipped for zip
  installs without .git), lists new commits, the new CHANGELOG entries and anything to do by hand, then previews
  the rule sync with Sync-AIRules.ps1 -WhatIf. With -Apply it runs the sync for real (backup first, marked block only).

  結束代碼：0 成功；1 錯誤（找不到 git、git pull 失敗、同步失敗）；2 本資料夾有改過的追蹤檔。
  Exit codes: 0 success; 1 error (git missing, pull failed, sync failed); 2 tracked files were modified locally.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File .\Update-AICollab.ps1
.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File .\Update-AICollab.ps1 -Apply
#>
param(
  [switch]$Apply,
  [string[]]$Targets,   # 傳給 Sync-AIRules.ps1（測試或自訂規則檔用）
  [string]$ArchiveRoot,
  [switch]$NoLog,
  [ValidateSet('zh-TW','en')][string]$Lang = $(if ($env:AI_COLLAB_LANG -eq 'en') { 'en' } else { 'zh-TW' })
)
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding($false) } catch {}
$IsEnglish = ($Lang -eq 'en')
function T([string]$zh, [string]$en) { if ($script:IsEnglish) { $en } else { $zh } }
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$changelog = Join-Path $dir 'CHANGELOG.md'
$env:GIT_TERMINAL_PROMPT = '0'   # 讓 AI 在無互動環境執行時不會卡在登入提示

# 呼叫 git：5.1 會把 stderr 包成錯誤紀錄，這裡改用 Continue 並收集成文字
function Invoke-Git([string[]]$argv) {
  $ErrorActionPreference = 'Continue'
  $out = & git -C $dir @argv 2>&1 | ForEach-Object { "$_" }
  [pscustomobject]@{ Code = $LASTEXITCODE; Out = (@($out) -join "`n").Trim() }
}
function Get-TopVersion([string]$text) {
  $m = [regex]::Match($text, '(?m)^## \[([^\]]+)\]')
  if ($m.Success) { $m.Groups[1].Value } else { $null }
}
function Read-Changelog { if (Test-Path -LiteralPath $changelog) { [IO.File]::ReadAllText($changelog, [Text.Encoding]::UTF8) } else { '' } }

$oldLog = Read-Changelog
$oldVer = Get-TopVersion $oldLog
$isGit = Test-Path -LiteralPath (Join-Path $dir '.git')
$oldHead = $null; $newHead = $null

if ($isGit) {
  if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Output (T '找不到 git。請先安裝 Git for Windows，或改為下載新版 zip 解壓到本資料夾後再執行本腳本。' 'git was not found. Install Git for Windows, or download the new zip, extract it over this folder and run this script again.')
    exit 1
  }
  $st = Invoke-Git @('status', '--porcelain', '--untracked-files=no')
  if ($st.Code -ne 0) { Write-Output ((T 'git status 失敗：' 'git status failed: ') + $st.Out); exit 1 }
  if ($st.Out) {
    Write-Output (T '本資料夾有改過的檔案，為避免更新時衝突，先停止：' 'Some tracked files were modified here; stopping to avoid conflicts during the update:')
    Write-Output $st.Out
    Write-Output (T '設定請改用環境變數（見 README）。要保留修改可先執行 git stash，更新後再 git stash pop；不需要的話用 git checkout -- <檔案> 還原。' 'Use environment variables for settings (see README). To keep your edits run git stash first and git stash pop afterwards; otherwise restore the files with git checkout -- <file>.')
    exit 2
  }
  $oldHead = (Invoke-Git @('rev-parse', 'HEAD')).Out
  Write-Output (T '取得新版（git pull --ff-only）…' 'Getting the new version (git pull --ff-only)...')
  $pull = Invoke-Git @('pull', '--ff-only')
  if ($pull.Code -ne 0) {
    Write-Output ((T 'git pull 失敗，沒有做任何變更：' 'git pull failed; nothing was changed: ') + "`n" + $pull.Out)
    exit 1
  }
  $newHead = (Invoke-Git @('rev-parse', 'HEAD')).Out
} else {
  Write-Output (T '本資料夾不是 git clone（例如 zip 安裝），略過下載。請確認已把新版解壓到這個資料夾。' 'This folder is not a git clone (e.g. a zip install), so nothing is downloaded. Make sure the new version was extracted over this folder.')
}

$newLog = Read-Changelog
$newVer = Get-TopVersion $newLog
if ($isGit -and $oldHead -eq $newHead) {
  Write-Output ((T '已是最新版' 'Already up to date') + $(if ($newVer) { " ($newVer)" } else { '' }) + (T '。' '.'))
} else {
  if ($isGit) {
    Write-Output ''
    Write-Output (T '== 新的 commit ==' '== New commits ==')
    Write-Output (Invoke-Git @('log', '--oneline', '--no-decorate', "$oldHead..$newHead")).Out
  }
  # CHANGELOG：列出比舊版新的段落
  if ($newLog -and $newVer -and $newVer -ne $oldVer) {
    $lines = $newLog -split "`r?`n"
    $start = [Array]::FindIndex($lines, [Predicate[string]]{ param($l) $l -match '^## \[' })
    $end = $lines.Count
    if ($start -lt 0) { $start = 0 }
    if ($oldVer) {
      for ($i = $start + 1; $i -lt $lines.Count; $i++) { if ($lines[$i] -match ('^## \[' + [regex]::Escape($oldVer) + '\]')) { $end = $i; break } }
    }
    Write-Output ''
    Write-Output ((T "== 新版說明（$oldVer → $newVer，CHANGELOG.md）==" "== What's new ($oldVer -> $newVer, CHANGELOG.md) =="))
    Write-Output (($lines[$start..($end - 1)]) -join "`n").TrimEnd()
  }
  # 需要手動處理的事項
  if ($isGit) {
    $notes = (Invoke-Git @('diff', '--name-only', $oldHead, $newHead, '--', 'examples/agent-notes')).Out
    if ($notes) {
      Write-Output ''
      Write-Output (T '== 需要手動處理 ==' '== To do by hand ==')
      Write-Output (T '以下專屬執行備註有更新。它們位於全域規則檔的標記區塊外，同步不會替換，請手動更新到你的全域規則檔：' 'These execution notes changed. They sit outside the marked block, so the sync does not replace them; update them in your global instruction files by hand:')
      Write-Output $notes
    }
  }
}

# 規則同步：以子程序執行，確保用的是剛取得的新版 Sync-AIRules.ps1
$sync = Join-Path $dir 'Sync-AIRules.ps1'
$argv = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $sync, '-Lang', $Lang)
if (-not $Apply) { $argv += '-WhatIf' }
if ($Targets) { $argv += @('-Targets', (@($Targets) -join ',')) }
if ($ArchiveRoot) { $argv += @('-ArchiveRoot', $ArchiveRoot) }
if ($NoLog) { $argv += '-NoLog' }
Write-Output ''
Write-Output $(if ($Apply) { T '== 同步規則 ==' '== Syncing the rules ==' } else { T '== 規則同步預覽（未寫入）==' '== Rule sync preview (nothing written) ==' })
$ErrorActionPreference = 'Continue'
& powershell.exe @argv 2>&1 | ForEach-Object { "$_" }
$syncCode = $LASTEXITCODE
if ($syncCode -ne 0) { Write-Output ((T '同步失敗，結束代碼 ' 'The sync failed with exit code ') + $syncCode); exit 1 }

Write-Output ''
if ($Apply) {
  Write-Output (T '更新完成。新規則在各 AI 的下一個對話生效。' 'Update complete. The new rules take effect in each agent''s next conversation.')
} else {
  $langArg = if ($IsEnglish) { ' -Lang en' } else { '' }
  Write-Output (T '以上為預覽，全域規則檔尚未變更。確認後執行：' 'This was a preview; your global instruction files are unchanged. To apply, run:')
  Write-Output "powershell -NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $dir 'Update-AICollab.ps1')`"$langArg -Apply"
}
exit 0
