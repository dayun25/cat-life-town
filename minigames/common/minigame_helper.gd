class_name MiniGameHelper
extends RefCounted

## 六大店铺小游戏共用工具库
## 负责：上下文解析、店员个体增益、VIP/节庆演出信息、虚拟库存账本（严禁局内直接改库）、
## 结算结果拼装、输入去重与可访问性高对比度样式。


static func build_result(ctx: MiniGameContext, fallback_building_id: String) -> MiniGameResult:
	var res := MiniGameResult.new()
	if ctx != null:
		res.building_id = ctx.building_id if not ctx.building_id.is_empty() else fallback_building_id
		res.instance_id = ctx.instance_id
		res.shift_id = ctx.shift_id
	else:
		res.building_id = fallback_building_id
	res.completed = false
	res.full_clear = false
	res.stars = 0
	res.coins_earned = 0
	res.fish_earned = 0
	res.fish_used = 0
	res.items_used = {}
	res.items_earned = {}
	res.accessory_id = ""
	res.fever_duration_sec = 0.0
	res.staff_tip = 0
	res.festival_tip = 0
	return res


static func resolve_building_id(ctx: MiniGameContext, fallback_id: String) -> String:
	if ctx != null and not ctx.building_id.is_empty():
		return ctx.building_id
	return fallback_id


static func resolve_building_level(ctx: MiniGameContext, building_id: String) -> int:
	if ctx != null and ctx.building_level > 0:
		return ctx.building_level
	if GameManager != null and GameManager.has_method("get_shop_level"):
		return maxi(1, int(GameManager.get_shop_level(building_id)))
	return 1


static func is_vip_shift(ctx: MiniGameContext, building_id: String) -> bool:
	if ctx != null and (ctx.is_vip or ctx.trigger_reason == "vip"):
		return true
	if EventManager != null and EventManager.has_method("get_active_vip_shop_id"):
		return str(EventManager.get_active_vip_shop_id()) == building_id
	return false


static func is_festival_shift(ctx: MiniGameContext) -> bool:
	if ctx != null and ctx.is_festival:
		return true
	if EventManager != null and EventManager.has_method("is_festival_active"):
		return bool(EventManager.is_festival_active())
	return false


static func get_vip_persona() -> Dictionary:
	if EventManager != null and EventManager.has_method("get_active_event"):
		var ev: Dictionary = EventManager.get_active_event()
		if str(ev.get("id", "")) == "vip_visit":
			return {
				"name": str(ev.get("vip_name", "美食家布偶评审")),
				"species_id": str(ev.get("vip_species_id", "cat_ragdoll")),
			}
	return {
		"name": "美食家布偶评审",
		"species_id": "cat_ragdoll",
	}


## 解析当前局内上岗店员信息与真实可感知的局内增益（P2-03）
static func resolve_staff_profile(ctx: MiniGameContext, building_id: String) -> Dictionary:
	var inst: ResidentInstance = null
	var sp: SpeciesData = null
	var has_site := ctx != null and not ctx.instance_id.is_empty()

	if ResidentManager != null:
		# 指定了分店就以该岗位为准，空岗时不能借用首店员工。
		if has_site:
			inst = ResidentManager.get_assigned_instance(ctx.instance_id)
		elif not building_id.is_empty():
			inst = ResidentManager.get_assigned_instance(building_id)
		# 旧上下文仍允许用 uid 或 species_id 指定员工。
		if not has_site and inst == null and ctx != null and not ctx.assigned_staff_ids.is_empty():
			for raw_id in ctx.assigned_staff_ids:
				var sid := str(raw_id)
				if sid.is_empty():
					continue
				inst = ResidentManager.get_instance_by_uid(sid)
				if inst == null:
					inst = ResidentManager.get_instance_for_species(sid)
				if inst != null:
					break
		if inst != null:
			sp = ResidentManager.species_catalog.get(inst.species_id) as SpeciesData
		elif not has_site and ctx != null and not ctx.assigned_staff_ids.is_empty():
			var first_id := str(ctx.assigned_staff_ids[0])
			sp = ResidentManager.species_catalog.get(first_id) as SpeciesData

	var staff_bonus: float = 1.0
	if ctx != null and ctx.staff_bonus > 0.0 and (not has_site or inst != null):
		staff_bonus = maxf(1.0, ctx.staff_bonus)
	elif inst != null and ResidentManager != null:
		var site_key: String = ctx.instance_id if (ctx != null and not ctx.instance_id.is_empty()) else building_id
		staff_bonus = maxf(1.0, ResidentManager.get_shop_talent_multiplier(site_key))

	var has_staff: bool = inst != null or sp != null or staff_bonus > 1.001
	var display_name: String = ""
	var species_id: String = ""
	var level: int = 1
	var bond_level: int = 1
	var mood: float = 100.0
	var stamina: float = 100.0
	var trait_id: String = ""
	var trait_name: String = ""
	var chat_line: String = ""
	var is_talent_match: bool = false

	if inst != null:
		display_name = inst.nickname
		species_id = inst.species_id
		level = inst.level
		bond_level = inst.bond_level
		mood = inst.mood
		stamina = inst.stamina
		trait_id = inst.trait_id
		if ResidentManager != null:
			trait_name = ResidentManager.get_trait_name(trait_id)
			chat_line = ResidentManager.get_trait_chat_line(trait_id)
	elif sp != null:
		display_name = sp.display_name
		species_id = sp.species_id

	if sp != null and sp.talent_shop_id == building_id:
		is_talent_match = true

	# 计算具体可观察的局内玩法加成
	var patience_mult: float = 1.0
	var forgive_mult: float = 1.0
	var rare_weight_bonus: int = 0
	var speed_bonus: float = 0.0

	if has_staff:
		var mood_factor: float = 1.0 if mood >= 50.0 else 0.65
		var tired_factor: float = 0.55 if stamina <= 30.0 else 1.0
		var eff: float = mood_factor * tired_factor
		patience_mult = 1.0 + (0.12 + float(bond_level - 1) * 0.04 + (0.08 if trait_id == "trait_social" else 0.0)) * eff
		forgive_mult = 1.0 + (0.10 + float(level - 1) * 0.02 + (0.10 if trait_id == "trait_neat" or trait_id == "trait_chill" else 0.0)) * eff
		rare_weight_bonus = int(round((6.0 + float(bond_level * 3) + (8.0 if trait_id == "trait_lucky" else 0.0) + (6.0 if is_talent_match else 0.0)) * eff))
		speed_bonus = (0.08 + float(level - 1) * 0.02 + (0.08 if is_talent_match else 0.0)) * eff

	var summary_tag: String = ""
	if has_staff:
		var parts: Array[String] = []
		if not display_name.is_empty():
			parts.append("值班:%s Lv.%d %d♥" % [display_name, level, bond_level])
		else:
			parts.append("店员协助")
		if is_talent_match:
			parts.append("擅长岗位")
		if not trait_name.is_empty():
			parts.append(trait_name)
		var pct: int = int(round((staff_bonus - 1.0) * 100.0))
		if pct > 0:
			parts.append("小费+%d%%" % pct)
		summary_tag = " · ".join(parts)

	return {
		"has_staff": has_staff,
		"instance": inst,
		"species": sp,
		"species_id": species_id,
		"name": display_name,
		"level": level,
		"bond_level": bond_level,
		"mood": mood,
		"stamina": stamina,
		"trait_id": trait_id,
		"trait_name": trait_name,
		"chat_line": chat_line,
		"is_talent_match": is_talent_match,
		"staff_bonus": staff_bonus,
		"patience_mult": patience_mult,
		"forgive_mult": forgive_mult,
		"rare_weight_bonus": rare_weight_bonus,
		"speed_bonus": speed_bonus,
		"summary_tag": summary_tag,
	}


## 根据基础收入计算店员小费与节庆额外小费
static func compute_bonus_tips(base_coins: int, staff_profile: Dictionary, is_festival: bool) -> Dictionary:
	var safe_base: int = maxi(0, base_coins)
	if safe_base <= 0:
		return {"staff_tip": 0, "festival_tip": 0}
	var staff_bonus: float = float(staff_profile.get("staff_bonus", 1.0))
	var staff_tip: int = int(round(float(safe_base) * maxf(0.0, staff_bonus - 1.0)))
	var festival_tip: int = int(round(float(safe_base) * 0.25)) if is_festival else 0
	return {
		"staff_tip": staff_tip,
		"festival_tip": festival_tip,
	}


## 读取当前虚拟可用库存（局内绝不修改 InventoryManager，只读取初始快照并扣除本局已消耗）
static func read_initial_stock(ctx: MiniGameContext) -> Dictionary:
	var snap: Dictionary = {}
	if InventoryManager != null:
		for entry in InventoryManager.ITEM_CATALOG:
			var iid: String = str(entry.get("id", ""))
			if not iid.is_empty():
				snap[iid] = InventoryManager.get_count(iid)
	if ctx != null and ctx.available_fish > 0 and not snap.has("fish_common"):
		snap["fish_common"] = ctx.available_fish
	elif not snap.has("fish_common"):
		snap["fish_common"] = EconomyManager.fish if EconomyManager != null else 0
	return snap


static func get_virtual_count(initial_stock: Dictionary, used_items: Dictionary, fish_used: int, item_id: String) -> int:
	var init_val: int = int(initial_stock.get(item_id, 0))
	if item_id == "fish_common":
		return maxi(0, init_val - fish_used)
	return maxi(0, init_val - int(used_items.get(item_id, 0)))


static func get_warehouse_capacity() -> int:
	if InventoryManager != null:
		return maxi(10, InventoryManager.capacity)
	return 60


## 获取某店铺已研发解锁的菜谱列表（确保至少返回初始菜谱）
static func get_unlocked_shop_recipes(shop_id: String) -> Array[Dictionary]:
	var all_list: Array[Dictionary] = RecipeCatalog.get_recipes_for_shop(shop_id)
	var unlocked: Array[Dictionary] = []
	for entry in all_list:
		var rid: String = str(entry.get("id", ""))
		var is_open: bool = bool(entry.get("starter", false))
		if RecipeManager != null and RecipeManager.has_method("is_unlocked"):
			is_open = RecipeManager.is_unlocked(rid)
		if is_open:
			unlocked.append(entry)
	if unlocked.is_empty() and not all_list.is_empty():
		unlocked.append(all_list[0])
	return unlocked


static func get_featured_recipe_id(shop_id: String) -> String:
	if RecipeManager != null and RecipeManager.has_method("get_featured_recipe"):
		return str(RecipeManager.get_featured_recipe(shop_id))
	return ""


## 加载物种贴图（优先主目录，其次 PackLoader 扩展包贴图，P1-08）
static func load_species_texture(species_id: String) -> Texture2D:
	if species_id.is_empty():
		return null
	var core_path: String = "res://assets/textures/species/%s.png" % species_id
	if ResourceLoader.exists(core_path):
		return load(core_path) as Texture2D
	if PackLoader != null and PackLoader.has_method("get_texture"):
		var pack_tex: Texture2D = PackLoader.get_texture(species_id)
		if pack_tex != null:
			return pack_tex
	var fallbacks: Dictionary = {
		"dog_corgi": "res://packs/pack_dogs/assets/dog_corgi.png",
		"dog_shiba": "res://packs/pack_dogs/assets/dog_shiba.png",
		"capybara_yuzu": "res://packs/pack_capybara/assets/capybara_yuzu.png",
		"capybara_onsen": "res://packs/pack_capybara/assets/capybara_onsen.png",
	}
	if fallbacks.has(species_id) and ResourceLoader.exists(str(fallbacks[species_id])):
		return load(str(fallbacks[species_id])) as Texture2D
	return null


## 判断是否为触屏模拟鼠标事件（防止移动端鼠标+触控双重触发，P1-11）
static func is_emulated_mouse(event: InputEvent) -> bool:
	if event is InputEventMouseButton or event is InputEventMouseMotion:
		return event.device == InputEvent.DEVICE_ID_EMULATION
	return false


## 为小游戏按钮应用符合 WCAG AA 对比度与键盘焦点可见性的绘本风格（P3-07）
static func style_accessible_button(btn: Button, variant: String = "cream", radius: int = 18) -> void:
	if btn == null:
		return
	var base := Color("#FDEFD5")
	var hover := Color("#FFF5E2")
	var pressed := Color("#EBCFA4")
	var text_col := StorybookUI.COL_INK

	match variant:
		"coral":
			# 加深珊瑚橘保证白字对比度 >= 4.5:1
			base = Color("#C2552D")
			hover = Color("#D46238")
			pressed = Color("#9F411E")
			text_col = Color("#FFFDF8")
		"mint":
			# 加深柔薄荷绿保证白字对比度 >= 4.5:1
			base = Color("#347A53")
			hover = Color("#3F8D62")
			pressed = Color("#265E3F")
			text_col = Color("#FFFDF8")
		"gold":
			base = Color("#F5C356")
			hover = Color("#FAD072")
			pressed = Color("#D6A035")
			text_col = StorybookUI.COL_INK
		"danger":
			base = Color("#B83B3B")
			hover = Color("#CC4B4B")
			pressed = Color("#942C2C")
			text_col = Color("#FFFDF8")
		"wood":
			base = Color("#E7C8A0")
			hover = Color("#F0D5B2")
			pressed = Color("#CFA77A")
			text_col = StorybookUI.COL_INK
		"cream":
			base = Color("#FDEFD5")
			hover = Color("#FFF5E2")
			pressed = Color("#EBCFA4")
			text_col = StorybookUI.COL_INK

	btn.add_theme_stylebox_override("normal", StorybookUI.make_button_box(base, StorybookUI.COL_INK, 6, radius, 14.0, 10.0, 3))
	btn.add_theme_stylebox_override("hover", StorybookUI.make_button_box(hover, StorybookUI.COL_INK, 6, radius, 14.0, 10.0, 4))
	btn.add_theme_stylebox_override("pressed", StorybookUI.make_button_box(pressed, StorybookUI.COL_INK, 3, radius, 14.0, 12.0, 1))
	btn.add_theme_stylebox_override("disabled", StorybookUI.make_button_box(StorybookUI.COL_DISABLED_BG, StorybookUI.COL_DISABLED_BORDER, 4, radius, 14.0, 10.0, 0))

	var focus_sb := StyleBoxFlat.new()
	focus_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	focus_sb.border_color = Color("#FF9E2C")
	focus_sb.set_border_width_all(4)
	focus_sb.set_corner_radius_all(radius + 2)
	focus_sb.expand_margin_left = 3.0
	focus_sb.expand_margin_right = 3.0
	focus_sb.expand_margin_top = 3.0
	focus_sb.expand_margin_bottom = 3.0
	btn.add_theme_stylebox_override("focus", focus_sb)

	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_focus_color", text_col)
	btn.add_theme_color_override("font_disabled_color", StorybookUI.COL_DISABLED_TEXT)


## 在舞台绘制安全字体（避免硬编码 ThemeDB.fallback_font 导致中文缺字，P3-04）
static func get_stage_font(ctrl: Control) -> Font:
	if ctrl != null:
		var f: Font = ctrl.get_theme_default_font()
		if f != null:
			return f
	return ThemeDB.fallback_font


static func play_sfx_safe(sfx_key: String, volume_db: float = -2.0, pitch_jitter: float = 0.05, min_interval_sec: float = 0.0) -> void:
	if AudioManager != null and AudioManager.has_method("play_sfx"):
		AudioManager.play_sfx(sfx_key, volume_db, pitch_jitter, min_interval_sec)


## 后台或失焦时向节点树内所有 BaseButton 发送 NOTIFICATION_SCROLL_BEGIN 取消按住手势，
## 维持开关状态与键盘焦点，防止恢复前台后旧松手误触 pressed/toggled。
static func cancel_held_buttons(root: Node) -> void:
	if root == null or not is_instance_valid(root):
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is BaseButton:
			(node as BaseButton).notification(Control.NOTIFICATION_SCROLL_BEGIN)
		for child in node.get_children():
			stack.append(child)
