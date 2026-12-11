class_name Combatant
extends Node2D

signal health_changed(current: int, maximum: int)
signal died(unit: Combatant)

const BOLT_SCENE := preload("res://scenes/combat/Bolt.tscn")

@export var unit_name := "Unit"
@export var max_hp := 100
@export var attack_damage := 10
@export var attack_interval := 0.8
@export var preferred_range := 140.0
@export var move_speed := 140.0
@export var impact_frame := 2
@export var visual_scale := 1.0
@export var frames: SpriteFrames
@export var show_label := false
@export var ranged := false
@export var bolt_color := Color(0.7, 0.9, 1.0)
@export var bolt_speed := 760.0
@export var base_faces_left := false

var hp := 100
var dead := false
var iframe := 0.0
var goal_x := 0.0
var facing := 1.0

var _ground_y := 548.0
var _vx := 0.0
var _attack_cd := 0.0
var _attack_target: Combatant
var _hit_fired := true
var _flash_tween: Tween
var _punch_tween: Tween

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D


func _ready() -> void:
	hp = max_hp
	_ground_y = position.y
	_setup_visual()


func set_ground(y: float) -> void:
	_ground_y = y
	global_position.y = y


func take_damage(amount: int, source_x: float, heavy: bool) -> void:
	if dead or amount <= 0:
		return
	var next_iframe := _hurt_iframe(heavy)
	if next_iframe > 0.0 and iframe > 0.0 and not heavy:
		return
	hp = maxi(hp - amount, 0)
	health_changed.emit(hp, max_hp)
	_punch_visual(signf(global_position.x - source_x))
	_flash(heavy)
	_spawn_hit_spark()
	_on_damaged(heavy)
	float_text(str(amount), Color(1.0, 0.88, 0.72) if not heavy else Color(1.0, 0.36, 0.34), heavy)
	queue_redraw()
	if hp == 0:
		_die()
	else:
		if next_iframe > 0.0:
			iframe = next_iframe
		if not _suppress_hurt():
			_play_hurt_anim()


func receive_heal(amount: int) -> void:
	if dead or amount <= 0:
		return
	hp = mini(hp + amount, max_hp)
	health_changed.emit(hp, max_hp)
	float_text("+%d" % amount, Color(0.55, 1.0, 0.72), false)
	queue_redraw()
	_on_healed()


func float_text(text: String, color: Color, big: bool = false) -> void:
	var stage: Node = get_tree().get_first_node_in_group("stage")
	if stage and stage.has_method("spawn_floater"):
		var lift: float = -minf(215.0 * visual_scale, 265.0) - 10.0
		var jitter: Vector2 = Vector2(randf_range(-26.0, 26.0), lift + randf_range(-10.0, 12.0))
		stage.spawn_floater(global_position + jitter, text, color, big)


func _spawn_hit_spark() -> void:
	var parent: Node = get_tree().get_first_node_in_group("bolts")
	if parent == null:
		return
	var spark: LaneFx = LaneFx.new()
	parent.add_child(spark)
	var at: Vector2 = global_position + Vector2(randf_range(-10.0, 10.0), -110.0 * visual_scale)
	spark.setup("spark", at, Color(1.0, 0.86, 0.5), 0.14, 0, facing, 0.95)


func _visual_node() -> CanvasItem:
	return sprite


func _play_hurt_anim() -> void:
	if sprite and sprite.sprite_frames:
		sprite.play(&"hurt")


func _setup_visual() -> void:
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprite.centered = true
	sprite.offset = Vector2(0, -128)
	sprite.scale = Vector2(visual_scale, visual_scale)
	if not sprite.frame_changed.is_connected(_on_frame_changed):
		sprite.frame_changed.connect(_on_frame_changed)
	if not sprite.animation_finished.is_connected(_on_animation_finished):
		sprite.animation_finished.connect(_on_animation_finished)
	if frames:
		sprite.sprite_frames = frames
		sprite.play(&"idle")
	_build_label()
	queue_redraw()


func _build_label() -> void:
	if not show_label:
		return
	var label := Label.new()
	label.name = "NameLabel"
	label.text = unit_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(0.97, 0.98, 0.99))
	label.add_theme_color_override("font_outline_color", Color(0.04, 0.06, 0.08))
	label.add_theme_constant_override("outline_size", 4)
	label.position = Vector2(-64.0, -256.0 * visual_scale - 24.0)
	label.size = Vector2(128, 22)
	label.z_index = 3
	add_child(label)


func _draw() -> void:
	var ground_dy := maxf(_ground_y - global_position.y, 0.0)
	var height_scale := clampf(1.0 - ground_dy / 520.0, 0.48, 1.0)
	var shadow_w := 46.0 * visual_scale * height_scale
	var shadow_alpha := lerpf(0.20, 0.40, height_scale)
	draw_set_transform(Vector2(0.0, ground_dy), 0.0, Vector2(shadow_w / 18.0, shadow_w / 54.0))
	draw_circle(Vector2.ZERO, 21.0, Color(0, 0, 0, shadow_alpha * 0.45))
	draw_circle(Vector2.ZERO, 15.0, Color(0, 0, 0, shadow_alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if not dead and max_hp > 0:
		var bw := _hp_bar_width()
		var bh := 5.0
		var ratio := clampf(float(hp) / float(max_hp), 0.0, 1.0)
		var bar := Rect2(-bw * 0.5, 7.0, bw, bh)
		draw_rect(Rect2(bar.position - Vector2(1.0, 1.0), bar.size + Vector2(2.0, 2.0)), Color(0.03, 0.04, 0.07, 0.9))
		if ratio > 0.0:
			draw_rect(Rect2(bar.position, Vector2(bw * ratio, bh)), _hp_bar_color())


func _hurt_iframe(_heavy: bool) -> float:
	return 0.0


func _hit_flash_color(heavy: bool) -> Color:
	return Color(2.0, 1.45, 1.35) if heavy else Color(1.75, 1.75, 1.75)


func _hp_bar_color() -> Color:
	return Color(0.94, 0.24, 0.26)


func _hp_bar_width() -> float:
	return 54.0


func _process(delta: float) -> void:
	iframe = maxf(iframe - delta, 0.0)
	_attack_cd = maxf(_attack_cd - delta, 0.0)


func _try_attack(target: Combatant) -> void:
	if dead or target == null or _attack_cd > 0.0:
		return
	if sprite.sprite_frames == null:
		return
	if sprite.animation == &"attack" and sprite.is_playing():
		return
	_attack_cd = attack_interval
	_attack_target = target
	_hit_fired = false
	sprite.play(&"attack")


func _on_frame_changed() -> void:
	if dead or sprite.animation != &"attack" or _hit_fired:
		return
	if sprite.frame != impact_frame:
		return
	_hit_fired = true
	_apply_attack_hit()


func _on_animation_finished() -> void:
	if dead:
		return
	if sprite.animation == &"attack" or sprite.animation == &"hurt":
		_update_anim()


func _apply_attack_hit() -> void:
	var target := _attack_target
	if not _hit_valid(target):
		return
	if ranged:
		_spawn_bolt(target)
		return
	target.take_damage(attack_damage, global_position.x, false)
	_on_melee_connected()


func _hit_valid(target: Combatant) -> bool:
	if target == null or not is_instance_valid(target) or target.dead:
		return false
	if ranged:
		return true
	return absf(target.global_position.x - global_position.x) <= preferred_range + 42.0


func _spawn_bolt(target: Combatant) -> void:
	var bolt: Node = BOLT_SCENE.instantiate()
	var root: Node = get_tree().get_first_node_in_group("bolts")
	if root == null:
		root = get_parent()
	root.add_child(bolt)
	var dir: float = -1.0 if target.global_position.x < global_position.x else 1.0
	var origin: Vector2 = global_position + Vector2(dir * 32.0 * visual_scale, -110.0 * visual_scale)
	bolt.setup(origin, target, attack_damage, bolt_color, bolt_speed)


func _play(anim_name: StringName) -> void:
	if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(anim_name):
		return
	if sprite.animation == anim_name and sprite.is_playing():
		return
	sprite.play(anim_name)


func _update_anim() -> void:
	if dead or sprite.sprite_frames == null:
		return
	if sprite.animation == &"attack" and sprite.is_playing():
		return
	if sprite.animation == &"hurt" and sprite.is_playing():
		return
	if absf(_vx) > 24.0:
		_play(&"run")
	else:
		_play(&"idle")


func _flash(heavy: bool) -> void:
	var stage: Node = get_tree().get_first_node_in_group("stage")
	if stage and stage.has_method("allows_bright_flash") and not bool(stage.allows_bright_flash()):
		return
	var target_node: CanvasItem = _visual_node()
	if target_node == null:
		return
	if _flash_tween:
		_flash_tween.kill()
	target_node.modulate = _hit_flash_color(heavy)
	_flash_tween = create_tween()
	_flash_tween.tween_property(target_node, "modulate", Color.WHITE, 0.16)


func _punch_visual(dir: float) -> void:
	if dir == 0.0:
		dir = -1.0
	if _punch_tween:
		_punch_tween.kill()
	sprite.position = Vector2(dir * 12.0, 0.0)
	_punch_tween = create_tween()
	_punch_tween.tween_property(sprite, "position", Vector2.ZERO, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _die() -> void:
	if dead:
		return
	dead = true
	hp = 0
	_attack_target = null
	health_changed.emit(hp, max_hp)
	queue_redraw()
	if sprite.sprite_frames:
		sprite.play(&"death")
	died.emit(self)
	_on_died()


func _suppress_hurt() -> bool:
	return false


func _on_damaged(_heavy: bool) -> void:
	pass


func _on_healed() -> void:
	pass


func _on_melee_connected() -> void:
	var stage: Node = get_tree().get_first_node_in_group("stage")
	if stage and stage.has_method("on_light_hit"):
		stage.on_light_hit()


func _on_died() -> void:
	pass
