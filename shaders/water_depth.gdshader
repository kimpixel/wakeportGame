shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

// Wasser mit Szenentiefe: Durchsicht im Flachen.
// Wird nur benutzt, wenn die Option an ist (transparent gerendert, etwas teurer).
#define WATER_DEPTH
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
// spiegelglatter See: echte Spiegelbilder aus dem fertigen Bild (nur Desktop)
#define MIRROR
#define MIRROR_MAX 0.85
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
#endif
#include "res://shaders/water.gdshaderinc"
