shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_schlick_ggx;
// 淺水面。mirror 是從水面下方鏡射拍到的畫面（平面反射），低畫質時改用固定的天空色。
uniform sampler2D mirror : source_color, repeat_disable, filter_linear;
uniform float real = 0.0;
uniform vec3 deep : source_color = vec3(0.09, 0.13, 0.1);
uniform vec3 sky : source_color = vec3(0.5, 0.56, 0.47);
uniform vec3 tint : source_color = vec3(1.0);      // 湖水的顏色，水窪維持原色
uniform vec3 hero;
uniform float wake = 0.0;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 ripple(vec2 p) {
	float t = TIME;
	vec2 g = vec2(cos(p.x * 2.3 + p.y * 1.1 + t * 0.9), cos(p.y * 2.9 - p.x * 0.8 + t * 0.7)) * 0.5;
	g += vec2(cos(p.x * 5.1 - p.y * 3.7 + t * 1.6), cos(p.y * 6.3 + p.x * 2.9 - t * 1.3)) * 0.35;
	vec2 d = p - hero.xz;
	float l = length(d);
	return g * 0.3 + d / max(l, 0.05) * cos(l * 11.0 - t * 9.0) * exp(-l * 1.3) * wake * 1.6;
}

void fragment() {
	vec2 g = ripple(wp.xz);
	float shore = smoothstep(0.0, 0.22, COLOR.r + g.x * 0.012);
	vec3 n = normalize(vec3(g.x * 0.09, 1.0, g.y * 0.09));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 refl = sky * (0.75 + 0.25 * g.y);
	if (real > 0.5) {
		vec2 uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + g * vec2(0.006, 0.011);
		refl = texture(mirror, uv).rgb;
	}
	float f = 0.72 + 0.28 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	// 對比拉高，倒影在霧裡才看得清楚
	refl = pow(refl, vec3(1.25)) * (1.1 + 0.22 * g.y + 0.14 * g.x);
	refl += sky * 0.35 * smoothstep(0.42, 0.5, g.x * 0.6 + g.y * 0.8);      // 波光
	refl *= tint;
	ALBEDO = deep * mix(1.7, 1.0, shore);
	EMISSION = refl * f * shore + vec3(0.5, 0.55, 0.45) * smoothstep(0.35, 0.0, abs(COLOR.r - 0.05) * 14.0) * 0.12;
	ROUGHNESS = 0.3;
	SPECULAR = 0.25;
	ALPHA = 0.97 * smoothstep(0.0, 0.5, shore);
}
