# 測試用假 Claude CLI：把 stdin 收到的提問寫到 $env:FAKE_CAPTURE，並輸出 Claude Code 的 JSON 格式結果。
# Fake Claude CLI for tests: saves the prompt from stdin to $env:FAKE_CAPTURE and prints a Claude-Code-style JSON result.
$utf8 = New-Object Text.UTF8Encoding($false)
[Console]::InputEncoding = $utf8
[Console]::OutputEncoding = $utf8
$in = [Console]::In.ReadToEnd()
if ($env:FAKE_CAPTURE) { [IO.File]::WriteAllText($env:FAKE_CAPTURE, $in, $utf8) }
'{"type":"result","is_error":false,"result":"fake reply OK","session_id":"fake-session","total_cost_usd":0,"modelUsage":{"claude-opus-5-5":{}}}'
