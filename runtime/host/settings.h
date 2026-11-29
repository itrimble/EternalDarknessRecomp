#pragma once
// Player settings shown in the launcher and the in-game menu, kept in
// settings.ini (ED_SETTINGS=path to use another file).
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    int aspect;           // 1 4:3, 2 16:9 (the game's own widescreen view), 4 21:9 and 5 32:9
                          // (that view widened); settings.ini's 0 (follow the game) and 3 (the old
                          // stretch) read as 16:9
    int render_height;   // 0 the window's own pixels; otherwise lines the game draws
                          // (720, 1080, 1440, 2160). The present scales that picture to the
                          // window. The game is told this height as its framebuffer, so a
                          // taller choice is not a separate upscale of a fixed console image.
    int frame_rate;       // 0 follow a display that can vary its rate; 60 the game's own;
                          // above it, frames in between at that rate. The game still steps at 60.
    int variable_refresh; // -1 unset (on, when the display can vary), 0 off, 1 on
    int game_font;        // the game's text: 0 sharp, 1 tome (default), 2 as on the disc
    bool hd_textures;     // use the texture pack in textures/ when there is one
    bool sharp_shadows;   // upscale the rooms' light maps as they load (lightmaps.cpp)
    int anisotropy;       // 1 the game's sampling; 2, 4, 8 or 16 add samples along a slope
    int glow;             // added haze: 0 none, 1 soft, 2 strong
    bool hdr;             // an SDR picture shown brighter than white, where the display has it
    int ssao;             // added ambient occlusion: 0 none, 1 soft, 2 strong
    // HDR calibration (Colour > Calibrate HDR): the display's
    // peak and SDR white in nits, and the black level in steps (-5 sinks,
    // up to 10 lifts the darkest light).
    int hdr_peak;
    int hdr_paper;
    int hdr_black;
    // Picture brightness, 0-100. 0 is black, 50 leaves the picture as it is,
    // 100 is twice the light. The same scale on HDR and without it.
    int brightness;
    int window_mode;      // 0 windowed, 1 borderless, 2 fullscreen
    int window_w;         // remembered windowed size, in logical points
    int window_h;
    bool fps_counter;     // frames per second in the window title
    int upscaler;         // enlarged picture: 0 off (plain blit), 1 automatic
                          // (MetalFX on the Mac, FSR 1 elsewhere), 2 FSR 1
    int fsr_sharpness;    // FSR 1 sharpening: 0 soft (0.4), 1 medium (0.8), 2 sharp (1.0)
    // Fictional system failures (insanity.cpp). 0: the game's own effects.
    // 1: this recomp may take a roll and draw a failure inside the window.
    // illusion_style picks which picture, and only matters when modern:
    // 0 this computer, 1 macOS, 2 Windows, 3 Linux, 4 handheld, 5 PlayStation.
    int system_illusions;
    int illusion_style;
    int music_volume;     // disc-streamed music, 0-100
    int effects_volume;   // the game's own mix (effects, voices), 0-100
    int audio_buffer_ms;  // audio queued ahead of the output: 60 ms, not a
                          // setting (the renderer adds reserve if it runs dry)
    int controls_layout;  // 0 original, 1 modern, 2 custom
    // Hold or toggle, per controls layout (original, modern, custom).
    bool sprint_toggle[3];  // press to start/stop sprinting (stops when you stop)
    bool creep_toggle[3];
    bool target_toggle[3];
    int stick_deadzone[3];  // percent of the stick's travel ignored, per layout
    bool vibration;
    int camera;           // 0 the game's own, 2 third person, 3 first person (camera.h)
    bool invert_first_person;  // first person: stick (and mouse) up looks down
    int mouse_sensitivity;     // first person mouse look, 1..20
    char controls_custom[512];  // custom bindings (controls.cpp format)
    char disc[1024];      // last disc image chosen in the launcher
} Settings;

extern Settings g_settings;

void settings_load(void);
void settings_save(void);
// Push the current values to the renderer, window and audio (safe to call
// again after any change).
void settings_apply(void);
// Glow, ambient occlusion and HDR only: safe from the game thread (the
// in-game shortcuts); baked shadows and HD textures are read where used.
void settings_apply_graphics(void);
// The picture's brightness as a light scale. 0 is black, 50 is 1.
float settings_picture_gain(void);

#ifdef __cplusplus
}
#endif
