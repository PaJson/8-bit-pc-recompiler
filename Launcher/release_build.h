#ifndef RELEASE_BUILD_H
#define RELEASE_BUILD_H
/* The recompiler writes a game's function bodies into this many files, generated\<prefix>_full_00.c ..:
   SMS_FULL_PARTS in Recomp/smsggrecomp/recompiler/src/game_config.h (the engine's CMake lists the same). */
#define FULL_PARTS 16

/* Build one game in a release folder (release_build.c). root = the release folder, gdir = its
   Games\<platform>\<slug> folder, rom = the ROM file. Output on stdout. 0 = built. */
int release_build(const char *root, const char *gdir, const char *rom);
#endif
