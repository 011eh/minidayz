shader_type canvas_item;
render_mode unshaded;

uniform vec4 frame_region;
uniform vec2 frame_size;
uniform float smear_pixels = 24.0;
varying vec2 frame_uv;
varying vec4 item_color;

void vertex() {
	frame_uv = (UV - frame_region.xy) / frame_region.zw;
	item_color = COLOR;
	VERTEX.x -= (1.0 - frame_uv.x) * smear_pixels;
}

void fragment() {
	vec2 pixel = frame_uv * frame_size;
	pixel.x = frame_uv.x * (frame_size.x + smear_pixels) - smear_pixels;
	vec4 result = vec4(0.0);
	for (int sample_index = 0; sample_index < 12; sample_index++) {
		float progress = float(sample_index) / 11.0;
		vec2 sample_uv = (pixel + vec2(progress * smear_pixels, 0.0)) / frame_size;
		float inside = step(0.0, sample_uv.x) * step(sample_uv.x, 1.0);
		vec4 sample_color = texture(TEXTURE, frame_region.xy + clamp(sample_uv, vec2(0.0), vec2(1.0)) * frame_region.zw);
		float alpha = sample_color.a * inside * (1.0 - progress * 0.85);
		result.rgb += sample_color.rgb * alpha;
		result.a += alpha;
	}
	result.rgb /= max(result.a, 0.0001);
	result.a = min(result.a, 1.0);
	COLOR = item_color * result;
}
