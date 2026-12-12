shader_type canvas_item;

// 在同一世界坐标系采样纸纹，跨分块和缩放时不出现接缝或随屏漂移。
uniform sampler2D pigment : repeat_enable, filter_linear_mipmap;
varying vec2 town_point;

void vertex() {
	town_point = VERTEX;
}

void fragment() {
	vec2 p = town_point * vec2(1.0, 1.72);
	float wash = texture(pigment, p / 1810.0).r - 0.5;
	float grain = texture(pigment, p / 203.0).r - 0.5;
	COLOR.rgb += vec3(0.13, 0.095, 0.058) * wash + vec3(0.065) * grain;
}
