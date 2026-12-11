class_name EnemyUnit
extends Combatant

signal aoe_windup(zone: Rect2, kind: String, duration: float)
signal aoe_impact(zone: Rect2, kind: String, damage: int)

const JIANGSHI_FRAMES := "res://assets/sprites/enemies/jiangshi_frames.tres"
const JIANGSHI_PNG := "res://assets/sprites/enemies/jiangshi.png"
const SKELETON_FRAMES := "res://art/placeholders/skeleton_frames.tres"
const CULTIST_FRAMES := "res://art/placeholders/cultist_frames.tres"
const DRAGON_FRAMES := "res://art/placeholders/dragon_frames.tres"

const AGGRO_RANGE := 480.0
const HOP_DURATION := 0.38
const HOP_PAUSE := 0.45
const HOP_HEIGHT := 28.0
const HOP_SPEED := 142.0

@export var kind := "jiangshi"
@export var gold_value := 12
@export var exp_value := 16
@export var swipe_damage := 72
@export var breath_damage := 110

var is_boss := false
var line_slot := 0
var pack_id := 0
var home_x := 0.0
var aggroed := false

var _boss_state := "intro"
var _boss_time := 1.7
var _claws_done := 0
var _next_breath := false
var _boss_kind := "swipe"
var _boss_zone := Rect2()
var _boss_bob_t := 0.0

var _idle_t := 0.0
var _hop_phase := "pause"
var _hop_timer := 0.0
var _hop_dir := -1.0
var _hop_land_squash := 0.0
var _patrol_dir := -1.0
var _patrol_cd := 1.6
var _lunge_x := 0.0
var _recoil_x := 0.0
var _tilt := 0.0
var _attack_elapsed := 0.0
var _death_t := 0.0


func _ready() -> void:
	_apply_kind()
	super._ready()
	home_x = global_position.x
	_idle_t = float(line_slot) * 1.15
	_hop_phase = "pause"
	_hop_timer = 0.12 + float(line_slot % 3) * 0.14
	_patrol_cd = 1.2 + float(line_slot % 3) * 0.7
	add_to_group("enemies")


func is_hopping() -> bool:
	return _hop_phase == "hop"


func is_hop_paused() -> bool:
	return _hop_phase == "pause"


func alert_pack() -> void:
	aggroed = true
	if pack_id <= 0 or not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group("enemies"):
		var mate: EnemyUnit = node as EnemyUnit
		if mate != null and not mate.dead and mate.pack_id == pack_id:
			mate.aggroed = true


func _process(delta: float) -> void:
	if dead:
		if kind == "jiangshi":
			_death_t += delta
			_apply_jiangshi_death_pose(delta)
		return
	super._process(delta)
	if is_boss:
		_tick_boss(delta)
	else:
		_tick_grunt(delta)
	global_position.y = _ground_y
	_update_anim()
	if not is_boss and kind == "jiangshi":
		_apply_jiangshi_pose(delta)


func _load_jiangshi_frames() -> SpriteFrames:
	if ResourceLoader.exists(JIANGSHI_FRAMES):
		var loaded: Resource = load(JIANGSHI_FRAMES)
		if loaded is SpriteFrames:
			return loaded as SpriteFrames
	var tex: Texture2D = null
	if ResourceLoader.exists(JIANGSHI_PNG):
		var res: Resource = load(JIANGSHI_PNG)
		if res is Texture2D:
			tex = res as Texture2D
	if tex == null and FileAccess.file_exists(JIANGSHI_PNG):
		var img: Image = Image.load_from_file(ProjectSettings.globalize_path(JIANGSHI_PNG))
		if img != null and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	if tex == null:
		return load(SKELETON_FRAMES) as SpriteFrames
	var built: SpriteFrames = SpriteFrames.new()
	if built.has_animation(&"default"):
		built.remove_animation(&"default")
	var anim_defs: Array = [
		{"name": &"idle", "loop": true, "speed": 6.0, "durations": [1.0]},
		{"name": &"run", "loop": true, "speed": 8.0, "durations": [1.0]},
		{"name": &"attack", "loop": false, "speed": 10.0, "durations": [2.2, 0.8, 1.4, 2.8]},
		{"name": &"hurt", "loop": false, "speed": 10.0, "durations": [1.0]},
		{"name": &"death", "loop": false, "speed": 6.0, "durations": [1.0]},
	]
	for item in anim_defs:
		var spec: Dictionary = item
		var anim_name: StringName = spec["name"]
		built.add_animation(anim_name)
		built.set_animation_loop(anim_name, bool(spec["loop"]))
		built.set_animation_speed(anim_name, float(spec["speed"]))
		var durations: Array = spec["durations"]
		for d in durations:
			built.add_frame(anim_name, tex, float(d))
	return built


func _apply_kind() -> void:
	show_label = false
	match kind:
		"jiangshi":
			unit_name = "Jiangshi"
			max_hp = 155
			attack_damage = 11
			attack_interval = 1.3
			preferred_range = 128.0
			move_speed = 60.0
			gold_value = 14
			exp_value = 18
			impact_frame = 2
			frames = _load_jiangshi_frames()
			visual_scale = 0.53
			base_faces_left = true
			is_boss = false
			ranged = false
		"cultist":
			unit_name = "Cultist"
			max_hp = 110
			attack_damage = 14
			attack_interval = 1.6
			preferred_range = 240.0
			move_speed = 56.0
			gold_value = 15
			exp_value = 18
			ranged = true
			bolt_color = Color(0.95, 0.38, 0.42)
			bolt_speed = 560.0
			frames = load(CULTIST_FRAMES) as SpriteFrames
			visual_scale = 0.58
			base_faces_left = false
			is_boss = false
		"dragon":
			unit_name = "Glacier Dragon"
			max_hp = 3200
			attack_damage = 24
			attack_interval = 0.9
			preferred_range = 240.0
			move_speed = 0.0
			gold_value = 200
			exp_value = 80
			frames = load(DRAGON_FRAMES) as SpriteFrames
			visual_scale = 1.64
			base_faces_left = true
			is_boss = true
			swipe_damage = 74
			breath_damage = 108
			ranged = false
		_:
			unit_name = "Skeleton"
			max_hp = 155
			attack_damage = 10
			attack_interval = 1.25
			preferred_range = 128.0
			move_speed = 62.0
			gold_value = 12
			exp_value = 16
			frames = load(SKELETON_FRAMES) as SpriteFrames
			visual_scale = 0.66
			base_faces_left = false
			is_boss = false
			ranged = false


func _tick_grunt(delta: float) -> void:
	if _hop_land_squash > 0.0:
		_hop_land_squash = maxf(_hop_land_squash - delta, 0.0)

	var target: HeroUnit = _pick_hero()
	if target == null:
		_vx = 0.0
		_hop_phase = "pause"
		return

	var dx: float = target.global_position.x - global_position.x
	if not aggroed:
		if absf(dx) <= AGGRO_RANGE and not target.is_airborne_or_lifted():
			alert_pack()
		else:
			_tick_idle_patrol(delta)
			return

	facing = -1.0 if dx < 0.0 else 1.0
	if sprite:
		sprite.flip_h = (facing < 0.0) != base_faces_left
	if target.is_airborne_or_lifted():
		_vx = 0.0
		_hop_phase = "pause"
		_hop_timer = minf(_hop_timer, HOP_PAUSE)
		return

	if sprite and sprite.animation == &"attack" and sprite.is_playing():
		_vx = 0.0
		_hop_phase = "pause"
		return

	var stop_x: float = _compute_stop_x(target)
	if kind == "jiangshi":
		_tick_jiangshi_hop_move(delta, stop_x, target)
	else:
		_tick_standard_move(delta, stop_x, target)


func _tick_idle_patrol(delta: float) -> void:
	# Calm pack idle/patrol around home_x until hero enters aggro range (~480px)
	if kind != "jiangshi":
		_vx = 0.0
		return
	if _hop_phase == "hop":
		_hop_timer -= delta
		var patrol_step: float = (HOP_SPEED * 0.45) * delta
		global_position.x = clampf(global_position.x + _hop_dir * patrol_step, home_x - 28.0, home_x + 28.0)
		_vx = _hop_dir * (HOP_SPEED * 0.45)
		facing = _hop_dir
		if sprite:
			sprite.flip_h = (facing < 0.0) != base_faces_left
		if _hop_timer <= 0.0:
			_hop_phase = "pause"
			_hop_timer = HOP_PAUSE
			_hop_land_squash = 0.14
			_vx = 0.0
			_patrol_cd = 1.8 + float(line_slot % 3) * 0.5
		return
	_vx = 0.0
	facing = -1.0
	if sprite:
		sprite.flip_h = (facing < 0.0) != base_faces_left
	_patrol_cd -= delta
	if _patrol_cd <= 0.0:
		if global_position.x <= home_x - 20.0:
			_patrol_dir = 1.0
		elif global_position.x >= home_x + 20.0:
			_patrol_dir = -1.0
		else:
			_patrol_dir = -_patrol_dir
		_hop_dir = _patrol_dir
		_hop_phase = "hop"
		_hop_timer = HOP_DURATION


func _compute_stop_x(target: HeroUnit) -> float:
	var hero_stop: float = maxf(preferred_range, CombatRules.MELEE_STOP_GAP + 88.0) if ranged else CombatRules.MELEE_STOP_GAP
	var on_right: bool = global_position.x >= target.global_position.x
	if on_right:
		var stop_x: float = target.global_position.x + hero_stop
		for node in get_tree().get_nodes_in_group("enemies"):
			var other: EnemyUnit = node as EnemyUnit
			if other == null or other == self or other.dead or other.is_boss:
				continue
			if other.global_position.x < target.global_position.x - 16.0:
				continue
			var ahead: bool = other.global_position.x < global_position.x - 0.5
			var tie_ahead: bool = absf(other.global_position.x - global_position.x) <= 0.5 and other.get_instance_id() < get_instance_id()
			if ahead or tie_ahead:
				stop_x = maxf(stop_x, other.global_position.x + CombatRules.ENEMY_QUEUE_GAP)
		return stop_x
	var stop_left: float = target.global_position.x - hero_stop
	for node in get_tree().get_nodes_in_group("enemies"):
		var other: EnemyUnit = node as EnemyUnit
		if other == null or other == self or other.dead or other.is_boss:
			continue
		if other.global_position.x > target.global_position.x + 16.0:
			continue
		var ahead: bool = other.global_position.x > global_position.x + 0.5
		var tie_ahead: bool = absf(other.global_position.x - global_position.x) <= 0.5 and other.get_instance_id() < get_instance_id()
		if ahead or tie_ahead:
			stop_left = minf(stop_left, other.global_position.x - CombatRules.ENEMY_QUEUE_GAP)
	return stop_left


func _tick_jiangshi_hop_move(delta: float, stop_x: float, target: HeroUnit) -> void:
	var dist_to_stop: float = stop_x - global_position.x
	if _hop_phase == "hop":
		_hop_timer -= delta
		var hop_step: float = HOP_SPEED * delta
		if absf(dist_to_stop) <= maxf(hop_step, 2.0):
			global_position.x = stop_x
			_vx = 0.0
		else:
			var step_dir: float = signf(dist_to_stop)
			_hop_dir = step_dir
			global_position.x += step_dir * hop_step
			_vx = step_dir * HOP_SPEED
		if _hop_timer <= 0.0:
			# Touchdown -> discrete ground pause with landing squash
			_hop_phase = "pause"
			_hop_timer = HOP_PAUSE
			_hop_land_squash = 0.16
			_vx = 0.0
		return

	# Pause phase: feet planted solidly on the ground (vx = 0)
	_vx = 0.0
	if absf(dist_to_stop) <= 2.5:
		_hop_timer = minf(_hop_timer, 0.18)
		if absf(target.global_position.x - global_position.x) <= preferred_range + 8.0:
			_try_attack(target)
		return

	_hop_timer -= delta
	if _hop_timer <= 0.0:
		_hop_phase = "hop"
		_hop_timer = HOP_DURATION
		_hop_dir = signf(dist_to_stop)


func _tick_standard_move(delta: float, stop_x: float, target: HeroUnit) -> void:
	var step: float = move_speed * delta
	if global_position.x > stop_x + 2.0:
		global_position.x = maxf(stop_x, global_position.x - step)
		_vx = -move_speed
	elif global_position.x < stop_x - 2.0:
		global_position.x = minf(stop_x, global_position.x + step)
		_vx = move_speed
	else:
		_vx = 0.0
		if absf(target.global_position.x - global_position.x) <= preferred_range + 8.0:
			_try_attack(target)


func _try_attack(target: Combatant) -> void:
	var was_attacking: bool = sprite != null and sprite.animation == &"attack" and sprite.is_playing()
	super._try_attack(target)
	if not was_attacking and sprite != null and sprite.animation == &"attack" and sprite.is_playing():
		_attack_elapsed = 0.0


func _apply_jiangshi_pose(delta: float) -> void:
	if sprite == null:
		return
	_idle_t += delta
	_recoil_x = lerpf(_recoil_x, 0.0, 1.0 - exp(-13.0 * delta))

	var target_lunge: float = 0.0
	var target_tilt: float = 0.0
	var lift_y: float = 0.0
	var squash: float = 1.0
	var blend_rate: float = 18.0

	if sprite.animation == &"attack" and sprite.is_playing():
		_attack_elapsed += delta
		if _attack_elapsed < 0.22:
			var t_coil: float = ease(clampf(_attack_elapsed / 0.22, 0.0, 1.0), 0.5)
			target_lunge = lerpf(0.0, -14.0, t_coil) * facing
			target_tilt = lerpf(0.0, -0.15, t_coil) * facing
			squash = lerpf(1.0, 0.89, t_coil)
			blend_rate = 20.0
		elif _attack_elapsed < 0.36:
			var t_snap: float = clampf((_attack_elapsed - 0.22) / 0.14, 0.0, 1.0)
			var snap_eased: float = 1.0 - pow(1.0 - t_snap, 3.0)
			target_lunge = lerpf(-14.0, 34.0, snap_eased) * facing
			target_tilt = lerpf(-0.15, 0.21, snap_eased) * facing
			lift_y = -sin(t_snap * PI) * 14.0
			squash = lerpf(0.89, 1.09, snap_eased)
			blend_rate = 38.0
		else:
			var t_ret: float = clampf((_attack_elapsed - 0.36) / 0.36, 0.0, 1.0)
			var ret_eased: float = 1.0 - pow(1.0 - t_ret, 2.0)
			target_lunge = lerpf(34.0, 0.0, ret_eased) * facing
			target_tilt = lerpf(0.21, 0.0, ret_eased) * facing
			squash = lerpf(1.09, 1.0, ret_eased)
			blend_rate = 16.0
	else:
		_attack_elapsed = 0.0
		if _hop_phase == "hop":
			# Discrete parabolic hop arc (~28px peak) over HOP_DURATION (0.38s)
			var u: float = 1.0 - clampf(_hop_timer / HOP_DURATION, 0.0, 1.0)
			var arc: float = 4.0 * u * (1.0 - u)
			lift_y = -arc * HOP_HEIGHT
			target_tilt = (0.14 * arc - 0.02) * _hop_dir
			squash = 1.0 + sin(u * PI) * 0.075
			blend_rate = 28.0
		else:
			# Feet planted solidly on the ground during 0.45s landing pause
			lift_y = 0.0
			target_tilt = sin(_idle_t * 1.9) * 0.025
			squash = 1.0 + sin(_idle_t * 2.5) * 0.02
			if _hop_land_squash > 0.0:
				var lt: float = clampf(_hop_land_squash / 0.16, 0.0, 1.0)
				squash *= (1.0 - sin(lt * PI) * 0.18)
			blend_rate = 20.0

	var blend: float = 1.0 - exp(-blend_rate * delta)
	_lunge_x = lerpf(_lunge_x, target_lunge, blend)
	_tilt = lerpf(_tilt, target_tilt, blend)
	sprite.position = Vector2(_lunge_x + _recoil_x, lift_y)
	sprite.rotation = _tilt
	sprite.scale = Vector2(visual_scale / squash, visual_scale * squash)


func _apply_jiangshi_death_pose(delta: float) -> void:
	if sprite == null:
		return
	var t: float = clampf(_death_t / 0.32, 0.0, 1.0)
	var eased: float = 1.0 - pow(1.0 - t, 2.5)
	var fall_dir: float = -facing
	sprite.rotation = lerpf(sprite.rotation, fall_dir * 1.38, 1.0 - exp(-14.0 * delta))
	sprite.position = Vector2(fall_dir * 20.0 * eased, 12.0 * eased)
	var fade: float = clampf(1.0 - maxf(_death_t - 0.55, 0.0) / 0.6, 0.0, 1.0)
	sprite.modulate.a = fade


func _tick_boss(delta: float) -> void:
	_vx = 0.0
	_boss_bob_t += delta
	if sprite:
		sprite.flip_h = false
		var bob: float = sin(_boss_bob_t * 2.6) * 5.0
		sprite.position.y = bob
		if _boss_state == "telegraph":
			var pulse: float = 0.5 + 0.5 * sin(_boss_bob_t * 14.0)
			sprite.modulate = Color(1.0 + 0.55 * pulse, 0.85 - 0.25 * pulse, 0.95)
		elif not _flash_tween or not _flash_tween.is_running():
			sprite.modulate = Color.WHITE
	_boss_time -= delta
	if _boss_time > 0.0:
		return
	match _boss_state:
		"intro", "recover":
			_claws_done = 0
			_begin_claw()
		"claw":
			if _claws_done < 2:
				_begin_claw()
			else:
				_begin_telegraph()
		"telegraph":
			_resolve_telegraph()


func _begin_claw() -> void:
	_boss_state = "claw"
	_claws_done += 1
	_boss_time = 0.95
	var target: HeroUnit = _pick_hero()
	if target:
		_try_attack(target)
		var bolts: Node = get_tree().get_first_node_in_group("bolts")
		if bolts:
			var arc: LaneFx = LaneFx.new()
			bolts.add_child(arc)
			arc.setup("arc", target.global_position + Vector2(18.0, -64.0), Color(0.55, 0.9, 1.0), 0.2, 0, -1.0, 1.15)


func _begin_telegraph() -> void:
	_boss_state = "telegraph"
	_boss_kind = "breath" if _next_breath else "swipe"
	_next_breath = not _next_breath
	_boss_zone = CombatRules.danger_zone(global_position.x, _boss_kind)
	_boss_time = CombatRules.TELEGRAPH_SECONDS
	aoe_windup.emit(_boss_zone, _boss_kind, CombatRules.TELEGRAPH_SECONDS)
	_play(&"idle")


func _resolve_telegraph() -> void:
	var damage: int = breath_damage if _boss_kind == "breath" else swipe_damage
	aoe_impact.emit(_boss_zone, _boss_kind, damage)
	_boss_state = "recover"
	_boss_time = 0.8
	_hit_fired = true
	if sprite:
		sprite.modulate = Color.WHITE
	if sprite.sprite_frames:
		sprite.play(&"attack")


func _pick_hero() -> HeroUnit:
	var vanguard: HeroUnit = null
	var nearest: HeroUnit = null
	var nearest_d: float = INF
	for node in get_tree().get_nodes_in_group("heroes"):
		var hero: HeroUnit = node as HeroUnit
		if hero == null or hero.dead or hero.stance != HeroUnit.Stance.FIGHT:
			continue
		if hero.role == "sword":
			vanguard = hero
		var dist: float = absf(hero.global_position.x - global_position.x)
		if dist < nearest_d:
			nearest_d = dist
			nearest = hero
	if vanguard:
		return vanguard
	return nearest


func _hit_flash_color(_heavy: bool) -> Color:
	return Color(2.35, 0.22, 0.20)


func _hp_bar_width() -> float:
	return 140.0 if is_boss else 50.0


func _on_damaged(_heavy: bool) -> void:
	alert_pack()


func _punch_visual(dir: float) -> void:
	if dir == 0.0:
		dir = 1.0
	if kind == "jiangshi" and not is_boss:
		_recoil_x = dir * 16.0
		_tilt = dir * 0.16
		return
	var mag: float = 5.0 if is_boss else 12.0
	if _punch_tween:
		_punch_tween.kill()
	sprite.position.x = dir * mag
	_punch_tween = create_tween()
	_punch_tween.tween_property(sprite, "position:x", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _hit_valid(target: Combatant) -> bool:
	if target is HeroUnit:
		var hero: HeroUnit = target as HeroUnit
		if hero.stance != HeroUnit.Stance.FIGHT or hero.is_airborne_or_lifted():
			return false
	return super._hit_valid(target)


func shove(pixels: float) -> void:
	if dead:
		return
	global_position.x += pixels * (0.22 if is_boss else 1.0)


func _suppress_hurt() -> bool:
	return is_boss


func _on_died() -> void:
	if is_boss:
		return
	get_tree().create_timer(1.2).timeout.connect(queue_free)
