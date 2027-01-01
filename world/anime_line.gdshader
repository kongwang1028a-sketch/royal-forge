shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
// 描邊：沿法線往外推，顏色是貼圖的深色
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float width = 0.0042;

void vertex() { VERTEX += NORMAL * width; }

void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = c.rgb * vec3(0.36, 0.24, 0.26);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.6;
}
