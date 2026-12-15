shader_type canvas_item;

uniform float time_sec = 0.0;
uniform float active_strength = 0.6;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm3(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 3; i++) {
		v += amp * value_noise(p);
		p = rot * p * 2.05 + vec2(7.1, 13.3);
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float theta = (r > 0.0001) ? atan(p.y, p.x) : 0.0;

	float s = clamp(active_strength, 0.1, 1.5);
	float spin = time_sec * (1.1 + 1.25 * s);

	// Seam-free swirled Cartesian coordinates for vortex turbulence
	float swirl_angle = spin - 2.6 * log(max(r, 0.045));
	float ca = cos(swirl_angle);
	float sa = sin(swirl_angle);
	vec2 sp = vec2(ca * p.x - sa * p.y, sa * p.x + ca * p.y);

	float n1 = fbm3(sp * 3.8 + vec2(time_sec * 0.35, -time_sec * 0.28));
	float n2 = value_noise(sp * 7.6 - vec2(time_sec * 0.55, time_sec * 0.42));

	// Integer-harmonic spiral arms (mathematically continuous across -PI/+PI)
	float arms = 0.5 + 0.5 * sin(3.0 * theta - r * 8.5 + spin * 1.45 + n1 * 3.2);
	float arcs = 0.5 + 0.5 * sin(5.0 * theta + r * 14.0 - spin * 1.9 + n2 * 2.6);

	// Rift palette: crisp dark void core, Rift violet (#9B6BFF), Arcana cyan (#4DC9D6)
	vec3 col_core = vec3(0.0196, 0.0157, 0.0431);
	vec3 col_deep_violet = vec3(0.220, 0.105, 0.460);
	vec3 col_violet = vec3(0.6078, 0.4196, 1.0000);
	vec3 col_cyan = vec3(0.3020, 0.7882, 0.8392);
	vec3 col_hot = vec3(0.840, 0.945, 1.000);

	// Crisp dark spatial tear core
	float core_r = 0.205 + 0.014 * sin(time_sec * 2.8) + (n1 - 0.5) * 0.032;
	float core_mask = 1.0 - smoothstep(core_r - 0.032, core_r + 0.022, r);

	// Violet/cyan plasma ring wrapping the dark core
	float ring_band = exp(-pow((r - (core_r + 0.115)) / 0.12, 2.0));
	float inner_rim = exp(-pow((r - (core_r + 0.028)) / 0.044, 2.0));

	// Outer swirling vortex tendrils
	float outer_fade = 1.0 - smoothstep(0.60, 1.0, r);
	float vortex_tendrils = (0.32 + 0.68 * arms) * (0.45 + 0.55 * n1) * (1.0 - smoothstep(core_r, 0.95, r));

	vec3 vortex_col = mix(col_deep_violet, col_violet, clamp(arms * 0.7 + n1 * 0.4, 0.0, 1.0));
	vec3 plasma_col = mix(col_violet, col_cyan, clamp(arcs * 0.68 + inner_rim * 0.42, 0.0, 1.0));

	float ring_intensity = ring_band * (0.65 + 0.55 * s);
	float rim_intensity = inner_rim * (0.55 + 0.60 * s);
	float tendril_intensity = vortex_tendrils * (0.45 + 0.40 * s);

	vec3 col = vortex_col * tendril_intensity + plasma_col * ring_intensity + mix(col_cyan, col_hot, 0.45) * rim_intensity;
	vec3 core_tint = col_core + col_deep_violet * (0.06 * n2);
	col = mix(col, core_tint, core_mask);

	// Smoothly fade to alpha 0 at radius 1.0
	float boundary_fade = 1.0 - smoothstep(0.86, 1.0, r);
	float alpha = max(core_mask * 0.96, (ring_intensity * 0.85 + rim_intensity * 0.90 + tendril_intensity * 0.72) * outer_fade);
	alpha = clamp(alpha, 0.0, 1.0) * boundary_fade;

	COLOR = vec4(col, alpha * COLOR.a);
}
