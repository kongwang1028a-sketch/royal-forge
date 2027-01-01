shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;
// 自由工坊裡的鋼：溫度、回火色、磨亮程度沿刀身每一段都不同，由 state 貼圖提供（第 0 列發光、第 1 列表面）
uniform sampler2DArray surface : filter_linear_mipmap, repeat_enable;
uniform sampler2D env_map : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D state : filter_linear, repeat_disable;
uniform float fire = 1.0;
varying float bevel;

void vertex() { bevel = UV2.y; }

void fragment() {
	float t = mix(0.0125, 0.9875, UV2.x);
	vec4 glow = texture(state, vec2(t, 0.25));
	vec4 skin = texture(state, vec2(t, 0.75));
	float shine = max(skin.a, smoothstep(0.15, 0.7, bevel));
	vec4 raw = texture(surface, vec3(UV * 1.1, 0.0));
	vec4 cut = texture(surface, vec3(UV * 1.7, 1.0));
	vec4 s = mix(raw, cut, shine);
	float ao = s.w;
	vec3 base = mix(vec3(0.1, 0.092, 0.095) * (0.5 + 0.8 * ao), pow(skin.rgb, vec3(1.6)) * (0.75 + 0.35 * ao), shine);
	NORMAL = normalize(NORMAL + vec3((0.5 - s.xy) * mix(1.1, 0.5, shine), 0.0));
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float rough = mix(0.72, 0.3 + 0.35 * s.z, shine);
	ALBEDO = base * (1.0 - glow.a);
	ROUGHNESS = rough;
	METALLIC = mix(0.35, 0.9, shine);
	vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	vec2 e = vec2(atan(r.x, -r.z) / TAU + 0.5, acos(clamp(r.y, -1.0, 1.0)) / PI);
	vec3 env = textureLod(env_map, e, 0.6 + rough * 5.6).rgb;
	env *= mix(1.0, fire, smoothstep(0.1, 0.5, env.r - env.b));
	vec3 heat = pow(glow.rgb, vec3(2.2)) * mix(0.72, 1.06, smoothstep(0.4, 1.0, ao));
	EMISSION = mix(env * mix(base, vec3(1.0), 0.1) * mix(0.9, 1.25, shine), heat, glow.a);
}
