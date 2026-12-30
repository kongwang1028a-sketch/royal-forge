shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;
// 物理材質（PBR）：基底色來自頂點，表面細節、法線、粗糙度來自貼圖，金屬反射環境全景。
// UV、UV2.x 是模型上的位置（公尺），UV2.y 是種類：0 素面、1 鐵、2 磨過的鋼、3 木、4 石、5 皮革、6 液體
uniform sampler2DArray surface : filter_linear_mipmap, repeat_enable;
uniform sampler2D env_map : source_color, filter_linear_mipmap, repeat_enable;
uniform float env_k = 1.0;
uniform float fire = 1.0;          // 爐火強弱，讓反光跟著閃爍
uniform float fine = 1.0;          // 低畫質為 0：每點只取一次貼圖
uniform vec3 tint : source_color = vec3(1.0);
// 以下只有鍛造中的鋼材會用到
uniform float finish = -1.0;       // 0 剛鍛好的黑皮、1 磨亮；-1 依頂點種類
uniform vec3 heat : source_color = vec3(0.0);
uniform float heat_k = 0.0;
varying vec3 rp;
varying float kind;

void vertex() {
	rp = vec3(UV, UV2.x);
	kind = UV2.y;
}

// 比標準 sRGB 淺一點，讓佈景和其他場景的亮度接近
vec3 to_linear(vec3 c) {
	return pow(c, vec3(1.62));
}

// 由導數求出貼圖座標的切線方向，不需要模型帶切線
vec3 bump(vec3 n, vec3 p, vec2 uv, vec2 b) {
	vec3 dp1 = dFdx(p);
	vec3 dp2 = dFdy(p);
	vec2 d1 = dFdx(uv);
	vec2 d2 = dFdy(uv);
	vec3 q2 = cross(dp2, n);
	vec3 q1 = cross(n, dp1);
	vec3 t = q2 * d1.x + q1 * d2.x;
	vec3 bt = q2 * d1.y + q1 * d2.y;
	float m = inversesqrt(max(max(dot(t, t), dot(bt, bt)), 1e-12));
	return normalize(n + (t * b.x + bt * b.y) * m);
}

void fragment() {
	vec3 base = to_linear(COLOR.rgb) * tint;
	int k = int(kind + 0.5);
	float mixed = 0.0;
	if (finish >= 0.0) {
		k = 1;
		mixed = finish;
	}
	vec3 n = NORMAL;
	float rough = 0.8;
	float metal = 0.0;
	float ao = 1.0;
	if (k == 6) {      // 桶裡的水和油
		vec2 g = vec2(cos(rp.x * 19.0 + TIME * 1.3 + rp.y * 7.0), cos(rp.y * 23.0 - TIME * 1.1 + rp.x * 5.0));
		n = normalize(NORMAL + vec3(g * 0.05, 0.0));
		rough = 0.05;
	} else if (k > 0) {
		vec3 fx = cross(dFdx(rp), dFdy(rp));
		vec3 w = abs(fx) / max(length(fx), 1e-9);
		vec2 uv = w.x > w.y && w.x > w.z ? rp.zy : (w.y > w.z ? rp.xz : rp.xy);
		float scale = k == 1 ? 0.75 : (k == 2 ? 1.6 : (k == 3 ? 0.9 : (k == 4 ? 0.8 : 1.8)));
		vec4 s = texture(surface, vec3(uv * scale, float(k - 1)));
		if (mixed > 0.0) {
			s = mix(s, texture(surface, vec3(uv * 1.6, 1.0)), mixed);
		}
		if (fine > 0.5 && k == 4) {      // 石頭再疊一層較大的起伏
			vec4 s2 = texture(surface, vec3(uv * 0.23 + 0.37, 3.0));
			s = vec4((s.xy + s2.xy) * 0.5, s.z, s.w * (0.55 + 0.55 * s2.w));
		}
		n = bump(NORMAL, VERTEX, uv, (0.5 - s.xy) * (k == 2 ? 0.9 : 1.7) * mix(1.0, 0.55, mixed));
		rough = s.z;
		ao = s.w;
		metal = k < 3 ? 0.92 : 0.0;
		if (k == 1) {      // 黑皮與鏽斑的部分不是裸露的金屬
			metal *= mix(smoothstep(0.3, 0.7, ao), 1.0, mixed);
			base = mix(base * vec3(0.95, 0.72, 0.55), base, clamp(metal + 0.1, 0.0, 1.0));
			rough *= mix(1.0, 0.72, mixed);
		}
	}
	base *= mix(k == 1 ? 0.68 : 0.5, 1.08, ao);
	ALBEDO = base;
	NORMAL = n;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.35;
	// 環境反射：越粗糙取越模糊的層
	vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz;
	vec2 e = vec2(atan(r.x, -r.z) / TAU + 0.5, acos(clamp(r.y, -1.0, 1.0)) / PI);
	vec3 env = textureLod(env_map, e, 0.6 + rough * 5.6).rgb * env_k;
	env *= mix(1.0, fire, smoothstep(0.1, 0.5, env.r - env.b));
	float f = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 5.0);
	vec3 f0 = mix(vec3(k == 6 ? 0.22 : 0.03), base, metal);
	EMISSION = env * (f0 + (max(vec3(1.0 - rough), f0) - f0) * f) * mix(ao, 1.0, metal * 0.6) * mix(1.0, 1.7, metal);
	if (heat_k > 0.001) {      // 燒紅：氧化皮較暗，邊緣先冷
		float scale_k = mix(0.72, 1.06, smoothstep(0.5, 1.0, ao));
		EMISSION = mix(EMISSION, heat * scale_k * (1.0 - 0.18 * f), heat_k);
		ALBEDO *= 1.0 - heat_k;
	}
}
