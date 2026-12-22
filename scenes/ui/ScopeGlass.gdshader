shader_type canvas_item;
render_mode unshaded;

// Fixed grain on the glass. Never sample or displace the underlying image.
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float edge = smoothstep(0.64, 1.95, dot(p, p));
	vec3 seed = fract(floor(FRAGCOORD.xyx) * vec3(0.1031, 0.1030, 0.0973));
	seed += dot(seed, seed.yzx + 33.33);
	float grain = fract((seed.x + seed.y) * seed.z);
	COLOR = vec4(0.0, 0.0, 0.0, 0.22 * edge + grain * 0.03);
}
