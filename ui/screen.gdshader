shader_type canvas_item;
// 畫面四周壓暗、整體染色；受傷時泛紅，血少時隨心跳收縮
uniform vec4 tint : source_color = vec4(0.05, 0.05, 0.1, 0.0);
uniform float edge = 0.5;
uniform float hurt = 0.0;
uniform float danger = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.75, 1.55);
	float r = dot(p, p);
	float beat = danger * (0.62 + 0.38 * pow(abs(sin(TIME * 2.6)), 6.0));
	float red = max(hurt * 0.75, beat * 0.7);
	float v = smoothstep(0.28, 1.45, r);
	vec3 c = mix(tint.rgb, vec3(0.45, 0.02, 0.02), red);
	COLOR = vec4(c, clamp(tint.a + v * (edge + red * 0.6), 0.0, 0.92));
}
