// Blitzkrater im Sand (Strand-Modus, BeachWeather): derselbe Boden mit Mulde, Auswurf und verglaster Mitte, siehe terrain.gdshaderinc
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#define KRATER
#include "res://shaders/terrain.gdshaderinc"
