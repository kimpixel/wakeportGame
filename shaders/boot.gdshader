shader_type spatial;
render_mode cull_disabled;
// Bindungsschuh: einfarbiges Material mit Knick am Knöchel (boot_flex.gdshaderinc).
#include "res://shaders/boot_flex.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, hint_default_white;
uniform float roughness = 0.7;
uniform float metallic = 0.0;
// KI-Bindung: Normal-Map und ORM-Textur (R Okklusion, G Rauheit, B Metall) aus dem glTF
uniform sampler2D normal_tex : hint_normal;
uniform bool use_normal = false;
uniform sampler2D orm_tex : hint_default_white;
uniform bool use_orm = false;

void vertex() {
	flex_vertex_tb(VERTEX, NORMAL, TANGENT, BINORMAL);
}

void fragment() {
	vec4 c = albedo * texture(albedo_tex, UV);
	ALBEDO = c.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	if (use_orm) {
		vec3 orm = texture(orm_tex, UV).rgb;
		AO = orm.r;
		ROUGHNESS = max(roughness * orm.g, 0.6);   // matt: glatte Felder der KI-Textur blendeten in der Sonne
		METALLIC = metallic * orm.b;
	}
	if (use_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
}
