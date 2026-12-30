shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// 從枝葉或岩縫透下的光束。COLOR.r 是每道光的相位
uniform vec3 tint = vec3(1.0, 0.85, 0.6);
uniform float amount = 0.2;
varying float ph;

void vertex() {
	ph = COLOR.r * 6.28;
}

void fragment() {
	float side = pow(sin(UV.x * 3.1416), 1.6) * (0.75 + 0.25 * sin(UV.x * 19.0 + ph * 3.0));
	float up = smoothstep(0.0, 0.22, UV.y) * (1.0 - smoothstep(0.45, 1.0, UV.y));
	ALBEDO = tint;
	ALPHA = side * up * amount * (0.72 + 0.28 * sin(TIME * 0.35 + ph));
}
