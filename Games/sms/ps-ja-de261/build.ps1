# Regenerate C from the ROM and build the game: ./build.ps1 [-Jobs N]   (Tools/game.ps1 does the work)
param([int]$Jobs = 0)
& "$PSScriptRoot\..\..\..\Tools\game.ps1" build $PSScriptRoot -Jobs $Jobs
