extends Node

## 小镇昼夜光影、暖黄路灯/店窗发光与动态天气粒子层
## - 在 TownWorld 挂载 CanvasModulate 平滑过渡四时段暖绘本调色（绝不压暗 HUD / MinigameLayer）
## - 在 HUD 底层（index 0，mouse_filter = IGNORE）绘制轻柔斜雨丝与樱花花瓣，不阻挡任何点击
## - 在傍晚/夜市点亮世界坐标下的暖金加法路灯与店窗光晕（自动发现路灯与店铺，也支持外部注入坐标）

const TINT_LERP_SPEED: float = 2.4
const LAMP_FADE_SPEED: float = 1.8

var _world_target: Node2D
var _hud_layer: CanvasLayer
var _fallback_weather_layer: CanvasLayer
var _canvas_modulate: CanvasModulate
var _glow_layer: _LanternGlowLayer
var _weather_ctrl: _WeatherParticleControl

var _target_tint: Color = Color.WHITE
var _target_lamp_intensity: float = 0.0
var _current_lamp_intensity: float = 0.0
var _auto_discover: bool = true
var _lights_dirty: bool = false
var _signals_connected: bool = false
var _ysort_ref: Node = null


func setup(world_target: Node2D, hud_layer: CanvasLayer = null, light_positions: Array = []) -> void:
	_cleanup_spawned_nodes()
	_world_target = world_target
	_hud_layer = hud_layer

	_target_tint = TimeWeatherManager.get_phase_tint()
	_target_lamp_intensity = TimeWeatherManager.get_lamp_intensity()
	_current_lamp_intensity = _target_lamp_intensity

	if _world_target != null and is_instance_valid(_world_target):
		# 1. 全局世界调色（仅作用于根画布层 IsoGround & YSortObjects，不影响 HUD/Overlay/MinigameLayer）
		_canvas_modulate = CanvasModulate.new()
		_canvas_modulate.name = "AtmosphereCanvasModulate"
		_canvas_modulate.color = _target_tint
		_world_target.add_child(_canvas_modulate)

		# 2. 世界空间暖金路灯 & 店窗加法光晕层
		_glow_layer = _LanternGlowLayer.new()
		_glow_layer.name = "AtmosphereLanternGlowLayer"
		_glow_layer.z_index = 25
		var add_mat := CanvasItemMaterial.new()
		add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		add_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_glow_layer.material = add_mat
		_world_target.add_child(_glow_layer)

	# 3. 屏幕空间轻量天气粒子层（置于 HUD 最底层，位于小镇之上、按钮之下，完全不截获点击）
	_weather_ctrl = _WeatherParticleControl.new()
	_weather_ctrl.name = "AtmosphereWeatherParticles"
	_weather_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_weather_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather_ctrl.z_index = -10
	_weather_ctrl.set_weather(TimeWeatherManager.current_weather, true)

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

	if _glow_layer != null and is_instance_valid(_glow_layer):
		var target_i: float = _target_lamp_intensity if TimeWeatherManager.is_lamps_lit() else 0.0
		_current_lamp_intensity = lerpf(_current_lamp_intensity, target_i, clampf(delta * LAMP_FADE_SPEED, 0.0, 1.0))
		if absf(_current_lamp_intensity - target_i) < 0.004:
			_current_lamp_intensity = target_i
		_glow_layer.set_intensity(_current_lamp_intensity)
		if _current_lamp_intensity > 0.005:
			_glow_layer.step_shimmer(delta)

	if _weather_ctrl != null and is_instance_valid(_weather_ctrl):
		var in_minigame: bool = MiniGameBridge != null and MiniGameBridge.is_in_minigame
		_weather_ctrl.visible = not in_minigame


## 手动指定路灯/店铺的发光世界坐标（关闭自动发现）
func set_light_positions(positions: Array) -> void:
	_auto_discover = false
	_unbind_ysort_watcher()
	if _glow_layer == null or not is_instance_valid(_glow_layer):
		return
	var sources: Array[Dictionary] = []
	for raw_pos in positions:
		if not (raw_pos is Vector2):
			continue
		var pos: Vector2 = raw_pos as Vector2
		sources.append({
			"pos": pos + Vector2(0.0, -56.0),
			"radius": 84.0,
			"warmth": 1.0,
			"phase": pos.x * 0.013 + pos.y * 0.019,
		})
	_glow_layer.set_sources(sources)


## 分别指定路灯与店铺坐标，以呈现差异化暖光半径
func set_lamp_and_shop_positions(lamp_positions: Array, shop_positions: Array) -> void:
	_auto_discover = false
	_unbind_ysort_watcher()
	if _glow_layer == null or not is_instance_valid(_glow_layer):
		return
	var sources: Array[Dictionary] = []
	for raw_pos in lamp_positions:
		if not (raw_pos is Vector2):
			continue
		var pos: Vector2 = raw_pos as Vector2
		sources.append({
			"pos": pos + Vector2(0.0, -62.0),
			"radius": 72.0,
			"warmth": 1.0,
			"phase": pos.x * 0.017 + pos.y * 0.011,
		})
	for raw_pos in shop_positions:
		if not (raw_pos is Vector2):
			continue
		var pos: Vector2 = raw_pos as Vector2
		sources.append({
			"pos": pos + Vector2(0.0, -58.0),
			"radius": 112.0,
			"warmth": 0.88,
			"phase": pos.x * 0.011 + pos.y * 0.023,
		})
	_glow_layer.set_sources(sources)


## 动态追加单个暖光点（例如新摆下店铺或灯饰时）
func add_light_source(world_pos: Vector2, radius: float = 84.0, offset: Vector2 = Vector2(0.0, -56.0)) -> void:
	if _glow_layer == null or not is_instance_valid(_glow_layer):
		return
	_glow_layer.add_source({
		"pos": world_pos + offset,
		"radius": radius,
		"warmth": 1.0,
		"phase": world_pos.x * 0.015 + world_pos.y * 0.017,
	})


func clear_light_sources() -> void:
	if _glow_layer != null and is_instance_valid(_glow_layer):
		_glow_layer.set_sources([])


## 自动扫描 TownWorld/YSortObjects 中的复古路灯与所有店铺建筑坐标
func refresh_world_lights() -> void:
	if _world_target == null or not is_instance_valid(_world_target):
		return
	if _glow_layer == null or not is_instance_valid(_glow_layer):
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
		if typeof(prop_val) == TYPE_STRING and str(prop_val) == "prop_street_lamp":
			sources.append({
				"pos": node2d.position + Vector2(0.0, -64.0),
				"radius": 74.0,
				"warmth": 1.0,
				"phase": node2d.position.x * 0.017 + node2d.position.y * 0.013,
			})
			continue

		var data_val: Variant = node2d.get("data")
		if data_val is BuildingData:
			var b_data: BuildingData = data_val as BuildingData
			if b_data.category != "decor":
				sources.append({
					"pos": node2d.position + Vector2(0.0, -62.0),
					"radius": 110.0,
					"warmth": 0.85,
					"phase": node2d.position.x * 0.011 + node2d.position.y * 0.019,
				})
	_glow_layer.set_sources(sources)


func get_active_light_count() -> int:
	if _glow_layer == null or not is_instance_valid(_glow_layer):
		return 0
	return _glow_layer.get_source_count()


func get_canvas_modulate() -> CanvasModulate:
	return _canvas_modulate


func get_weather_control() -> Control:
	return _weather_ctrl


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


func _on_phase_changed(_phase_id: String, _display_name: String, tint: Color) -> void:
	_target_tint = tint
	_target_lamp_intensity = TimeWeatherManager.get_lamp_intensity()


func _on_weather_changed(weather_id: String, _display_name: String) -> void:
	if _weather_ctrl != null and is_instance_valid(_weather_ctrl):
		_weather_ctrl.set_weather(weather_id, false)


func _cleanup_spawned_nodes() -> void:
	if _canvas_modulate != null and is_instance_valid(_canvas_modulate):
		_canvas_modulate.queue_free()
	_canvas_modulate = null

	if _glow_layer != null and is_instance_valid(_glow_layer):
		_glow_layer.queue_free()
	_glow_layer = null

	if _weather_ctrl != null and is_instance_valid(_weather_ctrl):
		_weather_ctrl.queue_free()
	_weather_ctrl = null

	if _fallback_weather_layer != null and is_instance_valid(_fallback_weather_layer):
		_fallback_weather_layer.queue_free()
	_fallback_weather_layer = null


## 世界坐标暖金加法路灯与店窗光晕绘制节点
class _LanternGlowLayer extends Node2D:
	var _sources: Array[Dictionary] = []
	var _intensity: float = 0.0
	var _time_sec: float = 0.0

	func set_sources(sources: Array[Dictionary]) -> void:
		_sources = sources
		queue_redraw()

	func add_source(source: Dictionary) -> void:
		_sources.append(source)
		queue_redraw()

	func get_source_count() -> int:
		return _sources.size()

	func set_intensity(val: float) -> void:
		var clamped: float = clampf(val, 0.0, 1.0)
		if absf(_intensity - clamped) > 0.002:
			_intensity = clamped
			visible = _intensity > 0.004
			queue_redraw()

	func step_shimmer(delta: float) -> void:
		_time_sec += delta
		queue_redraw()

	func _draw() -> void:
		if _intensity <= 0.004 or _sources.is_empty():
			return
		for src in _sources:
			var pos: Vector2 = src["pos"] as Vector2
			var base_r: float = float(src.get("radius", 80.0))
			var warmth: float = float(src.get("warmth", 1.0))
			var ph: float = float(src.get("phase", 0.0))
			var breath: float = 1.0 + sin(_time_sec * 2.1 + ph) * 0.07
			var r: float = base_r * breath
			var a: float = _intensity * warmth

			# 多层柔光同心圆（配合 BLEND_MODE_ADD 营造绘本暖灯氛围）
			draw_circle(pos, r, Color(1.0, 0.72, 0.30, 0.08 * a))
			draw_circle(pos, r * 0.68, Color(1.0, 0.80, 0.42, 0.14 * a))
			draw_circle(pos, r * 0.38, Color(1.0, 0.89, 0.62, 0.22 * a))
			draw_circle(pos, r * 0.16, Color(1.0, 0.96, 0.82, 0.34 * a))


## 轻量化全屏天气粒子控件（斜雨丝 + 樱花漂浮花瓣，零外置贴图，不阻塞输入）
class _WeatherParticleControl extends Control:
	const RAIN_COUNT: int = 58
	const SAKURA_COUNT: int = 38
	const SAKURA_COLORS: Array[Color] = [
		Color("#FFB7C9"),
		Color("#FFC9D9"),
		Color("#FFE2EC"),
		Color("#F6A4BC"),
	]

	var _weather_id: String = "sunny"
	var _active_alpha: float = 0.0
	var _time_sec: float = 0.0
	var _raindrops: Array[Dictionary] = []
	var _petals: Array[Dictionary] = []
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

	func _process(delta: float) -> void:
		if not visible:
			return
		var target_alpha: float = 1.0 if (_weather_id == "rainy" or _weather_id == "sakura") else 0.0
		_active_alpha = lerpf(_active_alpha, target_alpha, clampf(delta * 2.5, 0.0, 1.0))
		if absf(_active_alpha - target_alpha) < 0.005:
			_active_alpha = target_alpha

		if _active_alpha <= 0.005:
			return

		var area: Vector2 = _get_area_size()
		if area != _initialized_size and area.x > 10.0 and area.y > 10.0:
			_ensure_particles(true)

		_time_sec += delta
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
		if _active_alpha <= 0.005:
			return
		if _weather_id == "rainy":
			# 柔和淡蓝雨雾薄纱（轻微柔化对比，绝不发灰刺眼）
			draw_rect(Rect2(Vector2.ZERO, _get_area_size()), Color(0.68, 0.80, 0.94, 0.055 * _active_alpha), true)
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
