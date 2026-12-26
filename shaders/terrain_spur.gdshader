// Reifenprofil und Fußabdrücke im Strand-Modus (BeachWalk), siehe terrain.gdshaderinc
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#define SPUR
#include "res://shaders/terrain.gdshaderinc"
