# game_paths.sh - sourced by the shell tools (set P = the project folder first): a game's folder, ROM and exe, read
# from its game.toml (rom) and CMakeLists.txt (project()), as Tools/game.ps1 does.
#   P=...; . "$P/Tools/game_paths.sh"; rom=$(game_rom ps-plus); exe=$(game_exe ps-plus)
# game_rom prints a Windows path with forward slashes (cygpath -m): MSYS leaves arguments with [ ] unconverted.
game_dir() { ls -d "$P/Games"/*/"$1" 2>/dev/null | head -1; }
game_rom() {
  _g=$(game_dir "$1"); _r=$(grep '^[[:space:]]*rom[[:space:]]*=' "$_g/game.toml" | head -1 | sed 's/^[^"]*"\(.*\)".*/\1/')
  case "$_r" in /*|?:*) cygpath -m "$_r";; *) cygpath -m "$_g/$_r";; esac
}
game_exe() {
  _g=$(game_dir "$1"); _e=$(sed -n 's/^[[:space:]]*project([[:space:]]*\([A-Za-z0-9_]*\).*/\1/p' "$_g/CMakeLists.txt" | head -1)
  echo "$_g/build/$_e.exe"
}
game_slugs() { for _d in "$P/Games"/*/*/; do [ -f "$_d/game.toml" ] && basename "$_d"; done; }
