shader_type spatial;
render_mode specular_disabled;
// 手繪感的地面：大塊的深淺、細筆觸與草痕，中間一條邊緣不規則的土路
uniform sampler2D tex : filter_linear_mipmap, repeat_enable;
uniform vec3 base : source_color;
uniform vec3 path : source_color;
uniform float road = 0.0;
uniform float mottle = 1.0;      // 草地斑駁明顯，石地與雪地較淡
varying vec3 w;

void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	float big = texture(tex, w.xz * 0.035).r - 0.5;
	float mid = texture(tex, w.xz * 0.11 + big * 0.1).g - 0.5;
	float fine = texture(tex, w.xz * 0.23).b - 0.5;
	float patchy = smoothstep(-0.06, 0.06, big + mid * 0.45);      // 兩種草色，交界是筆觸
	vec3 c = mix(base * mix(vec3(1.0), vec3(0.86, 0.95, 0.84), mottle), base * mix(vec3(1.0), vec3(1.24, 1.2, 0.98), mottle), patchy);
	c *= 1.0 + (mid * 0.22 + fine * 0.34) * (0.35 + 0.65 * mottle);
	float d = abs(w.z - 0.45 * sin(w.x * 0.35)) + big * 0.7 + mid * 0.9 + fine * 0.35;
	float r = road * (1.0 - smoothstep(0.92, 1.08, d));
	float rim = road * (1.0 - smoothstep(1.0, 1.35, d));
	c = mix(c, c * 0.78, rim);
	ALBEDO = mix(c, path * (1.0 + mid * 0.3 + fine * 0.2), r);
	ROUGHNESS = 1.0;
}

void light() {
	float lit = smoothstep(0.0, 0.2, dot(NORMAL, LIGHT)) * ATTENUATION;
	DIFFUSE_LIGHT += mix(vec3(0.12, 0.14, 0.22) * (LIGHT_IS_DIRECTIONAL ? 1.0 : 0.0), vec3(0.95), lit) * LIGHT_COLOR / PI;
}
