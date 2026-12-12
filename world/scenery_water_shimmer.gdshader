shader_type canvas_item;
render_mode blend_mix;

// 轻量化手绘水面流光着色器（移动端友好：零贴图采样、纯解析波形、单 DrawCall）
// UV 为世界坐标 / 128.0，确保跨菱形网格完全无缝衔接
// COLOR.r: 0.0 海湾水面 / 0.5 东溪流水 / 1.0 西侧热泉溪
// COLOR.g: 振幅权重（靠岸较轻、开阔水面更舒展）
// COLOR.b: 1.0 表示沿溪流方向缓慢流动

uniform vec4 shimmer_color : source_color = vec4(0.95, 0.99, 1.0, 0.28);
uniform vec4 glint_color : source_color = vec4(1.0, 0.98, 0.90, 0.42);
uniform vec4 hot_tint : source_color = vec4(0.88, 1.0, 0.97, 0.30);
uniform float anim_speed : hint_range(0.1, 2.0) = 0.85;
uniform float shimmer_strength : hint_range(0.0, 1.5) = 1.0;
uniform float zoom_factor : hint_range(0.2, 2.0) = 1.0;

void fragment() {
	vec2 p = UV;
	float water_kind = COLOR.r;
	// 岸线/栈道/桥体边缘顶点权重为 0，经 smoothstep 确保岸壁与白沫带完全不被遮挡
	float shore_weight = smoothstep(0.14, 0.86, COLOR.g);
	float is_stream = COLOR.b;
	float t = TIME * anim_speed;

	// 溪流沿等距斜向缓缓流动；海湾轻柔左右荡漾
	vec2 flow_uv = p;
	if (is_stream > 0.5) {
		flow_uv += vec2(t * 0.18, -t * 0.34);
	} else {
		flow_uv += vec2(sin(t * 0.22 + p.y * 1.1) * 0.10 + t * 0.05, t * 0.03);
	}

	// 三组轻量化解析正弦波叠加，构成绘本风格的横向水彩波纹与微光斑
	float w1 = sin(flow_uv.x * 3.1 + flow_uv.y * 6.8 - t * 1.15);
	float w2 = sin(flow_uv.x * 5.7 - flow_uv.y * 4.3 + t * 0.88 + 1.4);
	float w3 = cos(flow_uv.x * 2.2 + flow_uv.y * 10.5 - t * 1.42 + 0.7);

	float wave_mix = w1 * 0.48 + w2 * 0.32 + w3 * 0.20;

	// 柔和横向绘本流光带（克制不刺眼）
	float band = smoothstep(0.32, 0.82, wave_mix);
	// 随缓慢波谷切出断续的手绘笔触感，避免机械长直条纹
	float stroke_break = 0.55 + 0.45 * sin(flow_uv.x * 2.4 - flow_uv.y * 1.9 + t * 0.55);
	float ribbon = band * stroke_break;

	// 细碎波峰碎光点（远景缩放时平滑衰减高频碎光，避免竖屏缩远产生像素闪烁）
	float far_glint_fade = smoothstep(0.32, 0.78, zoom_factor);
	float zoom_strength = mix(0.82, 1.0, smoothstep(0.38, 0.75, zoom_factor));
	float glint_field = sin(flow_uv.x * 9.4 + flow_uv.y * 11.2 - t * 1.9) * cos(flow_uv.x * 6.3 - flow_uv.y * 8.1 + t * 1.35);
	float glint = smoothstep(0.68, 0.94, glint_field) * smoothstep(0.15, 0.75, wave_mix) * far_glint_fade;

	// 热泉溪叠加一层极柔的温润雾面光泽
	float hot_factor = smoothstep(0.70, 0.95, water_kind);
	float hot_mist = hot_factor * (0.5 + 0.5 * sin(p.x * 2.6 + p.y * 3.2 - t * 0.65)) * 0.14;

	vec3 base_col = mix(shimmer_color.rgb, hot_tint.rgb, hot_factor * 0.75);
	float base_alpha = (ribbon * shimmer_color.a + hot_mist) * shore_weight;
	float glint_alpha = glint * glint_color.a * shore_weight;

	vec3 final_rgb = mix(base_col, glint_color.rgb, clamp(glint * 1.2, 0.0, 1.0));
	float final_alpha = clamp((base_alpha + glint_alpha) * shimmer_strength * zoom_strength, 0.0, 0.52);

	COLOR = vec4(final_rgb, final_alpha);
}
