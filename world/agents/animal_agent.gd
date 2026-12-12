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


func say(text: String, seconds := 3.0) -> void:
	_bubble.text = text
	_bubble.visible = true
	_bubble_timer = seconds


func _exit_tree() -> void:
	_release_seat()


func _release_seat() -> void:
	if _target != "" and resident and GameManager.visit_slots.get(_target) == resident.uid:
		GameManager.visit_slots.erase(_target)
	_target = ""


func visit_site(key: String, action: String = "") -> bool:
	var entry := GameManager.get_placement(key)
	if not resident or entry.is_empty() or GameManager.visit_slots.get(key, resident.uid) != resident.uid:
		return false
	var origin: Vector2i = entry.cell
	var data: BuildingData = GameManager.building_catalog[entry.building_id]
	var front := origin + data.footprint - Vector2i.ONE
	var best := Vector2i(-1, -1)
	var distance := INF
	for cell in walkable_cells:
		var d := cell.distance_squared_to(front)
		if d < distance and not astar.is_point_solid(cell):
			distance = d
			best = cell
	if best.x < 0 or distance > 12:
		return false
	var path := astar.get_id_path(_current_cell, best)
	if path.is_empty():
		return false
	_release_seat()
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
	_release_seat()
	_path.clear()
	_visit = Visit.RETURN
	_last_stop = ""


func visit_landmark(near: Vector2i, occasion: String) -> void:
	stop_visit()
	var shortest := INF
	for road in walkable_cells:
		var dist := road.distance_squared_to(near)
		if dist < shortest and not astar.is_point_solid(road):
			shortest = dist
			_current_cell = road
	position = IsoGrid.grid_to_world_elev(_current_cell, TownMapLayout.get_elevation(_current_cell))
	_visit = Visit.WALK
	_wait_timer = 6.0
	say(occasion, 4.0)


func _plan_visit() -> bool:
	if resident == null:
		return false
	var fav: Array = []
	if resident.is_tired() or TimeWeatherManager.current_phase_id == "night":
		fav = ["housing_cat_house", "decor_lanterns", "shop_capybara_onsen", "decor_bench"]
	elif TimeWeatherManager.current_weather == "rainy":
		fav = ["shop_catnip_cafe", "shop_cat_meal", "shop_grooming"]
	elif not resident.assigned_building_id.is_empty() and _last_stop != resident.assigned_building_id:
		if visit_site(resident.assigned_building_id, "正在值班"):
			return true
	var candidates := GameManager.placed_buildings.duplicate()
	candidates.shuffle()
	for entry in candidates:
		if entry.instance_id == _last_stop or not VISITS.has(entry.building_id):
			continue
		if not fav.is_empty() and not fav.has(entry.building_id):
			continue
		var action := "在屋檐下听雨" if TimeWeatherManager.current_weather == "rainy" and entry.building_id.begins_with("shop_") else ""
		if visit_site(entry.instance_id, action):
			return true
	return false


func _visit_step(delta: float) -> bool:
	_pose = Vector2.ZERO
	if _target.is_empty() and _visit != Visit.RETURN:
		return false
	if _target != "":
		var entry := GameManager.get_placement(_target)
		if entry.is_empty() or entry.cell != _origin:
			_path.clear()
			_release_seat()
			_visit = Visit.RETURN
	if _visit == Visit.WALK:
		if not _path.is_empty():
			return false
		_visit = Visit.WAIT
		_visit_time = 0.8
		say("等个空位…", 0.75)
	_visit_time -= delta
	_is_moving = _visit in [Visit.APPROACH, Visit.RETURN]
	match _visit:
		Visit.WAIT:
			if _visit_time <= 0:
				_visit = Visit.APPROACH
		Visit.APPROACH:
			position = position.move_toward(_visit_pos, _move_speed * delta)
			if position.is_equal_approx(_visit_pos):
				_visit = Visit.STAY
				_visit_time = 5.5
				say(_action, 4.0)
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
				_release_seat()
				_visit = Visit.RETURN
		Visit.RETURN:
			var road := IsoGrid.grid_to_world_elev(_current_cell, TownMapLayout.get_elevation(_current_cell))
			position = position.move_toward(road, _move_speed * delta)
			if position.is_equal_approx(road):
				_wait_timer = 1.3
				_visit = Visit.WALK
	return true


func _process(delta: float) -> void:
	_anim_time += delta
	if _bubble_timer > 0.0:
		_bubble_timer -= delta
		if _bubble_timer <= 0.0 and _bubble:
			_bubble.visible = false

	if _visit_step(delta):
		pass
	elif _path.is_empty():
		_is_moving = false
		_wait_timer -= delta
		if _wait_timer <= 0.0:
			_pick_next_destination()
	else:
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
	if astar == null or walkable_cells.is_empty():
		_wait_timer = 2.0
		return
	if randf() < 0.72 and _plan_visit():
		return
	var dest: Vector2i = walkable_cells[randi() % walkable_cells.size()]
	if dest == _current_cell:
		_wait_timer = 1.0
		return
	var id_path := astar.get_id_path(_current_cell, dest)
	_path.clear()
	for i in range(1, id_path.size()):
		_path.append(id_path[i])


func _show_random_chat() -> void:
	if _bubble == null:
		return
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
