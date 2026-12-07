<#
.SYNOPSIS
  把規則主檔同步到三方 AI 全域規則檔中 <!-- AI-COLLAB:BEGIN --> 與 <!-- AI-COLLAB:END --> 之間。
  Syncs the protocol into the agents' global instruction files, between the AI-COLLAB markers.

.DESCRIPTION
  ⚠ 本腳本會修改你的全域 AI 規則檔（預設 ~/.claude/CLAUDE.md、~/.codex/AGENTS.md、~/.gemini/config/GEMINI.md）。
  建議先用 -WhatIf 預覽。
  ⚠ This script modifies your global agent instruction files. Preview with -WhatIf first.

  - 語言：-Lang zh-TW（預設）或 en，或設定環境變數 AI_COLLAB_LANG=en。
    zh-TW 使用 rules\collab-rules.md 與 examples\agent-notes\*-notes.md；
    en 使用 rules\collab-rules.en.md 與 examples\agent-notes\*-notes.en.md。
  - 一般同步：只替換標記區塊內的內容；標記外的內容（你自己的規則、各方專屬執行備註）不會被改動。
    沒有標記的檔案會被跳過，請先用 -Install。
  - -Install：對尚未有標記的檔案，在檔尾附加標記區塊，以及對應的專屬執行備註（只附加，不改既有內容）。
    檔案不存在但上層資料夾存在時會建立新檔；上層資料夾不存在（代表沒裝該 CLI）則跳過。
  - -Uninstall：移除標記區塊（含標記本身）；專屬執行備註位於標記外，需自行刪除。
  - 每次寫入前都把原檔備份到 <本資料夾>\backup\<時間戳>\。
  - 主檔中的 {{AI_COLLAB_HOME}} 會換成本資料夾路徑，{{ARCHIVE_ROOT}} 會換成留存根目錄。

  切換語言時，用 -Lang 重新同步即可替換標記區塊；標記外的專屬執行備註不會自動替換，需手動更新。
  Switching language re-syncs the marked block only; replace the execution notes outside it by hand.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File .\Sync-AIRules.ps1 -Install -WhatIf
.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File .\Sync-AIRules.ps1 -Lang en -Install
#>
param(
  [switch]$WhatIf,
  [switch]$Install,
  [switch]$Uninstall,
  [string[]]$Targets,
  [string]$ArchiveRoot = $(if ($env:AI_COLLAB_ARCHIVE_ROOT) { $env:AI_COLLAB_ARCHIVE_ROOT } else { Join-Path $env:USERPROFILE '.ai-collab\archive' }),
  [string]$SyncLogDir,   # 同步紀錄位置；預設 <ArchiveRoot>\_rules-sync
  [switch]$NoLog,
  [ValidateSet('zh-TW','en')][string]$Lang = $(if ($env:AI_COLLAB_LANG -eq 'en') { 'en' } else { 'zh-TW' })
)
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding($false) } catch {}
$IsEnglish = ($Lang -eq 'en')
function T([string]$zh, [string]$en) { if ($script:IsEnglish) { $en } else { $zh } }
if ($Install -and $Uninstall) { throw (T '-Install 與 -Uninstall 不可同時使用。' '-Install and -Uninstall cannot be used together.') }
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$sfx = if ($IsEnglish) { '.en' } else { '' }
$masterPath = Join-Path $dir "rules\collab-rules$sfx.md"
$notesDir = Join-Path $dir 'examples\agent-notes'
$utf8 = New-Object Text.UTF8Encoding($false)

function Expand-Placeholders([string]$s) {
  $s.Replace('{{AI_COLLAB_HOME}}', $dir).Replace('{{ARCHIVE_ROOT}}', $ArchiveRoot.TrimEnd('\'))
}
$master = Expand-Placeholders ([IO.File]::ReadAllText($masterPath, [Text.Encoding]::UTF8).Trim())
if ($master -match '\{\{[A-Z_]+\}\}') { throw (T "主檔仍有未替換的佔位符：$($Matches[0])" "The master file still has an unreplaced placeholder: $($Matches[0])") }

if (-not $Targets) {
  $Targets = @(
    "$env:USERPROFILE\.claude\CLAUDE.md",
    "$env:USERPROFILE\.codex\AGENTS.md",
    "$env:USERPROFILE\.gemini\config\GEMINI.md"
  )
} else {
  # powershell -File 傳陣列會變成單一字串，接受逗號分隔
  $Targets = @($Targets | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().Trim('"') } | Where-Object { $_ })
}
function Get-NotesFile([string]$target) {
  switch -Regex ((Split-Path $target -Leaf)) {
    '^CLAUDE\.md$' { return Join-Path $notesDir "claude-notes$sfx.md" }
    '^AGENTS\.md$' { return Join-Path $notesDir "codex-notes$sfx.md" }
    '^GEMINI\.md$' { return Join-Path $notesDir "antigravity-notes$sfx.md" }
  }
  return $null
}

$begin = '<!-- AI-COLLAB:BEGIN -->'; $end = '<!-- AI-COLLAB:END -->'
$now = Get-Date
$bk = Join-Path $dir ('backup\' + $now.ToString('yyyyMMdd_HHmmss'))
$logRows = @()

foreach ($t in $Targets) {
  $exists = Test-Path -LiteralPath $t
  $txt = if ($exists) { [IO.File]::ReadAllText($t, [Text.Encoding]::UTF8) } else { '' }
  $beginHits = ([regex]::Matches($txt, [regex]::Escape($begin))).Count
  $endHits = ([regex]::Matches($txt, [regex]::Escape($end))).Count

  if ($Install -and $beginHits -eq 0 -and $endHits -eq 0) {
    if (-not $exists -and -not (Test-Path -LiteralPath (Split-Path $t -Parent))) { Write-Warning (T "跳過（上層資料夾不存在，可能未安裝該 CLI）：$t" "Skipped (parent folder missing; that CLI may not be installed): $t"); continue }
    $notes = ''
    $nf = Get-NotesFile $t
    if ($nf -and (Test-Path -LiteralPath $nf)) { $notes = "`n`n" + (Expand-Placeholders ([IO.File]::ReadAllText($nf, [Text.Encoding]::UTF8).Trim())) }
    $sep = if ($txt.Trim()) { $txt.TrimEnd() + "`n`n" } else { '' }
    $new = $sep + $begin + "`n" + $master + "`n" + $end + $notes + "`n"
    $action = 'install'
  } elseif ($Install -or $beginHits -ne 0 -or $endHits -ne 0 -or $Uninstall) {
    if (-not $exists) { Write-Warning (T "跳過（檔案不存在）：$t" "Skipped (file does not exist): $t"); continue }
    if ($beginHits -ne 1 -or $endHits -ne 1) {
      $hint = ''
      if ($beginHits -eq 0 -and $endHits -eq 0) { $hint = if ($Uninstall) { T '，沒有可移除的區塊' '; nothing to remove' } else { T '，請先用 -Install' '; run -Install first' } }
      Write-Warning (T "跳過（同步標記數量異常，BEGIN=$beginHits END=$endHits$hint）：$t" "Skipped (unexpected marker count, BEGIN=$beginHits END=$endHits$hint): $t"); continue
    }
    $i = $txt.IndexOf($begin); $j = $txt.IndexOf($end)
    if ($j -lt $i) { Write-Warning (T "跳過（END 在 BEGIN 之前）：$t" "Skipped (END comes before BEGIN): $t"); continue }
    if ($Uninstall) {
      $new = $txt.Substring(0, $i).TrimEnd() + "`n" + $txt.Substring($j + $end.Length).TrimStart("`r", "`n")
      if (-not $new.Trim()) { $new = '' }
      $action = 'uninstall'
    } else {
      $new = $txt.Substring(0, $i + $begin.Length) + "`n" + $master + "`n" + $txt.Substring($j)
      $action = 'update'
    }
  } else {
    $why = if ($exists) { T '沒有同步標記，請先用 -Install' 'no sync markers; run -Install first' } else { T '檔案不存在' 'file does not exist' }
    Write-Warning ((T "跳過（{0}）：{1}" "Skipped ({0}): {1}") -f $why, $t); continue
  }

  $actionText = @{
    install   = (T '已安裝' 'Installed');      installP   = (T '將安裝' 'Would install')
    update    = (T '已更新' 'Updated');        updateP    = (T '將更新' 'Would update')
    uninstall = (T '已移除區塊' 'Removed block'); uninstallP = (T '將移除區塊' 'Would remove block')
  }
  if ($new -eq $txt) { Write-Output (T "無變更：$t" "No change: $t"); continue }
  if ($WhatIf) { Write-Output ((T '（預覽）' '(preview) ') + $actionText["${action}P"] + (T '：' ': ') + $t); continue }
  $bkFile = T '（新檔，無備份）' '(new file, no backup)'
  if ($exists) {
    New-Item -ItemType Directory -Force $bk | Out-Null
    $bkFile = Join-Path $bk ((Split-Path (Split-Path $t -Parent) -Leaf) + '_' + (Split-Path $t -Leaf))
    Copy-Item -LiteralPath $t $bkFile
  }
  $tmp = "$t.tmp.$PID"
  try {
    [IO.File]::WriteAllText($tmp, $new, $utf8)
    [IO.File]::Copy($tmp, $t, $true)
  } finally {
    if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) }
  }
  $oldLines = if ($txt) { ($txt -split "`r?`n").Count } else { 0 }
  $newLines = ($new -split "`r?`n").Count
  $logRows += "| $t | $($actionText[$action]) | $oldLines → $newLines | $bkFile |"
  Write-Output ($actionText[$action] + (T '：' ': ') + $t)
}

if (-not $WhatIf -and -not $NoLog -and $logRows.Count -gt 0) {
  if (-not $SyncLogDir) { $SyncLogDir = Join-Path $ArchiveRoot '_rules-sync' }
  try {
    New-Item -ItemType Directory -Force $SyncLogDir | Out-Null
    $verLine = ($master -split "`r?`n" | Where-Object { $_ -match '^>\s*(版本|Version)' } | Select-Object -First 1)
    if (-not $verLine) { $verLine = T '（未標註版本行）' '(no version line)' }
    $logPath = Join-Path $SyncLogDir ($now.ToString('yyyy-MM-dd_HHmmss') + '_sync.md')
    $body = if ($IsEnglish) { @"
# AI collaboration rules sync log

- Time: $($now.ToString('yyyy-MM-dd HH:mm:ss'))
- Master file: $masterPath
- Version: $verLine
- Backup folder: $bk

| Target file | Action | Lines | Backup |
|---|---|---|---|
$($logRows -join "`n")
"@ } else { @"
# 三方 AI 協作規則同步紀錄

- 時間：$($now.ToString('yyyy-MM-dd HH:mm:ss'))
- 主檔：$masterPath
- 版本：$verLine
- 備份目錄：$bk

| 目標檔案 | 動作 | 行數變化 | 備份位置 |
|---|---|---|---|
$($logRows -join "`n")
"@ }
    [IO.File]::WriteAllText($logPath, $body, $utf8)
    Write-Output ((T '同步紀錄已存：' 'Sync log saved: ') + $logPath)
  } catch {
    Write-Warning ((T '同步紀錄寫入失敗（不影響規則更新）：' 'Could not write the sync log (rules were still updated): ') + $_.Exception.Message)
  }
}
