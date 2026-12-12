extends Node2D

## 通用 2.5D 动物逛街 Agent（优先加载正式绘本贴图或扩展包贴图 + Q 弹补间形变，缺省回退几何绘制）
## 按 res://assets/textures/species/<species_id>.png 或 PackLoader 注册路径自动启用。

const TEXTURE_DIR := "res://assets/textures/species/"

const Keepsake := preload("res://world/agents/keepsake.gd")
const VISITS := {
	"shop_cat_meal":"吃一碗热饭", "shop_grilled_fish":"等烤鱼出炉", "shop_catnip_cafe":"和朋友喝茶",
	"shop_massage":"放松爪爪", "shop_capybara_onsen":"泡个暖汤", "shop_dog_bbq":"等香喷喷的烤肉",
	"decor_cat_tree":"爬高高", "housing_cat_house":"回窝睡觉", "decor_bench":"晒太阳",
	"decor_flowers":"追蝴蝶", "decor_lanterns":"逛灯市", "shop_grooming":"梳毛",
}
enum Visit { WALK, WAIT, APPROACH, STAY, RETURN }
var resident: ResidentInstance
var _nameplate: Label
var _keepsake: Node2D
var _target := ""
var _origin := Vector2i.ZERO
var _action := ""
var _visit := Visit.WALK
var _visit_pos: Vector2
var _visit_time := 0.0
var _last_stop := ""
var _pose := Vector2.ZERO
var species: SpeciesData
var astar: AStarGrid2D
var walkable_cells: Array[Vector2i] = []

var _path: Array[Vector2i] = []
var _current_cell: Vector2i = Vector2i(6, 6)
var _move_speed: float = 95.0
var _wait_timer: float = 0.0
var _anim_time: float = 0.0
var _facing_dir: float = 1.0
var _is_moving: bool = false

var _body_pivot: Node2D
var _sprite: Sprite2D
var _has_texture: bool = false

var _bubble: Label
var _bubble_timer: float = 0.0
const CHAT_LINES: Array[String] = ["喵呜~", "想吃三文鱼!", "呼噜噜", "今天好暖和", "哪里有猫薄荷?", "鱼干好香~"]
const DOG_CHAT_LINES: Array[String] = ["汪呜~ 小鱼干也好香!", "摇尾巴~", "大骨头烤好了吗!"]


func setup(s_data: SpeciesData, grid_astar: AStarGrid2D, road_list: Array[Vector2i], start_cell: Vector2i) -> void:
	species = s_data
	astar = grid_astar
	walkable_cells = road_list
	_current_cell = start_cell
	position = IsoGrid.grid_to_world_elev(start_cell, TownMapLayout.get_elevation(start_cell))
	_anim_time = randf() * 6.28
	_wait_timer = randf_range(0.4, 2.0)
	_setup_sprite()
	_create_bubble()
	queue_redraw()


func _resolve_species_texture() -> Texture2D:
	if species == null:
		return null
	var core_path := "%s%s.png" % [TEXTURE_DIR, species.species_id]
	if ResourceLoader.exists(core_path):
		return load(core_path) as Texture2D
	var pack_tex := PackLoader.get_texture(species.species_id)
	if pack_tex != null:
		return pack_tex
	var fallback_path := "res://packs/pack_dogs/assets/%s.png" % species.species_id
	if ResourceLoader.exists(fallback_path):
		return load(fallback_path) as Texture2D
	return null


func _setup_sprite() -> void:
	_has_texture = false
	var tex := _resolve_species_texture()
	if tex == null:
		return

	if _body_pivot == null:
		_body_pivot = Node2D.new()
		add_child(_body_pivot)
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.centered = false
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_body_pivot.add_child(_sprite)

	_sprite.texture = tex
	var tex_size := tex.get_size()
	var target_h := 108.0
	var s := target_h / maxf(1.0, tex_size.y)
	_sprite.offset = Vector2(-tex_size.x * 0.5, -(tex_size.y - tex_size.y * 0.045))
	_sprite.scale = Vector2(s, s)
	_has_texture = true


func _create_bubble() -> void:
	if _bubble != null:
		return
	_bubble = Label.new()
	_bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble.position = Vector2(-180, -151)
	_bubble.custom_minimum_size = Vector2(360, 36)
	_bubble.visible = false
	_bubble.add_theme_color_override("font_color", Color("#4A3525"))
	_bubble.add_theme_color_override("font_outline_color", Color("#FFF8EC"))
	_bubble.add_theme_constant_override("outline_size", 4)
	_bubble.add_theme_font_size_override("font_size", 23)
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bubble)


func bind_resident(inst: ResidentInstance) -> void:
	resident = inst
	_nameplate = Label.new()
	_nameplate.position = Vector2(-115, 2)
	_nameplate.custom_minimum_size = Vector2(230, 30)
	_nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nameplate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nameplate.add_theme_font_size_override("font_size", 25)
	_nameplate.add_theme_color_override("font_color", Color("#4A3525"))
	_nameplate.add_theme_color_override("font_outline_color", Color("#FFF8EC"))
	_nameplate.add_theme_constant_override("outline_size", 7)
	add_child(_nameplate)
	if _body_pivot:
		_keepsake = Keepsake.new()
		_body_pivot.add_child(_keepsake)
	refresh_identity()


func refresh_identity() -> void:
	if not resident:
		return
	_nameplate.text = resident.nickname
	if _keepsake:
		_keepsake.position = Vector2(19,-43)
		if resident.accessory_id in ["crown", "flower"]:
			_keepsake.position = Vector2(26,-88)
		_keepsake.wear(resident.accessory_id)


func is_point_inside(point: Vector2) -> bool:
	return is_visible_in_tree() and Rect2(-60, -107, 120, 139).has_point(to_local(point))


const FAVORITES := {
	"trait_social": ["shop_catnip_cafe", "decor_lanterns", "decor_cat_tree"],
	"trait_neat": ["shop_grooming", "shop_massage", "shop_capybara_onsen"],
	"trait_foodie": ["shop_cat_meal", "shop_grilled_fish", "shop_dog_bbq"],
	"trait_lucky": ["decor_flowers", "decor_lanterns", "decor_cat_tree"],
	"trait_chill": ["decor_bench", "shop_massage", "housing_cat_house"],
}
const REST_SITES := ["housing_cat_house", "shop_capybara_onsen", "shop_massage"]
const SHELTERS := ["shop_catnip_cafe", "shop_cat_meal", "shop_grooming", "housing_cat_house"]
const GREET_RADIUS := 164.0
var _activity := "idle"
var _elapsed := 0.0
var _planned := ""
var _ambient := false
var _partner: Node2D
var _leads := false
var _replied := false
var _cooldown := 0.0
var _previous_kind := ""
var _outing := false


func life_snapshot() -> Dictionary:
	return {
		"activity": _activity, "elapsed": _elapsed,
		"partner_uid": _partner.resident.uid if is_instance_valid(_partner) else "",
		"target_id": _target, "facing": _facing_dir, "speaking": _bubble != null and _bubble.visible,
	}


func _set_activity(value: String) -> void:
	if value != _activity:
		_activity = value
		_elapsed = 0.0


func _clear_ambient() -> void:
	if _ambient:
		_bubble.visible = false
		_bubble_timer = 0.0
		_ambient = false


func _chat(line: String, duration: float) -> void:
	if _bubble == null or (_bubble.visible and not _ambient):
		return
	_bubble.text = line
	_bubble.visible = true
	_bubble_timer = duration
	_ambient = true


func say(text: String, seconds := 3.0) -> void:
	_end_greeting()
	_ambient = false
	_bubble.text = text
	_bubble.visible = true
	_bubble_timer = seconds


func _needs_rest() -> bool:
	return resident.is_tired() or TimeWeatherManager.current_phase_id == "night"


func _available() -> bool:
	return (resident != null and is_inside_tree() and is_processing() and can_process()
		and not is_queued_for_deletion() and is_visible_in_tree() and not _needs_rest()
		and resident.assigned_building_id.is_empty() and _target.is_empty() and _visit == Visit.WALK
		and not _outing and _road_open(_current_cell))


func can_greet() -> bool:
	# 只拦下自由漫步或歇脚的邻居，保留各自的散步路径。
	return (_available() and _cooldown <= 0 and _partner == null and not _bubble.visible
		and _activity in ["walk", "idle"])


func greet(other: Node2D) -> bool:
	if not is_instance_valid(other) or other == self or not can_greet() or not other.can_greet():
		return false
	var offset := other.position - position
	if absf(offset.x) < 60 or offset.length_squared() > GREET_RADIUS * GREET_RADIUS:
		return false
	var first := resident.uid < str(other.resident.uid)
	_begin_greeting(other, first)
	other._begin_greeting(self, not first)
	return true


func _familiar() -> bool:
	return resident.bond_level + _partner.resident.bond_level >= 5


func _begin_greeting(other: Node2D, leads: bool) -> void:
	_partner = other
	_leads = leads
	_replied = false
	_is_moving = false
	_facing_dir = signf(other.position.x - position.x)
	_set_activity("greet")
	if leads:
		var hello := "早呀，邻居！" if TimeWeatherManager.current_phase_id == "morning" else "你好呀！"
		_chat("老地方见？" if _familiar() else hello, 1.65)


func _end_greeting() -> void:
	if _activity != "greet":
		return
	var other := _partner
	_partner = null
	_clear_ambient()
	_set_activity("idle")
	_cooldown = 24.0 if resident.trait_id == "trait_social" else 36.0
	if is_instance_valid(other) and other._partner == self:
		other._end_greeting()


func _greeting_step() -> void:
	if not is_instance_valid(_partner) or not _available() or not _partner._available():
		_end_greeting()
	elif _leads:
		if _elapsed >= 3.8:
			_end_greeting()
		elif _elapsed >= 1.9 and not _replied:
			_replied = true
			_clear_ambient()
			_partner._chat("给你留了座！" if _familiar() else "一起逛逛？", 1.65)


func _exit_tree() -> void:
	stop_visit()
	_visit = Visit.WALK
	_set_activity("idle")


func _road_open(cell: Vector2i) -> bool:
	return astar != null and not astar.is_dirty() and astar.is_in_boundsv(cell) and not astar.is_point_solid(cell)


func refresh_roads(roads: Array[Vector2i]) -> void:
	walkable_cells = roads
	if not _road_open(_current_cell) or not roads.has(_current_cell):
		stop_visit()
		var best := INF
		for cell in roads:
			var point := IsoGrid.grid_to_world_elev(cell, TownMapLayout.get_elevation(cell))
			if _road_open(cell) and position.distance_squared_to(point) < best:
				best = position.distance_squared_to(point)
				_current_cell = cell
		if best < INF:
			position = IsoGrid.grid_to_world_elev(_current_cell, TownMapLayout.get_elevation(_current_cell))
		return
	for cell in _path:
		if not _road_open(cell) or not roads.has(cell):
			stop_visit()
			return


func _release_seat() -> void:
	_outing = false
	if _target != "" and resident and GameManager.visit_slots.get(_target) == resident.uid:
		GameManager.visit_slots.erase(_target)
	_target = ""
	_planned = ""
	_clear_ambient()


func visit_site(key: String, action: String = "") -> bool:
	var entry := GameManager.get_placement(key)
	if not resident or entry.is_empty() or (GameManager.visit_slots.has(key) and _target != key):
		return false
	if GameManager.visit_slots.get(key, resident.uid) != resident.uid:
		return false
	var work := key == resident.assigned_building_id
	if not work and ResidentManager.shop_assignments.has(key):
		return false
	var activity := "work" if work else _site_activity(entry.building_id)
	if activity in ["sun", "butterfly"] and not _outdoors_ok():
		return false
	if not _road_open(_current_cell):
		return false
	var origin: Vector2i = entry.cell
	var data: BuildingData = GameManager.building_catalog[entry.building_id]
	var front := origin + data.footprint - Vector2i.ONE
	var best := Vector2i(-1, -1)
	var distance := INF
	for cell in walkable_cells:
		var d := cell.distance_squared_to(front)
		if d < distance and _road_open(cell):
			distance = d
			best = cell
	if best.x < 0 or distance > 12:
		return false
	var path := astar.get_id_path(_current_cell, best)
	if path.is_empty():
		return false
	_end_greeting()
	_release_seat()
	_planned = activity
	_set_activity("walk")
	_target = key
	GameManager.visit_slots[key] = resident.uid
	_origin = origin
	_action = action if not action.is_empty() else str(VISITS.get(entry.building_id, "打个招呼"))
	_visit_pos = IsoGrid.grid_to_world_elev(front, TownMapLayout.get_elevation(front)) + Vector2(18, 22)
	_path.clear()
	for i in range(1, path.size()):
		_path.append(path[i])
	_visit = Visit.WALK
	_wait_timer = 0.0
	return true


func stop_visit() -> void:
	_end_greeting()
	_release_seat()
	_set_activity("walk")
	_pose = Vector2.ZERO
	_path.clear()
	_visit = Visit.RETURN
	_last_stop = ""
	_previous_kind = ""


func visit_landmark(near: Vector2i, occasion: String) -> void:
	stop_visit()
	var shortest := INF
	for road in walkable_cells:
		var dist := road.distance_squared_to(near)
		if dist < shortest and _road_open(road):
			shortest = dist
			_current_cell = road
	position = IsoGrid.grid_to_world_elev(_current_cell, TownMapLayout.get_elevation(_current_cell))
	_visit = Visit.WALK
	_set_activity("idle")
	_outing = true
	_wait_timer = 6.0
	say(occasion, 4.0)


func _site_activity(kind: String) -> String:
	match kind:
		"decor_bench": return "sun"
		"decor_flowers": return "butterfly"
		"housing_cat_house": return "rest"
	return "visit"


func _outdoors_ok() -> bool:
	return TimeWeatherManager.current_weather != "rainy" and not _needs_rest()


func _plan_visit() -> bool:
	if not resident:
		return false
	# 疲劳和夜间优先休息。白天轮流值班与散步，雨天只去岗位或有遮蔽的地点。
	var resting := _needs_rest()
	var rain := TimeWeatherManager.current_weather == "rainy"
	var job := resident.assigned_building_id
	if not resting and job != "" and job != _last_stop and visit_site(job, "正在值班"):
		return true

	var favorites: Array = FAVORITES.get(resident.trait_id, [])
	var candidates := GameManager.placed_buildings.duplicate()
	candidates.shuffle()
	var ranked: Array = []
	var priorities: Array = REST_SITES if resting else favorites
	for index in priorities.size() + 1:
		ranked.append([])
	for entry in candidates:
		var kind: String = entry.building_id
		if kind == _previous_kind or not VISITS.has(kind) or entry.instance_id == job:
			continue
		if ResidentManager.shop_assignments.has(entry.instance_id) or GameManager.visit_slots.has(entry.instance_id):
			continue
		if (resting or (rain and kind not in SHELTERS)) and kind not in REST_SITES:
			continue
		var rank := priorities.find(kind)
		ranked[rank].append(entry) # -1 是不在偏好表内的备选位置。
	for group in ranked:
		for entry in group:
			var action := "打个盹…" if resting else "在屋檐下听雨" if rain else ""
			if visit_site(entry.instance_id, action):
				if resting or rain:
					_planned = "rest" if resting else "shelter"
				return true
	return false


func check_reservation() -> void:
	if _activity == "greet" and not _available():
		_end_greeting()
	if not _target.is_empty() and _visit_invalid():
		stop_visit()


func _visit_invalid() -> bool:
	var entry := GameManager.get_placement(_target)
	if entry.is_empty() or entry.cell != _origin or GameManager.visit_slots.get(_target) != resident.uid:
		return true
	if _planned == "work":
		return resident.assigned_building_id != _target
	if _planned in ["sun", "butterfly"] and not _outdoors_ok():
		return true
	if _planned == "shelter" and TimeWeatherManager.current_weather != "rainy":
		return true
	return ResidentManager.shop_assignments.has(_target)


func _visit_step(delta: float) -> bool:
	_pose = Vector2.ZERO
	if _target.is_empty() and _visit != Visit.RETURN:
		return false
	check_reservation()
	if _visit == Visit.WALK:
		if not _path.is_empty():
			return false
		_visit = Visit.WAIT
		_visit_time = 0.8
		_set_activity("idle")
		_chat("等个空位…", 0.75)
	_visit_time -= delta
	_is_moving = _visit in [Visit.APPROACH, Visit.RETURN]
	match _visit:
		Visit.WAIT:
			if _visit_time <= 0:
				_visit = Visit.APPROACH
				_set_activity("walk")
		Visit.APPROACH:
			position = position.move_toward(_visit_pos, _move_speed * delta)
			if position.is_equal_approx(_visit_pos):
				_visit = Visit.STAY
				_visit_time = 5.5
				_set_activity(_planned)
				_chat(_action, 4.0)
		Visit.STAY:
			match _target.get_slice("#", 0):
				"decor_bench":
					_pose.y = -44
				"decor_cat_tree":
					_pose.y = -44 - absf(sin(_anim_time * 2.3)) * 32
				"decor_flowers":
					_pose = Vector2(20 * sin(_anim_time * 4), -absf(sin(_anim_time * 4)) * 21)
				"housing_cat_house", "shop_massage":
					_pose.y = 5 * sin(_anim_time * 2)
				_:
					_pose.x = 5 * sin(_anim_time * 3.5)
			if _visit_time <= 0:
				_last_stop = _target
				_previous_kind = _target.get_slice("#", 0)
				_set_activity("walk")
				_release_seat()
				_visit = Visit.RETURN
		Visit.RETURN:
			var road := IsoGrid.grid_to_world_elev(_current_cell, TownMapLayout.get_elevation(_current_cell))
			position = position.move_toward(road, _move_speed * delta)
			if position.is_equal_approx(road):
				_set_activity("idle")
				_wait_timer = 1.3
				_visit = Visit.WALK
	return true


func _process(delta: float) -> void:
	_anim_time += delta
	_elapsed += delta
	_cooldown = maxf(0, _cooldown - delta)
	if _bubble_timer > 0.0:
		_bubble_timer -= delta
		if _bubble_timer <= 0.0 and _bubble:
			_bubble.visible = false

	if not _path.is_empty() and not _road_open(_path[0]):
		refresh_roads(walkable_cells)
	if _activity == "greet":
		_greeting_step()
	elif _visit_step(delta):
		pass
	elif _path.is_empty():
		_is_moving = false
		if _activity in ["sun", "butterfly"]:
			if not _outdoors_ok():
				_clear_ambient()
				_wait_timer = 0.0
			elif _activity == "butterfly":
				_pose = Vector2(18 * sin(_elapsed * 4), -absf(sin(_elapsed * 4)) * 16)
		elif _activity != "rest":
			_set_activity("idle")
		_wait_timer -= delta
		if _wait_timer <= 0.0:
			_pick_next_destination()
	else:
		_set_activity("walk")
		_is_moving = true
		var next_cell: Vector2i = _path[0]
		var target_pos := IsoGrid.grid_to_world_elev(next_cell, TownMapLayout.get_elevation(next_cell))
		var diff := target_pos - position
		if absf(diff.x) > 1.0:
			_facing_dir = 1.0 if diff.x >= 0.0 else -1.0
		var step := _move_speed * delta
		if diff.length() <= step:
			position = target_pos
			_current_cell = next_cell
			_path.remove_at(0)
			if _path.is_empty() and _target.is_empty():
				_wait_timer = randf_range(1.2, 3.2)
				if randf() < 0.35:
					_show_random_chat()
		else:
			position += diff.normalized() * step

	if _has_texture and _body_pivot != null:
		var bounce_y: float = -absf(sin(_anim_time * 11.0)) * 5.5 if _is_moving else 0.0
		var squash: float = 1.0 + (sin(_anim_time * 22.0) * 0.05 if _is_moving else sin(_anim_time * 3.0) * 0.025)
		var tilt: float = sin(_anim_time * 11.0) * 0.045 if _is_moving else sin(_anim_time * 1.8) * 0.015
		_body_pivot.position = Vector2(0.0, bounce_y) + _pose
		if resident and _nameplate.text != resident.nickname:
			_nameplate.text = resident.nickname
		_body_pivot.scale = Vector2(_facing_dir / squash, squash)
		_body_pivot.rotation = tilt
	else:
		queue_redraw()


func _pick_next_destination() -> void:
	_outing = false
	_set_activity("idle")
	_wait_timer = 2.0
	if not _road_open(_current_cell) or walkable_cells.is_empty():
		return
	var rest := resident != null and _needs_rest()
	var due := resident != null and resident.assigned_building_id != "" and resident.assigned_building_id != _last_stop
	if (rest or due or randf() < 0.72) and _plan_visit():
		return
	if rest and _previous_kind != "nap":
		_previous_kind = "nap"
		_wait_timer = 6.0
		_set_activity("rest")
		_chat("眯一小会儿…", 2.3)
		return
	# 初始街区还没有花坛与长椅时，也可以在散步间隙停下来玩。
	if resident and _outdoors_ok() and not due and _previous_kind != "play":
		var playful := resident.trait_id in ["trait_lucky", "trait_chill"]
		if randf() < (0.55 if playful else 0.25):
			_previous_kind = "play"
			_wait_timer = 4.5
			var chase := resident.trait_id == "trait_lucky" or (not playful and randf() < 0.5)
			_set_activity("butterfly" if chase else "sun")
			_chat("蝴蝶，等等我！" if chase else "暖洋洋…", 1.8)
			return
	_previous_kind = ""
	_last_stop = ""
	var dest: Vector2i = walkable_cells.pick_random()
	if dest == _current_cell or not _road_open(dest):
		return
	var id_path := astar.get_id_path(_current_cell, dest)
	_path.clear()
	for i in range(1, id_path.size()):
		_path.append(id_path[i])


func _show_random_chat() -> void:
	if _bubble == null or _bubble.visible:
		return
	if TimeWeatherManager.current_weather == "rainy":
		_chat("雨点在敲小鼓…", 2.2)
		return
	_ambient = true
	var inst: ResidentInstance = null
	if species != null and ResidentManager != null:
		inst = resident
	if inst != null:
		if inst.stamina <= ResidentInstance.TIRED_STAMINA_THRESHOLD and inst.assigned_building_id == "":
			if randf() < 0.65:
				_bubble.text = "💤 正在小憩回体..."
				_bubble.visible = true
				_bubble_timer = 2.4
				return
		elif inst.stamina <= ResidentInstance.TIRED_STAMINA_THRESHOLD and inst.assigned_building_id != "":
			if randf() < 0.55:
				_bubble.text = "💤 困啦，想换班休息~"
				_bubble.visible = true
				_bubble_timer = 2.4
				return
		var trait_line: String = ResidentManager.get_trait_chat_line(inst.trait_id)
		if not trait_line.is_empty() and randf() < 0.40:
			_bubble.text = trait_line
			_bubble.visible = true
			_bubble_timer = 2.4
			return
	var pool: Array[String] = CHAT_LINES
	if species != null:
		var pack_lines := PackLoader.get_chat_lines(species.animal_group)
		if not pack_lines.is_empty():
			pool = pack_lines
		elif species.animal_group == "dog":
			pool = DOG_CHAT_LINES
	_bubble.text = pool[randi() % pool.size()]
	_bubble.visible = true
	_bubble_timer = 2.2


func _draw() -> void:
	if species == null:
		return

	# 1. 统一脚底椭圆暖棕投影（贴图与兜底绘制共享）
	draw_set_transform(Vector2(0, -1), 0.0, Vector2(1.22, 0.44))
	draw_circle(Vector2.ZERO, 22.0 if _has_texture else 18.0, Color("#4A3525", 0.20))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if _has_texture:
		return

	var outline := Color("#4A3525")
	var bounce_y: float = -absf(sin(_anim_time * 10.0)) * 7.0 if _is_moving else 0.0
	var squash: float = 1.0 + (sin(_anim_time * 20.0) * 0.07 if _is_moving else sin(_anim_time * 3.0) * 0.03)
	var tail_swing: float = sin(_anim_time * 6.0) * 7.0

	draw_set_transform(Vector2(0, bounce_y), 0.0, Vector2(_facing_dir / squash, squash))

	draw_line(Vector2(-12, -12), Vector2(-24, -22 + tail_swing), species.primary_color, 6.0, true)
	draw_line(Vector2(-12, -12), Vector2(-24, -22 + tail_swing), outline, 1.8, true)

	draw_circle(Vector2(0, -14), 15.0, species.primary_color)
	draw_circle(Vector2(2, -12), 9.0, species.secondary_color)
	draw_arc(Vector2(0, -14), 15.0, 0.0, TAU, 24, outline, 2.2, true)

	var head_pos := Vector2(2, -32)
	var ear_l := PackedVector2Array([head_pos + Vector2(-12, -6), head_pos + Vector2(-10, -21), head_pos + Vector2(-2, -11)])
	var ear_r := PackedVector2Array([head_pos + Vector2(12, -6), head_pos + Vector2(10, -21), head_pos + Vector2(2, -11)])
	draw_colored_polygon(ear_l, species.primary_color)
	draw_colored_polygon(ear_r, species.primary_color)
	draw_polyline(ear_l + PackedVector2Array([ear_l[0]]), outline, 2.0, true)
	draw_polyline(ear_r + PackedVector2Array([ear_r[0]]), outline, 2.0, true)

	draw_circle(head_pos, 14.0, species.primary_color)
	draw_arc(head_pos, 14.0, 0.0, TAU, 24, outline, 2.2, true)

	draw_circle(head_pos + Vector2(4, -2), 2.2, outline)
	draw_circle(head_pos + Vector2(10, -2), 2.2, outline)
	draw_circle(head_pos + Vector2(7, 2), 1.8, Color("#E88C8C"))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
