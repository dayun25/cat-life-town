extends Node

## 小镇昼夜真实 2D 光照、暖黄路灯/店窗 PointLight2D、地面光斑、萤火虫与动态天气粒子层
## - CanvasModulate 平滑过渡四时段暖绘本调色（清晨柔金 / 午后暖阳 / 傍晚橘霞 / 夜市星蓝，绝不影响 HUD/Minigame）
## - 真实 PointLight2D（BLEND_MODE_ADD）在傍晚与夜市照亮暗下来的草坪、石板路、建筑门廊与散步小猫
## - Unshaded 加法光晕层绘制灯头暖芯、地面等距光斑与夜晚漂浮萤火虫
## - HUD 底层（index 0，mouse_filter = IGNORE）绘制斜雨丝、樱花花瓣与轻柔夜空星点暗角

const TINT_LERP_SPEED: float = 1.8
const LAMP_FADE_SPEED: float = 1.6

var _world_target: Node2D
var _hud_layer: CanvasLayer
var _fallback_weather_layer: CanvasLayer
var _canvas_modulate: CanvasModulate
var _point_lights_root: Node2D
var _point_lights: Array[Dictionary] = [] # { "node": PointLight2D, "base_energy": float, "phase": float }
var _light_texture: GradientTexture2D
var _glow_layer: _LanternGlowLayer
var _weather_ctrl: _WeatherParticleControl

var _target_tint: Color = Color.WHITE
var _target_lamp_intensity: float = 0.0
var _current_lamp_intensity: float = 0.0
var _flicker_time: float = 0.0
var _auto_discover: bool = true
var _lights_dirty: bool = false
var _signals_connected: bool = false
var _ysort_ref: Node = null


func setup(world_target: Node2D, hud_layer: CanvasLayer = null, light_positions: Array = []) -> void:
	_cleanup_spawned_nodes()
	_world_target = world_target
	_hud_layer = hud_layer

	if _light_texture == null:
		_light_texture = _build_radial_light_texture()

	_target_tint = TimeWeatherManager.get_phase_tint()
	_target_lamp_intensity = TimeWeatherManager.get_lamp_intensity()
	_current_lamp_intensity = _target_lamp_intensity

	if _world_target != null and is_instance_valid(_world_target):
		# 1. 全局世界调色（仅作用于根画布层 IsoGround & YSortObjects，不影响 HUD/Overlay/MinigameLayer）
		_canvas_modulate = CanvasModulate.new()
		_canvas_modulate.name = "AtmosphereCanvasModulate"
		_canvas_modulate.color = _target_tint
		_world_target.add_child(_canvas_modulate)

		# 2. 真实 Godot 2D 点光源容器（在暗蓝夜晚照亮地面、小猫与店面）
		_point_lights_root = Node2D.new()
		_point_lights_root.name = "AtmospherePointLights"
		_world_target.add_child(_point_lights_root)

		# 3. 世界空间暖金加法光晕、地面光斑与夜晚萤火虫层（UNSHADED 保证灯芯璀璨不被压暗）
		_glow_layer = _LanternGlowLayer.new()
		_glow_layer.name = "AtmosphereLanternGlowLayer"
		_glow_layer.z_index = 25
		var add_mat := CanvasItemMaterial.new()
		add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		add_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_glow_layer.material = add_mat
		_world_target.add_child(_glow_layer)
		_glow_layer.set_intensity(_current_lamp_intensity, true)

	# 4. 屏幕空间轻量天气粒子与夜空星点暗角层（置于 HUD 最底层，完全不截获点击）
	_weather_ctrl = _WeatherParticleControl.new()
	_weather_ctrl.name = "AtmosphereWeatherParticles"
	_weather_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_weather_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather_ctrl.z_index = -10
	_weather_ctrl.set_weather(TimeWeatherManager.current_weather, true)
	_weather_ctrl.set_phase(TimeWeatherManager.current_phase_id, true)

	if _hud_layer != null and is_instance_valid(_hud_layer):
		_hud_layer.add_child(_weather_ctrl)
		_hud_layer.move_child(_weather_ctrl, 0)
	else:
		_fallback_weather_layer = CanvasLayer.new()
		_fallback_weather_layer.name = "AtmosphereWeatherLayer"
		_fallback_weather_layer.layer = 0
		if _world_target != null and is_instance_valid(_world_target):
			_world_target.add_child(_fallback_weather_layer)
		else:
			add_child(_fallback_weather_layer)
		_fallback_weather_layer.add_child(_weather_ctrl)

	if not light_positions.is_empty():
		set_light_positions(light_positions)
	else:
		_auto_discover = true
		_bind_ysort_watcher()
		refresh_world_lights()

	_connect_time_weather_signals()


func _ready() -> void:
	_connect_time_weather_signals()


func _exit_tree() -> void:
	if _signals_connected:
		if TimeWeatherManager.phase_changed.is_connected(_on_phase_changed):
			TimeWeatherManager.phase_changed.disconnect(_on_phase_changed)
		if TimeWeatherManager.weather_changed.is_connected(_on_weather_changed):
			TimeWeatherManager.weather_changed.disconnect(_on_weather_changed)
		_signals_connected = false
	_unbind_ysort_watcher()
	_cleanup_spawned_nodes()


func _process(delta: float) -> void:
	if _lights_dirty and _auto_discover:
		_lights_dirty = false
		refresh_world_lights()

	if _canvas_modulate != null and is_instance_valid(_canvas_modulate):
		_canvas_modulate.color = _canvas_modulate.color.lerp(_target_tint, clampf(delta * TINT_LERP_SPEED, 0.0, 1.0))

	var target_i: float = _target_lamp_intensity if TimeWeatherManager.is_lamps_lit() else 0.0
	_current_lamp_intensity = lerpf(_current_lamp_intensity, target_i, clampf(delta * LAMP_FADE_SPEED, 0.0, 1.0))
	if absf(_current_lamp_intensity - target_i) < 0.004:
		_current_lamp_intensity = target_i

	_flicker_time += delta
	_update_point_lights()

	if _glow_layer != null and is_instance_valid(_glow_layer):
		_glow_layer.set_intensity(_current_lamp_intensity, false)
		if _current_lamp_intensity > 0.005:
			_glow_layer.step_shimmer(delta)

	if _weather_ctrl != null and is_instance_valid(_weather_ctrl):
		var in_minigame: bool = MiniGameBridge != null and MiniGameBridge.is_in_minigame
		_weather_ctrl.visible = not in_minigame


## 手动指定路灯/店铺的发光世界坐标（关闭自动发现）
func set_light_positions(positions: Array) -> void:
	_auto_discover = false
	_unbind_ysort_watcher()
	var sources: Array[Dictionary] = []
	for raw_pos in positions:
		if not (raw_pos is Vector2):
			continue
		var pos: Vector2 = raw_pos as Vector2
		sources.append({
			"kind": "lamp",
			"pos": pos + Vector2(0.0, -96.0),
			"ground_pos": pos + Vector2(0.0, 4.0),
			"radius": 92.0,
			"light_scale": 2.4,
			"light_energy": 1.45,
			"light_color": Color("#FFCE70"),
			"warmth": 1.0,
			"phase": pos.x * 0.013 + pos.y * 0.019,
		})
	_apply_light_sources(sources)


## 分别指定路灯与店铺坐标，以呈现差异化暖光半径
func set_lamp_and_shop_positions(lamp_positions: Array, shop_positions: Array) -> void:
	_auto_discover = false
	_unbind_ysort_watcher()
	var sources: Array[Dictionary] = []
	for raw_pos in lamp_positions:
		if not (raw_pos is Vector2):
			continue
		var pos: Vector2 = raw_pos as Vector2
		sources.append({
			"kind": "lamp",
			"pos": pos + Vector2(0.0, -106.0),
			"ground_pos": pos + Vector2(0.0, 6.0),
			"radius": 88.0,
			"light_scale": 2.55,
			"light_energy": 1.55,
			"light_color": Color("#FFD176"),
			"warmth": 1.0,
			"phase": pos.x * 0.017 + pos.y * 0.011,
		})
	for raw_pos in shop_positions:
		if not (raw_pos is Vector2):
			continue
		var pos: Vector2 = raw_pos as Vector2
		sources.append({
			"kind": "shop",
			"pos": pos + Vector2(0.0, -68.0),
			"ground_pos": pos + Vector2(0.0, 14.0),
			"radius": 124.0,
			"light_scale": 3.15,
			"light_energy": 1.25,
			"light_color": Color("#FFB964"),
			"warmth": 0.92,
			"phase": pos.x * 0.011 + pos.y * 0.023,
		})
	_apply_light_sources(sources)


## 动态追加单个暖光点（例如新摆下店铺或灯饰时）
func add_light_source(world_pos: Vector2, radius: float = 92.0, offset: Vector2 = Vector2(0.0, -76.0)) -> void:
	var src := {
		"kind": "lamp",
		"pos": world_pos + offset,
		"ground_pos": world_pos + Vector2(0.0, 6.0),
		"radius": radius,
		"light_scale": 2.4,
		"light_energy": 1.4,
		"light_color": Color("#FFCE70"),
		"warmth": 1.0,
		"phase": world_pos.x * 0.015 + world_pos.y * 0.017,
	}
	if _glow_layer != null and is_instance_valid(_glow_layer):
		_glow_layer.add_source(src)
	_spawn_point_light_for_source(src)
	_update_point_lights()


func clear_light_sources() -> void:
	_apply_light_sources([])


## 自动扫描 TownWorld/YSortObjects 中的复古路灯、中央喷泉与所有店铺/住宅建筑坐标
func refresh_world_lights() -> void:
	if _world_target == null or not is_instance_valid(_world_target):
		return
	var ysort: Node = _world_target.get_node_or_null("YSortObjects")
	if ysort == null:
		return

	var sources: Array[Dictionary] = []
	for child in ysort.get_children():
		if not (child is Node2D):
			continue
		var node2d: Node2D = child as Node2D
		var prop_val: Variant = node2d.get("prop_id")
		if typeof(prop_val) == TYPE_STRING:
			var pid: String = str(prop_val)
			if pid == "prop_street_lamp":
				sources.append({
					"kind": "lamp",
					"pos": node2d.position + Vector2(0.0, -108.0),
					"ground_pos": node2d.position + Vector2(0.0, 6.0),
					"radius": 90.0,
					"light_scale": 2.65,
					"light_energy": 1.55,
					"light_color": Color("#FFD37A"),
					"warmth": 1.0,
					"phase": node2d.position.x * 0.017 + node2d.position.y * 0.013,
				})
				continue
			elif pid == "prop_fish_fountain":
				sources.append({
					"kind": "fountain",
					"pos": node2d.position + Vector2(0.0, -34.0),
					"ground_pos": node2d.position + Vector2(0.0, 4.0),
					"radius": 96.0,
					"light_scale": 2.15,
					"light_energy": 0.90,
					"light_color": Color("#94DCFF"),
					"warmth": 0.78,
					"phase": node2d.position.x * 0.019 + node2d.position.y * 0.011,
				})
				continue

		var data_val: Variant = node2d.get("data")
		if data_val is BuildingData:
			var b_data: BuildingData = data_val as BuildingData
			if b_data.category != "decor":
				sources.append({
					"kind": "shop",
					"pos": node2d.position + Vector2(0.0, -68.0),
					"ground_pos": node2d.position + Vector2(0.0, 14.0),
					"radius": 128.0,
					"light_scale": 3.25,
					"light_energy": 1.28,
					"light_color": Color("#FFBC66"),
					"warmth": 0.92,
					"phase": node2d.position.x * 0.011 + node2d.position.y * 0.019,
				})
	_apply_light_sources(sources)


func get_active_light_count() -> int:
	if _glow_layer == null or not is_instance_valid(_glow_layer):
		return 0
	return _glow_layer.get_source_count()


func get_point_light_count() -> int:
	return _point_lights.size()


func get_canvas_modulate() -> CanvasModulate:
	return _canvas_modulate


func get_weather_control() -> Control:
	return _weather_ctrl


func _apply_light_sources(sources: Array[Dictionary]) -> void:
	if _glow_layer != null and is_instance_valid(_glow_layer):
		_glow_layer.set_sources(sources)
	_rebuild_point_lights(sources)


func _rebuild_point_lights(sources: Array[Dictionary]) -> void:
	for entry in _point_lights:
		var node: PointLight2D = entry.get("node") as PointLight2D
		if node != null and is_instance_valid(node):
			node.queue_free()
	_point_lights.clear()

	if _point_lights_root == null or not is_instance_valid(_point_lights_root):
		return
	for src in sources:
		_spawn_point_light_for_source(src)
	_update_point_lights()


func _spawn_point_light_for_source(src: Dictionary) -> void:
	if _point_lights_root == null or not is_instance_valid(_point_lights_root):
		return
	var light := PointLight2D.new()
	light.texture = _light_texture
	light.blend_mode = Light2D.BLEND_MODE_ADD
	light.position = src.get("pos", Vector2.ZERO) as Vector2
	light.color = src.get("light_color", Color("#FFD176")) as Color
	light.texture_scale = float(src.get("light_scale", 2.5))
	light.energy = 0.0
	light.visible = false
	_point_lights_root.add_child(light)
	_point_lights.append({
		"node": light,
		"base_energy": float(src.get("light_energy", 1.35)),
		"phase": float(src.get("phase", 0.0)),
	})


func _update_point_lights() -> void:
	var lit: bool = _current_lamp_intensity > 0.005
	for entry in _point_lights:
		var light: PointLight2D = entry.get("node") as PointLight2D
		if light == null or not is_instance_valid(light):
			continue
		light.visible = lit
		if lit:
			var base_e: float = float(entry.get("base_energy", 1.35))
			var ph: float = float(entry.get("phase", 0.0))
			var shimmer: float = 0.94 + 0.06 * sin(_flicker_time * 2.7 + ph)
			light.energy = base_e * _current_lamp_intensity * shimmer
		else:
			light.energy = 0.0


func _build_radial_light_texture() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.58, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 0.96, 0.88, 0.78),
		Color(1.0, 0.86, 0.66, 0.26),
		Color(1.0, 0.78, 0.52, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 256
	tex.height = 256
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	return tex


func _connect_time_weather_signals() -> void:
	if _signals_connected:
		return
	if not TimeWeatherManager.phase_changed.is_connected(_on_phase_changed):
		TimeWeatherManager.phase_changed.connect(_on_phase_changed)
	if not TimeWeatherManager.weather_changed.is_connected(_on_weather_changed):
		TimeWeatherManager.weather_changed.connect(_on_weather_changed)
	_signals_connected = true


func _bind_ysort_watcher() -> void:
	_unbind_ysort_watcher()
	if _world_target == null or not is_instance_valid(_world_target):
		return
	var ysort: Node = _world_target.get_node_or_null("YSortObjects")
	if ysort == null:
		return
	_ysort_ref = ysort
	if not _ysort_ref.child_entered_tree.is_connected(_on_ysort_changed):
		_ysort_ref.child_entered_tree.connect(_on_ysort_changed)
	if not _ysort_ref.child_exiting_tree.is_connected(_on_ysort_changed):
		_ysort_ref.child_exiting_tree.connect(_on_ysort_changed)


func _unbind_ysort_watcher() -> void:
	if _ysort_ref != null and is_instance_valid(_ysort_ref):
		if _ysort_ref.child_entered_tree.is_connected(_on_ysort_changed):
			_ysort_ref.child_entered_tree.disconnect(_on_ysort_changed)
		if _ysort_ref.child_exiting_tree.is_connected(_on_ysort_changed):
			_ysort_ref.child_exiting_tree.disconnect(_on_ysort_changed)
	_ysort_ref = null


func _on_ysort_changed(_node: Node) -> void:
	_lights_dirty = true


func _on_phase_changed(phase_id: String, _display_name: String, tint: Color) -> void:
	_target_tint = tint
	_target_lamp_intensity = TimeWeatherManager.get_lamp_intensity()
	if _weather_ctrl != null and is_instance_valid(_weather_ctrl):
		_weather_ctrl.set_phase(phase_id, false)


func _on_weather_changed(weather_id: String, _display_name: String) -> void:
	if _weather_ctrl != null and is_instance_valid(_weather_ctrl):
		_weather_ctrl.set_weather(weather_id, false)


func _cleanup_spawned_nodes() -> void:
	if _canvas_modulate != null and is_instance_valid(_canvas_modulate):
		_canvas_modulate.queue_free()
	_canvas_modulate = null

	if _point_lights_root != null and is_instance_valid(_point_lights_root):
		_point_lights_root.queue_free()
	_point_lights_root = null
	_point_lights.clear()

	if _glow_layer != null and is_instance_valid(_glow_layer):
		_glow_layer.queue_free()
	_glow_layer = null

	if _weather_ctrl != null and is_instance_valid(_weather_ctrl):
		_weather_ctrl.queue_free()
	_weather_ctrl = null

	if _fallback_weather_layer != null and is_instance_valid(_fallback_weather_layer):
		_fallback_weather_layer.queue_free()
	_fallback_weather_layer = null


## 世界坐标暖金加法灯芯光晕、等距地面光斑与夜晚漂浮萤火虫绘制节点
class _LanternGlowLayer extends Node2D:
	const FIREFLY_COUNT: int = 28

	var _sources: Array[Dictionary] = []
	var _fireflies: Array[Dictionary] = []
	var _intensity: float = 0.0
	var _time_sec: float = 0.0

	func _ready() -> void:
		_init_fireflies()

	func _init_fireflies() -> void:
		_fireflies.clear()
		var center: Vector2 = IsoGrid.grid_to_world(Vector2i(6, 7))
		for i in range(FIREFLY_COUNT):
			var angle: float = (float(i) / float(FIREFLY_COUNT)) * TAU + randf_range(-0.2, 0.2)
			var dist: float = randf_range(160.0, 920.0)
			_fireflies.append({
				"base": center + Vector2(cos(angle) * dist, sin(angle) * dist * 0.58),
				"amp_x": randf_range(16.0, 42.0),
				"amp_y": randf_range(10.0, 28.0),
				"freq": randf_range(0.45, 1.15),
				"blink_freq": randf_range(1.6, 3.2),
				"phase": randf_range(0.0, TAU),
				"radius": randf_range(3.2, 5.6),
			})

	func set_sources(sources: Array[Dictionary]) -> void:
		_sources = sources
		queue_redraw()

	func add_source(source: Dictionary) -> void:
		_sources.append(source)
		queue_redraw()

	func get_source_count() -> int:
		return _sources.size()

	func set_intensity(val: float, force: bool = false) -> void:
		var clamped: float = clampf(val, 0.0, 1.0)
		if force or absf(_intensity - clamped) > 0.002:
			_intensity = clamped
			visible = _intensity > 0.004
			queue_redraw()

	func step_shimmer(delta: float) -> void:
		_time_sec += delta
		queue_redraw()

	func _draw() -> void:
		if _intensity <= 0.004:
			return
		for src in _sources:
			var kind: String = str(src.get("kind", "lamp"))
			var pos: Vector2 = src["pos"] as Vector2
			var gpos: Vector2 = src.get("ground_pos", pos + Vector2(0.0, 88.0)) as Vector2
			var base_r: float = float(src.get("radius", 90.0))
			var warmth: float = float(src.get("warmth", 1.0))
			var ph: float = float(src.get("phase", 0.0))
			var breath: float = 1.0 + sin(_time_sec * 2.3 + ph) * 0.075
			var r: float = base_r * breath
			var a: float = _intensity * warmth

			if kind == "fountain":
				# 中央鱼形喷泉：柔和月光水波辉光
				draw_set_transform(gpos, 0.0, Vector2(1.55, 0.78))
				draw_circle(Vector2.ZERO, r * 0.72, Color(0.55, 0.86, 1.0, 0.14 * a))
				draw_circle(Vector2.ZERO, r * 0.42, Color(0.76, 0.94, 1.0, 0.22 * a))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				continue

			# 1. 地面等距暖光投射池（贴合 2.5D 石板路与草坪透视）
			draw_set_transform(gpos, 0.0, Vector2(1.65, 0.82))
			draw_circle(Vector2.ZERO, r * 0.85, Color(1.0, 0.68, 0.26, 0.14 * a))
			draw_circle(Vector2.ZERO, r * 0.50, Color(1.0, 0.80, 0.42, 0.20 * a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

			# 2. 灯头 / 店窗璀璨多层暖光辉光
			draw_circle(pos, r, Color(1.0, 0.68, 0.24, 0.14 * a))
			draw_circle(pos, r * 0.65, Color(1.0, 0.78, 0.38, 0.24 * a))
			draw_circle(pos, r * 0.34, Color(1.0, 0.90, 0.62, 0.40 * a))
			if kind == "lamp":
				# 复古路灯明亮灯芯 + 轻柔星芒
				draw_circle(pos, r * 0.14, Color(1.0, 0.98, 0.86, 0.72 * a))
				var ray: float = r * 0.30
				draw_line(pos + Vector2(-ray, 0.0), pos + Vector2(ray, 0.0), Color(1.0, 0.95, 0.76, 0.34 * a), 2.2, true)
				draw_line(pos + Vector2(0.0, -ray), pos + Vector2(0.0, ray), Color(1.0, 0.95, 0.76, 0.34 * a), 2.2, true)
			else:
				draw_circle(pos, r * 0.16, Color(1.0, 0.95, 0.78, 0.44 * a))

		# 3. 傍晚/夜市草坪与树荫间的金色萤火虫
		for ff in _fireflies:
			var base: Vector2 = ff["base"] as Vector2
			var ph: float = float(ff["phase"])
			var freq: float = float(ff["freq"])
			var blink: float = 0.25 + 0.75 * pow(0.5 + 0.5 * sin(_time_sec * float(ff["blink_freq"]) + ph), 2.0)
			var fpos := base + Vector2(
				sin(_time_sec * freq + ph) * float(ff["amp_x"]),
				cos(_time_sec * freq * 0.85 + ph * 1.3) * float(ff["amp_y"])
			)
			var fr: float = float(ff["radius"])
			var fa: float = _intensity * blink
			draw_circle(fpos, fr * 3.4, Color(1.0, 0.86, 0.36, 0.16 * fa))
			draw_circle(fpos, fr * 1.6, Color(1.0, 0.94, 0.58, 0.42 * fa))
			draw_circle(fpos, fr * 0.72, Color(1.0, 1.0, 0.88, 0.85 * fa))


## 轻量化全屏天气粒子 + 傍晚晚霞/夜空星点暗角控件（零外置贴图，不阻塞输入）
class _WeatherParticleControl extends Control:
	const RAIN_COUNT: int = 58
	const SAKURA_COUNT: int = 38
	const STAR_COUNT: int = 26
	const SAKURA_COLORS: Array[Color] = [
		Color("#FFB7C9"),
		Color("#FFC9D9"),
		Color("#FFE2EC"),
		Color("#F6A4BC"),
	]

	var _weather_id: String = "sunny"
	var _phase_id: String = "morning"
	var _active_alpha: float = 0.0
	var _night_alpha: float = 0.0
	var _evening_alpha: float = 0.0
	var _time_sec: float = 0.0
	var _raindrops: Array[Dictionary] = []
	var _petals: Array[Dictionary] = []
	var _stars: Array[Dictionary] = []
	var _initialized_size: Vector2 = Vector2.ZERO

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ensure_particles(true)

	func set_weather(weather_id: String, immediate: bool = false) -> void:
		_weather_id = weather_id
		if immediate:
			_active_alpha = 1.0 if (_weather_id == "rainy" or _weather_id == "sakura") else 0.0
		_ensure_particles(false)
		queue_redraw()

	func set_phase(phase_id: String, immediate: bool = false) -> void:
		_phase_id = phase_id
		if immediate:
			_night_alpha = 1.0 if _phase_id == "night" else 0.0
			_evening_alpha = 1.0 if _phase_id == "evening" else 0.0
		queue_redraw()

	func _process(delta: float) -> void:
		if not visible:
			return
		var target_alpha: float = 1.0 if (_weather_id == "rainy" or _weather_id == "sakura") else 0.0
		_active_alpha = lerpf(_active_alpha, target_alpha, clampf(delta * 2.5, 0.0, 1.0))
		if absf(_active_alpha - target_alpha) < 0.005:
			_active_alpha = target_alpha

		var target_night: float = 1.0 if _phase_id == "night" else 0.0
		_night_alpha = lerpf(_night_alpha, target_night, clampf(delta * 1.8, 0.0, 1.0))
		if absf(_night_alpha - target_night) < 0.004:
			_night_alpha = target_night

		var target_evening: float = 1.0 if _phase_id == "evening" else 0.0
		_evening_alpha = lerpf(_evening_alpha, target_evening, clampf(delta * 1.8, 0.0, 1.0))
		if absf(_evening_alpha - target_evening) < 0.004:
			_evening_alpha = target_evening

		if _active_alpha <= 0.005 and _night_alpha <= 0.005 and _evening_alpha <= 0.005:
			return

		var area: Vector2 = _get_area_size()
		if area != _initialized_size and area.x > 10.0 and area.y > 10.0:
			_ensure_particles(true)

		_time_sec += delta
		if _active_alpha > 0.005:
			if _weather_id == "rainy":
				_step_rain(delta, area)
			elif _weather_id == "sakura":
				_step_sakura(delta, area)
		queue_redraw()

	func _get_area_size() -> Vector2:
		if size.x > 10.0 and size.y > 10.0:
			return size
		var vp: Viewport = get_viewport()
		if vp != null:
			var vr: Vector2 = vp.get_visible_rect().size
			if vr.x > 10.0 and vr.y > 10.0:
				return vr
		return Vector2(1080.0, 1920.0)

	func _ensure_particles(reset_positions: bool) -> void:
		var area: Vector2 = _get_area_size()
		_initialized_size = area
		if reset_positions or _raindrops.is_empty():
			_raindrops.clear()
			for _i in range(RAIN_COUNT):
				_raindrops.append({
					"pos": Vector2(randf_range(0.0, area.x), randf_range(0.0, area.y)),
					"vy": randf_range(420.0, 620.0),
					"vx": randf_range(-105.0, -70.0),
					"len": randf_range(20.0, 36.0),
					"width": randf_range(1.5, 2.3),
					"alpha": randf_range(0.24, 0.48),
				})
		if reset_positions or _petals.is_empty():
			_petals.clear()
			for _i in range(SAKURA_COUNT):
				_petals.append({
					"pos": Vector2(randf_range(0.0, area.x), randf_range(0.0, area.y)),
					"vy": randf_range(46.0, 88.0),
					"drift": randf_range(-26.0, 12.0),
					"sway_amp": randf_range(22.0, 48.0),
					"sway_freq": randf_range(1.1, 2.2),
					"phase": randf_range(0.0, TAU),
					"rot": randf_range(0.0, TAU),
					"rot_spd": randf_range(-1.8, 1.8),
					"radius": randf_range(6.5, 11.5),
					"color": SAKURA_COLORS[randi() % SAKURA_COLORS.size()],
					"alpha": randf_range(0.65, 0.90),
				})
		if reset_positions or _stars.is_empty():
			_stars.clear()
			for _i in range(STAR_COUNT):
				_stars.append({
					"pos": Vector2(randf_range(24.0, area.x - 24.0), randf_range(28.0, area.y * 0.28)),
					"radius": randf_range(1.6, 3.2),
					"freq": randf_range(1.4, 3.4),
					"phase": randf_range(0.0, TAU),
				})

	func _step_rain(delta: float, area: Vector2) -> void:
		for drop in _raindrops:
			var p: Vector2 = drop["pos"] as Vector2
			p.x += float(drop["vx"]) * delta
			p.y += float(drop["vy"]) * delta
			if p.y > area.y + 40.0:
				p.y = randf_range(-60.0, -10.0)
				p.x = randf_range(0.0, area.x + 120.0)
			if p.x < -40.0:
				p.x = area.x + randf_range(10.0, 80.0)
			drop["pos"] = p

	func _step_sakura(delta: float, area: Vector2) -> void:
		for petal in _petals:
			var p: Vector2 = petal["pos"] as Vector2
			var ph: float = float(petal["phase"])
			var sway: float = sin(_time_sec * float(petal["sway_freq"]) + ph) * float(petal["sway_amp"])
			p.x += (float(petal["drift"]) + sway) * delta
			p.y += float(petal["vy"]) * delta
			petal["rot"] = float(petal["rot"]) + float(petal["rot_spd"]) * delta
			if p.y > area.y + 30.0:
				p.y = randf_range(-40.0, -10.0)
				p.x = randf_range(-20.0, area.x + 40.0)
			if p.x < -40.0:
				p.x = area.x + 25.0
			elif p.x > area.x + 40.0:
				p.x = -25.0
			petal["pos"] = p

	func _draw() -> void:
		var area: Vector2 = _get_area_size()

		# 1. 傍晚柔橘晚霞顶缘薄光
		if _evening_alpha > 0.005:
			for step in range(4):
				var band_h: float = area.y * 0.075
				var band_a: float = (0.11 - float(step) * 0.024) * _evening_alpha
				draw_rect(Rect2(0.0, float(step) * band_h, area.x, band_h), Color(0.98, 0.54, 0.30, maxf(0.0, band_a)), true)

		# 2. 夜市温柔深蓝星夜顶缘渐变 + 闪烁小星星
		if _night_alpha > 0.005:
			for step in range(5):
				var band_h: float = area.y * 0.072
				var band_a: float = (0.28 - float(step) * 0.052) * _night_alpha
				draw_rect(Rect2(0.0, float(step) * band_h, area.x, band_h), Color(0.09, 0.13, 0.28, maxf(0.0, band_a)), true)
			# 底部轻微夜幕暗角
			draw_rect(Rect2(0.0, area.y * 0.86, area.x, area.y * 0.14), Color(0.08, 0.12, 0.26, 0.16 * _night_alpha), true)
			for st in _stars:
				var sp: Vector2 = st["pos"] as Vector2
				var sr: float = float(st["radius"])
				var tw: float = 0.35 + 0.65 * (0.5 + 0.5 * sin(_time_sec * float(st["freq"]) + float(st["phase"])))
				var sa: float = _night_alpha * tw
				draw_circle(sp, sr * 2.2, Color(0.95, 0.96, 1.0, 0.16 * sa))
				draw_circle(sp, sr, Color(1.0, 0.98, 0.88, 0.82 * sa))

		# 3. 动态天气粒子（斜雨丝 / 樱花花瓣）
		if _active_alpha <= 0.005:
			return
		if _weather_id == "rainy":
			draw_rect(Rect2(Vector2.ZERO, area), Color(0.68, 0.80, 0.94, 0.055 * _active_alpha), true)
			for drop in _raindrops:
				var p: Vector2 = drop["pos"] as Vector2
				var dir: Vector2 = Vector2(float(drop["vx"]), float(drop["vy"])).normalized()
				var length: float = float(drop["len"])
				var col: Color = Color(0.84, 0.93, 1.0, float(drop["alpha"]) * _active_alpha)
				draw_line(p, p - dir * length, col, float(drop["width"]), true)
		elif _weather_id == "sakura":
			for petal in _petals:
				var p: Vector2 = petal["pos"] as Vector2
				var r: float = float(petal["radius"])
				var rot: float = float(petal["rot"])
				var base_col: Color = petal["color"] as Color
				var col: Color = Color(base_col.r, base_col.g, base_col.b, float(petal["alpha"]) * _active_alpha)
				var flutter_y: float = 0.55 + 0.35 * absf(cos(_time_sec * 2.0 + float(petal["phase"])))
				draw_set_transform(p, rot, Vector2(1.0, flutter_y))
				var poly := PackedVector2Array([
					Vector2(-r, 0.0),
					Vector2(-r * 0.35, -r * 0.65),
					Vector2(r * 0.85, -r * 0.25),
					Vector2(r, 0.0),
					Vector2(r * 0.85, r * 0.25),
					Vector2(-r * 0.35, r * 0.65),
				])
				draw_colored_polygon(poly, col)
				draw_circle(Vector2(-r * 0.15, 0.0), r * 0.22, Color(1.0, 0.96, 0.98, 0.55 * _active_alpha))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
