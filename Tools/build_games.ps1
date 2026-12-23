# build_games.ps1 - build several games of the dev tree one after the other (each build uses every processor), e.g.
# after an engine change: one line per game with the exit code, the time and the build's last line.
#   Tools/build_games.ps1 [<slug>...] [-Log <folder>]     (default: every game that has a build folder)
# The build output of each game goes to <Log>/<slug>.log (default: build_log.txt in the game folder).
param([Parameter(Position = 0, ValueFromRemainingArguments = $true)][string[]]$Slugs, [string]$Log = '')
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$dirs = Get-ChildItem -LiteralPath (Join-Path $root 'Games') -Directory | ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Directory } |
    Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'game.toml') }
if ($Slugs) { $dirs = foreach ($s in $Slugs) { $d = $dirs | Where-Object Name -eq $s; if ($d) { $d } else { Write-Warning "no game folder $s" } } }
else { $dirs = $dirs | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'build') } }
if ($Log) { New-Item -ItemType Directory -Force $Log | Out-Null }
$t00 = Get-Date
$failed = 0
foreach ($d in $dirs) {
    $t0 = Get-Date
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $d.FullName 'build.ps1') 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE
    $file = if ($Log) { Join-Path $Log "$($d.Name).log" } else { Join-Path $d.FullName 'build_log.txt' }
    $out | Out-File -LiteralPath $file -Encoding utf8
    if ($code -ne 0) { $failed++ }
    $last = ($out | Where-Object { $_.Trim() } | Select-Object -Last 1)
    "{0,-24} exit {1}  {2,6:N1} s  | {3}" -f $d.Name, $code, ((Get-Date) - $t0).TotalSeconds, $last
}
"{0} games in {1:N0} s, {2} failed" -f @($dirs).Count, ((Get-Date) - $t00).TotalSeconds, $failed
if ($failed) { exit 1 }
