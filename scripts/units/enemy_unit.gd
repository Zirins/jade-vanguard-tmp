class_name EnemyUnit
extends Combatant

signal aoe_windup(zone: Rect2, kind: String, duration: float)
signal aoe_impact(zone: Rect2, kind: String, damage: int)

const SKELETON_FRAMES := "res://art/placeholders/skeleton_frames.tres"
const CULTIST_FRAMES := "res://art/placeholders/cultist_frames.tres"
const DRAGON_FRAMES := "res://art/placeholders/dragon_frames.tres"

@export var kind := "skeleton"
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


func _ready() -> void:
	_apply_kind()
	super._ready()
	add_to_group("enemies")


func _process(delta: float) -> void:
	if dead:
		return
	super._process(delta)
	if is_boss:
		_tick_boss(delta)
	else:
		_tick_grunt(delta)
	global_position.y = _ground_y
	_update_anim()


func _apply_kind() -> void:
	show_label = false
	match kind:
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
	var target := _pick_hero()
	if target == null:
		_vx = 0.0
		return
	var dx := target.global_position.x - global_position.x
	facing = -1.0 if dx < 0.0 else 1.0
	if sprite:
		sprite.flip_h = (facing < 0.0) != base_faces_left
	if target.is_airborne_or_lifted():
		_vx = 0.0
		return

	var hero_stop := maxf(preferred_range, CombatRules.MELEE_STOP_GAP + 88.0) if ranged else CombatRules.MELEE_STOP_GAP
	var step := move_speed * delta
	var on_right := global_position.x >= target.global_position.x
	if on_right:
		var stop_x := target.global_position.x + hero_stop
		for node in get_tree().get_nodes_in_group("enemies"):
			var other := node as EnemyUnit
			if other == null or other == self or other.dead or other.is_boss:
				continue
			if other.global_position.x < target.global_position.x - 16.0:
				continue
			var ahead := other.global_position.x < global_position.x - 0.5
			var tie_ahead := absf(other.global_position.x - global_position.x) <= 0.5 and other.get_instance_id() < get_instance_id()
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
		var stop_x := target.global_position.x - hero_stop
		for node in get_tree().get_nodes_in_group("enemies"):
			var other := node as EnemyUnit
			if other == null or other == self or other.dead or other.is_boss:
				continue
			if other.global_position.x > target.global_position.x + 16.0:
				continue
			var ahead := other.global_position.x > global_position.x + 0.5
			var tie_ahead := absf(other.global_position.x - global_position.x) <= 0.5 and other.get_instance_id() < get_instance_id()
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


func _tick_boss(delta: float) -> void:
	_vx = 0.0
	_boss_bob_t += delta
	if sprite:
		sprite.flip_h = false
		var bob := sin(_boss_bob_t * 2.6) * 5.0
		sprite.position.y = bob
		if _boss_state == "telegraph":
			var pulse := 0.5 + 0.5 * sin(_boss_bob_t * 14.0)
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
	var target := _pick_hero()
	if target:
		_try_attack(target)
		var bolts := get_tree().get_first_node_in_group("bolts")
		if bolts:
			var arc := LaneFx.new()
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
	var damage := breath_damage if _boss_kind == "breath" else swipe_damage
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
	var nearest_d := INF
	for node in get_tree().get_nodes_in_group("heroes"):
		var hero := node as HeroUnit
		if hero == null or hero.dead or hero.stance != HeroUnit.Stance.FIGHT:
			continue
		if hero.role == "sword":
			vanguard = hero
		var dist := absf(hero.global_position.x - global_position.x)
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
	var mag := 5.0 if is_boss else 12.0
	if _punch_tween:
		_punch_tween.kill()
	sprite.position.x = dir * mag
	_punch_tween = create_tween()
	_punch_tween.tween_property(sprite, "position:x", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _hit_valid(target: Combatant) -> bool:
	if target is HeroUnit:
		var hero := target as HeroUnit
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
