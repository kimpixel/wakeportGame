shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// Weiche Wolke für Partikel (Wassersäulen, Dampf, Sturmwehen). Blendet nach der Höhe über dem Wasser aus: das Wasser
// ist durchsichtig und fehlt im Tiefenpuffer, der übliche Tiefen-Übergang ließ dort gerade Schnittkanten stehen.

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float soft = 1.0;          // m über dem Wasser bis zur vollen Deckkraft
uniform float base = 0.0;          // Höhe von Wasser bzw. Boden (Strand)
uniform vec3 along = vec3(0.0);    // ungleich 0: Fahne liegt in dieser Richtung (Wind) statt zur Kamera gedreht

varying float v_y;
varying float v_edge;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 to_cam = CAMERA_POSITION_WORLD - center;
	float dist = length(to_cam);
	vec3 x_axis;
	vec3 y_axis;
	v_edge = 1.0;
	if (dot(along, along) > 0.0) {
		x_axis = normalize(along);
		y_axis = normalize(cross(to_cam / dist, x_axis) + vec3(0.0, 1e-4, 0.0));
		// fast in Windrichtung geschaut: die Fahne stünde auf der Kante
		v_edge = 1.0 - smoothstep(0.8, 0.97, abs(dot(to_cam / dist, x_axis)));
	} else {
		float c = cos(INSTANCE_CUSTOM.x);
		float s = sin(INSTANCE_CUSTOM.x);
		x_axis = INV_VIEW_MATRIX[0].xyz * c + INV_VIEW_MATRIX[1].xyz * s;
		y_axis = INV_VIEW_MATRIX[1].xyz * c - INV_VIEW_MATRIX[0].xyz * s;
	}
	vec3 wp = center + (x_axis * VERTEX.x + y_axis * VERTEX.y) * size;
	v_y = wp.y;
	v_edge *= smoothstep(1.0, 5.0, dist);      // nicht als Fläche direkt vor der Kamera
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = wp;
}

void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = albedo.rgb * COLOR.rgb * c.rgb;
	ALPHA = albedo.a * COLOR.a * c.a * v_edge * smoothstep(0.0, soft, v_y - base);
}
