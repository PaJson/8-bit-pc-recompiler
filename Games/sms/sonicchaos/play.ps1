# Play: ./play.ps1 [-Scale 3] [-Speed 1.0]   Keys: arrows, Z/X = buttons, Enter = Start, Tab = x4 turbo, Esc = quit
param([int]$Scale = 3, [double]$Speed = 1.0)
& "$PSScriptRoot\..\..\..\Tools\game.ps1" play $PSScriptRoot -Scale $Scale -Speed $Speed
