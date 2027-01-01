shader_type spatial;
render_mode cull_disabled, specular_disabled;
// 日系角色：貼圖本身已經畫好明暗，光照只分亮面與暗面兩階，暗面偏暖紫。
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec3 flash : source_color = vec3(0.0);

void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = c.rgb * COLOR.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = c.rgb * edge * 0.12 + flash;
	ROUGHNESS = 1.0;
}

void light() {
	float lit = smoothstep(-0.05, 0.12, dot(NORMAL, LIGHT)) * ATTENUATION;
	DIFFUSE_LIGHT += mix(vec3(0.4, 0.32, 0.4), vec3(0.8), lit) * LIGHT_COLOR / PI * mix(ATTENUATION, 1.0, LIGHT_IS_DIRECTIONAL ? 1.0 : 0.0);
}
