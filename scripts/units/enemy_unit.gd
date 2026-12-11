class_name EnemyUnit
extends Combatant

signal aoe_windup(zone: Rect2, kind: String, duration: float)
signal aoe_impact(zone: Rect2, kind: String, damage: int)

const JIANGSHI_FRAMES := "res://assets/sprites/enemies/jiangshi_frames.tres"
const JIANGSHI_PNG := "res://assets/sprites/enemies/jiangshi.png"
const SKELETON_FRAMES := "res://art/placeholders/skeleton_frames.tres"
const CULTIST_FRAMES := "res://art/placeholders/cultist_frames.tres"
const DRAGON_FRAMES := "res://art/placeholders/dragon_frames.tres"

@export var kind := "jiangshi"
@export var gold_value := 12
@export var exp_value := 16
@export var swipe_damage := 72
@export var breath_damage := 110

var is_boss := false
var line_slot := 0

var _boss_state := "intro"
var _boss_time := 1.7
var _claws_done := 0
var _next_breath := false
var _boss_kind := "swipe"
var _boss_zone := Rect2()
var _boss_bob_t := 0.0
var _hop_t := 0.0
var _lunge_x := 0.0
var _recoil_x := 0.0
var _tilt := 0.0
var _attack_elapsed := 0.0
var _death_t := 0.0


func _ready() -> void:
	_apply_kind()
	super._ready()
	_hop_t = float(line_slot) * 1.15
	add_to_group("enemies")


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
	var target: HeroUnit = _pick_hero()
	if target == null:
		_vx = 0.0
		return
	var dx: float = target.global_position.x - global_position.x
	facing = -1.0 if dx < 0.0 else 1.0
	if sprite:
		sprite.flip_h = (facing < 0.0) != base_faces_left
	if target.is_airborne_or_lifted():
		_vx = 0.0
		return

	if sprite and sprite.animation == &"attack" and sprite.is_playing():
		_vx = 0.0
		return

	var hero_stop: float = maxf(preferred_range, CombatRules.MELEE_STOP_GAP + 88.0) if ranged else CombatRules.MELEE_STOP_GAP
	var step: float = move_speed * delta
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
	else:
		var stop_x: float = target.global_position.x - hero_stop
		for node in get_tree().get_nodes_in_group("enemies"):
			var other: EnemyUnit = node as EnemyUnit
			if other == null or other == self or other.dead or other.is_boss:
				continue
			if other.global_position.x > target.global_position.x + 16.0:
				continue
			var ahead: bool = other.global_position.x > global_position.x + 0.5
			var tie_ahead: bool = absf(other.global_position.x - global_position.x) <= 0.5 and other.get_instance_id() < get_instance_id()
			if ahead or tie_ahead:
				stop_x = minf(stop_x, other.global_position.x - CombatRules.ENEMY_QUEUE_GAP)
		if global_position.x < stop_x - 2.0:
			global_position.x = minf(stop_x, global_position.x + step)
			_vx = move_speed
		elif global_position.x > stop_x + 2.0:
			global_position.x = maxf(stop_x, global_position.x - step)
			_vx = -move_speed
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
	_hop_t += delta
	_recoil_x = lerpf(_recoil_x, 0.0, 1.0 - exp(-13.0 * delta))

	var target_lunge: float = 0.0
	var target_tilt: float = 0.0
	var lift_y: float = 0.0
	var squash: float = 1.0
	var blend_rate: float = 18.0

	if sprite.animation == &"attack" and sprite.is_playing():
		_attack_elapsed += delta
		if _attack_elapsed < 0.22:
			# Stiff coil back before undead lunge
			var t_coil: float = ease(clampf(_attack_elapsed / 0.22, 0.0, 1.0), 0.5)
			target_lunge = lerpf(0.0, -14.0, t_coil) * facing
			target_tilt = lerpf(0.0, -0.15, t_coil) * facing
			squash = lerpf(1.0, 0.89, t_coil)
			blend_rate = 20.0
		elif _attack_elapsed < 0.36:
			# Snappy forward claw lunge toward hero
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
		if absf(_vx) > 8.0:
			# Classic Jiangshi rhythmic hopping-corpse stride
			var hop_wave: float = absf(sin(_hop_t * 4.6))
			lift_y = -pow(hop_wave, 0.72) * 26.0
			target_tilt = (0.12 * hop_wave - 0.02) * facing
			if hop_wave < 0.18:
				var impact: float = 1.0 - (hop_wave / 0.18)
				squash = 1.0 - impact * 0.13
			else:
				squash = 1.0 + hop_wave * 0.065
			blend_rate = 24.0
		else:
			# Eerie stiff idle sway
			target_tilt = sin(_hop_t * 1.9) * 0.035
			squash = 1.0 + sin(_hop_t * 2.6) * 0.025
			blend_rate = 12.0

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
