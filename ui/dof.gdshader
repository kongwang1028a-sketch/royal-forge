shader_type canvas_item;
render_mode unshaded;
// 電影景深：主角附近清楚，越遠越模糊。以畫面上的焦點橢圓近似，不需要深度圖。
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec2 center = vec2(0.5);
uniform vec2 inner = vec2(0.16, 0.3);     // 完全清楚的範圍（以畫面高度為單位）
uniform float amount = 0.0;
uniform float radius = 0.012;
uniform int taps = 14;

void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 d = (SCREEN_UV - center) * vec2(aspect, 1.0) / inner;
	float k = smoothstep(1.0, 2.6, length(d)) * amount;
	vec3 c = textureLod(screen, SCREEN_UV, 0.0).rgb;
	if (k > 0.01) {
		float r = radius * k;
		float lod = max(0.0, log2(r / SCREEN_PIXEL_SIZE.y * 2.2 / sqrt(float(taps))));
		vec3 sum = vec3(0.0);
		float all = 0.0;
		for (int i = 0; i < taps; i++) {
			float a = float(i) * 2.39996;
			vec2 o = vec2(cos(a) / aspect, sin(a)) * sqrt((float(i) + 0.5) / float(taps)) * r;
			vec3 s = textureLod(screen, SCREEN_UV + o, lod).rgb;
			float w = 1.0 + 2.5 * pow(max(s.r, max(s.g, s.b)), 4.0);      // 亮點散成光斑
			sum += s * w;
			all += w;
		}
		c = mix(c, sum / all, smoothstep(0.0, 0.35, k));
	}
	COLOR = vec4(c, 1.0);
}
