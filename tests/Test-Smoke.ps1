<#
.SYNOPSIS
  離線冒煙測試：不呼叫任何 AI、不碰真實的全域規則檔，只在暫存資料夾操作。
  powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Test-Smoke.ps1
#>
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$sync = Join-Path $root 'Sync-AIRules.ps1'
$consult = Join-Path $root 'Invoke-AIConsult.ps1'
$tmp = Join-Path $env:TEMP ('ai-collab-smoke_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$arch = Join-Path $tmp 'archive'
New-Item -ItemType Directory -Force $tmp | Out-Null
$utf8 = New-Object Text.UTF8Encoding($false)
# 子程序（兩支腳本）一律以 UTF-8 輸出；測試端也以 UTF-8 解讀，結果才不受執行環境的主控台字碼頁影響
try { [Console]::OutputEncoding = $utf8 } catch {}
$OutputEncoding = $utf8
$script:fail = 0; $script:pass = 0
function Check([string]$name, [bool]$ok) {
  if ($ok) { $script:pass++; Write-Host "PASS  $name" } else { $script:fail++; Write-Host "FAIL  $name" -ForegroundColor Red }
}
function Run([string]$file, [string[]]$argv) {
  $ErrorActionPreference = 'Continue'   # 5.1 會把子程序 stderr 包成 NativeCommandError，Stop 模式下會中斷測試
  $out =& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $file @argv 2>&1 | Out-String
  [pscustomobject]@{ Code = $LASTEXITCODE; Out = $out }
}
function ReadT($p) { [IO.File]::ReadAllText($p, [Text.Encoding]::UTF8) }
$bkBefore = @(Get-ChildItem (Join-Path $root 'backup') -Directory -ErrorAction SilentlyContinue | ForEach-Object Name)

try {
  # 1. 語法與編碼
  foreach ($f in Get-ChildItem $root -Recurse -Filter *.ps1) {
    $errs = $null; [void][Management.Automation.PSParser]::Tokenize((Get-Content -Raw -LiteralPath $f.FullName), [ref]$errs)
    Check "語法無誤：$($f.Name)" ($errs.Count -eq 0)
    $b = [IO.File]::ReadAllBytes($f.FullName)
    Check "UTF-8 BOM：$($f.Name)" ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF)
  }

  # 2. 規則同步
  $claudeF = Join-Path $tmp 'home\.claude\CLAUDE.md'
  $codexF  = Join-Path $tmp 'home\.codex\AGENTS.md'           # 上層資料夾存在、檔案不存在
  $gemF    = Join-Path $tmp 'home\.gemini\config\GEMINI.md'   # 上層資料夾不存在
  New-Item -ItemType Directory -Force (Split-Path $claudeF), (Split-Path $codexF) | Out-Null
  $mine = "# 我自己的規則`n- 保留這一行`n"
  [IO.File]::WriteAllText($claudeF, $mine, $utf8)
  $targets = "$claudeF,$codexF,$gemF"

  $r = Run $sync @('-Targets', $targets, '-ArchiveRoot', $arch, '-NoLog')
  Check '未安裝時一般同步不改檔' ((ReadT $claudeF) -eq $mine -and -not (Test-Path $codexF))

  $r = Run $sync @('-Install', '-WhatIf', '-Targets', $targets, '-ArchiveRoot', $arch, '-NoLog')
  Check '-Install -WhatIf 不改檔' ((ReadT $claudeF) -eq $mine -and -not (Test-Path $codexF) -and $r.Out -match '預覽')

  $r = Run $sync @('-Install', '-Targets', $targets, '-ArchiveRoot', $arch, '-NoLog')
  $c = ReadT $claudeF
  Check '-Install 保留原內容' ($c.StartsWith($mine.TrimEnd()))
  Check '-Install 標記各一' (([regex]::Matches($c, 'AI-COLLAB:BEGIN')).Count -eq 1 -and ([regex]::Matches($c, 'AI-COLLAB:END')).Count -eq 1)
  Check '-Install 附加 Claude 專屬備註' ($c -match 'Claude 專屬執行備註')
  Check '佔位符已全部替換' ($c -notmatch '\{\{' -and $c.Contains($root) -and $c.Contains($arch))
  Check '-Install 建立 AGENTS.md 並附 Codex 備註' ((Test-Path $codexF) -and ((ReadT $codexF) -match 'Codex）專屬執行備註'))
  Check '上層資料夾不存在時跳過' (-not (Test-Path $gemF))

  $r = Run $sync @('-Targets', $targets, '-ArchiveRoot', $arch, '-NoLog')
  Check '再次同步為無變更' ($r.Out -match '無變更' -and (ReadT $claudeF) -eq $c)

  $r = Run $sync @('-Install', '-Targets', $targets, '-ArchiveRoot', $arch, '-NoLog')
  Check '重複 -Install 不重複附加' (([regex]::Matches((ReadT $claudeF), 'AI-COLLAB:BEGIN')).Count -eq 1)

  $r = Run $sync @('-Uninstall', '-Targets', $claudeF, '-ArchiveRoot', $arch)
  $u = ReadT $claudeF
  Check '-Uninstall 移除區塊並保留原內容' ($u -notmatch 'AI-COLLAB' -and $u -match '保留這一行')
  Check '同步紀錄寫入 ArchiveRoot\_rules-sync' (@(Get-ChildItem (Join-Path $arch '_rules-sync') -Filter *_sync.md -ErrorAction SilentlyContinue).Count -ge 1)

  # 3. 諮詢腳本的存共識模式（不呼叫 AI）
  $rd = Join-Path $arch 'P\2026-01-01_0000_t'
  New-Item -ItemType Directory -Force $rd | Out-Null
  $cf = Join-Path $tmp 'consensus.md'; [IO.File]::WriteAllText($cf, "# 共識`n", $utf8)
  $env:AI_COLLAB_ARCHIVE_ROOT = $arch
  $r1 = Run $consult @('-From', 'claude', '-Project', 'P', '-Round', '1', '-RoundDir', $rd, '-ConsensusFile', $cf, '-OutputJson')
  $r2 = Run $consult @('-From', 'claude', '-Project', 'P', '-Round', '1', '-RoundDir', $rd, '-ConsensusFile', $cf, '-OutputJson')
  Check '環境變數 ArchiveRoot 生效、共識存入' (Test-Path (Join-Path $rd '04_consensus.md'))
  Check '共識不覆寫（_v2）' (Test-Path (Join-Path $rd '04_consensus_v2.md'))
  $out = Join-Path $tmp 'outside'; New-Item -ItemType Directory -Force $out | Out-Null
  $r3 = Run $consult @('-From', 'claude', '-Project', 'P', '-RoundDir', $out, '-ConsensusFile', $cf)
  Check '拒絕留存根目錄外的 -RoundDir' ($r3.Code -ne 0 -and $r3.Out -match '必須位於留存根目錄之下')
  $r4 = Run $consult @('-Lang', 'en', '-From', 'claude', '-Project', 'P', '-RoundDir', $out, '-ConsensusFile', $cf)
  Check '英文模式錯誤訊息為英文' ($r4.Code -ne 0 -and $r4.Out -match 'must be inside the archive root')

  # 4. 英文規則同步
  $enF = Join-Path $tmp 'home-en\.claude\CLAUDE.md'
  New-Item -ItemType Directory -Force (Split-Path $enF) | Out-Null
  $r = Run $sync @('-Lang', 'en', '-Install', '-Targets', $enF, '-ArchiveRoot', $arch, '-NoLog')
  $e = ReadT $enF
  Check '英文 -Install 寫入英文規則與英文備註' ($e -match 'Three-way AI consultation protocol' -and $e -match 'Claude execution notes' -and $e -notmatch '三方 AI 交流協定')
  Check '英文規則佔位符已替換' ($e -notmatch '\{\{' -and $e.Contains($root))
  Check '英文同步訊息為英文' ($r.Out -match 'Installed')
  $r = Run $sync @('-Targets', $enF, '-ArchiveRoot', $arch, '-NoLog')
  $z = ReadT $enF
  Check '改回中文同步只替換標記區塊' ($z -match '三方 AI 交流協定' -and $z -notmatch 'Three-way AI consultation protocol' -and $z -match 'Claude execution notes')

  # 5. 以假 CLI 走完整諮詢流程（不呼叫真正的 AI）
  $env:AI_COLLAB_CLAUDE_EXE = Join-Path $root 'tests\fake-cli\fake-claude.cmd'
  $env:FAKE_CAPTURE = Join-Path $tmp 'captured.txt'
  $q = Join-Path $tmp 'q.md'; [IO.File]::WriteAllText($q, "## 問題`n測試題目 test question`n", $utf8)
  function Get-Json($o) { $s = $o.IndexOf('{'); $e = $o.LastIndexOf('}'); if ($s -ge 0 -and $e -gt $s) { try { return ($o.Substring($s, $e - $s + 1) | ConvertFrom-Json) } catch {} }; $null }

  $j = Get-Json (Run $consult @('-From', 'gpt', '-To', 'claude', '-Project', 'F', '-Topic', 'zh', '-QuestionFile', $q, '-OutputJson')).Out
  $cap = ReadT $env:FAKE_CAPTURE
  Check '中文模式：諮詢成功' ($j -and $j.Replies[0].Status -eq 'SUCCESS' -and $j.Replies[0].Text -eq 'fake reply OK')
  Check '中文模式：送出中文標頭與題目' ($cap -match '【AI諮詢】' -and $cap -match '繁體中文' -and $cap -match '測試題目')
  Check '中文模式：留存中文紀錄' ($j -and (ReadT (Join-Path $j.ArchiveDir '02_claude_response.md')) -match '回覆（第 1 輪' -and (ReadT (Join-Path $j.ArchiveDir '01_prompt.md')) -match '第 1 輪提問')
  $zhDir = $j.ArchiveDir

  $j = Get-Json (Run $consult @('-Lang', 'en', '-From', 'gpt', '-To', 'claude', '-Project', 'F', '-Topic', 'en', '-QuestionFile', $q, '-OutputJson')).Out
  $cap = ReadT $env:FAKE_CAPTURE
  Check '英文模式：諮詢成功' ($j -and $j.Replies[0].Status -eq 'SUCCESS')
  Check '英文模式：送出英文標頭並要求英文回覆' ($cap -match '\[AI-CONSULT\]' -and $cap -match 'reply in English' -and $cap -notmatch '【AI諮詢】' -and $cap -match '測試題目')
  Check '英文模式：留存英文紀錄' ($j -and (ReadT (Join-Path $j.ArchiveDir '02_claude_response.md')) -match 'reply \(round 1' -and (ReadT (Join-Path $j.ArchiveDir '01_prompt.md')) -match '# Round 1 prompt')
  $enDir = $j.ArchiveDir

  $r = Run $consult @('-Lang', 'en', '-From', 'gpt', '-To', 'claude', '-Project', 'F', '-Round', '1', '-RoundDir', $enDir, '-Retry', '-QuestionFile', $q, '-OutputJson')
  Check '英文模式：-Retry 相同題目成功（_retry1）' (Test-Path (Join-Path $enDir '02_claude_retry1_response.md'))
  $q2 = Join-Path $tmp 'q2.md'; [IO.File]::WriteAllText($q2, "## Question`nchanged`n", $utf8)
  $r = Run $consult @('-Lang', 'en', '-From', 'gpt', '-To', 'claude', '-Project', 'F', '-Round', '1', '-RoundDir', $enDir, '-Retry', '-QuestionFile', $q2)
  Check '英文模式：-Retry 改題被拒' ($r.Code -ne 0 -and $r.Out -match 'must match')
  $r = Run $consult @('-From', 'gpt', '-To', 'claude', '-Project', 'F', '-Round', '1', '-RoundDir', $enDir, '-Retry', '-QuestionFile', $q, '-OutputJson')
  Check '跨語言：以中文模式重試英文紀錄成功' (Test-Path (Join-Path $enDir '02_claude_retry2_response.md'))
  $r = Run $consult @('-Lang', 'en', '-From', 'gpt', '-To', 'claude', '-Project', 'F', '-Round', '1', '-RoundDir', $zhDir, '-Retry', '-QuestionFile', $q, '-OutputJson')
  Check '跨語言：以英文模式重試中文紀錄成功' (Test-Path (Join-Path $zhDir '02_claude_retry1_response.md'))

  $env:AI_COLLAB_CLAUDE_EXE = Join-Path $tmp 'nope.exe'
  $j = Get-Json (Run $consult @('-Lang', 'en', '-From', 'gpt', '-To', 'claude', '-Project', 'F', '-Topic', 'missing', '-QuestionFile', $q, '-OutputJson')).Out
  Check '執行檔不存在時回報 ERROR（英文說明）' ($j -and $j.Replies[0].Status -like 'ERROR (cannot start:*')
  Remove-Item Env:\AI_COLLAB_CLAUDE_EXE, Env:\FAKE_CAPTURE, Env:\AI_COLLAB_ARCHIVE_ROOT

  # 5. 一行更新（Update-AICollab.ps1）：以暫存資料夾模擬「上游 repo」與「使用者的 clone」
  if (Get-Command git -ErrorAction SilentlyContinue) {
    function G([string]$repo, [string[]]$argv) {
      $ErrorActionPreference = 'Continue'
      $o = & git -C $repo -c user.name=smoke -c user.email=smoke@example.invalid -c core.autocrlf=false @argv 2>&1 | Out-String
      if ($LASTEXITCODE -ne 0) { throw "git $($argv -join ' ') 失敗：$o" }
    }
    $up = Join-Path $tmp 'upstream'; $mine2 = Join-Path $tmp 'clone'
    New-Item -ItemType Directory -Force $up | Out-Null
    Get-ChildItem -LiteralPath $root -Force | Where-Object { $_.Name -notin @('.git', 'backup') } | Copy-Item -Destination $up -Recurse -Force
    G $up @('init', '-q', '-b', 'main'); G $up @('add', '-A'); G $up @('commit', '-q', '-m', 'v1')
    G $tmp @('clone', '-q', $up, $mine2)
    $updF = Join-Path $tmp 'home2\.claude\CLAUDE.md'
    New-Item -ItemType Directory -Force (Split-Path $updF) | Out-Null
    [IO.File]::WriteAllText($updF, "# mine`n", $utf8)
    $r = Run (Join-Path $mine2 'Sync-AIRules.ps1') @('-Install', '-Targets', $updF, '-ArchiveRoot', $arch, '-NoLog')
    $before = ReadT $updF

    # 上游發新版：CHANGELOG 新段落、規則多一行、專屬備註有改
    $cl = Join-Path $up 'CHANGELOG.md'
    [IO.File]::WriteAllText($cl, ((ReadT $cl) -replace '(?m)^(## \[)', "## [9.9.9] - 2099-01-01`n`n- SMOKE_NEW_FEATURE`n`n`$1"), $utf8)
    $rf = Join-Path $up 'rules\collab-rules.md'; [IO.File]::WriteAllText($rf, (ReadT $rf) + "`n- SMOKE_NEW_RULE`n", $utf8)
    $nf = Join-Path $up 'examples\agent-notes\claude-notes.md'; [IO.File]::WriteAllText($nf, (ReadT $nf) + "`n- SMOKE_NOTE`n", $utf8)
    G $up @('commit', '-q', '-am', 'v9.9.9')

    $upd = Join-Path $mine2 'Update-AICollab.ps1'
    $r = Run $upd @('-Targets', $updF, '-ArchiveRoot', $arch, '-NoLog')
    Check '更新預覽：結束代碼 0' ($r.Code -eq 0)
    Check '更新預覽：已取得新版' ((ReadT (Join-Path $mine2 'rules\collab-rules.md')) -match 'SMOKE_NEW_RULE')
    Check '更新預覽：列出 CHANGELOG 新段落' ($r.Out -match 'SMOKE_NEW_FEATURE' -and $r.Out -match '1\.0\.0 → 9\.9\.9')
    Check '更新預覽：提醒專屬備註需手動處理' ($r.Out -match 'claude-notes\.md')
    Check '更新預覽：不改全域規則檔' ((ReadT $updF) -eq $before)
    $r = Run $upd @('-Apply', '-Targets', $updF, '-ArchiveRoot', $arch, '-NoLog')
    Check '更新 -Apply：規則已同步' ($r.Code -eq 0 -and (ReadT $updF) -match 'SMOKE_NEW_RULE')
    $r = Run $upd @('-Lang', 'en', '-Targets', $updF, '-ArchiveRoot', $arch, '-NoLog')
    Check '更新：已是最新版（英文訊息）' ($r.Code -eq 0 -and $r.Out -match 'Already up to date')
    $rm = Join-Path $mine2 'README.md'; [IO.File]::AppendAllText($rm, "local edit`n", $utf8)
    $r = Run $upd @('-Targets', $updF, '-ArchiveRoot', $arch, '-NoLog')
    Check '更新：本機改過檔案時停止（代碼 2）' ($r.Code -eq 2 -and $r.Out -match 'README\.md')
  } else {
    Write-Host 'SKIP  找不到 git，略過更新腳本測試'
  }
} finally {
  if ([IO.Directory]::Exists($tmp)) {
    # git 物件檔為唯讀，先清除屬性才能刪除
    foreach ($f in [IO.Directory]::EnumerateFiles($tmp, '*', [IO.SearchOption]::AllDirectories)) { [IO.File]::SetAttributes($f, [IO.FileAttributes]::Normal) }
    [IO.Directory]::Delete($tmp, $true)
  }
  # 清掉測試期間產生的備份資料夾
  Get-ChildItem (Join-Path $root 'backup') -Directory -ErrorAction SilentlyContinue | Where-Object { $bkBefore -notcontains $_.Name } | Remove-Item -Recurse -Force
  if ((Test-Path (Join-Path $root 'backup')) -and -not (Get-ChildItem (Join-Path $root 'backup'))) { Remove-Item (Join-Path $root 'backup') }
}
Write-Host "`n通過 $script:pass，失敗 $script:fail"
if ($script:fail) { exit 1 }
