shader_type canvas_item;
render_mode unshaded;

varying vec4 vertex_tint;

void vertex() {
	vertex_tint = COLOR;
}

void fragment() {
	float mask = texture(TEXTURE, UV).a > 0.0 ? 1.0 : 0.0;
	COLOR = vec4(vertex_tint.rgb, vertex_tint.a * mask);
}
