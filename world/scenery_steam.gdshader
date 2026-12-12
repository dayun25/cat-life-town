shader_type canvas_item;
render_mode blend_mix;

// 轻量化热泉蒸汽着色器：三团错相缓缓升腾并向四周柔化消散的水彩雾气，绝无矩形边缘
uniform vec4 steam_color : source_color = vec4(1.0, 0.99, 0.95, 0.34);
uniform float steam_intensity : hint_range(0.0, 1.2) = 1.0;
uniform float rise_speed : hint_range(0.1, 1.2) = 0.36;

float soft_puff(vec2 uv, float phase, float x_center, float sway_amp, float width_scale) {
	// life: 0 在泉面底部生成 -> 1 升至顶端淡出
	float life = fract(TIME * rise_speed + phase);
	float y_pos = mix(0.86, 0.14, life);
	float x_pos = x_center + sin(life * 5.2 + phase * 6.2831) * sway_amp;

	// 随升高逐渐舒展变宽
	vec2 d = (uv - vec2(x_pos, y_pos)) / vec2((0.17 + life * 0.15) * width_scale, 0.14 + life * 0.12);
	// 柔和扭曲让雾团更像自然水汽而非正圆
	d.x += sin(uv.y * 9.0 + TIME * 1.1 + phase * 9.0) * 0.12;
	float r2 = dot(d, d);
	float blob = exp(-r2 * 2.2);

	// 底部柔和涌现，顶部缓缓化散
	float fade_in = smoothstep(0.0, 0.22, life);
	float fade_out = 1.0 - smoothstep(0.55, 1.0, life);
	return blob * fade_in * fade_out;
}

void fragment() {
	vec2 uv = UV;

	// 4 组错相雾团（左、中、右与中心慢雾），流畅衔接无断档
	float p1 = soft_puff(uv, 0.00, 0.50, 0.055, 1.15);
	float p2 = soft_puff(uv, 0.33, 0.36, 0.045, 0.95);
	float p3 = soft_puff(uv, 0.66, 0.64, 0.050, 1.00);
	float p4 = soft_puff(uv, 0.18, 0.46, 0.040, 1.25) * 0.72;

	float mist = clamp(p1 + p2 + p3 + p4, 0.0, 1.0);

	// 椭圆边界保护罩，确保四个边缘永远完全透明（0 边界硬切）
	vec2 edge_d = (uv - vec2(0.5, 0.52)) * vec2(2.05, 2.05);
	float edge_mask = 1.0 - smoothstep(0.55, 0.98, length(edge_d));

	float alpha = mist * edge_mask * steam_color.a * steam_intensity;
	COLOR = vec4(steam_color.rgb, clamp(alpha, 0.0, 0.42));
}
