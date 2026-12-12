extends Control

## 喵喵钓鱼码头可视化舞台（暖绘本水岸风光、木码头与三花垂钓、动态鱼竿浮标水纹、舒缓拉扯条与丰收展示）

signal stage_tapped()
signal stage_hold_changed(is_holding: bool)

enum VisualPhase { CAST, CASTING, WAIT, BITE, REEL, CATCH }

const COLOR_CREAM := Color("#FFF8EC")
const COLOR_SKY_LOW := Color("#DFF2F8")
const COLOR_WATER_TOP := Color("#7EC8E3")
const COLOR_WATER_MID := Color("#6ABBD8")
const COLOR_WATER_DEEP := Color("#58AAC9")
const COLOR_WOOD := Color("#C9976B")
const COLOR_WOOD_DARK := Color("#A8774E")
const COLOR_OUTLINE := Color("#4A3525")
const COLOR_ZONE_IDLE := Color("#7ED49A")
const COLOR_ZONE_ACTIVE := Color("#62DE8C")
const COLOR_GOLD := Color("#FFC845")

var phase: VisualPhase = VisualPhase.CAST
var angler_species_id: String = "cat_calico"

var _anim_t: float = 0.0
var _cast_t: float = 0.0
var _cast_duration: float = 0.36
var _bite_ratio: float = 1.0
var _catch_t: float = 0.0
var _catch_id: String = "sardine"

# 拉扯收线可视化状态（0..1 归一化坐标）
var _reel_fish_pos: float = 0.55
var _reel_zone_center: float = 0.35
var _reel_zone_half_w: float = 0.17
var _reel_progress: float = 0.0
var _reel_aligned: bool = false
var _reel_fish_dir: float = 1.0
var _reel_is_rare: bool = false
var _is_festival: bool = false
var _is_vip: bool = false

# 动态粒子与水纹
var _ripples: Array[Dictionary] = [] # { pos: Vector2, radius: float, max_r: float, alpha: float }
var _splashes: Array[Dictionary] = [] # { pos: Vector2, vel: Vector2, life: float, max_life: float, r: float }
var _sparkles: Array[Dictionary] = [] # { pos: Vector2, vel: Vector2, life: float, max_life: float, size: float }
var _ambient_fish: Array[Dictionary] = [] # { x_n: float, y_n: float, speed: float, dir: float, size: float }

var _is_holding: bool = false
var _active_touch_idx: int = -1
var _last_tap_msec: int = 0
var _app_paused: bool = false
var _window_unfocused: bool = false
var _splash_cd: float = 0.0
var _ripple_cd: float = 0.0
var _tex_cache: Dictionary = {}

# 预创建圆角 StyleBox 避免每帧重复分配
var _wood_frame_sb: StyleBoxFlat
var _track_bg_sb: StyleBoxFlat
var _zone_idle_sb: StyleBoxFlat
var _zone_active_sb: StyleBoxFlat
var _prog_bg_sb: StyleBoxFlat
var _prog_fill_sb: StyleBoxFlat


func _ready() -> void:
	_init_styleboxes()
	_init_ambient_fish()


func _init_styleboxes() -> void:
	_wood_frame_sb = StyleBoxFlat.new()
	_wood_frame_sb.bg_color = COLOR_WOOD
	_wood_frame_sb.border_color = COLOR_OUTLINE
	_wood_frame_sb.set_border_width_all(4)
	_wood_frame_sb.set_corner_radius_all(26)
	_wood_frame_sb.shadow_color = Color(0.29, 0.21, 0.14, 0.22)
	_wood_frame_sb.shadow_size = 8
	_wood_frame_sb.shadow_offset = Vector2(0, 5)

	_track_bg_sb = StyleBoxFlat.new()
	_track_bg_sb.bg_color = Color("#EDF8FB")
	_track_bg_sb.border_color = Color("#8EB8C9")
	_track_bg_sb.set_border_width_all(2)
	_track_bg_sb.set_corner_radius_all(18)

	_zone_idle_sb = StyleBoxFlat.new()
	_zone_idle_sb.bg_color = Color(COLOR_ZONE_IDLE, 0.78)
	_zone_idle_sb.border_color = Color("#469B66")
	_zone_idle_sb.set_border_width_all(3)
	_zone_idle_sb.set_corner_radius_all(16)

	_zone_active_sb = StyleBoxFlat.new()
	_zone_active_sb.bg_color = Color(COLOR_ZONE_ACTIVE, 0.90)
	_zone_active_sb.border_color = Color("#FFE36E")
	_zone_active_sb.set_border_width_all(4)
	_zone_active_sb.set_corner_radius_all(16)

	_prog_bg_sb = StyleBoxFlat.new()
	_prog_bg_sb.bg_color = Color("#F5E8D3")
	_prog_bg_sb.border_color = COLOR_OUTLINE
	_prog_bg_sb.set_border_width_all(3)
	_prog_bg_sb.set_corner_radius_all(14)

	_prog_fill_sb = StyleBoxFlat.new()
	_prog_fill_sb.bg_color = Color("#F4B844")
	_prog_fill_sb.set_corner_radius_all(11)


func _init_ambient_fish() -> void:
	_ambient_fish = [
		{"x_n": 0.25, "y_n": 0.64, "speed": 0.045, "dir": 1.0, "size": 24.0},
		{"x_n": 0.78, "y_n": 0.56, "speed": 0.036, "dir": -1.0, "size": 20.0},
		{"x_n": 0.52, "y_n": 0.76, "speed": 0.028, "dir": 1.0, "size": 28.0},
	]


func _get_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var t := load(path) as Texture2D
		_tex_cache[path] = t
		return t
	_tex_cache[path] = null
	return null


func _get_species_tex(sp_id: String) -> Texture2D:
	var key := "species:" + sp_id
	if _tex_cache.has(key):
		return _tex_cache[key] as Texture2D
	var t := MiniGameHelper.load_species_texture(sp_id)
	_tex_cache[key] = t
	return t


func _is_suspended() -> bool:
	return _app_paused or _window_unfocused


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_app_paused = true
			_active_touch_idx = -1
			if _is_holding:
				_is_holding = false
				stage_hold_changed.emit(false)
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_window_unfocused = true
			_active_touch_idx = -1
			if _is_holding:
				_is_holding = false
				stage_hold_changed.emit(false)
		NOTIFICATION_APPLICATION_RESUMED:
			_app_paused = false
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_window_unfocused = false


func setup_angler(species_id: String) -> void:
	angler_species_id = species_id if species_id != "" else "cat_calico"
	queue_redraw()


func set_event_flags(is_festival: bool, is_vip: bool) -> void:
	_is_festival = is_festival
	_is_vip = is_vip
	queue_redraw()


func set_reel_is_rare(is_rare: bool) -> void:
	_reel_is_rare = is_rare
	queue_redraw()


func set_phase(next_phase: VisualPhase) -> void:
	phase = next_phase
	if phase == VisualPhase.CAST:
		_is_holding = false
		_active_touch_idx = -1
		_reel_progress = 0.0
	queue_redraw()


func trigger_cast_animation(duration_sec: float = 0.36) -> void:
	phase = VisualPhase.CASTING
	_cast_t = 0.0
	_cast_duration = maxf(0.15, duration_sec)
	queue_redraw()


func trigger_water_landing() -> void:
	var bp := _get_bobber_home()
	_spawn_ripple(bp, 115.0)
	_spawn_ripple(bp, 72.0)
	_spawn_splash_burst(bp, 12, 1.0)


func trigger_bite_burst() -> void:
	phase = VisualPhase.BITE
	_bite_ratio = 1.0
	var bp := _get_bobber_home()
	_spawn_ripple(bp, 145.0)
	_spawn_ripple(bp, 95.0)
	_spawn_splash_burst(bp, 16, 1.25)
	queue_redraw()


func trigger_miss_ripple() -> void:
	var bp := _get_bobber_home()
	_spawn_ripple(bp, 90.0)
	_spawn_splash_burst(bp, 6, 0.7)


func spawn_gentle_ripple() -> void:
	_spawn_ripple(_get_bobber_home(), 64.0)


func update_bite_window(ratio_left: float) -> void:
	_bite_ratio = clampf(ratio_left, 0.0, 1.0)


func update_reel_state(
	fish_pos: float,
	zone_center: float,
	zone_half_w: float,
	progress: float,
	aligned: bool,
	fish_dir: float
) -> void:
	_reel_fish_pos = clampf(fish_pos, 0.0, 1.0)
	_reel_zone_center = clampf(zone_center, 0.0, 1.0)
	_reel_zone_half_w = clampf(zone_half_w, 0.05, 0.45)
	_reel_progress = clampf(progress, 0.0, 1.0)
	_reel_aligned = aligned
	_reel_fish_dir = fish_dir


func show_catch_visual(catch_id: String) -> void:
	phase = VisualPhase.CATCH
	_catch_id = catch_id
	_catch_t = 0.0
	_is_holding = false
	_active_touch_idx = -1
	var showcase := _get_catch_showcase_pos()
	_spawn_sparkles(showcase, 18)
	_spawn_splash_burst(_get_bobber_home(), 14, 1.1)
	queue_redraw()


func _process(delta: float) -> void:
	if _is_suspended():
		return
	_anim_t += delta
	if _splash_cd > 0.0:
		_splash_cd -= delta
	if _ripple_cd > 0.0:
		_ripple_cd -= delta

	if phase == VisualPhase.CASTING:
		_cast_t = minf(_cast_duration, _cast_t + delta)
	elif phase == VisualPhase.WAIT:
		if _ripple_cd <= 0.0:
			_spawn_ripple(_get_bobber_home(), 78.0)
			_ripple_cd = 1.45
	elif phase == VisualPhase.BITE:
		if _ripple_cd <= 0.0:
			_spawn_ripple(_get_bobber_home(), 125.0)
			_spawn_splash_burst(_get_bobber_home(), 4, 0.8)
			_ripple_cd = 0.28
	elif phase == VisualPhase.REEL:
		var bp := _get_active_bobber_pos()
		if _splash_cd <= 0.0:
			_spawn_splash_burst(bp, 4 if _reel_aligned else 2, 0.85)
			_spawn_ripple(bp, 86.0)
			_splash_cd = 0.24 if _reel_aligned else 0.42
		if _reel_aligned and randf() < delta * 5.0:
			_spawn_sparkles(Vector2(_get_tension_track_rect().position.x + _get_tension_track_rect().size.x * _reel_fish_pos, _get_tension_track_rect().get_center().y), 1)
	elif phase == VisualPhase.CATCH:
		_catch_t += delta
		if randf() < delta * 4.5:
			_spawn_sparkles(_get_catch_showcase_pos(), 1)

	# 更新水下小鱼剪影
	for f in _ambient_fish:
		f["x_n"] = float(f["x_n"]) + float(f["speed"]) * float(f["dir"]) * delta
		if float(f["x_n"]) > 0.96:
			f["x_n"] = 0.96
			f["dir"] = -1.0
		elif float(f["x_n"]) < 0.08:
			f["x_n"] = 0.08
			f["dir"] = 1.0

	# 更新扩散水纹
	for i in range(_ripples.size() - 1, -1, -1):
		var r: Dictionary = _ripples[i]
		r["radius"] = float(r["radius"]) + 64.0 * delta
		r["alpha"] = clampf(1.0 - float(r["radius"]) / maxf(1.0, float(r["max_r"])), 0.0, 1.0)
		if float(r["radius"]) >= float(r["max_r"]):
			_ripples.remove_at(i)

	# 更新水花水滴
	for i in range(_splashes.size() - 1, -1, -1):
		var s: Dictionary = _splashes[i]
		var vel: Vector2 = s["vel"]
		s["pos"] = (s["pos"] as Vector2) + vel * delta
		vel.y += 560.0 * delta
		s["vel"] = vel
		s["life"] = float(s["life"]) - delta
		if float(s["life"]) <= 0.0:
			_splashes.remove_at(i)

	# 更新星光粒子
	for i in range(_sparkles.size() - 1, -1, -1):
		var sp: Dictionary = _sparkles[i]
		sp["pos"] = (sp["pos"] as Vector2) + (sp["vel"] as Vector2) * delta
		sp["life"] = float(sp["life"]) - delta
		if float(sp["life"]) <= 0.0:
			_sparkles.remove_at(i)

	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _is_suspended() or MiniGameHelper.is_emulated_mouse(event):
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_handle_pointer(mb.pressed)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _active_touch_idx == -1 or _active_touch_idx == st.index:
				_active_touch_idx = st.index
				_handle_pointer(true)
		elif st.index == _active_touch_idx:
			_active_touch_idx = -1
			_handle_pointer(false)


func _handle_pointer(pressed: bool) -> void:
	if pressed:
		var now_ms := Time.get_ticks_msec()
		if not _is_holding:
			_is_holding = true
			stage_hold_changed.emit(true)
		if now_ms - _last_tap_msec >= 80:
			_last_tap_msec = now_ms
			stage_tapped.emit()
	else:
		if _is_holding:
			_is_holding = false
			stage_hold_changed.emit(false)


func _spawn_ripple(pos: Vector2, max_r: float) -> void:
	if _ripples.size() > 16:
		_ripples.remove_at(0)
	_ripples.append({
		"pos": pos,
		"radius": 10.0,
		"max_r": max_r,
		"alpha": 0.9,
	})


func _spawn_splash_burst(pos: Vector2, count: int, power: float) -> void:
	for _i in range(count):
		if _splashes.size() > 48:
			_splashes.remove_at(0)
		var ang := randf_range(-PI * 0.88, -PI * 0.12)
		var spd := randf_range(110.0, 260.0) * power
		_splashes.append({
			"pos": pos + Vector2(randf_range(-14.0, 14.0), randf_range(-6.0, 6.0)),
			"vel": Vector2(cos(ang) * spd, sin(ang) * spd),
			"life": randf_range(0.35, 0.62),
			"max_life": 0.62,
			"r": randf_range(4.0, 7.5),
		})


func _spawn_sparkles(center: Vector2, count: int) -> void:
	for _i in range(count):
		if _sparkles.size() > 36:
			_sparkles.remove_at(0)
		_sparkles.append({
			"pos": center + Vector2(randf_range(-130.0, 130.0), randf_range(-90.0, 70.0)),
			"vel": Vector2(randf_range(-18.0, 18.0), randf_range(-52.0, -24.0)),
			"life": randf_range(0.55, 1.05),
			"max_life": 1.05,
			"size": randf_range(7.0, 13.0),
		})


func _get_horizon_y() -> float:
	return size.y * 0.30


func _get_pier_anchor() -> Vector2:
	return Vector2(size.x * 0.25, size.y * 0.43)


func _get_cat_pos() -> Vector2:
	return Vector2(size.x * 0.27, size.y * 0.365)


func _get_rod_base() -> Vector2:
	var s := _stage_scale()
	return _get_cat_pos() + Vector2(64.0 * s, 16.0 * s)


func _stage_scale() -> float:
	return clampf(minf(size.x / 720.0, size.y / 900.0), 0.52, 1.15)


func _get_rod_tip() -> Vector2:
	var base := _get_rod_base()
	var s := _stage_scale()
	var bend_y := 0.0
	var bend_x := 0.0
	match phase:
		VisualPhase.CAST:
			bend_y = sin(_anim_t * 1.8) * 5.0
		VisualPhase.CASTING:
			var t := clampf(_cast_t / _cast_duration, 0.0, 1.0)
			bend_y = -48.0 * sin(t * PI)
			bend_x = 24.0 * sin(t * PI)
		VisualPhase.WAIT:
			bend_y = sin(_anim_t * 2.2) * 4.0
		VisualPhase.BITE:
			bend_y = 44.0 + sin(_anim_t * 32.0) * 14.0
			bend_x = 20.0
		VisualPhase.REEL:
			var strain := 38.0 + _reel_progress * 26.0
			bend_y = strain + sin(_anim_t * 24.0) * (9.0 if _reel_aligned else 14.0)
			bend_x = 18.0 + (_reel_fish_pos - 0.5) * 34.0
		VisualPhase.CATCH:
			bend_y = -24.0 + sin(_anim_t * 3.0) * 6.0
	return base + Vector2((188.0 + bend_x) * s, (-126.0 + bend_y) * s)


func _get_bobber_home() -> Vector2:
	return Vector2(size.x * 0.65, size.y * 0.58)


func _get_active_bobber_pos() -> Vector2:
	var home := _get_bobber_home()
	match phase:
		VisualPhase.CAST:
			return _get_rod_tip() + Vector2(4.0, 44.0)
		VisualPhase.CASTING:
			var t := clampf(_cast_t / _cast_duration, 0.0, 1.0)
			var start := _get_rod_tip() + Vector2(4.0, 26.0)
			var p := start.lerp(home, t)
			p.y -= sin(t * PI) * 165.0
			return p
		VisualPhase.WAIT:
			return home + Vector2(sin(_anim_t * 1.3) * 5.0, sin(_anim_t * 2.9) * 5.5)
		VisualPhase.BITE:
			return home + Vector2(sin(_anim_t * 34.0) * 7.0, 20.0 + sin(_anim_t * 28.0) * 6.0)
		VisualPhase.REEL:
			var swim_x := (_reel_fish_pos - 0.5) * (size.x * 0.34)
			var pull_y := lerpf(12.0, -34.0, _reel_progress)
			return home + Vector2(swim_x, pull_y + sin(_anim_t * 18.0) * 6.0)
		VisualPhase.CATCH:
			return _get_rod_tip() + Vector2(0.0, 52.0)
	return home


func _get_catch_showcase_pos() -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.28)


func _get_tension_track_rect() -> Rect2:
	var w := clampf(size.x - 64.0, 220.0, 860.0)
	var h := clampf(size.y * 0.095, 56.0, 80.0)
	var x := (size.x - w) * 0.5
	var y := size.y * 0.78 - h * 0.5
	return Rect2(x, y, w, h)


func _draw() -> void:
	if size.x < 10.0 or size.y < 10.0:
		return

	_draw_sky_and_hills()
	_draw_water_canal()
	_draw_pier_and_cat()
	_draw_rod_line_and_bobber()
	_draw_water_effects()

	if phase == VisualPhase.BITE:
		_draw_bite_starburst()
	elif phase == VisualPhase.REEL:
		_draw_reel_hud()
	elif phase == VisualPhase.CATCH:
		_draw_catch_showcase()

	_draw_sparkles()


func _draw_sky_and_hills() -> void:
	var hy := _get_horizon_y()
	# 奶油暖晴天分层背景
	draw_rect(Rect2(0.0, 0.0, size.x, hy * 0.58), COLOR_CREAM, true)
	draw_rect(Rect2(0.0, hy * 0.58, size.x, hy * 0.42 + 4.0), COLOR_SKY_LOW, true)

	# 暖阳与柔光晕
	var sun_pos := Vector2(size.x * 0.80, hy * 0.34)
	draw_circle(sun_pos, 96.0, Color("#FFE7A0", 0.24))
	draw_circle(sun_pos, 64.0, Color("#FFE28A", 0.45))
	draw_circle(sun_pos, 42.0, Color("#FFD66B", 0.92))

	# 缓慢飘动的绘本软云朵
	var cloud_specs: Array[Dictionary] = [
		{"bx": 0.18, "y": hy * 0.24, "s": 1.0, "spd": 8.0},
		{"bx": 0.54, "y": hy * 0.42, "s": 0.82, "spd": 5.5},
		{"bx": 0.88, "y": hy * 0.58, "s": 0.72, "spd": 6.8},
	]
	for cs in cloud_specs:
		var cx := fmod(float(cs["bx"]) * size.x + _anim_t * float(cs["spd"]), size.x + 220.0) - 110.0
		var cy := float(cs["y"])
		var sc := float(cs["s"])
		draw_circle(Vector2(cx - 32.0 * sc, cy + 6.0 * sc), 24.0 * sc, Color(1.0, 0.99, 0.96, 0.88))
		draw_circle(Vector2(cx, cy - 6.0 * sc), 32.0 * sc, Color(1.0, 0.99, 0.96, 0.92))
		draw_circle(Vector2(cx + 34.0 * sc, cy + 6.0 * sc), 25.0 * sc, Color(1.0, 0.99, 0.96, 0.88))

	# 远岸连绵小山丘与温暖小镇剪影
	draw_set_transform(Vector2(size.x * 0.22, hy + 16.0), 0.0, Vector2(1.0, 0.38))
	draw_circle(Vector2.ZERO, size.x * 0.36, Color("#C6E2C5"))
	draw_set_transform(Vector2(size.x * 0.78, hy + 20.0), 0.0, Vector2(1.0, 0.35))
	draw_circle(Vector2.ZERO, size.x * 0.40, Color("#B4D6B6"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 远岸小房子（点缀猫咪小镇海岸氛围）
	var house_x := size.x * 0.74
	var house_y := hy - 14.0
	draw_rect(Rect2(house_x - 22.0, house_y - 18.0, 44.0, 26.0), COLOR_CREAM, true)
	draw_colored_polygon(PackedVector2Array([
		Vector2(house_x - 28.0, house_y - 18.0),
		Vector2(house_x, house_y - 38.0),
		Vector2(house_x + 28.0, house_y - 18.0),
	]), Color("#D97A54"))
	draw_rect(Rect2(house_x - 6.0, house_y - 10.0, 12.0, 12.0), Color("#FFE28A"), true)

	# 岸边暖木护岸线
	draw_line(Vector2(0.0, hy), Vector2(size.x, hy), Color("#9FD1B4"), 5.0)

	# 海滨鱼干节彩旗装饰
	if _is_festival:
		var flags: int = 9
		var prev_p := Vector2(16.0, 14.0)
		for fi in range(1, flags + 1):
			var t := float(fi) / float(flags)
			var cur_p := Vector2(lerpf(16.0, size.x - 16.0, t), 14.0 + sin(t * PI) * 26.0)
			draw_line(prev_p, cur_p, COLOR_OUTLINE, 2.5, true)
			var mid := (prev_p + cur_p) * 0.5
			var fcol := Color("#F26C4F") if fi % 3 == 0 else (Color("#F7C844") if fi % 3 == 1 else Color("#5BB685"))
			draw_colored_polygon(PackedVector2Array([prev_p, cur_p, mid + Vector2(0.0, 22.0)]), fcol)
			prev_p = cur_p


func _draw_water_canal() -> void:
	var hy := _get_horizon_y()
	var water_h := size.y - hy
	draw_rect(Rect2(0.0, hy, size.x, water_h * 0.34), COLOR_WATER_TOP, true)
	draw_rect(Rect2(0.0, hy + water_h * 0.34, size.x, water_h * 0.36), COLOR_WATER_MID, true)
	draw_rect(Rect2(0.0, hy + water_h * 0.70, size.x, water_h * 0.30 + 2.0), COLOR_WATER_DEEP, true)

	# 粼粼波光条纹
	for i in range(14):
		var t_i := float(i)
		var wy := hy + 28.0 + t_i * (water_h / 15.0)
		var base_x := fmod(t_i * 197.0 + sin(_anim_t * 0.7 + t_i) * 28.0, size.x - 140.0) + 40.0
		var seg_w := 56.0 + fmod(t_i * 23.0, 62.0)
		var shimmer_a := 0.24 + 0.16 * sin(_anim_t * 2.1 + t_i * 1.3)
		draw_line(Vector2(base_x, wy), Vector2(base_x + seg_w, wy), Color(COLOR_CREAM, shimmer_a), 4.0, true)

	# 水下悠闲游动的小鱼剪影
	for f in _ambient_fish:
		var fx := float(f["x_n"]) * size.x
		var fy := float(f["y_n"]) * size.y + sin(_anim_t * 2.4 + fx * 0.02) * 8.0
		var fs := float(f["size"])
		var dir := float(f["dir"])
		var col := Color("#3E85A3", 0.34)
		draw_set_transform(Vector2(fx, fy), 0.0, Vector2(dir, 0.52))
		draw_circle(Vector2.ZERO, fs, col)
		draw_colored_polygon(PackedVector2Array([
			Vector2(-fs * 0.7, 0.0),
			Vector2(-fs * 1.45, -fs * 0.8),
			Vector2(-fs * 1.45, fs * 0.8),
		]), col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_pier_and_cat() -> void:
	var pier_anchor := _get_pier_anchor()
	var pier_tex := _get_tex("res://assets/textures/buildings/producer_pier.png")

	# 木码头下方柔和水中倒影
	draw_set_transform(pier_anchor + Vector2(-10.0, 118.0), 0.0, Vector2(1.0, 0.28))
	draw_circle(Vector2.ZERO, 220.0, Color("#3A7C96", 0.26))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var s := _stage_scale()
	if pier_tex != null:
		var p_sz := Vector2(460.0, 460.0) * s
		var p_rect := Rect2(pier_anchor - Vector2(p_sz.x * 0.48, p_sz.y * 0.56), p_sz)
		draw_texture_rect(pier_tex, p_rect, false)
	else:
		# 兜底绘本木码头甲板
		var deck := Rect2(0.0, pier_anchor.y - 26.0 * s, size.x * 0.42, 86.0 * s)
		draw_rect(deck, COLOR_WOOD, true)
		draw_rect(deck, COLOR_OUTLINE, false, 4.0)
		for px in range(44, int(deck.size.x), 54):
			draw_line(Vector2(px, deck.position.y), Vector2(px, deck.position.y + deck.size.y), COLOR_WOOD_DARK, 3.0)

	# 垂钓猫咪（支持任意已派驻店员，含扩展包贴图回退）
	var cat_pos := _get_cat_pos()
	var bounce_y := sin(_anim_t * 2.6) * 4.0
	var tilt := 0.0
	var scale_v := Vector2.ONE
	if phase == VisualPhase.BITE:
		bounce_y = -10.0 + sin(_anim_t * 26.0) * 4.0
		tilt = -0.06
	elif phase == VisualPhase.REEL:
		bounce_y = sin(_anim_t * 14.0) * 5.0
		tilt = -0.10 if _reel_aligned else -0.04
	elif phase == VisualPhase.CATCH:
		var hop := absf(sin(_anim_t * 5.2))
		bounce_y = -hop * 18.0
		scale_v = Vector2(1.0 + hop * 0.04, 1.0 - hop * 0.03)

	var cat_tex := _get_species_tex(angler_species_id)
	if cat_tex == null:
		cat_tex = _get_tex("res://assets/textures/species/cat_calico.png")

	# 小猫脚下柔和投影
	draw_set_transform(cat_pos + Vector2(0.0, 70.0 * s), 0.0, Vector2(1.0, 0.30))
	draw_circle(Vector2.ZERO, 64.0 * s, Color(COLOR_OUTLINE, 0.18))
	draw_set_transform(cat_pos + Vector2(0.0, bounce_y), tilt, scale_v)

	if cat_tex != null:
		var c_sz := Vector2(190.0, 190.0) * s
		draw_texture_rect(cat_tex, Rect2(-c_sz * 0.5, c_sz), false)
	else:
		draw_circle(Vector2.ZERO, 48.0 * s, Color("#FFF8F0"))
		draw_arc(Vector2.ZERO, 48.0 * s, 0.0, TAU, 32, COLOR_OUTLINE, 3.5, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_rod_line_and_bobber() -> void:
	var rod_base := _get_rod_base()
	var rod_tip := _get_rod_tip()
	var bobber_pos := _get_active_bobber_pos()

	# 1. 手绘竹钓鱼竿（微弯弧线，更有韧性手感）
	var rod_ctrl := rod_base.lerp(rod_tip, 0.52) + Vector2(-12.0, -34.0)
	var rod_pts := PackedVector2Array()
	for i in range(13):
		var t := float(i) / 12.0
		rod_pts.append(_quad_bezier(rod_base, rod_ctrl, rod_tip, t))
	draw_polyline(rod_pts, COLOR_OUTLINE, 11.0, true)
	draw_polyline(rod_pts, Color("#D7A46E"), 6.5, true)
	# 握柄缠绕绳
	draw_line(rod_base, rod_pts[2], Color("#7A5234"), 10.0, true)

	# 2. 鱼线（抛竿/等鱼时自然下垂，咬钩/收线时紧绷微震）
	var line_ctrl := rod_tip.lerp(bobber_pos, 0.5)
	if phase == VisualPhase.WAIT or phase == VisualPhase.CAST:
		line_ctrl += Vector2(-18.0, 46.0)
	elif phase == VisualPhase.CASTING:
		line_ctrl += Vector2(-24.0, -35.0)
	else:
		line_ctrl += Vector2(sin(_anim_t * 36.0) * 4.0, 8.0)

	var line_pts := PackedVector2Array()
	for i in range(15):
		var t := float(i) / 14.0
		line_pts.append(_quad_bezier(rod_tip, line_ctrl, bobber_pos, t))
	var line_col := Color("#FFFDF8", 0.92) if phase == VisualPhase.REEL else Color("#F5EFE6", 0.78)
	draw_polyline(line_pts, line_col, 2.8 if phase == VisualPhase.REEL else 2.2, true)

	# 3. 经典红白绘本浮标
	if phase != VisualPhase.CATCH:
		var bob_r := 18.0
		# 水面暗影
		if phase != VisualPhase.CAST and phase != VisualPhase.CASTING:
			draw_set_transform(bobber_pos + Vector2(0.0, 14.0), 0.0, Vector2(1.0, 0.35))
			draw_circle(Vector2.ZERO, 22.0, Color("#2E6D87", 0.32))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# 下半白色 + 上半暖红色
		draw_circle(bobber_pos, bob_r, COLOR_CREAM)
		var top_arc := PackedVector2Array()
		for i in range(15):
			var a := PI + (float(i) / 14.0) * PI
			top_arc.append(bobber_pos + Vector2(cos(a) * bob_r, sin(a) * bob_r))
		draw_colored_polygon(top_arc, Color("#E85D54"))
		draw_arc(bobber_pos, bob_r, 0.0, TAU, 24, COLOR_OUTLINE, 3.2, true)
		draw_line(bobber_pos + Vector2(-bob_r, 0.0), bobber_pos + Vector2(bob_r, 0.0), COLOR_OUTLINE, 2.4, true)
		# 高光与浮标天线小杆
		draw_circle(bobber_pos + Vector2(-5.5, -6.5), 4.2, Color(1.0, 1.0, 1.0, 0.85))
		draw_line(bobber_pos + Vector2(0.0, -bob_r), bobber_pos + Vector2(0.0, -bob_r - 12.0), COLOR_OUTLINE, 3.2, true)
		draw_circle(bobber_pos + Vector2(0.0, -bob_r - 13.0), 3.6, COLOR_GOLD)


func _draw_water_effects() -> void:
	# 扩散椭圆水纹
	for r in _ripples:
		var p: Vector2 = r["pos"]
		var rad := float(r["radius"])
		var a := float(r["alpha"]) * 0.72
		draw_set_transform(p + Vector2(0.0, 10.0), 0.0, Vector2(1.0, 0.36))
		draw_arc(Vector2.ZERO, rad, 0.0, TAU, 36, Color(COLOR_CREAM, a), 3.2, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 飞溅水滴
	for s in _splashes:
		var p: Vector2 = s["pos"]
		var a := clampf(float(s["life"]) / maxf(0.01, float(s["max_life"])), 0.0, 1.0)
		draw_circle(p, float(s["r"]), Color("#EAF9FF", a * 0.92))


func _draw_bite_starburst() -> void:
	var bp := _get_bobber_home() + Vector2(0.0, -24.0)
	var pulse := 1.0 + sin(_anim_t * 22.0) * 0.12

	# 放射状惊叹星芒
	for i in range(10):
		var ang := float(i) * (TAU / 10.0) + _anim_t * 1.4
		var p1 := bp + Vector2(cos(ang), sin(ang)) * (38.0 * pulse)
		var p2 := bp + Vector2(cos(ang), sin(ang)) * (68.0 * pulse)
		draw_line(p1, p2, Color("#FFE26A", 0.92), 5.0, true)

	# 咬钩倒计时黄金光环（1.8s 充裕响应窗口）
	draw_arc(bp, 54.0, -PI * 0.5, -PI * 0.5 + TAU, 36, Color(COLOR_OUTLINE, 0.25), 9.0, true)
	draw_arc(bp, 54.0, -PI * 0.5, -PI * 0.5 + TAU * _bite_ratio, 36, Color("#FF9E3D"), 7.0, true)


func _draw_reel_hud() -> void:
	var track_rect := _get_tension_track_rect()
	var frame_rect := track_rect.grow(10.0)

	# 1. 上方收线进度条（柔和木框 + 金绿渐变感填充）
	var prog_w := track_rect.size.x * 0.86
	var prog_rect := Rect2(
		(size.x - prog_w) * 0.5,
		frame_rect.position.y - 46.0,
		prog_w,
		26.0
	)
	draw_style_box(_prog_bg_sb, prog_rect)
	var inner_prog := prog_rect.grow(-4.0)
	var fill_w := maxf(14.0, inner_prog.size.x * _reel_progress)
	_prog_fill_sb.bg_color = Color("#5CD486") if _reel_aligned else Color("#F4B844")
	draw_style_box(_prog_fill_sb, Rect2(inner_prog.position, Vector2(fill_w, inner_prog.size.y)))

	# 2. 拉扯条暖木外框 + 浅海蓝轨道
	draw_style_box(_wood_frame_sb, frame_rect)
	draw_style_box(_track_bg_sb, track_rect)

	# 轨道内的细腻刻度线
	for k in range(1, 8):
		var tx := track_rect.position.x + track_rect.size.x * (float(k) / 8.0)
		draw_line(
			Vector2(tx, track_rect.position.y + 12.0),
			Vector2(tx, track_rect.position.y + track_rect.size.y - 12.0),
			Color("#B7DCE8", 0.55),
			2.0
		)

	# 3. 舒适绿色捕获区
	var zx0 := clampf(_reel_zone_center - _reel_zone_half_w, 0.0, 1.0)
	var zx1 := clampf(_reel_zone_center + _reel_zone_half_w, 0.0, 1.0)
	var zone_rect := Rect2(
		track_rect.position.x + zx0 * track_rect.size.x,
		track_rect.position.y + 5.0,
		maxf(24.0, (zx1 - zx0) * track_rect.size.x),
		track_rect.size.y - 10.0
	)
	draw_style_box(_zone_active_sb if _reel_aligned else _zone_idle_sb, zone_rect)

	# 稀有鱼专属：捕获区正中央黄金精准加分核心带（色盲友好：带菱形标记）
	if _reel_is_rare:
		var core_w: float = zone_rect.size.x * 0.42
		var core_rect := Rect2(zone_rect.get_center().x - core_w * 0.5, zone_rect.position.y + 4.0, core_w, zone_rect.size.y - 8.0)
		draw_rect(core_rect, Color("#FFE270", 0.55), true)
		draw_rect(core_rect, Color("#B87414", 0.85), false, 2.5)
		var cc := core_rect.get_center()
		draw_colored_polygon(PackedVector2Array([
			cc + Vector2(0.0, -9.0), cc + Vector2(8.0, 0.0), cc + Vector2(0.0, 9.0), cc + Vector2(-8.0, 0.0)
		]), Color("#FFF8D6", 0.85))

	# 4. 轨道上的小金鱼图标（游动摆尾）
	var fx := track_rect.position.x + _reel_fish_pos * track_rect.size.x
	var fy := track_rect.get_center().y + sin(_anim_t * 14.0) * 3.0
	_draw_mini_gold_fish(Vector2(fx, fy), _reel_fish_dir)


func _draw_mini_gold_fish(pos: Vector2, dir: float) -> void:
	var flip := 1.0 if dir >= 0.0 else -1.0
	var tail_wag := sin(_anim_t * 24.0) * 4.5
	draw_set_transform(pos, 0.0, Vector2(flip, 1.0))

	# 外发光（命中捕获区时闪金光）
	if _reel_aligned:
		draw_circle(Vector2.ZERO, 30.0, Color("#FFE77A", 0.45))

	# 尾巴
	var tail := PackedVector2Array([
		Vector2(-18.0, 0.0),
		Vector2(-34.0, -14.0 + tail_wag),
		Vector2(-30.0, 0.0 + tail_wag * 0.4),
		Vector2(-34.0, 14.0 + tail_wag),
	])
	draw_colored_polygon(tail, Color("#F59B38"))
	draw_polyline(tail + PackedVector2Array([tail[0]]), COLOR_OUTLINE, 2.8, true)

	# 胖乎乎鱼身
	draw_set_transform(pos, 0.0, Vector2(flip * 1.18, 0.84))
	draw_circle(Vector2.ZERO, 20.0, Color("#FFC94A"))
	draw_arc(Vector2.ZERO, 20.0, 0.0, TAU, 24, COLOR_OUTLINE, 2.8, true)
	draw_set_transform(pos, 0.0, Vector2(flip, 1.0))

	# 肚皮高光、眼睛与小腮红
	draw_circle(Vector2(2.0, 5.0), 8.0, Color("#FFF4C2", 0.72))
	draw_circle(Vector2(10.0, -4.0), 4.0, COLOR_OUTLINE)
	draw_circle(Vector2(11.2, -5.2), 1.5, Color.WHITE)
	draw_circle(Vector2(12.0, 4.0), 3.6, Color("#F48A8A", 0.75))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_catch_showcase() -> void:
	var center := _get_catch_showcase_pos()
	# Q 弹跃起缓动
	var pop := clampf(_catch_t / 0.34, 0.0, 1.0)
	var ease_sc := 1.0 + sin(pop * PI) * 0.22 if pop < 1.0 else 1.0 + sin(_anim_t * 3.8) * 0.04
	var leap_y := (1.0 - pop) * 140.0

	# 暖金光轮背景
	var halo_pos := center + Vector2(0.0, leap_y)
	draw_circle(halo_pos, 134.0 * ease_sc, Color("#FFF8EC", 0.48))
	draw_circle(halo_pos, 104.0 * ease_sc, Color("#FFE699", 0.62))
	for i in range(12):
		var a := float(i) * (TAU / 12.0) + _anim_t * 0.55
		draw_line(
			halo_pos + Vector2(cos(a), sin(a)) * 88.0,
			halo_pos + Vector2(cos(a), sin(a)) * 124.0,
			Color("#FFF8EC", 0.72),
			4.0,
			true
		)

	var rot := sin(_anim_t * 3.2) * 0.06
	match _catch_id:
		"sardine":
			_draw_catch_sardine(halo_pos, rot, ease_sc)
		"salmon":
			_draw_catch_salmon(halo_pos, rot, ease_sc)
		"tuna":
			_draw_catch_tuna(halo_pos, rot, ease_sc)
		"bottle":
			_draw_catch_bottle(halo_pos, rot, ease_sc)
		_:
			_draw_catch_sardine(halo_pos, rot, ease_sc)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_catch_sardine(pos: Vector2, rot: float, sc: float) -> void:
	# 清爽银蓝小沙丁鱼
	draw_set_transform(pos, rot, Vector2(sc, sc))
	var tail := PackedVector2Array([Vector2(-56, 0), Vector2(-94, -32), Vector2(-84, 0), Vector2(-94, 32)])
	draw_colored_polygon(tail, Color("#8CC2DB"))
	draw_polyline(tail + PackedVector2Array([tail[0]]), COLOR_OUTLINE, 4.0, true)
	draw_set_transform(pos, rot, Vector2(sc * 1.38, sc * 0.78))
	draw_circle(Vector2.ZERO, 48.0, Color("#BBE0F0"))
	draw_arc(Vector2.ZERO, 48.0, 0.0, TAU, 32, COLOR_OUTLINE, 3.6, true)
	draw_set_transform(pos, rot, Vector2(sc, sc))
	draw_arc(Vector2(0, -4), 56.0, PI * 1.15, PI * 1.85, 20, Color("#6FA8C8"), 8.0, true)
	draw_circle(Vector2(36, -6), 7.5, COLOR_OUTLINE)
	draw_circle(Vector2(38, -8), 2.8, Color.WHITE)
	draw_circle(Vector2(42, 8), 6.0, Color("#F49AA0", 0.7))


func _draw_catch_salmon(pos: Vector2, rot: float, sc: float) -> void:
	# 优先展示手绘暖绘本三文鱼贴图，衬上白边徽章感
	var tex := _get_tex("res://assets/textures/food/food_salmon.png")
	if tex != null:
		draw_set_transform(pos, rot, Vector2(sc, sc))
		draw_circle(Vector2.ZERO, 86.0, Color("#FFF8EC", 0.92))
		draw_arc(Vector2.ZERO, 86.0, 0.0, TAU, 36, COLOR_WOOD, 5.0, true)
		var sz := Vector2(142.0, 142.0)
		draw_texture_rect(tex, Rect2(-sz * 0.5, sz), false)
		return
	# 兜底绘本肥美三文鱼
	draw_set_transform(pos, rot, Vector2(sc, sc))
	var tail := PackedVector2Array([Vector2(-60, 0), Vector2(-98, -36), Vector2(-86, 0), Vector2(-98, 36)])
	draw_colored_polygon(tail, Color("#E07A5F"))
	draw_polyline(tail + PackedVector2Array([tail[0]]), COLOR_OUTLINE, 4.0, true)
	draw_set_transform(pos, rot, Vector2(sc * 1.34, sc * 0.88))
	draw_circle(Vector2.ZERO, 52.0, Color("#F29678"))
	draw_arc(Vector2.ZERO, 52.0, 0.0, TAU, 32, COLOR_OUTLINE, 3.6, true)
	draw_set_transform(pos, rot, Vector2(sc, sc))
	draw_circle(Vector2(36, -8), 8.0, COLOR_OUTLINE)
	draw_circle(Vector2(38, -10), 3.0, Color.WHITE)


func _draw_catch_tuna(pos: Vector2, rot: float, sc: float) -> void:
	# 超稀有闪亮金枪鱼
	draw_set_transform(pos, rot, Vector2(sc, sc))
	var tail := PackedVector2Array([Vector2(-64, 0), Vector2(-108, -46), Vector2(-88, 0), Vector2(-108, 46)])
	draw_colored_polygon(tail, Color("#4D88BA"))
	draw_polyline(tail + PackedVector2Array([tail[0]]), COLOR_OUTLINE, 4.0, true)
	# 背鳍与小金鳍
	var fin := PackedVector2Array([Vector2(-18, -42), Vector2(4, -76), Vector2(24, -40)])
	draw_colored_polygon(fin, COLOR_GOLD)
	draw_polyline(fin + PackedVector2Array([fin[0]]), COLOR_OUTLINE, 3.5, true)
	draw_set_transform(pos, rot, Vector2(sc * 1.42, sc * 0.88))
	draw_circle(Vector2.ZERO, 54.0, Color("#FFD766"))
	draw_arc(Vector2.ZERO, 54.0, 0.0, TAU, 36, COLOR_OUTLINE, 3.8, true)
	draw_set_transform(pos, rot, Vector2(sc, sc))
	# 蓝金背部条纹
	var back := PackedVector2Array([
		Vector2(-66, -12), Vector2(-38, -42), Vector2(12, -46), Vector2(54, -26),
		Vector2(66, -4), Vector2(12, -10), Vector2(-42, -6)
	])
	draw_colored_polygon(back, Color("#5695C9"))
	draw_circle(Vector2(42, -8), 8.5, COLOR_OUTLINE)
	draw_circle(Vector2(44, -10), 3.2, Color.WHITE)
	draw_circle(Vector2(46, 10), 7.0, Color("#F48A8A", 0.72))


func _draw_catch_bottle(pos: Vector2, rot: float, sc: float) -> void:
	# 海边奇遇漂流瓶（海玻璃瓶身 + 木塞 + 丝带卷纸信笺）
	draw_set_transform(pos, rot, Vector2(sc, sc))
	var body := Rect2(-44.0, -34.0, 88.0, 108.0)
	draw_rect(body, Color("#A8E1DF", 0.88), true)
	draw_rect(body, COLOR_OUTLINE, false, 4.0)
	# 瓶颈与软木塞
	var neck := Rect2(-20.0, -68.0, 40.0, 36.0)
	draw_rect(neck, Color("#BBEAE8", 0.92), true)
	draw_rect(neck, COLOR_OUTLINE, false, 4.0)
	var cork := Rect2(-16.0, -86.0, 32.0, 24.0)
	draw_rect(cork, COLOR_WOOD, true)
	draw_rect(cork, COLOR_OUTLINE, false, 3.8)
	# 瓶中卷起的暖色信纸与小红丝带
	var scroll := Rect2(-18.0, -14.0, 36.0, 72.0)
	draw_rect(scroll, COLOR_CREAM, true)
	draw_rect(scroll, COLOR_OUTLINE, false, 2.8)
	draw_line(Vector2(-18.0, 22.0), Vector2(18.0, 22.0), Color("#E65C6E"), 7.0)
	# 玻璃高光
	draw_line(Vector2(-30.0, -18.0), Vector2(-30.0, 54.0), Color(1.0, 1.0, 1.0, 0.72), 6.0, true)


func _draw_sparkles() -> void:
	for sp in _sparkles:
		var p: Vector2 = sp["pos"]
		var sz := float(sp["size"])
		var a := clampf(float(sp["life"]) / maxf(0.01, float(sp["max_life"])), 0.0, 1.0)
		draw_line(p + Vector2(-sz, 0.0), p + Vector2(sz, 0.0), Color("#FFD84D", a), 3.4, true)
		draw_line(p + Vector2(0.0, -sz), p + Vector2(0.0, sz), Color("#FFD84D", a), 3.4, true)
		draw_circle(p, sz * 0.24, Color(1.0, 1.0, 1.0, a))


func _quad_bezier(p0: Vector2, p1: Vector2, p2: Vector2, t: float) -> Vector2:
	var inv := 1.0 - t
	return inv * inv * p0 + 2.0 * inv * t * p1 + t * t * p2
