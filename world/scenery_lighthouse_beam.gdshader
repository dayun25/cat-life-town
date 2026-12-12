shader_type canvas_item;
render_mode blend_add, unshaded;

// 轻量化海滨灯塔体积旋转光束着色器（2:1 等距投影双向柔羽光锥 + 灯室暖芯，绝无生硬几何边）
uniform vec4 beam_color : source_color = vec4(1.0, 0.84, 0.46, 0.42);
uniform vec4 core_color : source_color = vec4(1.0, 0.96, 0.80, 0.82);
uniform float intensity : hint_range(0.0, 1.2) = 1.0;
uniform float rot_speed : hint_range(0.05, 1.5) = 0.42;

void fragment() {
	// UV 映射到 [-1, 1]，中心 (0, 0) 精准对准灯塔玻璃灯室
	vec2 p = (UV - vec2(0.5)) * 2.0;
	// 还原 2:1 等距椭圆俯视比例，使旋转光束如同在海面上水平扫过
	vec2 iso_p = vec2(p.x, p.y * 1.75);
	float dist = length(iso_p);

	float angle = TIME * rot_speed;
	vec2 dir = vec2(cos(angle), sin(angle));

	// 双向对称光束：主束 1.0，背束 0.65，视觉柔和平衡
	float along = dot(iso_p, dir);
	float across = abs(dot(iso_p, vec2(-dir.y, dir.x)));

	float fwd = max(along, 0.0);
	float bwd = max(-along, 0.0);

	// 光锥随距离自然发散，高斯式柔羽边缘
	float cone_w_fwd = 0.055 + fwd * 0.25;
	float beam_fwd = exp(-pow(across / cone_w_fwd, 2.0) * 1.45)
		* smoothstep(0.02, 0.14, fwd)
		* (1.0 - smoothstep(0.32, 0.92, fwd));

	float cone_w_bwd = 0.055 + bwd * 0.23;
	float beam_bwd = exp(-pow(across / cone_w_bwd, 2.0) * 1.55)
		* smoothstep(0.02, 0.14, bwd)
		* (1.0 - smoothstep(0.24, 0.78, bwd)) * 0.62;

	float beam = beam_fwd + beam_bwd;

	// 柔化灯室暖芯微光
	float pulse = 0.94 + 0.06 * sin(TIME * 2.2);
	float core_inner = exp(-dot(p * vec2(8.5, 6.2), p * vec2(8.5, 6.2)));
	float core_halo = exp(-dot(p * vec2(3.6, 3.0), p * vec2(3.6, 3.0))) * 0.36;

	// 外圈边界保护，确保矩形四边完全衰减到 0
	float rect_mask = (1.0 - smoothstep(0.75, 0.98, abs(p.x))) * (1.0 - smoothstep(0.75, 0.98, abs(p.y)));

	vec3 col = beam_color.rgb * (beam * beam_color.a) + core_color.rgb * ((core_inner * 0.68 + core_halo) * core_color.a * pulse);
	float alpha = clamp((beam * beam_color.a + (core_inner * 0.75 + core_halo) * core_color.a) * rect_mask * intensity, 0.0, 0.85);

	// blend_add 下直接将强度预乘到 RGB 避免暗区残留
	COLOR = vec4(col * rect_mask * intensity, alpha);
}
