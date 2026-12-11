extends Node2D

var tint := Color(0.4, 0.9, 1.0)
var owner_hero: Node = null
var _t := 0.0
var _glow := 1.0


func _process(delta: float) -> void:
	_t += delta
	var dir := 1.0
	var parent_sprite := get_parent() as AnimatedSprite2D
	if parent_sprite and parent_sprite.flip_h:
		dir = -1.0

	var target_pos := Vector2(-48.0 * dir, -168.0 + sin(_t * 2.6) * 7.0)
	var target_rot := (-0.7 + sin(_t * 1.8) * 0.07) * dir
	_glow = 1.0

	if owner_hero != null and is_instance_valid(owner_hero) and owner_hero.has_method("get_attack_state"):
		var state: Dictionary = owner_hero.get_attack_state()
		if bool(state.get("lifted", false)):
			target_pos = Vector2(-36.0 * dir, -206.0 + sin(_t * 7.2) * 8.0)
			target_rot = (-0.28 + sin(_t * 5.0) * 0.18) * dir
		elif bool(state.get("active", false)):
			var elapsed: float = float(state.get("elapsed", 0.0))
			if elapsed < 0.33:
				# Beat 1: Windup coil — draw blade high behind shoulder and charge glow
				var tc := ease(clampf(elapsed / 0.28, 0.0, 1.0), 0.55)
				target_pos = Vector2(lerpf(-48.0, -82.0, tc) * dir, lerpf(-168.0, -218.0, tc))
				target_rot = lerpf(-0.7, -1.78, tc) * dir
				_glow = lerpf(1.0, 1.85, tc)
			elif elapsed < 0.45:
				# Beat 2: Explosive forward slash snap
				var ts := clampf((elapsed - 0.33) / 0.12, 0.0, 1.0)
				var fast := 1.0 - pow(1.0 - ts, 3.0)
				target_pos = Vector2(lerpf(-82.0, 118.0, fast) * dir, lerpf(-218.0, -96.0, fast))
				target_rot = lerpf(-1.78, 1.65, fast) * dir
				_glow = 2.1
			else:
				# Beat 3: Heavy follow-through settle back to guard
				var tf := clampf((elapsed - 0.45) / 0.35, 0.0, 1.0)
				var settle := 1.0 - pow(1.0 - tf, 2.2)
				target_pos = Vector2(lerpf(118.0, -48.0, settle) * dir, lerpf(-96.0, -168.0, settle))
				target_rot = lerpf(1.65, -0.7, settle) * dir
				_glow = lerpf(1.5, 1.0, settle)

	var blend := 1.0 - exp(-26.0 * delta)
	position = position.lerp(target_pos, blend)
	rotation = lerpf(rotation, target_rot, blend)
	queue_redraw()


func _draw() -> void:
	var aura := PackedVector2Array([
		Vector2(0, -44),
		Vector2(10 * _glow, -6),
		Vector2(0, 6),
		Vector2(-10 * _glow, -6),
	])
	draw_colored_polygon(aura, Color(tint.r, tint.g, tint.b, minf(0.28 * _glow, 0.65)))
	var blade := PackedVector2Array([
		Vector2(0, -38),
		Vector2(5.5, -6),
		Vector2(0, 2),
		Vector2(-5.5, -6),
	])
	draw_colored_polygon(blade, tint)
	draw_line(Vector2(0, -34), Vector2(0, -4), Color(1, 1, 1, 0.94), 1.8)
	draw_rect(Rect2(-7.5, 0, 15, 5), Color(0.75, 0.78, 0.82))
	draw_circle(Vector2(0, -40), 3.4 * minf(_glow, 1.4), Color(tint.r, tint.g, tint.b, 0.95))
