# Add new character entries to mandarin/data/chars.js.
#   powershell -NoProfile -ExecutionPolicy Bypass -File _tools\add-chars.ps1 -New path\to\new.jsonl [-DryRun]
# Each line of the -New file is one entry in the chars.js format WITHOUT "sound", e.g.
#   "饺":{"py":"jiǎo","t":3,"senses":["dumpling"],"words":[...],"sents":[...]},
# The pronunciation notes are built from the pinyin using the exact notes already in chars.js
# (initial, final, tone), so new entries always match the old ones. Entries are written back sorted
# by character code, which is how the file is ordered. -DryRun prints the notes without writing.
# ASCII-only on purpose: Windows PowerShell 5.1 reads scripts without a byte-order mark as ANSI.
param([Parameter(Mandatory = $true)][string]$New,
      [string]$Chars = (Join-Path $PSScriptRoot '..\mandarin\data\chars.js'),
      [switch]$DryRun)
$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding($false)
$U = [char]0xFC

# 1. Index every existing pronunciation note by the sound it describes.
$notes = @{}; $entries = @{}
$lines = [IO.File]::ReadAllLines($Chars, $utf8)
foreach ($line in $lines) {
  if ($line -notmatch '^\s+"(.)":(\{.*\}),?$') { continue }
  $entries[$matches[1]] = '  "' + $matches[1] + '":' + $matches[2] + ','
  foreach ($s in ($matches[2] | ConvertFrom-Json).sound) {
    if ($s -match '^Tone (\d)') { $notes['T' + $matches[1]] = $s }
    elseif ($s -match '^Neutral tone') { $notes['T5'] = $s }
    elseif ($s -match '^The y-/w-') { $notes['YW'] = $s }
    elseif ($s -match '^Starts straight') { $notes['ZERO'] = $s }
    elseif ($s -match '^-i here is not') { $notes['-I*'] = $s }
    elseif ($s -match '^([a-z]+)- :') { $notes[$matches[1] + '-'] = $s }
    elseif ($s -match '^(-\S+?)( :| is really| ends)') { $notes[$matches[1]] = $s }
  }
}

# 2. Pinyin -> tone + plain syllable (v stands for u-umlaut).
$marks = @{}
foreach ($r in @(
  @(0x101,'a',1),@(0xE1,'a',2),@(0x1CE,'a',3),@(0xE0,'a',4),
  @(0x113,'e',1),@(0xE9,'e',2),@(0x11B,'e',3),@(0xE8,'e',4),
  @(0x12B,'i',1),@(0xED,'i',2),@(0x1D0,'i',3),@(0xEC,'i',4),
  @(0x14D,'o',1),@(0xF3,'o',2),@(0x1D2,'o',3),@(0xF2,'o',4),
  @(0x16B,'u',1),@(0xFA,'u',2),@(0x1D4,'u',3),@(0xF9,'u',4),
  @(0x1D6,'v',1),@(0x1D8,'v',2),@(0x1DA,'v',3),@(0x1DC,'v',4),@(0xFC,'v',0))) { $marks[[int]$r[0]] = $r }

function Sound([string]$py) {
  $tone = 5; $base = ''
  foreach ($ch in $py.ToLower().ToCharArray()) {
    $m = $marks[[int]$ch]
    if ($m) { $base += $m[1]; if ($m[2] -gt 0) { $tone = $m[2] } } else { $base += $ch }
  }
  $ini = ''
  foreach ($i in 'zh','ch','sh','b','p','m','f','d','t','n','l','g','k','h','j','q','x','r','z','c','s','y','w') {
    if ($base.StartsWith($i)) { $ini = $i; break }
  }
  $fin = $base.Substring($ini.Length)
  $out = @()
  if ($ini -eq 'y' -or $ini -eq 'w') {
    $ymap = @{ 'i'='i';'a'='ia';'an'='ian';'ang'='iang';'ao'='iao';'e'='ie';'in'='in';'ing'='ing';'ong'='iong';'ou'='iu';'u'='v';'uan'='van';'ue'='ve';'un'='vn' }
    $wmap = @{ 'u'='u';'a'='ua';'o'='uo';'ai'='uai';'ei'='ui';'an'='uan';'en'='un';'ang'='uang' }
    $fin = if ($ini -eq 'y') { $ymap[$fin] } else { $wmap[$fin] }
    $out += $notes['YW']; $out += $notes['ZERO']
  } elseif ($ini -eq '') {
    $out += $notes['ZERO']
  } else {
    if ('j','q','x' -contains $ini -and $fin.StartsWith('u')) { $fin = 'v' + $fin.Substring(1) }
    $out += $notes[$ini + '-']
  }
  if ('zh','ch','sh','r','z','c','s' -contains $ini -and $fin -eq 'i') { $key = '-I*' }
  else { $key = '-' + "$fin".Replace('v', [string]$U) }
  if (-not $notes.ContainsKey($key)) { throw "No existing note for the final '$key' ($py): write this entry's sound by hand" }
  $out += $notes[$key]
  $out += $notes['T' + $tone]
  if ($out -contains $null) { throw "Missing note for $py" }
  return ,$out
}

# 3. Build the new entries and merge.
$added = 0
foreach ($line in [IO.File]::ReadAllLines((Resolve-Path $New), $utf8)) {
  if ($line -notmatch '^\s+"(.)":(\{.*\}),?$') { continue }
  $ch = $matches[1]; $body = $matches[2]
  if ($entries.ContainsKey($ch)) { throw "Already in chars.js: $ch" }
  $o = $body | ConvertFrom-Json
  $snd = Sound $o.py
  $json = '"sound":[' + (($snd | ForEach-Object { '"' + $_ + '"' }) -join ',') + '],'
  $body = $body.Replace(',"words":', ',' + $json + '"words":')
  $null = $body | ConvertFrom-Json
  $entries[$ch] = '  "' + $ch + '":' + $body + ','
  $added++
  if ($DryRun) { "$ch $($o.py): " + ($snd -join ' | ') }
}
if (-not $DryRun) {
  $head = $lines | Where-Object { $_ -notmatch '^\s+"(.)":\{' -and $_ -ne '};' }
  $sorted = $entries.Keys | Sort-Object { [int][char]$_ } | ForEach-Object { $entries[$_] }
  [IO.File]::WriteAllLines($Chars, [string[]](@($head) + @($sorted) + '};'), $utf8)
}
"added: $added   total entries: $($entries.Count)" + $(if ($DryRun) { '   (dry run, nothing written)' } else { '' })
