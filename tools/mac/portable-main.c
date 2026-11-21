/* Launcher for the portable app. Finder starts this with a working directory
   that is not the bundle, so the game's relative files (disc, saves, settings,
   card) would miss. This changes to Contents/Resources, points the texture
   pack and menus at the copies inside the app, and starts the game.

   --no-launcher boots the disc the way the game does (logos, then the title
   screen, saves on the memory card). The tome menu is the dev launcher. */
#include <mach-o/dyld.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <limits.h>

static int parent_of(char* path) {
    char* slash = strrchr(path, '/');
    if (slash == NULL || slash == path)
        return -1;
    *slash = '\0';
    return 0;
}

int main(void) {
    char raw[PATH_MAX];
    uint32_t size = sizeof raw;
    if (_NSGetExecutablePath(raw, &size) != 0) {
        fprintf(stderr, "portable: executable path too long\n");
        return 1;
    }
    char exe[PATH_MAX];
    if (realpath(raw, exe) == NULL) {
        perror("portable");
        return 1;
    }
    char macos[PATH_MAX];
    snprintf(macos, sizeof macos, "%s", exe);
    if (parent_of(macos) != 0)
        return 1;
    char contents[PATH_MAX];
    snprintf(contents, sizeof contents, "%s", macos);
    if (parent_of(contents) != 0)
        return 1;

    char resources[PATH_MAX];
    snprintf(resources, sizeof resources, "%s/Resources", contents);
    if (chdir(resources) != 0) {
        perror("portable: resources");
        return 1;
    }

    char game[PATH_MAX], dol[PATH_MAX], iso[PATH_MAX], res[PATH_MAX], tex[PATH_MAX];
    snprintf(game, sizeof game, "%s/game", macos);
    snprintf(dol, sizeof dol, "%s/generated/main.dol", resources);
    snprintf(iso, sizeof iso, "%s/dump/GEDP01.iso", resources);
    snprintf(res, sizeof res, "%s/res", resources);
    snprintf(tex, sizeof tex, "%s/textures", resources);
    setenv("ED_RES_DIR", res, 1);
    setenv("ED_TEXTURE_PACK", tex, 1);
    setenv("ED_ISO", iso, 1);

    execl(game, "Eternal Darkness", dol, "--iso", iso, "--no-launcher",
          "--max-blocks", "1000000000000000", (char*)NULL);
    perror("portable: game");
    return 1;
}
