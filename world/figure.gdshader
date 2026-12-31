shader_type spatial;
render_mode cull_disabled;
// 人物與魔物的材質。UV、UV2.x 是模型上的原始位置，UV2.y 是材質種類：
// 0 一般、1 布、2 皮革、3 金屬、4 頭髮與毛、5 皮膚、6 濕潤（史萊姆）
uniform float fine = 1.0;      // 低畫質時為 0，省略紋理
uniform sampler2D env_map : source_color, filter_linear_mipmap, repeat_enable;
uniform float env_k = 0.0;     // 金屬反射天空的強度
varying vec3 rp;
varying float kind;
varying vec3 grain;      // 髮絲方向

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	if (fine < 0.5) {
		return 0.5;
	}
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	rp = vec3(UV, UV2.x);
	kind = UV2.y;
	grain = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(1.32));
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	if (kind > 1.5 && kind < 2.5) {            // 皮革：淡淡的斑駁
		c *= 0.86 + 0.24 * noise(rp * 30.0);
	} else if (kind > 2.5 && kind < 3.5) {     // 金屬：靠反射顯出明暗
		float n = noise(rp * vec3(18.0, 60.0, 18.0));
		c *= 0.76 + 0.14 * n + 0.22 * clamp(NORMAL.y, -0.6, 1.0);
		EMISSION = c * edge * 0.3;
		if (env_k > 0.0) {
			vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
			vec2 e = vec2(atan(r.x, -r.z) / TAU + 0.5, acos(clamp(r.y, -1.0, 1.0)) / PI);
			vec3 env = textureLod(env_map, e, 2.0 + 2.0 * n).rgb;
			EMISSION += c * env * env_k * (0.6 + 0.4 * n);
			c *= 0.72;
		}
	} else if (kind > 5.5) {
		EMISSION = c * edge * 0.45;
	} else {      // 布、頭髮、皮膚：乾淨的平塗，只留一圈柔和的逆光
		EMISSION = c * edge * (kind > 4.5 ? 0.1 : 0.22);
	}
	ALBEDO = c;
	ROUGHNESS = 0.75;
}

// 日系平塗：亮面與暗面分明，暗面偏暖紫，不是單純變黑
void light() {
	float nl = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.06, 0.12, nl) * ATTENUATION;
	vec3 dark = kind > 4.5 && kind < 5.5 ? vec3(0.38, 0.22, 0.22) : vec3(0.2, 0.15, 0.23);
	DIFFUSE_LIGHT += mix(dark, vec3(0.74 + 0.1 * smoothstep(0.2, 0.9, nl)), lit) * LIGHT_COLOR / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float s = 0.0;
	if (kind > 1.5 && kind < 2.5) {
		s = 0.14 * pow(nh, 18.0);
	} else if (kind > 2.5 && kind < 3.5) {
		s = 0.95 * pow(nh, 70.0) + 0.28 * pow(nh, 10.0);
	} else if (kind > 3.5 && kind < 4.5) {     // 頭髮的一圈光澤
		float th = dot(normalize(grain + NORMAL * 0.25), h);
		s = 0.3 * smoothstep(0.93, 0.99, sqrt(max(0.0, 1.0 - th * th)));
	} else if (kind > 5.5) {
		s = 1.3 * pow(nh, 90.0) + 0.2 * pow(nh, 12.0);
	}
	SPECULAR_LIGHT += s * lit * LIGHT_COLOR / PI;
}
