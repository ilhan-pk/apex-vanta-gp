shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled, cull_disabled, depth_draw_opaque;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float sway_strength : hint_range(0.0, 0.4) = 0.09;
uniform float sway_speed : hint_range(0.0, 4.0) = 1.7;

void vertex() {
	// UV.y is geometry height here: 0 at the roots, 1 at the tips.
	float bend = pow(clamp(UV.y, 0.0, 1.0), 2.0);
	float phase = dot(MODEL_MATRIX[3].xz, vec2(0.31, 0.47));
	float gust = sin(TIME * sway_speed + phase) + 0.55 * sin(TIME * sway_speed * 2.17 + phase * 1.7);
	VERTEX.x += gust * sway_strength * bend;
	VERTEX.z += gust * sway_strength * 0.6 * bend;
}

void fragment() {
	// Flip V so geometry-up (UV.y=1) samples the top of the painted tuft.
	vec4 tex = texture(albedo_tex, vec2(UV.x, 1.0 - UV.y));
	ALBEDO = tex.rgb * albedo.rgb;
	ALPHA = tex.a * albedo.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ROUGHNESS = 0.95;
}
