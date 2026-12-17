# Run after any change to the Mandarin data (sets.js, chars.js, context.js), before committing:
#   powershell -NoProfile -ExecutionPolicy Bypass -File _tools\release.ps1
# 1. Runs check.ps1 and stops, changing nothing, if it finds a problem.
# 2. Stamps a fresh ?v= number on the data files in mandarin/index.html and on sets.js in the main
#    index.html, so browsers (and the offline app) fetch the new data instead of an old copy.
# 3. Updates the deck, card and character counts shown in the Mandarin section of the main page
#    (those are only shown if the page's script can't run; the script counts them itself).
# ASCII-only on purpose: Windows PowerShell 5.1 reads scripts without a byte-order mark as ANSI.
$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding($false)
$root = Resolve-Path (Join-Path $PSScriptRoot '..')

$out = & (Join-Path $PSScriptRoot 'check.ps1') *>&1 | Out-String
$code = $LASTEXITCODE
$out.TrimEnd()
if ($code -ne 0) { "Nothing was changed: fix the problems above, then run this again."; exit 1 }
if ($out -notmatch 'decks: (\d+)\s+cards: (\d+)\s+unique characters on cards: (\d+)') { throw 'Could not read the totals from check.ps1' }
$decks = $matches[1]; $cards = $matches[2]; $unique = $matches[3]
$stamp = Get-Date -Format 'yyyyMMddHHmm'

function Update([string]$rel, [scriptblock]$change) {
  $path = Join-Path $root $rel
  $before = [IO.File]::ReadAllText($path, $utf8)
  $after = & $change $before
  if ($after -ne $before) { [IO.File]::WriteAllText($path, $after, $utf8); "updated $rel" } else { "no change needed in $rel" }
}

Update 'mandarin\index.html' {
  param($t) [regex]::Replace($t, '(data/(?:sets|chars|context)\.js)\?v=[\w.]+', "`${1}?v=$stamp")
}
Update 'index.html' {
  param($t)
  $t = [regex]::Replace($t, '(mandarin/data/sets\.js)\?v=[\w.]+', "`${1}?v=$stamp")
  $t = [regex]::Replace($t, '(<b id="m-sets">)\d+', "`${1}$decks")
  $t = [regex]::Replace($t, '(<b id="m-cards">)\d+', "`${1}$cards")
  [regex]::Replace($t, '(<b id="m-chars">)\d+', "`${1}$unique")
}
"Ready to commit: $decks decks, $cards cards, $unique unique characters (version $stamp)."
