class_name LaneFx
extends Node2D

var kind := "arc"
var tint := Color.WHITE
var life := 0.22
var duration := 0.22
var speed := 0.0
var damage := 0
var knockback := 0.0
var radius := 64.0
var dir := 1.0
var fx_scale := 1.0
var span := 0.0
var _hit: Dictionary = {}


func setup(fx_kind: String, at: Vector2, color: Color, fx_life: float, fx_damage: int = 0, fx_dir: float = 1.0, scale_mul: float = 1.0) -> void:
	kind = fx_kind
	global_position = at
	tint = color
	life = fx_life
	duration = fx_life
	damage = fx_damage
	dir = -1.0 if fx_dir < 0.0 else 1.0
	fx_scale = maxf(scale_mul, 0.25)
	z_index = 11
	queue_redraw()


func _process(delta: float) -> void:
	life -= delta
	global_position.x += dir * absf(speed) * delta
	if kind == "wave" or kind == "shock":
		_strike()
	queue_redraw()
	if life <= 0.0:
		queue_free()


func _strike() -> void:
	var reach := radius
	if kind == "shock":
		reach = radius * (1.0 - life / maxf(duration, 0.01))
	for node in get_tree().get_nodes_in_group("enemies"):
		var foe := node as EnemyUnit
		if foe == null or foe.dead or _hit.has(foe.get_instance_id()):
			continue
		var dist := absf(foe.global_position.x - global_position.x)
		var limit := 34.0 if kind == "wave" else reach
		if dist > limit:
			continue
		_hit[foe.get_instance_id()] = true
		foe.take_damage(damage, global_position.x, false)
		foe.shove(dir * absf(knockback))
		if kind == "wave":
			_spawn_hit_spark(foe.global_position + Vector2(0.0, -95.0 * foe.visual_scale), tint)


func _spawn_hit_spark(at: Vector2, color: Color) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var spark: LaneFx = (get_script() as GDScript).new()
	parent.add_child(spark)
	spark.setup("spark", at, color, 0.14, 0, dir, 0.85)


func _draw() -> void:
	var fade := clampf(life / maxf(duration, 0.01), 0.0, 1.0)
	var prog := 1.0 - fade
	var color := Color(tint.r, tint.g, tint.b, fade)
	var base_ang := 0.0 if dir > 0.0 else PI
	match kind:
		"arc":
			var r_out := (76.0 + prog * 26.0) * fx_scale
			var thickness := (30.0 * (1.0 - prog * 0.45)) * fx_scale
			var start_a := base_ang - 1.32
			var end_a := base_ang + 1.02
			var steps := 18
			var outer_pts := PackedVector2Array()
			var inner_pts := PackedVector2Array()
			var core_outer := PackedVector2Array()
			var core_inner := PackedVector2Array()
			for i in range(steps + 1):
				var frac := float(i) / float(steps)
				var ang := lerpf(start_a, end_a, frac)
				var taper := sin(frac * PI)
				var w := thickness * pow(taper, 0.72)
				var dir_vec := Vector2(cos(ang), sin(ang))
				outer_pts.append(dir_vec * (r_out + w * 0.25))
				inner_pts.append(dir_vec * maxf(r_out - w * 1.15, 8.0))
				core_outer.append(dir_vec * (r_out + w * 0.08))
				core_inner.append(dir_vec * maxf(r_out - w * 0.52, 8.0))
			var poly := PackedVector2Array()
			for pt in outer_pts:
				poly.append(pt)
			for i in range(inner_pts.size() - 1, -1, -1):
				poly.append(inner_pts[i])
			var core_poly := PackedVector2Array()
			for pt in core_outer:
				core_poly.append(pt)
			for i in range(core_inner.size() - 1, -1, -1):
				core_poly.append(core_inner[i])
			draw_arc(Vector2(dir * 4.0, 0.0), r_out * 1.02, start_a, end_a, 24, Color(tint.r, tint.g, tint.b, fade * 0.35), 22.0 * fx_scale, true)
			draw_colored_polygon(poly, Color(tint.r, tint.g, tint.b, fade * 0.92))
			draw_colored_polygon(core_poly, Color(0.96, 1.0, 1.0, fade * 0.96))
			for j in 3:
				var sa := lerpf(start_a + 0.35, end_a - 0.25, float(j) / 2.0)
				var p0 := Vector2(cos(sa), sin(sa)) * (r_out * 0.78)
				var p1 := Vector2(cos(sa), sin(sa)) * (r_out * (1.22 + prog * 0.2))
				draw_line(p0, p1, Color(1.0, 1.0, 1.0, fade * 0.7), 2.5 * fx_scale, true)
		"land_dust":
			for side in [-1.0, 1.0]:
				var ox := side * (14.0 + prog * 34.0) * fx_scale
				var oy := -4.0 - prog * 10.0
				draw_circle(Vector2(ox, oy), (11.0 - prog * 4.0) * fx_scale, Color(tint.r, tint.g, tint.b, fade * 0.45))
				draw_circle(Vector2(ox * 0.65, oy - 4.0), (7.0 - prog * 2.0) * fx_scale, Color(1.0, 1.0, 1.0, fade * 0.32))
		"gate_shatter":
			var sr := (36.0 + prog * 150.0) * fx_scale
			draw_arc(Vector2.ZERO, sr, 0.0, TAU, 36, Color(tint.r, tint.g, tint.b, fade * 0.85), 7.0 * fx_scale, true)
			draw_arc(Vector2.ZERO, sr * 0.72, 0.0, TAU, 28, Color(1.0, 0.96, 0.78, fade * 0.9), 3.5 * fx_scale, true)
			for i in 8:
				var a := float(i) * (TAU / 8.0) + 0.25
				var p0 := Vector2(cos(a), sin(a)) * (sr * 0.45)
				var p1 := Vector2(cos(a), sin(a)) * (sr * 1.15)
				draw_line(p0, p1, Color(0.85, 1.0, 0.95, fade * 0.9), 4.0 * fx_scale, true)
		"xslash":
			var s := (34.0 + prog * 12.0) * fx_scale
			draw_line(Vector2(-s, -s), Vector2(s, s), color, 8.0 * fx_scale, true)
			draw_line(Vector2(-s * 0.9, -s * 0.9), Vector2(s * 0.9, s * 0.9), Color(1.0, 0.96, 0.96, fade), 3.2 * fx_scale, true)
			draw_line(Vector2(-s, s), Vector2(s, -s), color, 8.0 * fx_scale, true)
			draw_line(Vector2(-s * 0.9, s * 0.9), Vector2(s * 0.9, -s * 0.9), Color(1.0, 0.96, 0.96, fade), 3.2 * fx_scale, true)
		"spark":
			var sp := (16.0 + prog * 14.0) * fx_scale
			draw_line(Vector2(-sp, 0.0), Vector2(sp, 0.0), Color(1.0, 0.96, 0.82, fade), 3.2, true)
			draw_line(Vector2(0.0, -sp), Vector2(0.0, sp), Color(1.0, 0.96, 0.82, fade), 3.2, true)
			draw_line(Vector2(-sp * 0.6, -sp * 0.6), Vector2(sp * 0.6, sp * 0.6), color, 2.2, true)
			draw_line(Vector2(-sp * 0.6, sp * 0.6), Vector2(sp * 0.6, -sp * 0.6), color, 2.2, true)
			draw_circle(Vector2.ZERO, 6.0 * fade * fx_scale, Color(1.0, 1.0, 1.0, fade * 0.85))
		"wave":
			var wr := (30.0 + prog * 18.0) * fx_scale
			draw_arc(Vector2.ZERO, wr, base_ang - 1.15, base_ang + 1.15, 22, color, 6.5 * fx_scale, true)
			draw_arc(Vector2(dir * 3.0, 0.0), wr * 0.88, base_ang - 0.95, base_ang + 0.95, 18, Color(1.0, 1.0, 1.0, fade * 0.85), 2.8 * fx_scale, true)
			draw_arc(Vector2(-dir * 10.0, 0.0), wr * 0.72, base_ang - 0.85, base_ang + 0.85, 14, Color(color.r, color.g, color.b, fade * 0.45), 3.5 * fx_scale, true)
		"shock":
			var grown := radius * prog
			draw_arc(Vector2(0, -48), grown, 0.0, TAU, 44, color, 5.5, true)
			draw_arc(Vector2(0, -48), maxf(grown - 10.0, 4.0), 0.0, TAU, 36, Color(1.0, 0.95, 0.75, fade * 0.75), 2.5, true)
		"heal":
			var hr := (26.0 + prog * 34.0) * fx_scale
			draw_arc(Vector2(0, -18), hr, 0.0, TAU, 32, Color(0.32, 1.0, 0.65, fade * 0.85), 3.5, true)
			for i in 3:
				var ox := (float(i) - 1.0) * 16.0
				var oy := -24.0 - prog * 48.0 - float(i % 2) * 14.0
				draw_line(Vector2(ox - 5.0, oy), Vector2(ox + 5.0, oy), Color(0.65, 1.0, 0.8, fade), 2.5)
				draw_line(Vector2(ox, oy - 5.0), Vector2(ox, oy + 5.0), Color(0.65, 1.0, 0.8, fade), 2.5)
		"puff":
			draw_circle(Vector2(-10, -16), 24.0 * (0.65 + prog * 0.65), Color(0.28, 0.04, 0.08, fade * 0.55))
			draw_circle(Vector2(12, -28), 18.0 * (0.7 + prog * 0.7), Color(0.08, 0.1, 0.16, fade * 0.65))
			draw_circle(Vector2(0, -8), 14.0 * (0.6 + prog * 0.5), Color(0.92, 0.24, 0.3, fade * 0.45))
			draw_arc(Vector2(0, -20), 28.0 * (0.5 + prog * 0.7), 0.0, TAU, 24, Color(0.95, 0.35, 0.4, fade * 0.4), 2.5, true)
		"boss_swipe":
			var w := maxf(span, 320.0)
			for i in 3:
				var y := -38.0 - float(i) * 28.0
				draw_line(Vector2(w * 0.92, y - 34.0), Vector2(w * 0.04, y + 32.0), Color(0.6, 0.92, 1.0, fade * 0.85), 11.0, true)
				draw_line(Vector2(w * 0.92, y - 34.0), Vector2(w * 0.04, y + 32.0), Color(1.0, 1.0, 1.0, fade * 0.95), 4.0, true)
		"boss_breath":
			var bw := maxf(span, 420.0)
			var beam_h := 56.0 * (0.5 + 0.5 * fade)
			draw_rect(Rect2(0.0, -76.0 - beam_h * 0.5, bw, beam_h), Color(0.32, 0.78, 1.0, fade * 0.55))
			draw_rect(Rect2(0.0, -76.0 - beam_h * 0.22, bw, beam_h * 0.44), Color(0.9, 0.98, 1.0, fade * 0.9))
			for j in 6:
				var sx := bw * (float(j) + 0.4) / 6.0 - prog * 45.0
				var sy := -76.0 + sin(float(j) * 2.1) * 32.0
				draw_circle(Vector2(sx, sy), 9.0 * fade, Color(0.85, 0.98, 1.0, fade * 0.85))
