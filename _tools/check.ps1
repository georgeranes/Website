# Check the Mandarin data for mistakes and print totals. Run from anywhere:
#   powershell -NoProfile -ExecutionPolicy Bypass -File _tools\check.ps1
# Exits with code 1 if anything is wrong. ASCII-only on purpose (Windows PowerShell 5.1 reads scripts
# without a byte-order mark as ANSI), so Chinese characters and tone marks are written as code points.
param([string]$Data = (Join-Path $PSScriptRoot '..\mandarin\data'))
$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding($false)
function IsHan([char]$c) { [int]$c -ge 0x4e00 -and [int]$c -le 0x9fff }

# tone-marked vowels -> tone number (a e i o u u-umlaut, tones 1-4)
$toneOf = @{}
$marks = @(
  @(1, 0x101, 0x113, 0x12B, 0x14D, 0x16B, 0x1D6),
  @(2, 0xE1, 0xE9, 0xED, 0xF3, 0xFA, 0x1D8),
  @(3, 0x1CE, 0x11B, 0x1D0, 0x1D2, 0x1D4, 0x1DA),
  @(4, 0xE0, 0xE8, 0xEC, 0xF2, 0xF9, 0x1DC))
foreach ($row in $marks) { foreach ($cp in $row[1..6]) { $toneOf[[int]$cp] = $row[0] } }
function Tones([string]$p) { @($p.ToLower().ToCharArray() | ForEach-Object { $toneOf[[int]$_] } | Where-Object { $_ }) }
function Letters([string]$s) { ($s.ToLower() -replace '\(r\)', '') -replace '[^\p{L}]', '' }

$problems = New-Object System.Collections.Generic.List[string]
$info = New-Object System.Collections.Generic.List[string]

# --- chars.js: every entry valid and complete
$chars = @{}
foreach ($line in [IO.File]::ReadAllLines((Join-Path $Data 'chars.js'), $utf8)) {
  if ($line -notmatch '^\s+"(.)":(\{.*\}),?$') { continue }
  try { $o = $matches[2] | ConvertFrom-Json } catch { $problems.Add("chars.js: bad JSON for " + $matches[1]); continue }
  $chars[$matches[1]] = $o
  foreach ($k in 'py', 't', 'senses', 'sound', 'words', 'sents') {
    if ($null -eq $o.$k) { $problems.Add("chars.js: " + $matches[1] + " is missing '$k'") }
  }
}

# --- sets.js: every card
$set = ''; $ids = @{}; $missing = @{}; $hzSeen = @{}; $allHz = @{}; $unique = @{}; $crossDeck = @{}
$decks = 0; $cards = 0
foreach ($line in [IO.File]::ReadAllLines((Join-Path $Data 'sets.js'), $utf8)) {
  if ($line -match '^\s+"id": "([^"]+)"') { $set = $matches[1]; $ids = @{}; $decks++; continue }
  if ($line -notmatch '^\s+(\{"id":.*\}),$') { continue }
  try { $c = $matches[1] | ConvertFrom-Json } catch { $problems.Add("sets.js: bad JSON in $set near: " + $line.Trim().Substring(0, 40)); continue }
  $cards++
  $where = "$set #$($c.id) $($c.hz)"
  foreach ($k in 'hz', 'py', 'en', 'cat', 'toks') { if (-not $c.$k) { $problems.Add("$where is missing '$k'") } }
  if ($ids.ContainsKey($c.id)) { $problems.Add("$set has two cards with id $($c.id)") }
  $ids[$c.id] = 1
  $allHz[$c.hz] = 1
  foreach ($part in ($c.hz -split ('\s*[/' + [char]0xFF0F + ']\s*'))) { $allHz[$part] = 1 }
  # same characters with the same meaning twice in one deck is a real duplicate; across decks is normal
  $dupKey = "$set|$($c.hz)|$($c.en)"
  if ($hzSeen.ContainsKey($dupKey)) { $problems.Add("$set has the same card twice: $($c.hz) ($($c.en))") }
  $hzSeen[$dupKey] = 1
  if (-not $c.kind) { $crossDeck[$c.hz] = @($crossDeck[$c.hz]) + $set | Select-Object -Unique }
  $han = @($c.hz.ToCharArray() | Where-Object { IsHan $_ })
  if ($han.Count -ne $c.toks.Count) { $problems.Add("${where}: $($han.Count) characters but $($c.toks.Count) toks"); continue }
  $joined = ''
  for ($i = 0; $i -lt $han.Count; $i++) {
    $t = $c.toks[$i]
    if ([string]$han[$i] -ne $t.c) { $problems.Add("${where}: tok $($i + 1) is for the wrong character") }
    if (-not $chars.ContainsKey([string]$han[$i])) { $missing[[string]$han[$i]] = 1 }
    $unique[$t.c] = 1
    $joined += $t.p
    if ($t.p -eq '(r)') { continue }
    $found = Tones $t.p
    if ($t.t -lt 1 -or $t.t -gt 5) { $problems.Add("${where}: tone $($t.t) is not 1-5") }
    elseif ($t.t -eq 5 -and $found.Count -gt 0) { $problems.Add("${where}: '$($t.p)' has a tone mark but is marked neutral") }
    elseif ($t.t -ne 5 -and ($found.Count -ne 1 -or $found[0] -ne $t.t)) { $problems.Add("${where}: '$($t.p)' doesn't match tone $($t.t)") }
  }
  if ((Letters $c.py) -ne (Letters $joined)) { $problems.Add("${where}: pinyin line '$($c.py)' doesn't match its toks '$joined'") }
}

# --- context.js: every note attached to a card
$ctxKeys = @()
$ctxFile = Join-Path $Data 'context.js'
if (Test-Path $ctxFile) {
  foreach ($line in [IO.File]::ReadAllLines($ctxFile, $utf8)) {
    if ($line -match '^    "([^"]+)":\s*(\{|[A-Z_]+,)') { $ctxKeys += $matches[1] }
  }
  foreach ($k in $ctxKeys) { if (-not $allHz.ContainsKey($k)) { $problems.Add("context.js: '$k' doesn't match any card") } }
}

if ($missing.Count) { $problems.Add("no dictionary entry for: " + (($missing.Keys | Sort-Object) -join ' ') + "  (add them with _tools\add-chars.ps1)") }
$repeats = @($crossDeck.Keys | Where-Object { @($crossDeck[$_]).Count -gt 1 }).Count

"decks: $decks   cards: $cards   unique characters on cards: $($unique.Count)   dictionary entries: $($chars.Count)   context notes: $($ctxKeys.Count)"
"words that appear in more than one deck (normal): $repeats"
if ($problems.Count) { "PROBLEMS ($($problems.Count)):"; $problems | ForEach-Object { "  $_" }; exit 1 }
"OK: no problems found"
exit 0
