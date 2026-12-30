shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// 貼地流動的薄霧。主角腳邊較淡，看得清楚敵人與攻擊範圍
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 tint = vec3(0.8);
uniform float amount = 0.4;
uniform vec2 drift = vec2(0.012, 0.006);
uniform vec3 hero;
varying vec3 w;

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float a = texture(noise, w.xz * 0.045 + drift * TIME).r;
	float b = texture(noise, w.xz * 0.11 - drift.yx * TIME * 1.7).r;
	float n = smoothstep(0.34, 0.86, a * 0.65 + b * 0.35);
	float d = distance(w.xz, hero.xz);
	ALBEDO = tint;
	ALPHA = n * amount * mix(0.3, 1.0, smoothstep(1.5, 6.5, d));
}
