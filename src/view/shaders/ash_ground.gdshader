shader_type canvas_item;

uniform vec2 map_size = vec2(4000.0, 4000.0);
uniform float time_sec = 0.0;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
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

float fbm4(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += amp * value_noise(p);
		p = rot * p * 2.03 + vec2(13.7, 29.3);
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 world_pos = UV * map_size;

	// Post-collapse ash desert palette (#141619 -> #1F242B with subtle rust-mineral wash)
	vec3 col_deep = vec3(0.0784, 0.0863, 0.0980);
	vec3 col_mid = vec3(0.1020, 0.1137, 0.1333);
	vec3 col_crest = vec3(0.1216, 0.1412, 0.1686);
	vec3 col_rust_ash = vec3(0.1480, 0.1160, 0.1080);

	// Anisotropic wind-sculpted ash dunes
	vec2 wind_dir = normalize(vec2(0.92, 0.39));
	vec2 perp_dir = vec2(-wind_dir.y, wind_dir.x);
	float along_wind = dot(world_pos, wind_dir);
	float across_wind = dot(world_pos, perp_dir);

	float macro_elev = fbm4(world_pos * 0.00085 + vec2(4.2, -2.7));
	float dune_warp = fbm4(vec2(along_wind * 0.0014, across_wind * 0.0028));
	float dune_phase = across_wind * 0.0115 + dune_warp * 4.2 + macro_elev * 1.8;
	float dune_wave = sin(dune_phase) + 0.32 * sin(dune_phase * 2.0 + 0.65);
	float dune_crest = smoothstep(-0.85, 0.92, dune_wave);

	float dune_height = clamp(macro_elev * 0.52 + dune_crest * 0.48, 0.0, 1.0);
	vec3 col = mix(col_deep, col_mid, smoothstep(0.18, 0.62, dune_height));
	col = mix(col, col_crest, smoothstep(0.56, 0.94, dune_height));

	// Subtle oxidized iron/rust dust pockets in low desert basins
	float rust_pocket = smoothstep(0.58, 0.88, fbm4(world_pos * 0.0016 + vec2(19.1, 7.4)));
	col = mix(col, col_rust_ash, rust_pocket * 0.22 * (1.0 - dune_crest * 0.5));

	// Wind-blown micro-ripples and fine ash grit
	float ripple = value_noise(vec2(along_wind * 0.018, across_wind * 0.095));
	float grit = hash21(floor(world_pos * 0.38));
	col += vec3((ripple - 0.5) * 0.014 + (grit - 0.5) * 0.016);

	// Dark orbital impact craters (deterministic per 560px sector, kept clear of Outpost/Rift centers)
	float cell_size = 560.0;
	vec2 cell_id = floor(world_pos / cell_size);
	vec2 cell_local = (fract(world_pos / cell_size) - 0.5) * cell_size;
	float has_crater = step(0.42, hash21(cell_id + vec2(11.3, 5.7)));
	vec2 jitter = (hash22(cell_id + vec2(3.1, 17.9)) - 0.5) * (cell_size * 0.26);
	float crater_rad = mix(68.0, 152.0, hash21(cell_id + vec2(23.7, 9.2)));

	vec2 crater_center_world = (cell_id + 0.5) * cell_size + jitter;
	float clear_outpost = smoothstep(260.0, 380.0, length(crater_center_world - vec2(720.0, 2000.0)));
	float clear_rift = smoothstep(140.0, 240.0, length(crater_center_world - vec2(3220.0, 3050.0)));
	float crater_enable = has_crater * clear_outpost * clear_rift;

	float c_dist = length(cell_local - jitter);
	float c_warp = (value_noise(world_pos * 0.021) - 0.5) * 0.16;
	float r_norm = c_dist / max(crater_rad, 1.0) + c_warp;

	float crater_bowl = (1.0 - smoothstep(0.25, 0.88, r_norm)) * crater_enable;
	float crater_inner_step = (1.0 - smoothstep(0.08, 0.50, r_norm)) * crater_enable;
	float crater_rim = exp(-pow((r_norm - 0.96) / 0.13, 2.0)) * crater_enable;

	vec3 col_crater = vec3(0.0510, 0.0569, 0.0686);
	col = mix(col, col_crater, crater_bowl * 0.62 + crater_inner_step * 0.25);
	col += vec3(0.022, 0.025, 0.030) * crater_rim * (0.65 + 0.35 * dune_crest);

	// Faint ruined pre-collapse survey lines & understated #232933 sector grid ticks (~8% alpha)
	vec3 col_grid = vec3(0.1373, 0.1608, 0.2000);
	vec2 major_dist = abs(fract(world_pos / 400.0 + 0.5) - 0.5) * 400.0;
	float weather_mask = smoothstep(0.36, 0.72, value_noise(world_pos * 0.0042 + vec2(7.0, 3.0)));
	float line_x = 1.0 - smoothstep(0.8, 1.8, major_dist.x);
	float line_y = 1.0 - smoothstep(0.8, 1.8, major_dist.y);
	float dash_x = step(0.32, fract(world_pos.y * 0.025));
	float dash_y = step(0.32, fract(world_pos.x * 0.025));
	float survey_lines = max(line_x * dash_x, line_y * dash_y) * weather_mask;

	// Crisp sector intersection cross-ticks every 400px
	float tick_x = (1.0 - smoothstep(0.8, 1.9, major_dist.x)) * (1.0 - smoothstep(14.0, 18.0, major_dist.y));
	float tick_y = (1.0 - smoothstep(0.8, 1.9, major_dist.y)) * (1.0 - smoothstep(14.0, 18.0, major_dist.x));
	float major_ticks = max(tick_x, tick_y);

	// Very faint sub-sector ticks every 200px
	vec2 minor_dist = abs(fract(world_pos / 200.0 + 0.5) - 0.5) * 200.0;
	float sub_tick_x = (1.0 - smoothstep(0.6, 1.5, minor_dist.x)) * (1.0 - smoothstep(6.0, 9.0, minor_dist.y));
	float sub_tick_y = (1.0 - smoothstep(0.6, 1.5, minor_dist.y)) * (1.0 - smoothstep(6.0, 9.0, minor_dist.x));
	float minor_ticks = max(sub_tick_x, sub_tick_y);

	float grid_alpha = clamp(survey_lines * 0.055 + major_ticks * 0.085 + minor_ticks * 0.045, 0.0, 0.11);
	col = mix(col, col_grid, grid_alpha);

	// Faint drifting ash/dust wisps across the wastes
	vec2 wisp_uv1 = world_pos * 0.0022 - wind_dir * (time_sec * 16.0);
	vec2 wisp_uv2 = world_pos * 0.0049 - wind_dir * (time_sec * 27.0) + vec2(17.3, -9.1);
	float wisp_noise = fbm4(wisp_uv1) * 0.64 + value_noise(wisp_uv2) * 0.36;
	float wisp = smoothstep(0.52, 0.88, wisp_noise);
	vec3 col_wisp = vec3(0.165, 0.188, 0.224);
	col = mix(col, col_wisp, wisp * 0.14);

	// Dark map edge vignette
	vec2 edge_px = min(world_pos, map_size - world_pos);
	float edge_fade = smoothstep(0.0, 220.0, edge_px.x) * smoothstep(0.0, 220.0, edge_px.y);
	float corner_dist = length(UV - vec2(0.5)) * 1.41421356;
	float radial_vig = 1.0 - smoothstep(0.72, 1.25, corner_dist) * 0.32;
	vec3 col_edge = vec3(0.035, 0.043, 0.055);
	col = mix(col_edge, col * radial_vig, mix(0.28, 1.0, edge_fade));

	COLOR = vec4(col, COLOR.a);
}
