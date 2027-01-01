shader_type spatial;
render_mode cull_disabled, specular_disabled;
// 葉片卡片：貼圖決定形狀與明暗，頂點色決定顏色。法線由葉叢中心往外，整棵樹像一團柔軟的體積
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float sway = 1.0;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float a = UV2.x * sway;
	VERTEX.x += a * (sin(TIME * 1.5 + w.x * 0.6 + w.z * 0.4) * 0.07 + sin(TIME * 3.7 + w.x * 2.3) * 0.02);
	VERTEX.z += a * cos(TIME * 1.3 + w.x * 0.5) * 0.04;
}

void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = COLOR.rgb * COLOR.rgb * (0.25 + 1.0 * c.rgb);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ROUGHNESS = 1.0;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.25, 0.45, nl) * mix(0.35, 1.0, ATTENUATION);
	DIFFUSE_LIGHT += mix(vec3(0.2, 0.24, 0.32), vec3(0.95, 0.93, 0.84), lit) * LIGHT_COLOR / PI * mix(ATTENUATION, 1.0, LIGHT_IS_DIRECTIONAL ? 1.0 : 0.0);
}
