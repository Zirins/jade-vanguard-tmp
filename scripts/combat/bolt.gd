extends Node2D

var target: Combatant
var damage := 0
var color := Color.WHITE
var vel := Vector2.ZERO
var _life := 1.5


func setup(from: Vector2, tgt: Combatant, dmg: int, col: Color, speed: float) -> void:
	global_position = from
	target = tgt
	damage = dmg
	color = col
	var dest := from + Vector2(speed, 0.0)
	if is_instance_valid(tgt):
		dest = tgt.global_position + Vector2(0.0, -120.0 * tgt.visual_scale)
	var direction := dest - from
	if direction.length() < 1.0:
		direction = Vector2.RIGHT
	vel = direction.normalized() * speed
	queue_redraw()


func _process(delta: float) -> void:
	global_position += vel * delta
	_life -= delta
	queue_redraw()
	if _life <= 0.0 or not is_instance_valid(target):
		queue_free()
		return
	var chest := target.global_position + Vector2(0.0, -120.0 * target.visual_scale)
	if global_position.distance_to(chest) <= 26.0:
		if not target.dead:
			target.take_damage(damage, global_position.x, false)
		queue_free()
		return
	var passed := (vel.x > 0.0 and global_position.x > chest.x + 48.0) or (vel.x < 0.0 and global_position.x < chest.x - 48.0)
	if passed:
		queue_free()


func _draw() -> void:
	draw_circle(Vector2.ZERO, 16.0, Color(color.r, color.g, color.b, 0.28))
	draw_circle(Vector2.ZERO, 8.0, color)
	draw_circle(Vector2(-3.0, -3.0), 3.0, Color(1, 1, 1, 0.92))
