shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

// Target retro resolution (smooth PS1 / 32-bit era resolution)
uniform vec2 target_resolution = vec2(640.0, 360.0);

// Color depth reduction (PS1 15-bit RGB555 = 32 levels per channel)
uniform float color_depth : hint_range(8.0, 64.0, 1.0) = 28.0;

// 4x4 Bayer Matrix ordered dithering
uniform bool enable_dithering = true;
uniform float dither_strength : hint_range(0.0, 0.1, 0.005) = 0.04;

// Subtle CRT scanlines
uniform bool enable_scanlines = true;
uniform float scanline_strength : hint_range(0.0, 0.2, 0.01) = 0.04;

// PS1 4x4 Bayer Dithering Matrix
const float bayer_matrix_4x4[16] = float[16](
	0.0 / 16.0,  8.0 / 16.0,  2.0 / 16.0, 10.0 / 16.0,
	12.0 / 16.0, 4.0 / 16.0, 14.0 / 16.0,  6.0 / 16.0,
	3.0 / 16.0, 11.0 / 16.0,  1.0 / 16.0,  9.0 / 16.0,
	15.0 / 16.0, 7.0 / 16.0, 13.0 / 16.0,  5.0 / 16.0
);

void fragment() {
	// 1. Pixelation downscaling
	vec2 grid_uv = floor(SCREEN_UV * target_resolution) / target_resolution;
	
	// Sample pixelated screen color
	vec4 col = texture(screen_texture, grid_uv);
	
	// 2. Bayer 4x4 Ordered Dithering (classic PS1 hardware dither)
	if (enable_dithering) {
		ivec2 p = ivec2(mod(floor(SCREEN_UV * target_resolution), 4.0));
		int idx = p.y * 4 + p.x;
		float dither = (bayer_matrix_4x4[idx] - 0.5) * dither_strength;
		col.rgb += dither;
	}
	
	// 3. Color Depth Quantization (Posterization)
	col.rgb = floor(col.rgb * color_depth + 0.5) / color_depth;
	
	// 4. Subtle CRT scanlines
	if (enable_scanlines) {
		float scan = sin(SCREEN_UV.y * target_resolution.y * 3.14159265) * scanline_strength;
		col.rgb -= scan;
	}
	
	COLOR = vec4(clamp(col.rgb, 0.0, 1.0), 1.0);
}

