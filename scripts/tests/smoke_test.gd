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
		_check_prespawned_packs_and_banner(stage, errors)
		_check_manual_camera_pan(stage, errors)
		_check_sword_puppet_rig(stage, errors)
		_check_sky_drag_panic_and_gravity(stage, errors)
		_check_jiangshi_hop_and_combo(stage, errors)
		_check_stage_gate_clear(stage, errors)
		_check_revive(stage, errors)
	Engine.time_scale = 1.0
	return _finish(errors)


func _simulate(stage: HeroesWayStage, seconds: float) -> void:
	var steps: int = int(seconds / 0.05)
	for _i in steps:
		stage._process(0.05)
		if stage.camera:
			stage.camera._process(0.05)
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
	if stage.bench_heroes.size() != 2:
		errors.append("expected 2 disabled bench heroes, got %d" % stage.bench_heroes.size())
	var btn0: Button = stage.hud.hero_buttons[0]
	var btn1: Button = stage.hud.hero_buttons[1]
	var btn2: Button = stage.hud.hero_buttons[2]
	if btn0.disabled or not btn0.text.contains("RUN") or not btn0.text.contains("[1]"):
		errors.append("HUD slot 1 button invalid: %s" % btn0.text)
	if not btn1.disabled or not btn2.disabled:
		errors.append("HUD slots 2 & 3 should be disabled in solo mode")
	if stage.boss != null or stage.enable_boss:
		errors.append("placeholder Glacier Dragon should be disabled in Stage 1-1")


func _check_prespawned_packs_and_banner(stage: HeroesWayStage, errors: PackedStringArray) -> void:
	var expected_total: int = 0
	for item in stage.STAGE_PACKS:
		var pack: Dictionary = item
		var positions: Array = pack["positions"]
		expected_total += positions.size()
	var count: int = stage.living_enemy_count()
	if count != expected_total:
		errors.append("expected %d pre-spawned Stage 1-1 enemies on _ready(), got %d" % [expected_total, count])
	var banner: Label = stage.hud.get("_banner") as Label
	if banner == null or not banner.text.contains("Enemies Left: %d" % expected_total):
		errors.append("expected top HUD banner 'Enemies Left: %d', got '%s'" % [expected_total, banner.text if banner else "<null>"])

	var pack_counts: Dictionary = {}
	for node in stage.get_tree().get_nodes_in_group("enemies"):
		var foe: EnemyUnit = node as EnemyUnit
		if foe == null or foe.dead:
			continue
		if foe.kind != "jiangshi":
			errors.append("pre-spawned Stage 1-1 enemy is %s, expected jiangshi" % foe.kind)
		pack_counts[foe.pack_id] = int(pack_counts.get(foe.pack_id, 0)) + 1
		if foe.pack_id >= 2 and foe.aggroed:
			errors.append("distant pack %d Jiangshi should not be aggroed at start" % foe.pack_id)
	if pack_counts.size() != 3:
		errors.append("expected 3 pre-spawned encounter packs, got %d" % pack_counts.size())


func _check_manual_camera_pan(stage: HeroesWayStage, errors: PackedStringArray) -> void:
	var cam_before: float = stage.camera.global_position.x
	var sword: HeroUnit = stage.heroes[0]
	var hero_start_x: float = sword.global_position.x
	# Hero moving must NOT auto-follow camera
	sword.global_position.x = hero_start_x + 220.0
	_simulate(stage, 0.4)
	if absf(stage.camera.global_position.x - cam_before) > 1.0:
		errors.append("camera auto-followed hero instead of staying under manual control")
	sword.global_position.x = hero_start_x

	# Manual pan right and verify bounds clamping
	stage.pan_camera(420.0, true)
	if absf(stage.camera.global_position.x - (cam_before + 420.0)) > 1.0:
		errors.append("manual camera pan right failed (got %.1f)" % stage.camera.global_position.x)
	stage.pan_camera(99999.0, true)
	if absf(stage.camera.global_position.x - stage.camera_max_center_x()) > 1.0:
		errors.append("camera did not clamp at stage_end_x bound")
	stage.pan_camera(-99999.0, true)
	if absf(stage.camera.global_position.x - stage.camera_min_center_x()) > 1.0:
		errors.append("camera did not clamp at stage_min_x bound")


func _check_sword_puppet_rig(stage: HeroesWayStage, errors: PackedStringArray) -> void:
	var sword: HeroUnit = stage.heroes[0]
	if sword.has_real_sprite_strips():
		return
	if sword.rig == null:
		errors.append("Sword Immortal did not instantiate SwordImmortalRig")
		return
	if sword.sprite.visible:
		errors.append("Sword Immortal legacy AnimatedSprite2D should be hidden when puppet rig is active")
	var anim_player: AnimationPlayer = sword.rig_anim
	if anim_player == null:
		errors.append("SwordImmortalRig missing AnimationPlayer")
	else:
		var required_anims: Array[StringName] = [&"idle", &"walk", &"attack", &"lifted", &"hurt", &"death"]
		for anim_name in required_anims:
			if not anim_player.has_animation(anim_name):
				errors.append("SwordImmortalRig missing animation %s" % String(anim_name))


func _check_sky_drag_panic_and_gravity(stage: HeroesWayStage, errors: PackedStringArray) -> void:
	var sword: HeroUnit = stage.heroes[0]
	var origin_x: float = sword.global_position.x
	sword.begin_drag()
	if not sword.dragging:
		errors.append("begin_drag did not enter dragging state")
	if sword.current_anim_name() != &"lifted":
		errors.append("dragging hero should switch to lifted animation, got %s" % String(sword.current_anim_name()))
	var target_sky: Vector2 = Vector2(origin_x - 80.0, 260.0)
	sword.drag_to(target_sky)
	sword._process(0.05)
	if absf(sword.global_position.y - target_sky.y) > 1.5:
		errors.append("sky drag did not lift hero Y into the sky")
	var panic_badge: Label = sword.get_node_or_null("PanicBadge") as Label
	if not sword.has_strip_for(&"lifted") and (panic_badge == null or not panic_badge.visible):
		errors.append("lifted hero without lifted.png should show PanicBadge (?!) indicator")
	sword.end_drag()
	if sword.dragging or not sword.airborne:
		errors.append("end_drag from sky should enter airborne gravity drop")
	var landed: bool = false
	for _i in 45:
		sword._process(0.05)
		if not sword.airborne:
			landed = true
			break
	if not landed or not is_equal_approx(sword.global_position.y, stage.GROUND_Y):
		errors.append("hero did not land cleanly on ground_y")
	if panic_badge != null and panic_badge.visible:
		errors.append("PanicBadge should hide once hero lands")


func _check_jiangshi_hop_and_combo(stage: HeroesWayStage, errors: PackedStringArray) -> void:
	var sword: HeroUnit = stage.heroes[0]
	sword.global_position = Vector2(stage.START_X, stage.GROUND_Y)
	sword.goal_x = stage.START_X
	stage.march_x = stage.START_X

	# Isolate a single test Jiangshi within aggro range to verify true hop-and-pause cadence + 3-hit combo
	var test_js: EnemyUnit = stage._spawn_enemy("jiangshi", sword.global_position.x + 340.0)
	test_js.hp = 9999
	test_js.max_hp = 9999
	test_js.aggroed = true

	var saw_hop_airborne: bool = false
	var saw_ground_pause: bool = false
	for _i in 32:
		test_js._process(0.05)
		if test_js.is_hopping() and test_js.sprite.position.y < -4.0:
			saw_hop_airborne = true
		if test_js.is_hop_paused() and is_equal_approx(test_js._vx, 0.0) and is_equal_approx(test_js.sprite.position.y, 0.0):
			saw_ground_pause = true
	if not saw_hop_airborne or not saw_ground_pause:
		errors.append("Jiangshi did not demonstrate discrete hop arc + grounded pause (hop=%s pause=%s)" % [str(saw_hop_airborne), str(saw_ground_pause)])

	# Verify 3-hit Sword Combo Chain: Hit 1 (1.0x), Hit 2 (1.0x reverse), Hit 3 Finisher (1.45x + knockback)
	test_js.global_position.x = sword.global_position.x + 112.0
	sword.facing = 1.0
	sword.combo_step = 0

	var hp0: int = test_js.hp
	sword._advance_combo_step()
	sword._cleave(false)
	var dmg1: int = hp0 - test_js.hp
	if dmg1 != sword.attack_damage or sword.combo_step != 1:
		errors.append("Combo Hit 1 expected %d dmg & step=1, got %d & step=%d" % [sword.attack_damage, dmg1, sword.combo_step])

	var hp1: int = test_js.hp
	sword._advance_combo_step()
	sword._cleave(false)
	var dmg2: int = hp1 - test_js.hp
	if dmg2 != sword.attack_damage or sword.combo_step != 2:
		errors.append("Combo Hit 2 expected %d dmg & step=2, got %d & step=%d" % [sword.attack_damage, dmg2, sword.combo_step])

	var hp2: int = test_js.hp
	var x_before_finisher: float = test_js.global_position.x
	sword._advance_combo_step()
	sword._cleave(false)
	var dmg3: int = hp2 - test_js.hp
	var expected_finisher: int = int(round(float(sword.attack_damage) * HeroUnit.COMBO_FINISHER_MULT))
	if dmg3 != expected_finisher or sword.combo_step != 0:
		errors.append("Combo Hit 3 Finisher expected %d dmg & step=0, got %d & step=%d" % [expected_finisher, dmg3, sword.combo_step])
	if test_js.global_position.x <= x_before_finisher + 20.0:
		errors.append("Combo Hit 3 Finisher did not apply extra knockback")

	# Verify combo resets after > 2.0s idle
	sword.combo_step = 2
	sword._combo_idle_t = 0.0
	sword._rig_attack_active = false
	for _i in 44:
		sword._process(0.05)
	if sword.combo_step != 0:
		errors.append("combo_step did not reset to 0 after >2.0s idle (got %d)" % sword.combo_step)

	# Clear test Jiangshi
	test_js.take_damage(999999, sword.global_position.x, true)


func _check_stage_gate_clear(stage: HeroesWayStage, errors: PackedStringArray) -> void:
	var sword: HeroUnit = stage.heroes[0]
	# Clear all pre-spawned grunts so Shrine Gate unlocks
	for node in stage.get_tree().get_nodes_in_group("enemies"):
		var foe: EnemyUnit = node as EnemyUnit
		if foe != null and not foe.dead:
			foe.take_damage(999999, sword.global_position.x, true)
	if stage.living_enemy_count() != 0:
		errors.append("failed to clear pre-spawned enemies before gate check")
	if not stage.is_gate_attackable():
		errors.append("Stage 1-1 gate should unlock once all pre-spawned enemies are defeated")

	stage.march_x = stage.GATE_X - 240.0
	sword.global_position = Vector2(stage.GATE_X - 240.0, stage.GROUND_Y)
	sword.goal_x = stage.gate_stop_x()
	_simulate(stage, 3.0)

	var safety: int = 0
	while not stage.gate_destroyed and safety < 10:
		sword._advance_combo_step()
		sword._strike_gate()
		safety += 1
	if not stage.gate_destroyed or stage.phase != HeroesWayStage.Phase.VICTORY:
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
