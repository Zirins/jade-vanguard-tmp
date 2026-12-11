class_name HeroesWayStage
extends Node2D

const ENEMY_SCENE: PackedScene = preload("res://scenes/units/EnemyUnit.tscn")

const GROUND_Y := 548.0
const CAMERA_Y := 360.0
const MARCH_SPEED := 80.0
const START_X := 420.0
const STAGE_MIN_X := 0.0
const GATE_X := 2420.0
const STAGE_END_X := 2680.0
const CAMERA_PAN_SPEED := 650.0
const GATE_MAX_HP := 180
const ARENA_AT := 2420.0
const BOSS_AHEAD := 560.0

const STAGE_PACKS: Array = [
	{"pack_id": 1, "positions": [850.0, 960.0], "kind": "jiangshi"},
	{"pack_id": 2, "positions": [1450.0, 1545.0, 1640.0], "kind": "jiangshi"},
	{"pack_id": 3, "positions": [2050.0, 2150.0, 2250.0], "kind": "jiangshi"},
]

enum Phase { MARCH, TRASH, ADVANCE, GATE, BOSS, VICTORY }

signal gold_changed(total: int)
signal exp_changed(level: int, current: int, needed: int)
signal banner_changed(text: String)
signal boss_changed(boss_unit: EnemyUnit)
signal stage_cleared(stage_code: String)

@export var solo_sword_mode := true
@export var enable_boss := false

var phase: Phase = Phase.TRASH
var march_x := START_X
var camera_x := 640.0
var gold := 0
var level := 1
var exp := 0
var reduce_flash := false
var heroes: Array[HeroUnit] = []
var bench_heroes: Array[HeroUnit] = []
var boss: EnemyUnit

var gate_max_hp := GATE_MAX_HP
var gate_hp := GATE_MAX_HP
var gate_destroyed := false

var _zone_active := false
var _zone := Rect2()
var _flash_active := false
var _flash_time := 0.0
var _flash_kind := ""
var _strike := 0.0
var _visual_t := 0.0
var _hit_stop_id := 0
var _gate_flash := 0.0
var _gate_shake := 0.0
var _flash_rect: ColorRect
var _warn: Label
var _drag: HeroUnit
var _panning := false
var _pan_last_x := 0.0

@onready var camera: ShakeCamera = $Camera2D
@onready var hud = $BattleHud


func _ready() -> void:
	add_to_group("stage")
	$Bolts.add_to_group("bolts")
	heroes.clear()
	bench_heroes.clear()
	for child in $Units.get_children():
		if child is HeroUnit:
			var hero: HeroUnit = child as HeroUnit
			var inactive: bool = (solo_sword_mode and hero.role != "sword") or not hero.visible or hero.process_mode == Node.PROCESS_MODE_DISABLED
			if inactive:
				hero.visible = false
				hero.process_mode = Node.PROCESS_MODE_DISABLED
				if hero.is_in_group("heroes"):
					hero.remove_from_group("heroes")
				bench_heroes.append(hero)
			else:
				hero.visible = true
				hero.process_mode = Node.PROCESS_MODE_INHERIT
				if not hero.is_in_group("heroes"):
					hero.add_to_group("heroes")
				heroes.append(hero)
	heroes.sort_custom(func(a: HeroUnit, b: HeroUnit) -> bool: return a.slot_index < b.slot_index)
	for hero in heroes:
		hero.global_position = Vector2(march_x + hero.slot_offset, GROUND_Y)
		hero.goal_x = hero.global_position.x
		hero.set_ground(GROUND_Y)

	_prespawn_stage_packs()
	_build_overlay()
	hud.bind(self)

	camera_x = _clamp_camera_x(START_X + 220.0)
	camera.snap_to(Vector2(camera_x, CAMERA_Y))
	gold_changed.emit(gold)
	exp_changed.emit(level, exp, CombatRules.EXP_PER_LEVEL)
	_emit_stage_banner()


func _prespawn_stage_packs() -> void:
	var slot_counter: int = 0
	for item in STAGE_PACKS:
		var pack: Dictionary = item
		var pid: int = int(pack["pack_id"])
		var kind_name: String = String(pack["kind"])
		var positions: Array = pack["positions"]
		for px in positions:
			var foe: EnemyUnit = _spawn_enemy(kind_name, float(px))
			foe.pack_id = pid
			foe.line_slot = slot_counter
			foe.home_x = float(px)
			slot_counter += 1
	phase = Phase.TRASH if _living_grunts() > 0 else Phase.GATE


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	_visual_t += delta
	if _flash_active:
		_flash_time += delta
	if _strike > 0.0:
		_strike = maxf(_strike - delta, 0.0)
	if _gate_flash > 0.0:
		_gate_flash = maxf(_gate_flash - delta, 0.0)
	if _gate_shake > 0.0:
		_gate_shake = maxf(_gate_shake - delta, 0.0)
	_tick_manual_camera(delta)
	advance(delta)
	_update_flash()
	queue_redraw()


func _tick_manual_camera(delta: float) -> void:
	if _panning:
		return
	var dir_x: float = 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir_x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir_x += 1.0
	if dir_x != 0.0:
		pan_camera(dir_x * CAMERA_PAN_SPEED * delta, false)


func pan_camera(delta_x: float, instant: bool = false) -> void:
	camera_x = _clamp_camera_x(camera_x + delta_x)
	if camera:
		camera.set_manual_target(Vector2(camera_x, CAMERA_Y), instant)


func camera_min_center_x() -> float:
	var half_w: float = get_viewport_rect().size.x * 0.5
	if half_w <= 1.0:
		half_w = 640.0
	return STAGE_MIN_X + half_w


func camera_max_center_x() -> float:
	var half_w: float = get_viewport_rect().size.x * 0.5
	if half_w <= 1.0:
		half_w = 640.0
	return maxf(STAGE_END_X - half_w, camera_min_center_x())


func _clamp_camera_x(x: float) -> float:
	return clampf(x, camera_min_center_x(), camera_max_center_x())


func advance(delta: float) -> void:
	if phase == Phase.VICTORY:
		_steer_heroes()
		return

	var any_lifted: bool = _any_hero_lifted()
	var gate_front: float = gate_stop_x()
	var remaining: int = _living_grunts()

	if remaining > 0:
		phase = Phase.TRASH
		var lead: EnemyUnit = _front_grunt_ahead_of(_lead_hero_x())
		if lead == null:
			lead = _front_grunt()
		if lead and not any_lifted:
			var contact: float = lead.global_position.x - CombatRules.MELEE_STOP_GAP
			if march_x < contact:
				march_x = minf(contact, march_x + MARCH_SPEED * delta)
			elif march_x > contact:
				march_x = maxf(contact, march_x - MARCH_SPEED * delta)
	elif enable_boss:
		if phase != Phase.BOSS:
			if not any_lifted:
				march_x = minf(march_x + MARCH_SPEED * delta, ARENA_AT)
			if march_x >= ARENA_AT:
				_spawn_boss()
				phase = Phase.BOSS
				march_x = boss.global_position.x - CombatRules.TANK_GAP
				banner_changed.emit("Glacier Dragon")
		elif boss and is_instance_valid(boss) and not boss.dead:
			march_x = boss.global_position.x - CombatRules.TANK_GAP
	else:
		if phase != Phase.GATE:
			phase = Phase.GATE
			_emit_stage_banner()
		if not any_lifted:
			march_x = minf(march_x + MARCH_SPEED * delta, gate_front)

	_steer_heroes()


func _emit_stage_banner() -> void:
	if phase == Phase.VICTORY:
		banner_changed.emit("STAGE 1-1 CLEAR")
		return
	var remaining: int = _living_grunts()
	if remaining > 0:
		banner_changed.emit("Enemies Left: %d" % remaining)
	elif not enable_boss and not gate_destroyed:
		banner_changed.emit("Shrine Gate")
	else:
		banner_changed.emit("Glacier Dragon")


func _any_hero_lifted() -> bool:
	for hero in heroes:
		if hero.is_airborne_or_lifted():
			return true
	return false


func _lead_hero_x() -> float:
	var best: float = march_x
	for hero in heroes:
		if hero.stance == HeroUnit.Stance.FIGHT and not hero.is_airborne_or_lifted():
			best = maxf(best, hero.global_position.x)
	return best


func cancel_drag(hero: HeroUnit) -> void:
	if _drag == hero:
		_drag = null


func on_hero_landed(hero: HeroUnit) -> void:
	if hero == null:
		return
	hero.use_manual = false
	if solo_sword_mode and heroes.size() == 1 and hero == heroes[0]:
		march_x = clampf(hero.global_position.x, STAGE_MIN_X + 72.0, gate_stop_x())


func _mouse_world(event: InputEvent) -> Vector2:
	if event is InputEventMouse:
		return get_canvas_transform().affine_inverse() * (event as InputEventMouse).position
	return get_global_mouse_position()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var world: Vector2 = _mouse_world(mb)
			var hero: HeroUnit = _hero_under_mouse(world)
			if hero:
				_drag = hero
				hero.begin_drag(world)
				get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_panning = true
			_pan_last_x = mb.position.x
			get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if _panning:
		if event is InputEventMouseMotion:
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			var dx_screen: float = mm.position.x - _pan_last_x
			_pan_last_x = mm.position.x
			pan_camera(-dx_screen, true)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_RIGHT and not mb.pressed:
				_panning = false
				get_viewport().set_input_as_handled()

	if _drag == null:
		return
	if event is InputEventMouseMotion:
		_drag.drag_to(_mouse_world(event))
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb_left: InputEventMouseButton = event as InputEventMouseButton
		if mb_left.button_index == MOUSE_BUTTON_LEFT and not mb_left.pressed:
			_drag.drag_to(_mouse_world(mb_left))
			_drag.end_drag()
			_drag = null
			get_viewport().set_input_as_handled()


func _hero_under_mouse(world: Vector2) -> HeroUnit:
	var best: HeroUnit = null
	var best_z: int = -999
	for hero in heroes:
		if hero.contains_point(world) and hero.z_index >= best_z:
			best = hero
			best_z = hero.z_index
	return best


func _steer_heroes() -> void:
	var gate_front: float = gate_stop_x()
	for hero in heroes:
		if hero.is_airborne_or_lifted():
			continue
		if hero.stance == HeroUnit.Stance.RETREAT:
			hero.goal_x = _safe_x(hero.slot_index)
		elif hero.stance == HeroUnit.Stance.FIGHT:
			var nearest_foe: EnemyUnit = _nearest_grunt_to(hero.global_position.x)
			if nearest_foe != null:
				if hero.global_position.x <= nearest_foe.global_position.x:
					hero.goal_x = nearest_foe.global_position.x - CombatRules.MELEE_STOP_GAP
				else:
					hero.goal_x = nearest_foe.global_position.x + CombatRules.MELEE_STOP_GAP
			elif phase == Phase.GATE and not gate_destroyed:
				hero.goal_x = gate_front + hero.slot_offset
			elif phase == Phase.BOSS and boss and is_instance_valid(boss) and not boss.dead:
				hero.goal_x = boss.global_position.x - 148.0
			elif phase == Phase.VICTORY:
				hero.goal_x = hero.global_position.x
			else:
				hero.goal_x = minf(march_x + hero.slot_offset, gate_front)


func sky_min_y() -> float:
	return 155.0


func sky_max_y() -> float:
	return GROUND_Y - 18.0


func gate_stop_x() -> float:
	if enable_boss or gate_destroyed:
		return GATE_X + 120.0
	return GATE_X - CombatRules.GATE_STOP_GAP


func is_gate_attackable() -> bool:
	return not enable_boss and not gate_destroyed and _living_grunts() == 0


func damage_gate(amount: int, _source_x: float) -> void:
	if gate_destroyed or not is_gate_attackable() or amount <= 0:
		return
	gate_hp = maxi(gate_hp - amount, 0)
	_gate_flash = 0.18
	_gate_shake = 0.22
	spawn_floater(Vector2(GATE_X, GROUND_Y - 178.0), str(amount), Color(1.0, 0.88, 0.54), false)
	var spark: LaneFx = LaneFx.new()
	$Bolts.add_child(spark)
	spark.setup("spark", Vector2(GATE_X - 28.0, GROUND_Y - 88.0), Color(0.55, 0.96, 1.0), 0.16, 0, 1.0, 1.1)
	if gate_hp == 0:
		gate_destroyed = true
		phase = Phase.VICTORY
		gold += 100
		gold_changed.emit(gold)
		var shatter: LaneFx = LaneFx.new()
		$Bolts.add_child(shatter)
		shatter.setup("gate_shatter", Vector2(GATE_X, GROUND_Y - 90.0), Color(0.45, 0.95, 0.82), 0.48, 0, 1.0, 1.2)
		camera.add_trauma(0.42)
		banner_changed.emit("STAGE 1-1 CLEAR")
		stage_cleared.emit("1-1")
	queue_redraw()


func camera_left_x() -> float:
	var center: float = camera.global_position.x if camera else camera_x
	var half_w: float = get_viewport_rect().size.x * 0.5
	if half_w <= 1.0:
		half_w = 640.0
	return center - half_w


func camera_right_x() -> float:
	var center: float = camera.global_position.x if camera else camera_x
	var half_w: float = get_viewport_rect().size.x * 0.5
	if half_w <= 1.0:
		half_w = 640.0
	return center + half_w


func retreat_min_x() -> float:
	return maxf(STAGE_MIN_X + 72.0, camera_left_x() + 90.0)


func _safe_x(slot_index: int = 0) -> float:
	var base: float = march_x - 320.0 - float(slot_index) * 24.0
	if phase == Phase.BOSS and boss and is_instance_valid(boss) and not boss.dead:
		base = boss.global_position.x - CombatRules.SAFE_GAP - float(slot_index) * 24.0
	return maxf(base, retreat_min_x())


func revive_spawn_x(slot_index: int) -> float:
	return maxf(STAGE_MIN_X + 60.0, camera_left_x() - 80.0 - float(slot_index) * 80.0)


func allows_bright_flash() -> bool:
	return not reduce_flash


func set_shake_strength(value: float) -> void:
	camera.strength = clampf(value, 0.0, 1.0)


func on_light_hit() -> void:
	camera.add_trauma(0.14)


func on_heavy_hit() -> void:
	camera.add_trauma(0.28)


func spawn_floater(at: Vector2, text: String, color: Color, big: bool = false) -> void:
	var label: Label = Label.new()
	label.text = text
	label.position = at + Vector2(-44.0, -14.0)
	label.size = Vector2(88, 32)
	label.pivot_offset = Vector2(44, 16)
	label.scale = Vector2(1.32, 1.32)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.modulate = color
	label.z_index = 22
	label.add_theme_font_size_override("font_size", 24 if big else 20)
	label.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.05))
	label.add_theme_constant_override("outline_size", 5)
	$Floaters.add_child(label)
	var tw: Tween = label.create_tween()
	tw.tween_property(label, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(label, "position:y", label.position.y - 46.0, 0.48)
	tw.parallel().tween_property(label, "modulate:a", 0.0, 0.48)
	tw.finished.connect(label.queue_free)


func hit_stop(duration: float, slow: float = 0.05) -> void:
	_hit_stop_id += 1
	var my_id: int = _hit_stop_id
	Engine.time_scale = slow
	await get_tree().create_timer(duration, true, false, true).timeout
	if my_id == _hit_stop_id and is_inside_tree():
		Engine.time_scale = 1.0


func _spawn_boss() -> void:
	if not enable_boss:
		return
	boss = _spawn_enemy("dragon", march_x + BOSS_AHEAD)
	boss.aoe_windup.connect(_on_aoe_windup)
	boss.aoe_impact.connect(_on_aoe_impact)
	boss_changed.emit(boss)


func _spawn_enemy(kind: String, x: float) -> EnemyUnit:
	var foe: EnemyUnit = ENEMY_SCENE.instantiate() as EnemyUnit
	foe.kind = kind
	foe.position = Vector2(x, GROUND_Y)
	$Units.add_child(foe)
	foe.set_ground(GROUND_Y)
	foe.home_x = x
	foe.died.connect(_on_enemy_died)
	return foe


func _on_enemy_died(unit: Combatant) -> void:
	var foe: EnemyUnit = unit as EnemyUnit
	if foe == null:
		return
	gold += foe.gold_value
	var before: int = level
	var result: Dictionary = CombatRules.add_exp(level, exp, foe.exp_value)
	level = int(result["level"])
	exp = int(result["current"])
	gold_changed.emit(gold)
	exp_changed.emit(level, exp, int(result["needed"]))
	if level > before:
		for hero in heroes:
			if hero.stance != HeroUnit.Stance.DOWN:
				hero.receive_heal(maxi(int(float(hero.max_hp) * 0.12), 1))
		spawn_floater(Vector2(march_x, GROUND_Y - 220.0), "LEVEL UP", Color(1.0, 0.9, 0.45), true)
	if foe.is_boss:
		phase = Phase.VICTORY
		_zone_active = false
		_flash_active = false
		_strike = 0.0
		boss_changed.emit(null)
		banner_changed.emit("STAGE 1-1 CLEAR")
		stage_cleared.emit("1-1")
		camera.add_trauma(0.45)
	else:
		if _living_grunts() == 0 and not enable_boss and not gate_destroyed:
			phase = Phase.GATE
		_emit_stage_banner()


func _on_aoe_windup(zone: Rect2, kind: String, _duration: float) -> void:
	_zone = zone
	_zone_active = true
	_flash_active = true
	_flash_kind = kind
	_flash_time = 0.0


func _on_aoe_impact(zone: Rect2, kind: String, damage: int) -> void:
	_zone = zone
	_zone_active = false
	_flash_active = false
	_strike = 0.18
	_flash_kind = kind
	var fx: LaneFx = LaneFx.new()
	$Bolts.add_child(fx)
	fx.span = zone.size.x
	fx.setup("boss_breath" if kind == "breath" else "boss_swipe", Vector2(zone.position.x, GROUND_Y), Color(0.55, 0.92, 1.0), 0.28)
	var any_hit: bool = false
	for hero in heroes:
		var down: bool = hero.stance == HeroUnit.Stance.DOWN
		if not hero.is_airborne_or_lifted() and CombatRules.aoe_hits(hero.global_position.x, zone, down):
			any_hit = true
			hero.take_damage(damage, boss.global_position.x if boss else hero.global_position.x, true)
		elif not down and (hero.stance == HeroUnit.Stance.RETREAT or hero.is_airborne_or_lifted()):
			hero.float_text("DODGE", Color(0.75, 1.0, 0.86))
	camera.add_trauma(0.78 if any_hit else 0.32)
	if any_hit:
		hit_stop(0.045, 0.05)


func _living_grunts() -> int:
	var count: int = 0
	for node in get_tree().get_nodes_in_group("enemies"):
		var foe: EnemyUnit = node as EnemyUnit
		if foe and not foe.dead and not foe.is_boss:
			count += 1
	return count


func living_enemy_count() -> int:
	return _living_grunts()


func _front_grunt() -> EnemyUnit:
	var best: EnemyUnit = null
	var best_x: float = INF
	for node in get_tree().get_nodes_in_group("enemies"):
		var foe: EnemyUnit = node as EnemyUnit
		if foe == null or foe.dead or foe.is_boss:
			continue
		if foe.global_position.x < best_x:
			best_x = foe.global_position.x
			best = foe
	return best


func _front_grunt_ahead_of(ref_x: float) -> EnemyUnit:
	var best: EnemyUnit = null
	var best_x: float = INF
	for node in get_tree().get_nodes_in_group("enemies"):
		var foe: EnemyUnit = node as EnemyUnit
		if foe == null or foe.dead or foe.is_boss:
			continue
		if foe.global_position.x >= ref_x - 32.0 and foe.global_position.x < best_x:
			best_x = foe.global_position.x
			best = foe
	return best


func _nearest_grunt_to(ref_x: float) -> EnemyUnit:
	var best: EnemyUnit = null
	var best_d: float = INF
	for node in get_tree().get_nodes_in_group("enemies"):
		var foe: EnemyUnit = node as EnemyUnit
		if foe == null or foe.dead or foe.is_boss:
			continue
		var d: float = absf(foe.global_position.x - ref_x)
		if d < best_d:
			best_d = d
			best = foe
	return best


func _build_overlay() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "FlashLayer"
	layer.layer = 10
	add_child(layer)
	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(0.72, 0.03, 0.07, 0.0)
	layer.add_child(_flash_rect)
	_warn = Label.new()
	_warn.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_warn.offset_top = 112.0
	_warn.offset_bottom = 158.0
	_warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warn.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_warn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warn.add_theme_font_size_override("font_size", 30)
	_warn.add_theme_color_override("font_color", Color(1, 0.96, 0.93))
	_warn.add_theme_color_override("font_outline_color", Color(0.32, 0.02, 0.04))
	_warn.add_theme_constant_override("outline_size", 8)
	_warn.visible = false
	layer.add_child(_warn)


func _update_flash() -> void:
	if _flash_rect == null:
		return
	if not _flash_active:
		_flash_rect.color = Color(0.72, 0.03, 0.07, 0.0)
		_warn.visible = false
		return
	var alpha: float = 0.24
	if _flash_time < 0.12:
		alpha = 0.52
	else:
		alpha = 0.22 + 0.07 * sin(_flash_time * 6.2)
	if reduce_flash:
		alpha = 0.0
	_flash_rect.color = Color(0.72, 0.03, 0.07, alpha)
	_warn.visible = true
	_warn.text = "%s  -  RUN" % CombatRules.telegraph_title(_flash_kind)


func _draw() -> void:
	var cam_x: float = camera.global_position.x if camera else camera_x
	draw_rect(Rect2(-1600, -400, 9800, 460), Color(0.032, 0.048, 0.092))
	draw_rect(Rect2(-1600, 60, 9800, 220), Color(0.052, 0.078, 0.14))
	draw_rect(Rect2(-1600, 280, 9800, GROUND_Y - 280.0), Color(0.085, 0.125, 0.21))

	var moon_x: float = cam_x * 0.85 + 290.0
	var moon_pos: Vector2 = Vector2(moon_x, 126.0)
	draw_circle(moon_pos, 118.0, Color(0.32, 0.56, 0.72, 0.08))
	draw_circle(moon_pos, 78.0, Color(0.55, 0.78, 0.88, 0.14))
	draw_circle(moon_pos, 46.0, Color(0.86, 0.93, 0.96, 0.25))
	draw_circle(moon_pos, 32.0, Color(0.92, 0.96, 0.98, 0.86))

	for i in 22:
		var sx: float = cam_x * 0.9 + float((i * 193) % 1500) - 720.0
		var sy: float = 36.0 + float((i * 71) % 210)
		var tw: float = 0.28 + 0.28 * sin(_visual_t * 2.1 + float(i) * 1.3)
		draw_circle(Vector2(sx, sy), 1.4 + float(i % 2) * 0.6, Color(0.82, 0.9, 1.0, tw))

	for j in 6:
		var px: float = cam_x * 0.52 + float(j) * 420.0 - 380.0
		_hill(px, GROUND_Y, 340.0, 250.0 + float(j % 2) * 55.0, Color(0.052, 0.078, 0.14))

	draw_rect(Rect2(-1600, 395, 9800, 155), Color(0.24, 0.36, 0.52, 0.12))

	for k in 8:
		var mx: float = cam_x * 0.25 + float(k) * 460.0 - 320.0
		_hill(mx, GROUND_Y, 300.0, 145.0 + float((k + 1) % 2) * 38.0, Color(0.036, 0.054, 0.10))
		if k % 2 == 0:
			_pagoda(mx - 16.0, GROUND_Y - 140.0 - float((k + 1) % 2) * 32.0, Color(0.022, 0.034, 0.068))

	for n in 10:
		var tx: float = -200.0 + float(n) * 380.0
		_pine(tx, GROUND_Y, Color(0.02, 0.03, 0.056))
		_lantern(tx + 170.0, GROUND_Y)

	draw_rect(Rect2(-1600, 488, 9800, 60), Color(0.16, 0.26, 0.38, 0.1))

	for f in 10:
		var fx: float = cam_x - 560.0 + float(f) * 124.0 + sin(_visual_t * 0.9 + float(f)) * 22.0
		var fy: float = 330.0 + float((f * 47) % 180) + cos(_visual_t * 1.4 + float(f) * 0.7) * 16.0
		var fa: float = 0.25 + 0.25 * sin(_visual_t * 3.0 + float(f) * 1.7)
		draw_circle(Vector2(fx, fy), 2.5, Color(0.45, 0.95, 0.78, fa))

	var ground: Color = Color(0.055, 0.065, 0.095)
	var lip: Color = Color(0.24, 0.3, 0.38)
	if phase == Phase.VICTORY:
		lip = Color(0.36, 0.76, 0.64)
	elif phase == Phase.BOSS:
		ground = Color(0.05, 0.085, 0.125)
		lip = Color(0.42, 0.68, 0.82)
	draw_rect(Rect2(-1600, GROUND_Y, 9800, 520), ground)
	draw_rect(Rect2(-1600, GROUND_Y, 9800, 6), lip)
	draw_rect(Rect2(-1600, GROUND_Y + 6, 9800, 3), Color(0.02, 0.03, 0.05, 0.75))
	for s in 44:
		var sx: float = -400.0 + float(s) * 120.0
		draw_line(Vector2(sx, GROUND_Y + 6.0), Vector2(sx - 18.0, GROUND_Y + 28.0), Color(0.14, 0.18, 0.25, 0.45), 2.0)

	if not enable_boss:
		_draw_stage_gate(GATE_X, GROUND_Y)

	if (phase == Phase.BOSS or phase == Phase.VICTORY) and boss and is_instance_valid(boss):
		var ice_x: float = boss.global_position.x - 980.0
		for i in 8:
			_crystal(ice_x + float(i) * 165.0, Color(0.55, 0.82, 0.94, 0.55))

	if _zone_active or _strike > 0.0:
		var pulse: float = 0.45 + 0.25 * sin(_visual_t * 9.0)
		if _strike > 0.0:
			pulse = 0.88
		var band: Rect2 = Rect2(_zone.position.x, GROUND_Y - 22.0, _zone.size.x, 42.0)
		draw_rect(band, Color(0.86, 0.07, 0.14, pulse))
		draw_rect(Rect2(band.position.x, band.position.y, band.size.x, 3.0), Color(1.0, 0.86, 0.78, 0.92))
		draw_rect(Rect2(band.position.x, band.position.y - 6.0, 6.0, band.size.y + 12.0), Color(1, 0.9, 0.82, 0.95))
		draw_rect(Rect2(band.end.x - 6.0, band.position.y - 6.0, 6.0, band.size.y + 12.0), Color(1, 0.9, 0.82, 0.95))


func _draw_stage_gate(gx: float, base_y: float) -> void:
	var shake_x: float = sin(_visual_t * 58.0) * 6.0 * (_gate_shake / 0.22) if _gate_shake > 0.0 else 0.0
	var cx: float = gx + shake_x
	var flash_mix: float = clampf(_gate_flash / 0.18, 0.0, 1.0)
	var stone: Color = Color(0.16, 0.20, 0.26).lerp(Color(1.0, 0.92, 0.86), flash_mix * 0.45)
	var pillar: Color = Color(0.46, 0.13, 0.16).lerp(Color(1.0, 0.75, 0.65), flash_mix * 0.6)
	var gold_trim: Color = Color(0.86, 0.72, 0.34)
	var roof_jade: Color = Color(0.10, 0.30, 0.30).lerp(Color(0.55, 0.95, 0.85), flash_mix * 0.5)
	var roof_edge: Color = Color(0.24, 0.64, 0.56)

	draw_set_transform(Vector2(cx, base_y + 2.0), 0.0, Vector2(4.4, 0.55))
	draw_circle(Vector2.ZERO, 24.0, Color(0, 0, 0, 0.42))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	draw_rect(Rect2(cx - 88.0, base_y - 12.0, 176.0, 14.0), stone)
	draw_rect(Rect2(cx - 72.0, base_y - 26.0, 32.0, 16.0), stone.lightened(0.08))
	draw_rect(Rect2(cx + 40.0, base_y - 26.0, 32.0, 16.0), stone.lightened(0.08))

	draw_rect(Rect2(cx - 64.0, base_y - 196.0, 18.0, 172.0), pillar)
	draw_rect(Rect2(cx + 46.0, base_y - 196.0, 18.0, 172.0), pillar)
	draw_rect(Rect2(cx - 66.0, base_y - 196.0, 22.0, 6.0), gold_trim)
	draw_rect(Rect2(cx + 44.0, base_y - 196.0, 22.0, 6.0), gold_trim)

	draw_rect(Rect2(cx - 82.0, base_y - 176.0, 164.0, 12.0), pillar.darkened(0.12))
	draw_rect(Rect2(cx - 90.0, base_y - 204.0, 180.0, 14.0), pillar)
	draw_rect(Rect2(cx - 86.0, base_y - 204.0, 172.0, 3.0), gold_trim)

	draw_rect(Rect2(cx - 28.0, base_y - 196.0, 56.0, 28.0), Color(0.08, 0.11, 0.16))
	draw_rect(Rect2(cx - 28.0, base_y - 196.0, 56.0, 28.0), gold_trim, false, 2.0)

	var lower_roof: PackedVector2Array = PackedVector2Array([
		Vector2(cx - 118.0, base_y - 206.0),
		Vector2(cx - 94.0, base_y - 224.0),
		Vector2(cx + 94.0, base_y - 224.0),
		Vector2(cx + 118.0, base_y - 206.0),
		Vector2(cx + 102.0, base_y - 202.0),
		Vector2(cx - 102.0, base_y - 202.0),
	])
	draw_colored_polygon(lower_roof, roof_jade)
	draw_polyline(PackedVector2Array([lower_roof[0], lower_roof[1], lower_roof[2], lower_roof[3]]), roof_edge, 2.5, true)

	var upper_roof: PackedVector2Array = PackedVector2Array([
		Vector2(cx - 92.0, base_y - 228.0),
		Vector2(cx - 46.0, base_y - 252.0),
		Vector2(cx + 46.0, base_y - 252.0),
		Vector2(cx + 92.0, base_y - 228.0),
		Vector2(cx + 76.0, base_y - 222.0),
		Vector2(cx - 76.0, base_y - 222.0),
	])
	draw_colored_polygon(upper_roof, roof_jade.lightened(0.08))
	draw_line(Vector2(cx - 46.0, base_y - 252.0), Vector2(cx + 46.0, base_y - 252.0), gold_trim, 3.5)
	draw_circle(Vector2(cx, base_y - 258.0), 6.0, gold_trim)

	var sway: float = sin(_visual_t * 2.6) * 3.0
	for side in [-1.0, 1.0]:
		var lx: float = cx + side * 86.0 + sway
		var ly: float = base_y - 186.0
		draw_line(Vector2(cx + side * 86.0, base_y - 202.0), Vector2(lx, ly - 8.0), gold_trim, 1.5)
		draw_circle(Vector2(lx, ly), 16.0, Color(0.32, 0.92, 0.76, 0.22))
		draw_circle(Vector2(lx, ly), 7.0, Color(0.95, 0.82, 0.42, 0.92))

	if not gate_destroyed:
		var hp_ratio: float = clampf(float(gate_hp) / float(maxi(gate_max_hp, 1)), 0.0, 1.0)
		var unlocked: bool = is_gate_attackable()
		var pulse: float = 0.55 + 0.25 * sin(_visual_t * (6.0 if unlocked else 2.8))
		var barrier_col: Color = Color(0.28, 0.88, 0.78, pulse * 0.42) if unlocked else Color(0.75, 0.24, 0.34, pulse * 0.32)
		var rim_col: Color = Color(0.55, 1.0, 0.9, 0.85) if unlocked else Color(0.95, 0.45, 0.48, 0.75)
		draw_rect(Rect2(cx - 45.0, base_y - 164.0, 90.0, 152.0), barrier_col)
		draw_rect(Rect2(cx - 45.0, base_y - 164.0, 90.0, 152.0), rim_col, false, 2.0)
		var seal_y: float = base_y - 92.0
		var seal: PackedVector2Array = PackedVector2Array([
			Vector2(cx, seal_y - 26.0),
			Vector2(cx + 22.0, seal_y),
			Vector2(cx, seal_y + 26.0),
			Vector2(cx - 22.0, seal_y),
		])
		draw_colored_polygon(seal, Color(rim_col.r, rim_col.g, rim_col.b, 0.35 + flash_mix * 0.5))
		draw_polyline(PackedVector2Array([seal[0], seal[1], seal[2], seal[3], seal[0]]), Color(1, 0.98, 0.9, 0.9), 2.2, true)
		if hp_ratio < 0.75:
			draw_line(Vector2(cx - 26.0, base_y - 122.0), Vector2(cx + 6.0, base_y - 86.0), Color(0.95, 1.0, 0.96, 0.9), 2.5)
		if hp_ratio < 0.45:
			draw_line(Vector2(cx + 24.0, base_y - 134.0), Vector2(cx - 12.0, base_y - 54.0), Color(0.95, 1.0, 0.96, 0.9), 2.5)
			draw_line(Vector2(cx - 32.0, base_y - 70.0), Vector2(cx + 28.0, base_y - 60.0), Color(0.95, 1.0, 0.96, 0.85), 2.0)
		if unlocked or gate_hp < gate_max_hp:
			var bw: float = 104.0
			var bh: float = 7.0
			var bar: Rect2 = Rect2(cx - bw * 0.5, base_y + 10.0, bw, bh)
			draw_rect(Rect2(bar.position - Vector2(1.0, 1.0), bar.size + Vector2(2.0, 2.0)), Color(0.03, 0.04, 0.07, 0.92))
			if hp_ratio > 0.0:
				draw_rect(Rect2(bar.position, Vector2(bw * hp_ratio, bh)), Color(0.32, 0.92, 0.78))
	else:
		var glow: float = 0.35 + 0.15 * sin(_visual_t * 3.4)
		draw_rect(Rect2(cx - 44.0, base_y - 164.0, 88.0, 152.0), Color(0.95, 0.88, 0.52, glow * 0.42))
		draw_circle(Vector2(cx, base_y - 90.0), 42.0, Color(0.65, 1.0, 0.88, glow * 0.45))


func _hill(cx: float, base_y: float, half_w: float, height: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx - half_w, base_y),
		Vector2(cx - half_w * 0.48, base_y - height * 0.64),
		Vector2(cx - half_w * 0.14, base_y - height * 0.88),
		Vector2(cx, base_y - height),
		Vector2(cx + half_w * 0.18, base_y - height * 0.82),
		Vector2(cx + half_w * 0.52, base_y - height * 0.58),
		Vector2(cx + half_w, base_y),
	]), color)


func _pagoda(cx: float, top_y: float, color: Color) -> void:
	draw_rect(Rect2(cx - 12.0, top_y + 14.0, 24.0, 34.0), color)
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx, top_y),
		Vector2(cx + 22.0, top_y + 14.0),
		Vector2(cx - 22.0, top_y + 14.0),
	]), color)
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx, top_y + 14.0),
		Vector2(cx + 26.0, top_y + 28.0),
		Vector2(cx - 26.0, top_y + 28.0),
	]), color)


func _pine(x: float, base_y: float, color: Color) -> void:
	draw_line(Vector2(x, base_y), Vector2(x + 8.0, base_y - 94.0), color, 6.0)
	draw_line(Vector2(x + 6.0, base_y - 62.0), Vector2(x + 34.0, base_y - 76.0), color, 4.0)
	draw_circle(Vector2(x + 8.0, base_y - 98.0), 22.0, color)
	draw_circle(Vector2(x + 34.0, base_y - 78.0), 16.0, color)
	draw_circle(Vector2(x - 14.0, base_y - 80.0), 15.0, color)


func _lantern(x: float, base_y: float) -> void:
	var stone: Color = Color(0.06, 0.08, 0.12)
	draw_rect(Rect2(x - 4.0, base_y - 46.0, 8.0, 46.0), stone)
	draw_rect(Rect2(x - 10.0, base_y - 58.0, 20.0, 12.0), stone)
	draw_colored_polygon(PackedVector2Array([
		Vector2(x, base_y - 68.0),
		Vector2(x + 15.0, base_y - 58.0),
		Vector2(x - 15.0, base_y - 58.0),
	]), stone)
	var glow: float = 0.25 + 0.08 * sin(_visual_t * 3.8 + x * 0.02)
	draw_circle(Vector2(x, base_y - 52.0), 16.0, Color(0.45, 0.92, 0.78, glow * 0.45))
	draw_circle(Vector2(x, base_y - 52.0), 4.0, Color(0.75, 1.0, 0.9, 0.85))


func _crystal(x: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		Vector2(x, GROUND_Y - 72.0),
		Vector2(x + 16.0, GROUND_Y),
		Vector2(x - 13.0, GROUND_Y),
	]), color)
	draw_colored_polygon(PackedVector2Array([
		Vector2(x + 24.0, GROUND_Y - 44.0),
		Vector2(x + 38.0, GROUND_Y),
		Vector2(x + 14.0, GROUND_Y),
	]), Color(color.r, color.g, color.b, color.a * 0.75))
