# Play. ./play.ps1 [-Scale 3] [-Speed 1.0]   Keys: arrows, Z/X = buttons, Enter = Start, Tab = x4 turbo, Esc = quit
param([int]$Scale = 3, [double]$Speed = 1.0)
Set-Location $PSScriptRoot
New-Item -ItemType Directory -Force saves | Out-Null
$env:SMS_SAVE_DIR = (Resolve-Path saves).Path
& .\build\MiracleWarriorsPlusRecomp.exe (Resolve-Path -LiteralPath '../../../ROMs/sms/Patched/Miracle Warriors - Seal of The Dark Lord (USA, Europe, Brazil) (En) [Miracle Warriors Plus].sms').Path --window $Scale --speed $Speed
