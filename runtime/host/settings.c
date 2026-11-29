// settings.ini: one `key = value` per line, unknown keys ignored, missing
// keys keep their defaults.
#include "host/settings.h"

#if defined(__APPLE__)
#include <TargetConditionals.h>
#endif

#ifdef ED_AURORA
#include <aurora/gfx.h>
#include "gxruntime/aurora_backend.h"
#endif

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

Settings g_settings = {
    .aspect = 2,  // 16:9
    .render_height = 0,
    .frame_rate = 60,
    .variable_refresh = -1,
    .game_font = 1,  // Tome
    .hd_textures = true,
    .sharp_shadows = true,
    .anisotropy = 16,
    .glow = 0,
    .hdr = true,  // only where the display has it
    .ssao = 1,
    .hdr_peak = 1000,
#if defined(__APPLE__)
    .hdr_paper = 100,  // macOS's own SDR white (EDR 1.0)
#else
    .hdr_paper = 140,  // the PS5's own SDR picture
#endif
    .hdr_black = 0,
    .brightness = 50,
    .window_mode = 2,  // fullscreen, as before the window-mode setting
    .window_w = 960,
    .window_h = 600,
    .fps_counter = false,
    .upscaler = 1,
    .fsr_sharpness = 1,
    .system_illusions = 0,  // the game's own effects; modern is opt-in
    .illusion_style = 0,
    .music_volume = 100,
    .effects_volume = 100,
    .audio_buffer_ms = 60,
    .controls_layout = 1,  // Modern
    // Modern: sprint (left stick click) and creep (right stick click) toggle.
    .sprint_toggle = {false, true, false},
    .creep_toggle = {false, true, false},
    .target_toggle = {false, false, false},
    .stick_deadzone = {5, 5, 5},
    .vibration = true,
    .camera = 0,
    .invert_first_person = false,
    .mouse_sensitivity = 5,
    .controls_custom = "",
    .disc = "",
};

static const char* settings_path(void) {
    const char* path = getenv("ED_SETTINGS");
    return path != NULL && path[0] != '\0' ? path : "settings.ini";
}

static int clamp_int(int value, int lo, int hi) {
    return value < lo ? lo : value > hi ? hi : value;
}

static char* trim(char* s) {
    while (*s == ' ' || *s == '\t')
        s++;
    char* end = s + strlen(s);
    while (end > s && (end[-1] == ' ' || end[-1] == '\t' || end[-1] == '\n' ||
                       end[-1] == '\r'))
        *--end = '\0';
    return s;
}

static const char* const kLayoutKeys[3] = {"original", "modern", "custom"};

// "sprint_toggle_modern = 1" into sprint_toggle[1].
static bool parse_toggle(const char* key, const char* prefix, bool values[3], int n) {
    const size_t len = strlen(prefix);
    if (strncmp(key, prefix, len) != 0)
        return false;
    for (int i = 0; i < 3; i++)
        if (strcmp(key + len, kLayoutKeys[i]) == 0) {
            values[i] = n != 0;
            return true;
        }
    return false;
}

void settings_load(void) {
    int saw_render_height = 0;
    int saw_window_mode = 0;
    FILE* f = fopen(settings_path(), "r");
    if (f == NULL)
        return;
    char line[1200];
    while (fgets(line, sizeof line, f) != NULL) {
        char* eq = strchr(line, '=');
        if (line[0] == '#' || eq == NULL)
            continue;
        *eq = '\0';
        const char* key = trim(line);
        const char* value = trim(eq + 1);
        const int n = atoi(value);
        if (strcmp(key, "aspect") == 0)
            g_settings.aspect = n == 1 || n == 4 || n == 5 ? n : 2;
        else if (strcmp(key, "render_height") == 0) {
            g_settings.render_height = clamp_int(n, 0, 8192);
            saw_render_height = 1;
        } else if (strcmp(key, "render_scale") == 0 && !saw_render_height) {
            // Older settings: 0 native, then 720, 1080, 1440, 4K.
            static const int kLegacy[] = {0, 720, 1080, 1440, 2160};
            g_settings.render_height = kLegacy[clamp_int(n, 0, 4)];
        }
        else if (strcmp(key, "frame_rate") == 0)
            g_settings.frame_rate = n == 0 ? 0 : clamp_int(n, 60, 360);
        else if (strcmp(key, "variable_refresh") == 0)
            g_settings.variable_refresh = n != 0 ? 1 : 0;
        else if (strcmp(key, "game_font") == 0)
            g_settings.game_font = clamp_int(n, 0, 2);
        else if (strcmp(key, "hd_textures") == 0)
            g_settings.hd_textures = n != 0;
        else if (strcmp(key, "sharp_shadows") == 0)
            g_settings.sharp_shadows = n != 0;
        else if (strcmp(key, "texture_filtering") == 0)
            g_settings.anisotropy = n >= 16 ? 16 : n >= 8 ? 8 : n >= 4 ? 4 : n >= 2 ? 2 : 1;
        else if (strcmp(key, "glow") == 0)
            g_settings.glow = clamp_int(n, 0, 2);
        else if (strcmp(key, "hdr") == 0)
            g_settings.hdr = n != 0;
        else if (strcmp(key, "ssao") == 0)
            g_settings.ssao = clamp_int(n, 0, 2);
        else if (strcmp(key, "hdr_peak") == 0)
            g_settings.hdr_peak = clamp_int(n, 100, 4000);
        else if (strcmp(key, "hdr_paper") == 0)
            g_settings.hdr_paper = clamp_int(n, 60, 400);
        else if (strcmp(key, "hdr_black") == 0)
            g_settings.hdr_black = clamp_int(n, -10, 10);
        else if (strcmp(key, "brightness") == 0)
            g_settings.brightness = clamp_int(n, 0, 100);
        else if (strcmp(key, "window_mode") == 0) {
            g_settings.window_mode = clamp_int(n, 0, 2);
            saw_window_mode = 1;
        } else if (strcmp(key, "window_w") == 0)
            g_settings.window_w = clamp_int(n, 320, 8192);
        else if (strcmp(key, "window_h") == 0)
            g_settings.window_h = clamp_int(n, 240, 8192);
        else if (strcmp(key, "fullscreen") == 0 && !saw_window_mode)
            g_settings.window_mode = n != 0 ? 2 : 0;
        else if (strcmp(key, "upscaler") == 0)
            g_settings.upscaler = clamp_int(n, 0, 2);
        else if (strcmp(key, "fsr_sharpness") == 0)
            g_settings.fsr_sharpness = clamp_int(n, 0, 2);
        else if (strcmp(key, "fps_counter") == 0)
            g_settings.fps_counter = n != 0;
        else if (strcmp(key, "system_illusions") == 0)
            g_settings.system_illusions = n != 0 ? 1 : 0;
        else if (strcmp(key, "illusion_style") == 0)
            g_settings.illusion_style = clamp_int(n, 0, 5);
        else if (strcmp(key, "music_volume") == 0)
            g_settings.music_volume = clamp_int(n, 0, 100);
        else if (strcmp(key, "effects_volume") == 0)
            g_settings.effects_volume = clamp_int(n, 0, 100);
        else if (strcmp(key, "controls_layout") == 0)
            g_settings.controls_layout = clamp_int(n, 0, 2);
        else if (parse_toggle(key, "sprint_toggle_", g_settings.sprint_toggle, n) ||
                 parse_toggle(key, "creep_toggle_", g_settings.creep_toggle, n) ||
                 parse_toggle(key, "target_toggle_", g_settings.target_toggle, n))
            ;
        else if (strncmp(key, "stick_deadzone_", 15) == 0) {
            for (int i = 0; i < 3; i++)
                if (strcmp(key + 15, kLayoutKeys[i]) == 0)
                    g_settings.stick_deadzone[i] = clamp_int(n, 5, 25);
        }
        else if (strcmp(key, "invert_first_person") == 0)
            g_settings.invert_first_person = n != 0;
        else if (strcmp(key, "mouse_sensitivity") == 0)
            g_settings.mouse_sensitivity = clamp_int(n, 1, 20);
        else if (strcmp(key, "vibration") == 0)
            g_settings.vibration = n != 0;
        else if (strcmp(key, "camera") == 0)
            g_settings.camera = n == 1 ? 0 : clamp_int(n, 0, 3);  // 1 was a free look
        else if (strcmp(key, "controls_custom") == 0)
            snprintf(g_settings.controls_custom, sizeof g_settings.controls_custom, "%s", value);
        else if (strcmp(key, "disc") == 0)
            snprintf(g_settings.disc, sizeof g_settings.disc, "%s", value);
    }
    fclose(f);
#if TARGET_OS_TV
    // This build's tvOS Metal layer does not take EDR content
    // (SetSurfaceExtendedRange returns false there), so an HDR setting would
    // tone-map for a range the screen cannot show: off until that path exists.
    g_settings.hdr = false;
#endif
}

static void capture_window_size(void) {
#ifdef ED_AURORA
    int w = 0, h = 0;
    dol_aurora_get_windowed_size(&w, &h);
    if (w >= 320 && h >= 240) {
        g_settings.window_w = w;
        g_settings.window_h = h;
    }
#endif
}

void settings_save(void) {
    capture_window_size();
    FILE* f = fopen(settings_path(), "w");
    if (f == NULL) {
        fprintf(stderr, "[settings] cannot write %s\n", settings_path());
        return;
    }
    fprintf(f, "# Eternal Darkness settings (written by the launcher)\n");
    fprintf(f, "aspect = %d\n", g_settings.aspect);
    fprintf(f, "render_height = %d\n", g_settings.render_height);
    fprintf(f, "frame_rate = %d\n", g_settings.frame_rate);
    if (g_settings.variable_refresh >= 0)
        fprintf(f, "variable_refresh = %d\n", g_settings.variable_refresh);
    fprintf(f, "game_font = %d\n", g_settings.game_font);
    fprintf(f, "hd_textures = %d\n", g_settings.hd_textures ? 1 : 0);
    fprintf(f, "sharp_shadows = %d\n", g_settings.sharp_shadows ? 1 : 0);
    fprintf(f, "texture_filtering = %d\n", g_settings.anisotropy);
    fprintf(f, "glow = %d\n", g_settings.glow);
    fprintf(f, "hdr = %d\n", g_settings.hdr ? 1 : 0);
    fprintf(f, "ssao = %d\n", g_settings.ssao);
    fprintf(f, "hdr_peak = %d\n", g_settings.hdr_peak);
    fprintf(f, "hdr_paper = %d\n", g_settings.hdr_paper);
    fprintf(f, "hdr_black = %d\n", g_settings.hdr_black);
    fprintf(f, "brightness = %d\n", g_settings.brightness);
    fprintf(f, "window_mode = %d\n", g_settings.window_mode);
    fprintf(f, "window_w = %d\n", g_settings.window_w);
    fprintf(f, "window_h = %d\n", g_settings.window_h);
    // Older builds read this. Fullscreen is mode 2; windowed and borderless are off.
    fprintf(f, "fullscreen = %d\n", g_settings.window_mode == 2 ? 1 : 0);
    fprintf(f, "upscaler = %d\n", g_settings.upscaler);
    fprintf(f, "fsr_sharpness = %d\n", g_settings.fsr_sharpness);
    fprintf(f, "fps_counter = %d\n", g_settings.fps_counter ? 1 : 0);
    fprintf(f, "system_illusions = %d\n", g_settings.system_illusions);
    fprintf(f, "illusion_style = %d\n", g_settings.illusion_style);
    fprintf(f, "music_volume = %d\n", g_settings.music_volume);
    fprintf(f, "effects_volume = %d\n", g_settings.effects_volume);
    fprintf(f, "controls_layout = %d\n", g_settings.controls_layout);
    for (int i = 0; i < 3; i++) {
        fprintf(f, "sprint_toggle_%s = %d\n", kLayoutKeys[i], g_settings.sprint_toggle[i] ? 1 : 0);
        fprintf(f, "creep_toggle_%s = %d\n", kLayoutKeys[i], g_settings.creep_toggle[i] ? 1 : 0);
        fprintf(f, "target_toggle_%s = %d\n", kLayoutKeys[i], g_settings.target_toggle[i] ? 1 : 0);
    }
    for (int i = 0; i < 3; i++)
        fprintf(f, "stick_deadzone_%s = %d\n", kLayoutKeys[i], g_settings.stick_deadzone[i]);
    fprintf(f, "vibration = %d\n", g_settings.vibration ? 1 : 0);
    fprintf(f, "invert_first_person = %d\n", g_settings.invert_first_person ? 1 : 0);
    fprintf(f, "mouse_sensitivity = %d\n", g_settings.mouse_sensitivity);
    fprintf(f, "camera = %d\n", g_settings.camera);
    fprintf(f, "controls_custom = %s\n", g_settings.controls_custom);
    fprintf(f, "disc = %s\n", g_settings.disc);
    fclose(f);
}

void settings_apply(void) {
#ifdef ED_AURORA
    dol_aurora_set_aspect_mode(g_settings.aspect);
    dol_aurora_set_widescreen_hud(true);  // the HUD's side prompts at the screen's edges
    dol_aurora_set_window_mode(g_settings.window_mode, g_settings.window_w, g_settings.window_h);
    uint32_t window_w = 0, window_h = 0;
    float aspect = 16.f / 9.f;
    dol_aurora_get_display_info(&aspect, &window_w, &window_h);
    if (aspect < 0.5f)
        aspect = 16.f / 9.f;
    // 4K (and the other internal heights) may be taller than the window. The
    // present pass scales them to fit: MetalFX when enlarging, the blit when
    // shrinking. Only a picture wider than the GPU's 2D textures is refused.
    if (g_settings.render_height > 0) {
        const int picture_w = (int)(g_settings.render_height * (double)aspect + 0.5);
        if (picture_w > 16384 || g_settings.render_height > 16384) {
            fprintf(stderr,
                    "[display] render height %d is wider than the GPU allows at this aspect; using the window\n",
                    g_settings.render_height);
            g_settings.render_height = 0;
        }
    }
    dol_aurora_set_render_height(g_settings.render_height);
    dol_aurora_set_upscaler(g_settings.upscaler);
    dol_aurora_set_fsr_sharpness(g_settings.fsr_sharpness == 0 ? 0.4f
                                 : g_settings.fsr_sharpness == 2 ? 1.0f : 0.8f);
    static const char* const kModes[] = {"windowed", "borderless", "fullscreen"};
    const int mode = g_settings.window_mode >= 0 && g_settings.window_mode <= 2 ? g_settings.window_mode : 0;
    const bool screen_varies = dol_aurora_variable_refresh();
    if (g_settings.variable_refresh < 0 && screen_varies)
        g_settings.variable_refresh = 1;
    int presented = g_settings.frame_rate;
    if (g_settings.variable_refresh == 1 && screen_varies)
        presented = 0;
    else if (presented == 0)
        presented = 60;
    fprintf(stderr, "[display] window %ux%u pixels, render %s, %s, %s\n", window_w, window_h,
            g_settings.render_height == 0 ? "native" : "scaled",
            presented == 0 ? "variable refresh" : "fixed rate", kModes[mode]);
    if (presented != 0)
        fprintf(stderr, "[display] frame rate %d Hz\n", presented);
    if (presented == 0)
        g_settings.frame_rate = 0;
    if (g_settings.render_height != 0) {
        const int picture_w = (int)(g_settings.render_height * (double)aspect + 0.5);
        fprintf(stderr, "[display] render height %d lines (%d x %d)\n", g_settings.render_height,
                picture_w, g_settings.render_height);
    }
    {
        int rates[8];
        const int rate_count = dol_aurora_frame_rate_choices(rates, 8);
        fprintf(stderr, "[display] frame rates:");
        for (int i = 0; i < rate_count; i++)
            fprintf(stderr, rates[i] == 0 ? " variable" : " %d", rates[i]);
        fprintf(stderr, " (game runs at 60)\n");
    }
    dol_aurora_set_frame_rate(presented);
    dol_aurora_set_audio_buffer_ms(g_settings.audio_buffer_ms);
    dol_aurora_set_vibration(g_settings.vibration);
#endif
    settings_apply_graphics();
}

void settings_apply_graphics(void) {
#ifdef ED_AURORA
    static const float kGlow[] = {0.f, 0.6f, 1.0f};
    dol_aurora_set_glow(kGlow[g_settings.glow]);
    dol_aurora_set_anisotropy(g_settings.anisotropy);
    /* The living energy in the temples (the red doorways, the yellow floors):
     * a 256x256 C8 texture whose palette the game cycles every frame. With
     * HDR on it glows, at Soft when the glow setting is off. */
    aurora_glow_add_texture(9u, 256u, 256u, 0u, kGlow[1]);
    /* The streaks of a magick effect (green and white), round a struck
     * enemy and the player: by Dolphin's hash. */
    aurora_glow_add_texture(14u, 64u, 64u, 0x81aacb2ba734f59bull, kGlow[1]);
    aurora_glow_add_texture(14u, 64u, 64u, 0x7cb863247f69c913ull, kGlow[1]);
    dol_aurora_set_hdr(g_settings.hdr);
    static const float kSsao[] = {0.f, 1.3f, 2.4f};
    dol_aurora_set_ssao(kSsao[g_settings.ssao]);
    // Black level in steps of 0.0002 linear: -10 sinks the darkest 0.002
    // (about 7/255 of SDR) to black, the most that looked right on an OLED.
    dol_aurora_set_hdr_levels((float)g_settings.hdr_paper, (float)g_settings.hdr_peak,
                              (float)g_settings.hdr_black * 0.0002f);
    dol_aurora_set_picture_gain(settings_picture_gain());
    // Highlights up to 3.5x SDR white, 4x with ambient occlusion (which
    // darkens the room round them). The PS5 (HDR10, SDR white at 140 nits to
    // match the console's own SDR picture) goes to 5x and 6x: about 700 and
    // 850 nits, a TV's peak, where 3.5x at 200 nits only looked lighter.
#if defined(__PROSPERO__)
    dol_aurora_set_hdr_highlight(g_settings.ssao != 0 ? 5.0f : 4.0f);
#else
    dol_aurora_set_hdr_highlight(g_settings.ssao != 0 ? 3.0f : 2.5f);
#endif
#endif
}

float settings_picture_gain(void) {
    // 0 is black, 50 the picture as it is, and the top half is exposure:
    // 100 is twice the light.
    const int b = clamp_int(g_settings.brightness, 0, 100);
    if (b <= 50)
        return b / 50.f;
    return powf(2.f, (b - 50) / 50.f);
}
