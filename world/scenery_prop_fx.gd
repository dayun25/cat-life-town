class_name SceneryPropFx
extends Node2D

## 局部地标景物动态表现节点（仅挂载于 5 个动态地标，零全图重绘、零输入拦截）
## 支持：
## - prop_fish_fountain     : 鱼口抛物线水珠、落水飞溅水花与等距涟漪
## - prop_hot_spring_source : 纯 Shader 柔雾热泉蒸汽 + 竹筒出水涟漪
## - prop_coastal_lighthouse: 纯 Shader 体积旋转灯塔光束（随昼夜平滑显隐）
## - prop_windmill_tower    : 风车轮轴旋转、3/4 透视柔风轨迹、铜管水流与小烟囱微烟
## - prop_sakura_shrine     : 樱花树冠局部飘落花瓣

const STEAM_SHADER := preload("res://world/scenery_steam.gdshader")
const LIGHTHOUSE_SHADER := preload("res://world/scenery_lighthouse_beam.gdshader")

const SUPPORTED_PROPS: Array[String] = [
	"prop_fish_fountain",
	"prop_hot_spring_source",
	"prop_coastal_lighthouse",
	"prop_windmill_tower",
	"prop_sakura_shrine",
]

var _prop_id: String = ""
var _scale_f: float = 0.5
var _bottom_y: float = 24.0
var _tex_size: Vector2 = Vector2(512.0, 512.0)

var _time_sec: float = 0.0
var _redraw_accum: float = 0.0
var _redraw_interval: float = 0.042 # ~24 FPS 局部绘本节奏，移动端极低 CPU 开销
var _needs_custom_draw: bool = false

# Shader 节点引用
var _beam_rect: ColorRect
var _beam_mat: ShaderMaterial
var _beam_intensity: float = 0.0
var _steam_rect: ColorRect
var _steam_mat: ShaderMaterial
var _last_steam_intensity: float = -1.0

# 预计算局部坐标点（由实际 512x512 手绘贴图像素映射）
var _p_mouth: Vector2 = Vector2.ZERO
var _p_splash: Vector2 = Vector2.ZERO
var _p_basin: Vector2 = Vector2.ZERO
var _p_hub: Vector2 = Vector2.ZERO
var _p_pipe_top: Vector2 = Vector2.ZERO
var _p_pipe_pool: Vector2 = Vector2.ZERO
var _p_chimney: Vector2 = Vector2.ZERO
var _p_sakura_origin: Vector2 = Vector2.ZERO


static func supports_prop(p_id: String) -> bool:
	return SUPPORTED_PROPS.has(p_id)


func setup(p_id: String, sprite_scale: float, bottom_offset_y: float, tex_size: Vector2 = Vector2(512.0, 512.0)) -> void:
	_release_shader_nodes(true)
	_prop_id = p_id
	_scale_f = sprite_scale
	_bottom_y = bottom_offset_y
	_tex_size = tex_size
	name = "SceneryPropFx"
	z_index = 2

	match _prop_id:
		"prop_fish_fountain":
			_p_mouth = _tex_to_local(182.0, 200.0)
			_p_splash = _tex_to_local(123.0, 330.0)
			_p_basin = _tex_to_local(256.0, 320.0)
			_needs_custom_draw = true
			_redraw_interval = 0.042

		"prop_hot_spring_source":
			_p_pipe_top = _tex_to_local(261.0, 260.0)
			_p_splash = _tex_to_local(261.0, 290.0)
			_setup_hot_spring_steam()
			_needs_custom_draw = true
			_redraw_interval = 0.05

		"prop_coastal_lighthouse":
			_setup_lighthouse_beam()
			_needs_custom_draw = false

		"prop_windmill_tower":
			_p_hub = _tex_to_local(198.0, 170.0)
			_p_pipe_top = _tex_to_local(323.0, 372.0)
			_p_pipe_pool = _tex_to_local(325.0, 404.0)
			_p_chimney = _tex_to_local(306.0, 96.0)
			_needs_custom_draw = true
			_redraw_interval = 0.042

		"prop_sakura_shrine":
			_p_sakura_origin = _tex_to_local(350.0, 235.0)
			_needs_custom_draw = true
			_redraw_interval = 0.05


func _exit_tree() -> void:
	_release_shader_nodes(false)


func _release_shader_nodes(free_children: bool) -> void:
	if _beam_rect != null and is_instance_valid(_beam_rect):
		_beam_rect.material = null
		if free_children:
			_beam_rect.queue_free()
	if _steam_rect != null and is_instance_valid(_steam_rect):
		_steam_rect.material = null
		if free_children:
			_steam_rect.queue_free()
	_beam_rect = null
	_beam_mat = null
	_steam_rect = null
	_steam_mat = null
	_last_steam_intensity = -1.0


func _tex_to_local(px: float, py: float) -> Vector2:
	return Vector2(
		(px - _tex_size.x * 0.5) * _scale_f,
		_bottom_y + (py - (_tex_size.y - 16.0)) * _scale_f
	)


func _setup_hot_spring_steam() -> void:
	_steam_mat = ShaderMaterial.new()
	_steam_mat.shader = STEAM_SHADER
	_steam_mat.set_shader_parameter("steam_color", Color(1.0, 0.99, 0.95, 0.34))
	_last_steam_intensity = 1.0
	_steam_mat.set_shader_parameter("steam_intensity", _last_steam_intensity)
	_steam_mat.set_shader_parameter("rise_speed", 0.36)

	var sz := Vector2(310.0 * _scale_f, 250.0 * _scale_f)
	var center: Vector2 = _tex_to_local(256.0, 235.0)
	_steam_rect = ColorRect.new()
	_steam_rect.name = "HotSpringSteamQuad"
	_steam_rect.color = Color.WHITE
	_steam_rect.material = _steam_mat
	_steam_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_steam_rect.position = center - sz * 0.5
	_steam_rect.size = sz
	add_child(_steam_rect)


func _setup_lighthouse_beam() -> void:
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = LIGHTHOUSE_SHADER
	_beam_mat.set_shader_parameter("beam_color", Color(1.0, 0.84, 0.46, 0.44))
	_beam_mat.set_shader_parameter("core_color", Color(1.0, 0.96, 0.82, 0.80))
	_beam_mat.set_shader_parameter("rot_speed", 0.44)

	var init_i: float = _compute_lighthouse_target_intensity()
	_beam_intensity = init_i
	_beam_mat.set_shader_parameter("intensity", _beam_intensity)

	var sz := Vector2(820.0 * _scale_f, 470.0 * _scale_f)
	var center: Vector2 = _tex_to_local(256.0, 131.0)
	_beam_rect = ColorRect.new()
	_beam_rect.name = "LighthouseBeamQuad"
	_beam_rect.color = Color.WHITE
	_beam_rect.material = _beam_mat
	_beam_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beam_rect.z_index = 4
	_beam_rect.position = center - sz * 0.5
	_beam_rect.size = sz
	_beam_rect.visible = _beam_intensity > 0.01
	add_child(_beam_rect)


func _compute_lighthouse_target_intensity() -> float:
	var parent_node := get_parent() as CanvasItem
	if parent_node != null and parent_node.modulate.a < 0.75:
		return 0.0
	if TimeWeatherManager == null:
		return 0.25
	var lamp_i: float = TimeWeatherManager.get_lamp_intensity()
	# 白天仅保留极微弱的暖玻璃光晕，傍晚优雅亮起，夜市完整扫射海面
	if lamp_i <= 0.01:
		return 0.12
	return clampf(0.18 + lamp_i * 0.82, 0.0, 1.0)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if MiniGameBridge != null and MiniGameBridge.is_in_minigame:
		return

	if _prop_id == "prop_coastal_lighthouse" and _beam_mat != null:
		var target_i: float = _compute_lighthouse_target_intensity()
		if absf(_beam_intensity - target_i) > 0.004:
			_beam_intensity = lerpf(_beam_intensity, target_i, clampf(delta * 2.2, 0.0, 1.0))
			if absf(_beam_intensity - target_i) <= 0.004:
				_beam_intensity = target_i
			_beam_mat.set_shader_parameter("intensity", _beam_intensity)
			if _beam_rect != null:
				_beam_rect.visible = _beam_intensity > 0.01
		return

	if _prop_id == "prop_hot_spring_source" and _steam_mat != null:
		var parent_ci := get_parent() as CanvasItem
		var unlocked_factor: float = 1.0 if (parent_ci == null or parent_ci.modulate.a >= 0.75) else 0.22
		if absf(unlocked_factor - _last_steam_intensity) > 0.004:
			_last_steam_intensity = unlocked_factor
			_steam_mat.set_shader_parameter("steam_intensity", unlocked_factor)
			if _steam_rect != null:
				_steam_rect.visible = unlocked_factor > 0.01

	if not _needs_custom_draw:
		return

	_time_sec += delta
	_redraw_accum += delta
	if _redraw_accum >= _redraw_interval:
		_redraw_accum = 0.0
		queue_redraw()


func _draw() -> void:
	if not _needs_custom_draw:
		return
	match _prop_id:
		"prop_fish_fountain":
			_draw_fountain_fx()
		"prop_hot_spring_source":
			_draw_hot_spring_water_fx()
		"prop_windmill_tower":
			_draw_windmill_fx()
		"prop_sakura_shrine":
			_draw_sakura_petals_fx()


func _draw_fountain_fx() -> void:
	var s: float = _scale_f
	# 1. 鱼口到落水点的抛物线水流控制点
	var ctrl := Vector2(
		lerpf(_p_mouth.x, _p_splash.x, 0.42) - 18.0 * s,
		minf(_p_mouth.y, _p_splash.y) - 16.0 * s
	)

	# 沿水流滑动的 6 颗透亮水珠（与手绘水柱叠合，呈现自然流动感）
	for i in range(6):
		var t: float = fposmod(_time_sec * 1.35 + float(i) / 6.0, 1.0)
		var inv: float = 1.0 - t
		var pt: Vector2 = inv * inv * _p_mouth + 2.0 * inv * t * ctrl + t * t * _p_splash
		var alpha: float = sin(t * PI) * 0.72
		var r: float = (2.6 + (1.0 - t) * 1.4) * s
		draw_circle(pt, r * 1.45, Color(0.82, 0.96, 1.0, alpha * 0.42))
		draw_circle(pt, r, Color(1.0, 1.0, 1.0, alpha))

	# 2. 落水点跃起的小水花飞沫（5 颗错相小水滴）
	for j in range(5):
		var life: float = fposmod(_time_sec * 1.85 + float(j) * 0.21, 1.0)
		var dir_x: float = (float(j) - 2.0) * 11.5 * s
		var hop_y: float = -sin(life * PI) * (16.0 + float(j % 2) * 7.0) * s
		var dp: Vector2 = _p_splash + Vector2(dir_x * life, hop_y)
		var da: float = (1.0 - life) * sin(life * PI) * 0.82
		draw_circle(dp, (2.4 - life * 0.8) * s, Color(0.95, 0.99, 1.0, da))

	# 3. 落水点与池面扩散的 2 圈等距椭圆涟漪
	for k in range(2):
		var r_life: float = fposmod(_time_sec * 0.85 + float(k) * 0.5, 1.0)
		var rx: float = (10.0 + r_life * 34.0) * s
		var ra: float = (1.0 - r_life) * 0.46
		draw_set_transform(_p_splash + Vector2(2.0 * s, 2.0 * s), 0.0, Vector2(1.0, 0.46))
		draw_arc(Vector2.ZERO, rx, 0.0, TAU, 24, Color(0.96, 0.99, 1.0, ra), 1.5, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 4. 池面柔和浮光点缀（避免单调）
	var g1: float = 0.30 + 0.35 * sin(_time_sec * 2.4)
	var g2: float = 0.25 + 0.35 * sin(_time_sec * 2.0 + 1.9)
	draw_line(
		_p_basin + Vector2(-18.0 * s, -4.0 * s),
		_p_basin + Vector2(4.0 * s, -4.0 * s),
		Color(1.0, 1.0, 1.0, g1 * 0.55), 1.6, true
	)
	draw_line(
		_p_basin + Vector2(22.0 * s, -12.0 * s),
		_p_basin + Vector2(40.0 * s, -12.0 * s),
		Color(1.0, 1.0, 1.0, g2 * 0.50), 1.5, true
	)


func _draw_hot_spring_water_fx() -> void:
	var s: float = _scale_f
	# 竹筒泉口落下水珠
	for i in range(3):
		var t: float = fposmod(_time_sec * 1.5 + float(i) / 3.0, 1.0)
		var pt: Vector2 = _p_pipe_top.lerp(_p_splash, t) + Vector2(sin(t * PI) * 2.0 * s, 0.0)
		var a: float = sin(t * PI) * 0.65
		draw_circle(pt, 2.6 * s, Color(0.92, 1.0, 0.99, a))

	# 泉面扩散柔涟漪
	for k in range(2):
		var r_life: float = fposmod(_time_sec * 0.65 + float(k) * 0.5, 1.0)
		var rx: float = (8.0 + r_life * 32.0) * s
		var ra: float = (1.0 - r_life) * 0.36
		draw_set_transform(_p_splash, 0.0, Vector2(1.0, 0.48))
		draw_arc(Vector2.ZERO, rx, 0.0, TAU, 22, Color(0.92, 1.0, 0.98, ra), 1.5, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_windmill_fx() -> void:
	var s: float = _scale_f
	var spin: float = _time_sec * 1.15

	# 1. 3/4 透视柔风旋转轨迹（贴合手绘风车叶片圆盘平面，清晰传达风车运转而不与静态叶片重影打架）
	draw_set_transform(_p_hub, -0.26, Vector2(0.84, 1.0))
	for i in range(4):
		var base_ang: float = spin + float(i) * (PI * 0.5)
		var arc_r: float = (98.0 + float(i % 2) * 16.0) * s
		# 柔和双层拖尾弧线，模拟轻风扫过帆布扇叶的动势
		draw_arc(Vector2.ZERO, arc_r, base_ang - 0.58, base_ang, 12, Color(1.0, 0.98, 0.91, 0.24), 2.8 * s, true)
		draw_arc(Vector2.ZERO, arc_r - 14.0 * s, base_ang - 0.38, base_ang - 0.04, 10, Color(1.0, 0.97, 0.88, 0.16), 2.0 * s, true)

	# 2. 中心木质轮毂旋钮与黄铜铆钉（随 spin 真实转动，近看细节极佳）
	var hub_r: float = 14.0 * s
	draw_circle(Vector2.ZERO, hub_r, Color("#6F4B2E", 0.88))
	draw_arc(Vector2.ZERO, hub_r, 0.0, TAU, 16, Color("#3E2818", 0.72), 1.6, true)
	for j in range(4):
		var a: float = spin + float(j) * (PI * 0.5)
		var p_in := Vector2(cos(a), sin(a)) * (3.5 * s)
		var p_out := Vector2(cos(a), sin(a)) * (hub_r - 2.5 * s)
		draw_line(p_in, p_out, Color("#E7C68B", 0.85), 2.2 * s, true)
	draw_circle(Vector2.ZERO, 4.2 * s, Color("#F4D79A", 0.95))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 3. 铜管落水木槽水流与水花涟漪
	for w in range(3):
		var wt: float = fposmod(_time_sec * 1.9 + float(w) / 3.0, 1.0)
		var wp: Vector2 = _p_pipe_top.lerp(_p_pipe_pool, wt)
		draw_circle(wp, 2.3 * s, Color(0.92, 0.99, 1.0, sin(wt * PI) * 0.72))
	var pool_life: float = fposmod(_time_sec * 1.15, 1.0)
	draw_set_transform(_p_pipe_pool, 0.0, Vector2(1.0, 0.45))
	draw_arc(Vector2.ZERO, (5.0 + pool_life * 14.0) * s, 0.0, TAU, 16, Color(0.95, 0.99, 1.0, (1.0 - pool_life) * 0.48), 1.4, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 4. 屋顶小烟囱极轻柔暖烟（3 团慢漂小圆雾）
	for sm in range(3):
		var sl: float = fposmod(_time_sec * 0.34 + float(sm) / 3.0, 1.0)
		var sp := _p_chimney + Vector2(sin(sl * 4.0 + float(sm)) * 7.0 * s + sl * 12.0 * s, -sl * 42.0 * s)
		var sr: float = (4.0 + sl * 8.5) * s
		var sa: float = sin(sl * PI) * (1.0 - sl * 0.4) * 0.24
		draw_circle(sp, sr, Color(1.0, 0.98, 0.94, sa))


func _draw_sakura_petals_fx() -> void:
	var s: float = _scale_f
	for i in range(6):
		var life: float = fposmod(_time_sec * 0.26 + float(i) * 0.167, 1.0)
		var start_off := Vector2((float(i % 3) - 1.0) * 34.0 * s, (float(i / 3) - 0.5) * 26.0 * s)
		var sway_x: float = sin(life * 5.2 + float(i) * 1.7) * 18.0 * s - life * 24.0 * s
		var drop_y: float = life * 92.0 * s
		var pos: Vector2 = _p_sakura_origin + start_off + Vector2(sway_x, drop_y)
		var alpha: float = sin(life * PI) * 0.78
		var rot: float = _time_sec * 1.4 + float(i) * 1.1
		draw_set_transform(pos, rot, Vector2(1.0, 0.62))
		draw_circle(Vector2.ZERO, 3.6 * s, Color(1.0, 0.76, 0.85, alpha))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
