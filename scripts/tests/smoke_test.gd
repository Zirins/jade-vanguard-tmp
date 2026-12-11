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
	var packed: PackedScene = load("res://scenes/HeroesWayStage.tscn") as PackedScene
	if packed == null:
		errors.append("main scene failed to load")
		return _finish(errors)
	var stage: HeroesWayStage = packed.instantiate() as HeroesWayStage
	if stage == null:
		errors.append("main scene is not HeroesWayStage")
		return _finish(errors)
	root.add_child(stage)
	if stage.heroes.size() != 1:
		errors.append("expected 1 active hero in solo Sword Immortal mode, got %d" % stage.heroes.size())
	else:
		_check_solo_setup(stage, errors)
		_check_sword_puppet_rig(stage, errors)
		_check_sky_drag_and_gravity(stage, errors)
		_check_calm_spacing_and_combat(stage, errors)
		_check_stage_gate_clear(stage, errors)
		_check_revive(stage, errors)
	Engine.time_scale = 1.0
	return _finish(errors)


func _simulate(stage: HeroesWayStage, seconds: float) -> void:
	var steps: int = int(seconds / 0.05)
	for _i in steps:
		stage._process(0.05)
		for node in stage.get_tree().get_nodes_in_group("heroes"):
			if is_instance_valid(node):
				node._process(0.05)
		for node in stage.get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(node):
				node._process(0.05)
		var bolts: Node = stage.get_node_or_null("Bolts")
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
	var zone: Rect2 = CombatRules.danger_zone(1000.0, "swipe")
	if not CombatRules.aoe_hits(1000.0 - 400.0, zone, false):
		errors.append("fighter inside swipe should be hit")
	if CombatRules.aoe_hits(1000.0 - CombatRules.SAFE_GAP, zone, false):
		errors.append("safe pocket should clear the swipe")
	var breath: Rect2 = CombatRules.danger_zone(1000.0, "breath")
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
	var gained: Dictionary = CombatRules.add_exp(1, 90, 20)
	if int(gained["level"]) != 2 or int(gained["current"]) != 10:
		errors.append("exp should level up with remainder")


func _check_project(errors: PackedStringArray) -> void:
	var filter: int = int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter", -1))
	if filter != 1:
		errors.append("default texture filter is not Linear (%s)" % str(filter))
	if not ProjectSettings.has_setting("rendering/anti_aliasing/quality/msaa_2d"):
		errors.append("msaa_2d setting missing")
	elif int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_2d")) < 1:
		errors.append("2D MSAA is disabled")
	if int(ProjectSettings.get_setting("display/window/size/viewport_width")) != 1280:
		errors.append("viewport width is not 1280")
	if int(ProjectSettings.get_setting("display/window/size/viewport_height")) != 720:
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
	if sword.get_node_or_null("NameLabel") != null:
		errors.append("%s should not have a floating NameLabel" % sword.unit_name)
	var badge: Label = sword.get_node_or_null("SlotBadge") as Label
	if badge == null or badge.text != "1":
		errors.append("Sword Immortal missing SlotBadge 1")

	# Confirm GhostClaw and Guqin are kept intact but disabled/hidden
	if stage.bench_heroes.size() != 2:
		errors.append("expected 2 disabled bench heroes, got %d" % stage.bench_heroes.size())
	var claw: HeroUnit = stage.get_node_or_null("Units/GhostClaw") as HeroUnit
	var qin: HeroUnit = stage.get_node_or_null("Units/Guqin") as HeroUnit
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


func _check_sword_puppet_rig(stage: HeroesWayStage, errors: PackedStringArray) -> void:
	var sword: HeroUnit = stage.heroes[0]
	if sword.rig == null:
		errors.append("Sword Immortal did not instantiate SwordImmortalRig")
		return
	if sword.sprite.visible:
		errors.append("Sword Immortal legacy AnimatedSprite2D should be hidden when puppet rig is active")
	if sword.rig.texture_filter != CanvasItem.TEXTURE_FILTER_LINEAR:
		errors.append("SwordImmortalRig texture_filter is not Linear")
	var rig_px: float = HeroUnit.RIG_BASE_HEIGHT * absf(sword.rig.scale.y)
	if rig_px < 124.0 or rig_px > 136.0:
		errors.append("SwordImmortalRig height %.1fpx outside 125-135px" % rig_px)

	var anim_player: AnimationPlayer = sword.rig_anim
	if anim_player == null:
		errors.append("SwordImmortalRig missing AnimationPlayer")
	else:
		var required_anims: Array[StringName] = [&"idle", &"walk", &"attack", &"lifted", &"hurt", &"death"]
		for anim_name in required_anims:
			if not anim_player.has_animation(anim_name):
				errors.append("SwordImmortalRig missing animation %s" % String(anim_name))

	var part_paths: Array[String] = [
		"Hip/LegBackPivot/LegBack",
		"Hip/ArmBackPivot/ArmBack",
		"Hip/Torso",
		"Hip/Torso/HeadPivot/Head",
		"Hip/Torso/ArmFrontPivot/ArmFront",
		"Hip/Torso/ArmFrontPivot/SwordPivot/Sword",
		"Hip/LegFrontPivot/LegFront",
	]
	for p in part_paths:
		var part: Sprite2D = sword.rig.get_node_or_null(p) as Sprite2D
		if part == null:
			errors.append("SwordImmortalRig missing Sprite2D %s" % p)
		elif part.texture == null:
			errors.append("SwordImmortalRig Sprite2D %s has null texture" % p)

	var torso: Sprite2D = sword.rig.get_node_or_null("Hip/Torso") as Sprite2D
	var arm_back: Sprite2D = sword.rig.get_node_or_null("Hip/ArmBackPivot/ArmBack") as Sprite2D
	var leg_back: Sprite2D = sword.rig.get_node_or_null("Hip/LegBackPivot/LegBack") as Sprite2D
	var head: Sprite2D = sword.rig.get_node_or_null("Hip/Torso/HeadPivot/Head") as Sprite2D
	var arm_front: Sprite2D = sword.rig.get_node_or_null("Hip/Torso/ArmFrontPivot/ArmFront") as Sprite2D
	var sword_part: Sprite2D = sword.rig.get_node_or_null("Hip/Torso/ArmFrontPivot/SwordPivot/Sword") as Sprite2D
	var leg_front: Sprite2D = sword.rig.get_node_or_null("Hip/LegFrontPivot/LegFront") as Sprite2D
	if torso and arm_back and leg_back and head and arm_front and sword_part and leg_front:
		if arm_back.z_index >= torso.z_index or leg_back.z_index >= torso.z_index:
			errors.append("back limbs must have lower z_index than torso")
		if head.z_index <= torso.z_index or leg_front.z_index <= torso.z_index or arm_front.z_index <= torso.z_index or sword_part.z_index <= torso.z_index:
			errors.append("front parts (head, leg_front, arm_front, sword) must have higher z_index than torso")


func _check_sky_drag_and_gravity(stage: HeroesWayStage, errors: PackedStringArray) -> void:
	var sword: HeroUnit = stage.heroes[0]
	var origin_x: float = sword.global_position.x
	sword._play_rig(&"attack", true)
	sword.begin_drag()
	if not sword.dragging:
		errors.append("begin_drag did not enter dragging state")
	if sword.current_anim_name() != &"lifted":
		errors.append("dragging hero should switch to lifted animation, got %s" % String(sword.current_anim_name()))
	var target_sky: Vector2 = Vector2(origin_x - 120.0, 260.0)
	sword.drag_to(target_sky)
	sword._process(0.05)
	if absf(sword.global_position.x - target_sky.x) > 1.5:
		errors.append("sky drag did not move hero X (got %.1f, expected %.1f)" % [sword.global_position.x, target_sky.x])
	if absf(sword.global_position.y - target_sky.y) > 1.5:
		errors.append("sky drag did not lift hero Y into the sky (got %.1f, expected %.1f)" % [sword.global_position.y, target_sky.y])
	sword.end_drag()
	if sword.dragging or not sword.airborne:
		errors.append("end_drag from sky should enter airborne gravity drop")
	var prev_y: float = sword.global_position.y
	var landed: bool = false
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

	# Verify Stage 1-1 waves use Jiangshi grunts
	for wave_item in stage.STAGE_WAVES:
		var wave: Dictionary = wave_item
		var kinds: Array = wave["enemies"]
		for k in kinds:
			if String(k) != "jiangshi":
				errors.append("Stage 1-1 wave contains non-jiangshi enemy: %s" % String(k))

	# Spawn 3 Jiangshi grunts closely spaced to verify non-overlapping melee stop & queue separation
	var foes: Array[EnemyUnit] = []
	for i in 3:
		var js: EnemyUnit = stage._spawn_enemy("jiangshi", sword.global_position.x + 220.0 + float(i) * 30.0)
		if i == 0:
			if js.move_speed < 55.0 or js.move_speed > 65.0:
				errors.append("Jiangshi move_speed %.1f outside 55-65 px/s" % js.move_speed)
			var js_px: float = 236.0 * js.visual_scale
			if js_px < 118.0 or js_px > 132.0:
				errors.append("Jiangshi height %.1fpx outside ~125px target" % js_px)
			if not js.base_faces_left:
				errors.append("Jiangshi should set base_faces_left = true")
			if js.sprite.sprite_frames == null or not js.sprite.sprite_frames.has_animation(&"idle"):
				errors.append("Jiangshi missing sprite frames")
		foes.append(js)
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
		errors.append("expected 3 test Jiangshi alive for spacing check")
	else:
		var lead_gap: float = alive_foes[0].global_position.x - sword.global_position.x
		if lead_gap < CombatRules.MELEE_STOP_GAP - 6.0:
			errors.append("Sword Immortal overlapped lead enemy (gap=%.1f < %.1f)" % [lead_gap, CombatRules.MELEE_STOP_GAP])
		for i in range(alive_foes.size() - 1):
			var q_gap: float = alive_foes[i + 1].global_position.x - alive_foes[i].global_position.x
			if q_gap < CombatRules.ENEMY_QUEUE_GAP - 6.0:
				errors.append("enemies stacked on same X (queue gap %.1f < %.1f)" % [q_gap, CombatRules.ENEMY_QUEUE_GAP])

		# Verify single crisp cleave hit without rapid multi-hit spam
		var hp_before: int = alive_foes[0].hp
		sword.facing = 1.0
		sword._cleave(false)
		if alive_foes[0].hp != hp_before - sword.attack_damage:
			errors.append("cleave should deal one clean hit of %d (delta=%d)" % [sword.attack_damage, hp_before - alive_foes[0].hp])

	# Verify kill awards gold and clear out test Jiangshi
	var gold_before: int = stage.gold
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

	var safety: int = 0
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
