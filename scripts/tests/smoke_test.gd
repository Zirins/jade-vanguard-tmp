extends SceneTree

var _done := false


func _process(_delta: float) -> bool:
	if _done:
		return false
	_done = true
	quit(_run())
	return false


func _run() -> int:
	var errors: PackedStringArray = []
	_check_rules(errors)
	_check_project(errors)
	var packed: PackedScene = load("res://scenes/HeroesWayStage.tscn")
	if packed == null:
		errors.append("main scene failed to load")
		return _finish(errors)
	var stage := packed.instantiate() as HeroesWayStage
	if stage == null:
		errors.append("main scene is not HeroesWayStage")
		return _finish(errors)
	root.add_child(stage)
	if stage.heroes.size() != 1:
		errors.append("expected 1 active hero in solo Sword Immortal mode, got %d" % stage.heroes.size())
	else:
		_check_solo_setup(stage, errors)
		_check_sky_drag_and_gravity(stage, errors)
		_check_calm_spacing_and_combat(stage, errors)
		_check_stage_gate_clear(stage, errors)
		_check_revive(stage, errors)
	Engine.time_scale = 1.0
	return _finish(errors)


func _simulate(stage: HeroesWayStage, seconds: float) -> void:
	var steps := int(seconds / 0.05)
	for _i in steps:
		stage._process(0.05)
		for node in stage.get_tree().get_nodes_in_group("heroes"):
			if is_instance_valid(node):
				node._process(0.05)
		for node in stage.get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(node):
				node._process(0.05)
		var bolts := stage.get_node_or_null("Bolts")
		if bolts:
			for bolt in bolts.get_children():
				if is_instance_valid(bolt):
					bolt._process(0.05)


func _check_rules(errors: PackedStringArray) -> void:
	if not is_equal_approx(CombatRules.SWORD_ATTACK_COOLDOWN, 1.0):
		errors.append("sword attack cooldown is not 1.0s")
	if not is_equal_approx(CombatRules.GUQIN_ATTACK_COOLDOWN, 2.0):
		errors.append("guqin attack cooldown is not 2.0s")
	if not is_equal_approx(CombatRules.CLAW_ATTACK_COOLDOWN, 0.5):
		errors.append("ghost claw attack cooldown is not 0.5s")
	if CombatRules.MELEE_STOP_GAP < 100.0:
		errors.append("melee stop gap too narrow (%.1f)" % CombatRules.MELEE_STOP_GAP)
	if CombatRules.ENEMY_QUEUE_GAP < 72.0:
		errors.append("enemy queue gap too narrow (%.1f)" % CombatRules.ENEMY_QUEUE_GAP)
	if CombatRules.DROP_GRAVITY < 1200.0:
		errors.append("drop gravity too weak (%.1f)" % CombatRules.DROP_GRAVITY)
	if not is_equal_approx(CombatRules.TELEGRAPH_SECONDS, 1.1):
		errors.append("telegraph is not 1.1s")
	if not is_equal_approx(CombatRules.REVIVE_SECONDS, 10.0):
		errors.append("revive is not 10s")
	var zone := CombatRules.danger_zone(1000.0, "swipe")
	if not CombatRules.aoe_hits(1000.0 - 400.0, zone, false):
		errors.append("fighter inside swipe should be hit")
	if CombatRules.aoe_hits(1000.0 - CombatRules.SAFE_GAP, zone, false):
		errors.append("safe pocket should clear the swipe")
	var breath := CombatRules.danger_zone(1000.0, "breath")
	if breath.size.x <= zone.size.x:
		errors.append("breath should reach farther than swipe")
	if CombatRules.aoe_hits(1000.0 - 200.0, zone, true):
		errors.append("downed hero should ignore the zone")
	if CombatRules.button_caption(CombatRules.STANCE_FIGHT, 0, 1) != "RUN\n[1]":
		errors.append("fight caption should be RUN")
	if CombatRules.button_caption(CombatRules.STANCE_RETREAT, 0, 2) != "FIGHT\n[2]":
		errors.append("retreat caption should be FIGHT")
	if CombatRules.button_caption(CombatRules.STANCE_DOWN, 10, 3) != "REVIVE (10s)\n[3]":
		errors.append("down caption should be REVIVE")
	var gained := CombatRules.add_exp(1, 90, 20)
	if int(gained.level) != 2 or int(gained.current) != 10:
		errors.append("exp should level up with remainder")


func _check_project(errors: PackedStringArray) -> void:
	var filter := int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter", -1))
	if filter != 1:
		errors.append("default texture filter is not Linear (%s)" % str(filter))
	if not ProjectSettings.has_setting("rendering/anti_aliasing/quality/msaa_2d"):
		errors.append("msaa_2d setting missing")
	elif int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_2d")) < 1:
		errors.append("2D MSAA is disabled")
	if ProjectSettings.get_setting("display/window/size/viewport_width") != 1280:
		errors.append("viewport width is not 1280")
	if ProjectSettings.get_setting("display/window/size/viewport_height") != 720:
		errors.append("viewport height is not 720")
	if str(ProjectSettings.get_setting("application/run/main_scene")) != "res://scenes/HeroesWayStage.tscn":
		errors.append("main scene path mismatch")


func _check_solo_setup(stage: HeroesWayStage, errors: PackedStringArray) -> void:
	var sword: HeroUnit = stage.heroes[0]
	if sword.unit_name != "Sword Immortal":
		errors.append("slot 0 name is %s, expected Sword Immortal" % sword.unit_name)
	if not is_equal_approx(sword.attack_interval, 1.0):
		errors.append("Sword Immortal attack_interval is %.2f, expected 1.00" % sword.attack_interval)
	if sword.move_speed < 75.0 or sword.move_speed > 85.0:
		errors.append("Sword Immortal move_speed %.1f outside 75-85 px/s" % sword.move_speed)
	var hero_px := 236.0 * sword.visual_scale
	if hero_px < 124.0 or hero_px > 136.0:
		errors.append("%s height %.1fpx outside 125-135px" % [sword.unit_name, hero_px])
	if sword.get_node_or_null("NameLabel") != null:
		errors.append("%s should not have a floating NameLabel" % sword.unit_name)
	var badge := sword.get_node_or_null("SlotBadge") as Label
	if badge == null or badge.text != "1":
		errors.append("Sword Immortal missing SlotBadge 1")
	if sword.sprite.texture_filter != CanvasItem.TEXTURE_FILTER_LINEAR:
		errors.append("Sword Immortal sprite filter is not Linear")
	var frames := sword.sprite.sprite_frames
	if frames == null:
		errors.append("Sword Immortal has no sprite frames")
	else:
		for anim in ["idle", "run", "attack", "lifted", "hurt", "death"]:
			if not frames.has_animation(anim):
				errors.append("Sword Immortal missing %s animation" % anim)

	# Confirm GhostClaw and Guqin are kept intact but disabled/hidden
	if stage.bench_heroes.size() != 2:
		errors.append("expected 2 disabled bench heroes, got %d" % stage.bench_heroes.size())
	var claw := stage.get_node_or_null("Units/GhostClaw") as HeroUnit
	var qin := stage.get_node_or_null("Units/Guqin") as HeroUnit
	if claw == null or claw.visible or claw.process_mode != Node.PROCESS_MODE_DISABLED:
		errors.append("GhostClaw should be disabled and hidden in solo mode")
	elif not is_equal_approx(claw.attack_interval, 0.5):
		errors.append("GhostClaw saved attack_interval is %.2f, expected 0.50" % claw.attack_interval)
	if qin == null or qin.visible or qin.process_mode != Node.PROCESS_MODE_DISABLED:
		errors.append("Guqin should be disabled and hidden in solo mode")
	elif not is_equal_approx(qin.attack_interval, 2.0):
		errors.append("Guqin saved attack_interval is %.2f, expected 2.00" % qin.attack_interval)

	# HUD slot 1 active, slots 2 & 3 disabled
	var btn0: Button = stage.hud.hero_buttons[0]
	var btn1: Button = stage.hud.hero_buttons[1]
	var btn2: Button = stage.hud.hero_buttons[2]
	if btn0.disabled or not btn0.text.contains("RUN") or not btn0.text.contains("[1]"):
		errors.append("HUD slot 1 button invalid: %s" % btn0.text)
	if not btn1.disabled or not btn2.disabled:
		errors.append("HUD slots 2 & 3 should be disabled in solo mode")
	if stage.boss != null or stage.enable_boss:
		errors.append("placeholder Glacier Dragon should be disabled in Stage 1-1")

	# Confirm RUN/FIGHT toggle still works on slot 1
	sword.toggle_run()
	if sword.stance != HeroUnit.Stance.RETREAT:
		errors.append("RUN did not retreat")
	if not btn0.text.contains("FIGHT"):
		errors.append("retreated button should read FIGHT")
	_simulate(stage, 1.0)
	if sword.global_position.x < stage.retreat_min_x() - 1.0:
		errors.append("retreated hero escaped left of safe backline")
	sword.toggle_run()


func _check_sky_drag_and_gravity(stage: HeroesWayStage, errors: PackedStringArray) -> void:
	var sword: HeroUnit = stage.heroes[0]
	var origin_x := sword.global_position.x
	sword.sprite.play(&"attack")
	sword.begin_drag()
	if not sword.dragging:
		errors.append("begin_drag did not enter dragging state")
	if sword.sprite.animation != &"lifted":
		errors.append("dragging hero should switch to lifted animation, got %s" % String(sword.sprite.animation))
	var target_sky := Vector2(origin_x - 120.0, 260.0)
	sword.drag_to(target_sky)
	sword._process(0.05)
	if absf(sword.global_position.x - target_sky.x) > 1.5:
		errors.append("sky drag did not move hero X (got %.1f, expected %.1f)" % [sword.global_position.x, target_sky.x])
	if absf(sword.global_position.y - target_sky.y) > 1.5:
		errors.append("sky drag did not lift hero Y into the sky (got %.1f, expected %.1f)" % [sword.global_position.y, target_sky.y])
	sword.end_drag()
	if sword.dragging or not sword.airborne:
		errors.append("end_drag from sky should enter airborne gravity drop")
	var prev_y := sword.global_position.y
	var landed := false
	for _i in 45:
		sword._process(0.05)
		if sword.global_position.y < prev_y - 0.1:
			errors.append("hero moved upward during gravity drop")
			break
		prev_y = sword.global_position.y
		if not sword.airborne:
			landed = true
			break
	if not landed or not is_equal_approx(sword.global_position.y, stage.GROUND_Y):
		errors.append("hero did not land cleanly on ground_y (y=%.1f, airborne=%s)" % [sword.global_position.y, str(sword.airborne)])


func _check_calm_spacing_and_combat(stage: HeroesWayStage, errors: PackedStringArray) -> void:
	var sword: HeroUnit = stage.heroes[0]
	stage.march_x = stage.START_X
	sword.global_position = Vector2(stage.START_X, stage.GROUND_Y)
	sword.goal_x = stage.START_X

	var cultist := stage._spawn_enemy("cultist", stage.START_X + 700.0)
	if cultist.move_speed < 55.0 or cultist.move_speed > 65.0:
		errors.append("Cultist move_speed %.1f outside 55-65 px/s" % cultist.move_speed)
	cultist.dead = true
	cultist.queue_free()

	# Spawn 3 skeletons closely spaced to verify non-overlapping melee stop & queue separation
	var foes: Array[EnemyUnit] = []
	for i in 3:
		var skel := stage._spawn_enemy("skeleton", sword.global_position.x + 220.0 + float(i) * 30.0)
		if i == 0 and (skel.move_speed < 55.0 or skel.move_speed > 65.0):
			errors.append("Skeleton move_speed %.1f outside 55-65 px/s" % skel.move_speed)
		foes.append(skel)
	stage.phase = HeroesWayStage.Phase.TRASH

	# Prevent death during spacing simulation so all 3 stay alive to measure spacing
	for f in foes:
		f.hp = 9999
		f.max_hp = 9999
	_simulate(stage, 3.5)

	var alive_foes: Array[EnemyUnit] = []
	for f in foes:
		if is_instance_valid(f) and not f.dead:
			alive_foes.append(f)
	alive_foes.sort_custom(func(a: EnemyUnit, b: EnemyUnit) -> bool: return a.global_position.x < b.global_position.x)
	if alive_foes.size() < 3:
		errors.append("expected 3 test skeletons alive for spacing check")
	else:
		var lead_gap := alive_foes[0].global_position.x - sword.global_position.x
		if lead_gap < CombatRules.MELEE_STOP_GAP - 6.0:
			errors.append("Sword Immortal overlapped lead enemy (gap=%.1f < %.1f)" % [lead_gap, CombatRules.MELEE_STOP_GAP])
		for i in range(alive_foes.size() - 1):
			var q_gap := alive_foes[i + 1].global_position.x - alive_foes[i].global_position.x
			if q_gap < CombatRules.ENEMY_QUEUE_GAP - 6.0:
				errors.append("enemies stacked on same X (queue gap %.1f < %.1f)" % [q_gap, CombatRules.ENEMY_QUEUE_GAP])

		# Verify single crisp cleave hit without rapid multi-hit spam
		var hp_before := alive_foes[0].hp
		sword.facing = 1.0
		sword._cleave(false)
		if alive_foes[0].hp != hp_before - sword.attack_damage:
			errors.append("cleave should deal one clean hit of %d (delta=%d)" % [sword.attack_damage, hp_before - alive_foes[0].hp])

	# Verify kill awards gold and clear out test skeletons
	var gold_before := stage.gold
	for f in foes:
		if is_instance_valid(f) and not f.dead:
			f.take_damage(999999, sword.global_position.x, false)
	if stage.gold <= gold_before:
		errors.append("killing grunts did not award gold")


func _check_stage_gate_clear(stage: HeroesWayStage, errors: PackedStringArray) -> void:
	var sword: HeroUnit = stage.heroes[0]
	if stage.gate_hp <= 0 or stage.gate_destroyed:
		errors.append("Stage 1-1 right-side gate should start intact")
	# Finish waves and march right up to the Shrine Gate
	stage.wave_index = stage.STAGE_WAVES.size()
	stage.phase = HeroesWayStage.Phase.GATE
	stage.march_x = stage.GATE_X - 260.0
	sword.global_position = Vector2(stage.GATE_X - 260.0, stage.GROUND_Y)
	sword.goal_x = stage.gate_stop_x()
	_simulate(stage, 3.0)

	if not stage.is_gate_attackable():
		errors.append("Stage 1-1 gate should be attackable once waves are cleared")
	if sword.global_position.x > stage.GATE_X - CombatRules.GATE_STOP_GAP + 4.0:
		errors.append("Sword Immortal walked past the gate stop gap (x=%.1f)" % sword.global_position.x)

	var safety := 0
	while not stage.gate_destroyed and safety < 10:
		sword._strike_gate()
		safety += 1
	if not stage.gate_destroyed:
		errors.append("striking the gate did not destroy it")
	if stage.phase != HeroesWayStage.Phase.VICTORY:
		errors.append("destroying Stage 1-1 gate did not enter VICTORY phase")
	if not stage.hud.is_stage_clear_visible():
		errors.append("STAGE 1-1 CLEAR overlay did not become visible")


func _check_revive(stage: HeroesWayStage, errors: PackedStringArray) -> void:
	var sword: HeroUnit = stage.heroes[0]
	sword.take_damage(999999, 0.0, true)
	if sword.stance != HeroUnit.Stance.DOWN:
		errors.append("Sword Immortal should enter DOWN stance on fatal hit")
	if not is_equal_approx(sword.revive_left, CombatRules.REVIVE_SECONDS):
		errors.append("revive timer did not start at 10s")
	if not stage.hud.hero_buttons[0].text.contains("REVIVE"):
		errors.append("downed slot 1 button should read REVIVE")
	sword._tick_revive(1.0)
	if sword.revive_left > 9.01 or sword.revive_left < 8.99:
		errors.append("revive did not tick one second")


func _finish(errors: PackedStringArray) -> int:
	if errors.is_empty():
		print("SMOKE OK")
		return 0
	for err in errors:
		push_error(err)
		print("FAIL: ", err)
	return 1
