class_name HeroUnit
extends Combatant

signal stance_changed(hero: HeroUnit)
signal vitals_changed(hero: HeroUnit)
signal revive_second_changed(hero: HeroUnit, seconds_left: int)

enum Stance { FIGHT, RETREAT, DOWN }

const SWORD_DRAW: GDScript = preload("res://scripts/vfx/spirit_sword.gd")
const SWORD_RIG_SCENE: PackedScene = preload("res://scenes/units/SwordImmortalRig.tscn")
const RIG_BASE_HEIGHT := 482.0
const RIG_TARGET_HEIGHT := 130.0
const RIG_BLEND_TIME := 0.08
const RIG_ATTACK_DURATION := 0.55
const RIG_ATTACK_IMPACT_TIME := 0.22
const RIG_HURT_DURATION := 0.25

const COMBO_RESET_TIME := 2.0
const COMBO_FINISHER_MULT := 1.45
const COMBO_FINISHER_KNOCKBACK := 46.0
const COMBO_FINISHER_HITSTOP := 0.065

const STRIP_SPECS: Array = [
	{"file": "idle.png", "anim": &"idle", "loop": true, "speed": 6.0},
	{"file": "walk.png", "anim": &"run", "loop": true, "speed": 8.0},
	{"file": "attack.png", "anim": &"attack", "loop": false, "speed": 10.0},
	{"file": "attack_1.png", "anim": &"attack_1", "loop": false, "speed": 10.0},
	{"file": "attack_2.png", "anim": &"attack_2", "loop": false, "speed": 11.0},
	{"file": "attack_3.png", "anim": &"attack_3", "loop": false, "speed": 10.0},
	{"file": "lifted.png", "anim": &"lifted", "loop": true, "speed": 7.0},
	{"file": "hurt.png", "anim": &"hurt", "loop": false, "speed": 12.0},
	{"file": "death.png", "anim": &"death", "loop": false, "speed": 7.0},
]

@export_file("*.tres") var frames_path := ""
@export_dir var strip_dir := ""
@export_file("*.png") var fallback_sprite_path := ""
@export_file("*.png") var portrait_path := ""
@export var weapon: WeaponData
@export var slot_index := 0
@export var role := "sword"
@export var slot_offset := 0.0
@export var retreat_speed := 240.0
@export var charge_speed := 80.0
@export var max_mp := 80
@export var heal_amount := 0
@export var heal_interval := 3.2
@export var heal_cost := 28
@export var mp_regen := 7.0
@export var body_color := Color(0.2, 0.7, 0.5)
@export var blink_interval := 4.5

var stance: Stance = Stance.FIGHT
var mp := 0.0
var revive_left := 0.0
var portrait: Texture2D
var dragging := false
var airborne := false
var use_manual := false
var manual_offset := 0.0
var rig: Node2D = null
var rig_anim: AnimationPlayer = null
var combo_step := 0
var last_combo_hit := 0

var _heal_cd := 1.6
var _revive_shown := 0
var _drag_pos := Vector2.ZERO
var _drag_offset := Vector2.ZERO
var _drag_vx := 0.0
var _vy := 0.0
var _drop_height := 0.0
var _land_squash := 0.0
var _pose_t := 0.0
var _recoil := 0.0
var _lean := 0.0
var _lunge := 0.0
var _attack_elapsed := 0.0
var _hurt_elapsed := 0.0
var _combo_idle_t := 0.0
var _attacking_gate := false
var _blink_cd := 0.45
var _claw_left := 0
var _claw_timer := 0.0
var _claw_target: Combatant
var _sword: Node2D
var _panic_label: Label = null
var _has_strip: Dictionary = {}
var _anim_frame_sizes: Dictionary = {}
var _rig_base_scale := 0.27
var _rig_current_anim: StringName = &""
var _rig_attack_active := false
var _rig_hurt_active := false
var _using_sprite_sheets := false


func _ready() -> void:
	show_label = false
	_ensure_weapon()
	_apply_role_cooldown()
	_load_hero_frames()
	if portrait_path != "":
		portrait = load(portrait_path) as Texture2D
	super._ready()
	mp = float(max_mp)
	if visible and process_mode != Node.PROCESS_MODE_DISABLED:
		add_to_group("heroes")
	z_index = 8 - slot_index
	_build_slot_badge()
	_build_panic_badge()
	if role == "sword":
		# Horizontal sprite sheets take automatic priority over the puppet rig whenever present
		if has_real_sprite_strips():
			_using_sprite_sheets = true
			if sprite != null:
				sprite.visible = true
		else:
			_setup_sword_rig()
			if rig == null:
				_sword = Node2D.new()
				_sword.set_script(SWORD_DRAW)
				_sword.set("tint", weapon.accent if weapon else Color.CYAN)
				_sword.set("owner_hero", self)
				sprite.add_child(_sword)


func has_real_sprite_strips() -> bool:
	var core_anims: Array[StringName] = [&"idle", &"run", &"attack", &"attack_1", &"attack_2", &"attack_3"]
	for anim_name in core_anims:
		if bool(_has_strip.get(anim_name, false)):
			return true
	return false


func _setup_sword_rig() -> void:
	if SWORD_RIG_SCENE == null:
		return
	var instance: Node = SWORD_RIG_SCENE.instantiate()
	var rig_node: Node2D = instance as Node2D
	if rig_node == null:
		return
	rig = rig_node
	rig.name = "SwordImmortalRig"
	rig.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_rig_base_scale = RIG_TARGET_HEIGHT / RIG_BASE_HEIGHT
	rig.scale = Vector2(_rig_base_scale, _rig_base_scale)
	add_child(rig)
	rig_anim = rig.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if rig_anim != null and not rig_anim.animation_finished.is_connected(_on_rig_animation_finished):
		rig_anim.animation_finished.connect(_on_rig_animation_finished)
	if sprite != null:
		sprite.visible = false
	_play_rig(&"idle", true)


func _build_panic_badge() -> void:
	_panic_label = Label.new()
	_panic_label.name = "PanicBadge"
	_panic_label.text = "?!"
	_panic_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panic_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panic_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_panic_label.add_theme_font_size_override("font_size", 22)
	_panic_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.28))
	_panic_label.add_theme_color_override("font_outline_color", Color(0.32, 0.04, 0.06))
	_panic_label.add_theme_constant_override("outline_size", 6)
	_panic_label.position = Vector2(20.0, -236.0 * visual_scale - 38.0)
	_panic_label.size = Vector2(44.0, 30.0)
	_panic_label.pivot_offset = Vector2(22.0, 15.0)
	_panic_label.z_index = 6
	_panic_label.visible = false
	add_child(_panic_label)


func _uses_lifted_strip_override() -> bool:
	return is_airborne_or_lifted() and has_strip_for(&"lifted")


func _sync_lifted_visual_layer() -> void:
	if rig == null or sprite == null:
		return
	if _uses_lifted_strip_override():
		rig.visible = false
		sprite.visible = true
	else:
		rig.visible = true
		sprite.visible = false


func _visual_node() -> CanvasItem:
	if rig != null and rig.visible:
		return rig
	return sprite


func _play_hurt_anim() -> void:
	if rig_anim != null and not _using_sprite_sheets:
		if not is_airborne_or_lifted() and not _rig_attack_active:
			_rig_hurt_active = true
			_hurt_elapsed = 0.0
			_play_rig(&"hurt", true)
		return
	super._play_hurt_anim()


func _map_rig_anim(anim_name: StringName) -> StringName:
	if anim_name == &"run":
		return &"walk"
	if anim_name == &"attack_1" or anim_name == &"attack_2" or anim_name == &"attack_3":
		return &"attack"
	return anim_name


func _play_rig(anim_name: StringName, force_restart: bool = false) -> void:
	if rig_anim == null:
		return
	var mapped: StringName = _map_rig_anim(anim_name)
	if not rig_anim.has_animation(mapped):
		return
	if not force_restart and _rig_current_anim == mapped and rig_anim.is_playing():
		return
	_rig_current_anim = mapped
	rig_anim.play(mapped, RIG_BLEND_TIME)
	if force_restart:
		rig_anim.seek(0.0, true)


func _on_rig_animation_finished(anim_name: StringName) -> void:
	if dead:
		return
	if anim_name == &"attack":
		_rig_attack_active = false
		_attack_elapsed = 0.0
		_update_anim()
	elif anim_name == &"hurt":
		_rig_hurt_active = false
		_hurt_elapsed = 0.0
		_update_anim()


func _is_sprite_attack_anim(anim_name: StringName) -> bool:
	return anim_name == &"attack" or anim_name == &"attack_1" or anim_name == &"attack_2" or anim_name == &"attack_3"


func _combo_sprite_anim(step_index: int) -> StringName:
	match step_index:
		0:
			if has_strip_for(&"attack_1"):
				return &"attack_1"
		1:
			if has_strip_for(&"attack_2"):
				return &"attack_2"
		2:
			if has_strip_for(&"attack_3"):
				return &"attack_3"
	return &"attack"


func _on_frame_changed() -> void:
	if dead or _hit_fired:
		return
	if sprite == null or not _is_sprite_attack_anim(sprite.animation):
		return
	if sprite.frame != impact_frame:
		return
	_hit_fired = true
	_apply_attack_hit()


func _on_animation_finished() -> void:
	if dead:
		return
	if sprite != null and (_is_sprite_attack_anim(sprite.animation) or sprite.animation == &"hurt"):
		_update_anim()


func current_anim_name() -> StringName:
	if _uses_lifted_strip_override():
		return &"lifted"
	if rig_anim != null and not _using_sprite_sheets:
		return _rig_current_anim
	if sprite != null:
		return sprite.animation
	return &""


func _is_attack_playing() -> bool:
	if rig_anim != null and not _using_sprite_sheets:
		return _rig_attack_active
	return sprite != null and _is_sprite_attack_anim(sprite.animation) and sprite.is_playing()


func _apply_role_cooldown() -> void:
	if weapon != null and weapon.attack_cooldown > 0.0:
		attack_interval = weapon.attack_cooldown
		return
	match role:
		"claw":
			attack_interval = CombatRules.CLAW_ATTACK_COOLDOWN
		"qin":
			attack_interval = CombatRules.GUQIN_ATTACK_COOLDOWN
		_:
			attack_interval = CombatRules.SWORD_ATTACK_COOLDOWN


func _resolve_strip_dir() -> String:
	if strip_dir != "":
		return strip_dir
	if role == "sword":
		return "res://assets/sprites/heroes/sword_immortal"
	return ""


func _resolve_fallback_texture() -> Texture2D:
	var candidate: String = fallback_sprite_path
	if candidate == "":
		match role:
			"sword":
				candidate = "res://assets/sprites/heroes/sword_immortal.png"
			"claw":
				candidate = "res://assets/sprites/heroes/ghost_claw_assassin.png"
			"qin":
				candidate = "res://assets/sprites/heroes/guqin_cultivator.png"
	var tex: Texture2D = _load_png_texture(candidate)
	if tex != null:
		return tex
	if frames_path != "":
		var existing: SpriteFrames = load(frames_path) as SpriteFrames
		if existing and existing.has_animation(&"idle") and existing.get_frame_count(&"idle") > 0:
			var frame_tex: Texture2D = existing.get_frame_texture(&"idle", 0)
			if frame_tex is AtlasTexture and (frame_tex as AtlasTexture).atlas != null:
				return (frame_tex as AtlasTexture).atlas
			return frame_tex
	return null


func _load_png_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Texture2D:
			return res as Texture2D
	if FileAccess.file_exists(path):
		var img: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func _load_hero_frames() -> void:
	_has_strip.clear()
	_anim_frame_sizes.clear()
	var dir_path: String = _resolve_strip_dir()
	var fallback_tex: Texture2D = _resolve_fallback_texture()
	if fallback_tex == null:
		if frames == null and frames_path != "":
			frames = load(frames_path) as SpriteFrames
		return

	var built: SpriteFrames = SpriteFrames.new()
	if built.has_animation(&"default"):
		built.remove_animation(&"default")

	var fallback_size: int = maxi(fallback_tex.get_height(), 1)
	for item in STRIP_SPECS:
		var spec: Dictionary = item
		var anim_name: StringName = spec["anim"]
		var file_name: String = String(spec["file"])
		var is_loop: bool = bool(spec["loop"])
		var base_speed: float = float(spec["speed"])
		built.add_animation(anim_name)
		built.set_animation_loop(anim_name, is_loop)

		var strip_tex: Texture2D = null
		if dir_path != "":
			strip_tex = _load_png_texture("%s/%s" % [dir_path, file_name])

		if strip_tex != null and strip_tex.get_height() > 0:
			var frame_size: int = strip_tex.get_height()
			var frame_count: int = maxi(int(floor(float(strip_tex.get_width()) / float(frame_size))), 1)
			_has_strip[anim_name] = frame_count > 1 or file_name == "lifted.png"
			_anim_frame_sizes[anim_name] = frame_size
			var fps: float = base_speed
			if _is_sprite_attack_anim(anim_name):
				fps = clampf(float(frame_count) / 0.62, 6.0, 16.0)
				impact_frame = clampi(int(floor(float(frame_count) * 0.45)), 1, maxi(frame_count - 1, 1)) if frame_count > 1 else 0
			built.set_animation_speed(anim_name, fps)
			for i in frame_count:
				var atlas: AtlasTexture = AtlasTexture.new()
				atlas.atlas = strip_tex
				atlas.region = Rect2(float(i * frame_size), 0.0, float(frame_size), float(frame_size))
				built.add_frame(anim_name, atlas, 1.0)
		else:
			_has_strip[anim_name] = false
			_anim_frame_sizes[anim_name] = fallback_size
			built.set_animation_speed(anim_name, base_speed)
			var durations: Array[float] = [1.0, 1.0, 1.0, 1.0]
			if _is_sprite_attack_anim(anim_name):
				durations = [2.8, 0.5, 1.2, 3.5]
				impact_frame = 2
			for i in 4:
				var atlas: AtlasTexture = AtlasTexture.new()
				atlas.atlas = fallback_tex
				atlas.region = Rect2(0.0, 0.0, float(fallback_tex.get_width()), float(fallback_tex.get_height()))
				built.add_frame(anim_name, atlas, durations[i])

	frames = built


func has_strip_for(anim_name: StringName) -> bool:
	return bool(_has_strip.get(anim_name, false))


func is_airborne_or_lifted() -> bool:
	return dragging or airborne


func get_attack_state() -> Dictionary:
	return {
		"active": _is_attack_playing(),
		"elapsed": _attack_elapsed,
		"facing": facing,
		"lifted": is_airborne_or_lifted(),
		"combo_step": combo_step,
		"last_combo_hit": last_combo_hit,
	}


func _build_slot_badge() -> void:
	var badge: Label = Label.new()
	badge.name = "SlotBadge"
	badge.text = str(slot_index + 1)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 14)
	badge.add_theme_color_override("font_color", Color(0.99, 0.99, 1.0))
	badge.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.07))
	badge.add_theme_constant_override("outline_size", 4)
	badge.position = Vector2(-16.0, -236.0 * visual_scale - 34.0)
	badge.size = Vector2(32.0, 22.0)
	badge.z_index = 4
	add_child(badge)


func _ensure_weapon() -> void:
	if weapon != null:
		return
	weapon = WeaponData.new()
	match role:
		"claw":
			weapon.weapon_name = "Crimson Claws"
			weapon.accent = Color(0.86, 0.16, 0.24)
			weapon.attack_cooldown = CombatRules.CLAW_ATTACK_COOLDOWN
			weapon.cleave_reach = 36.0
		"qin":
			weapon.weapon_name = "Demon-Quelling Qin"
			weapon.accent = Color(0.78, 0.62, 1.0)
			weapon.attack_cooldown = CombatRules.GUQIN_ATTACK_COOLDOWN
			weapon.pulse_damage = 18
			weapon.pulse_radius = 240.0
		_:
			weapon.weapon_name = "Azure Sky Jian"
			weapon.accent = Color(0.35, 0.9, 1.0)
			weapon.attack_cooldown = CombatRules.SWORD_ATTACK_COOLDOWN
			weapon.cleave_reach = 48.0
			weapon.projects_wave = false
			weapon.wave_damage_ratio = 0.0


func contains_point(world: Vector2) -> bool:
	if stance == Stance.DOWN or not visible:
		return false
	var local: Vector2 = world - global_position
	var half_w: float = maxf(54.0, 115.0 * visual_scale)
	var top_y: float = -maxf(145.0, 250.0 * visual_scale)
	return local.x >= -half_w and local.x <= half_w and local.y <= 24.0 and local.y >= top_y


func _clamp_drag_pos(pos: Vector2) -> Vector2:
	var clamped: Vector2 = pos
	var stage: Node = get_tree().get_first_node_in_group("stage")
	if stage and stage.has_method("camera_left_x") and stage.has_method("camera_right_x"):
		clamped.x = clampf(clamped.x, float(stage.camera_left_x()) + 56.0, float(stage.camera_right_x()) - 56.0)
	var min_y: float = 150.0
	var max_y: float = _ground_y - 18.0
	if stage and stage.has_method("sky_min_y"):
		min_y = float(stage.sky_min_y())
	if stage and stage.has_method("sky_max_y"):
		max_y = float(stage.sky_max_y())
	clamped.y = clampf(clamped.y, min_y, max_y)
	return clamped


func begin_drag(grab_world: Vector2 = Vector2.INF) -> void:
	if stance == Stance.DOWN:
		return
	dragging = true
	airborne = false
	_vy = 0.0
	_drag_vx = 0.0
	_land_squash = 0.0
	if grab_world != Vector2.INF:
		var raw_offset: Vector2 = global_position - grab_world
		_drag_offset = Vector2(clampf(raw_offset.x, -40.0, 40.0), clampf(raw_offset.y, 12.0, 96.0))
		_drag_pos = _clamp_drag_pos(grab_world + _drag_offset)
	else:
		_drag_offset = Vector2.ZERO
		_drag_pos = _clamp_drag_pos(Vector2(global_position.x, minf(global_position.y, _ground_y - 18.0)))
	_cancel_action()
	_sync_lifted_visual_layer()
	if _uses_lifted_strip_override() or _using_sprite_sheets or rig_anim == null:
		_play(&"lifted")
	else:
		_play_rig(&"lifted")


func drag_to(world_pos: Vector2) -> void:
	if not dragging:
		return
	_drag_pos = _clamp_drag_pos(world_pos + _drag_offset)


func end_drag() -> void:
	if not dragging:
		return
	dragging = false
	_drag_offset = Vector2.ZERO
	_cancel_action()
	if global_position.y < _ground_y - 0.5:
		airborne = true
		_vy = 40.0
		_drop_height = _ground_y - global_position.y
		_sync_lifted_visual_layer()
		if _uses_lifted_strip_override() or _using_sprite_sheets or rig_anim == null:
			_play(&"lifted")
		else:
			_play_rig(&"lifted")
	else:
		global_position.y = _ground_y
		airborne = false
		_vy = 0.0
		_land_squash = 0.14
		_sync_lifted_visual_layer()
		_notify_landed()
		_update_anim()


func _notify_landed() -> void:
	var stage: Node = get_tree().get_first_node_in_group("stage")
	if stage and stage.has_method("on_hero_landed"):
		stage.on_hero_landed(self)
	elif stage:
		use_manual = false


func toggle_run() -> void:
	if stance == Stance.DOWN:
		return
	if dragging:
		end_drag()
	use_manual = false
	_cancel_action()
	var stage: Node = get_tree().get_first_node_in_group("stage")
	if stage and stage.has_method("cancel_drag"):
		stage.cancel_drag(self)
	if stance == Stance.FIGHT:
		stance = Stance.RETREAT
	else:
		stance = Stance.FIGHT
	stance_changed.emit(self)
	_update_anim()


func reenter(from_x: float) -> void:
	dead = false
	stance = Stance.FIGHT
	use_manual = false
	dragging = false
	airborne = false
	_rig_attack_active = false
	_rig_hurt_active = false
	combo_step = 0
	_combo_idle_t = 0.0
	_vy = 0.0
	_land_squash = 0.0
	hp = maxi(int(round(float(max_hp) * 0.55)), 1)
	mp = float(max_mp) * 0.4
	iframe = 0.45
	global_position = Vector2(from_x, _ground_y)
	_vx = move_speed
	_sync_lifted_visual_layer()
	if rig_anim != null and not _using_sprite_sheets:
		_play_rig(&"walk", true)
	elif sprite.sprite_frames:
		sprite.play(&"run")
	health_changed.emit(hp, max_hp)
	vitals_changed.emit(self)
	stance_changed.emit(self)


func _update_panic_indicator() -> void:
	if _panic_label == null:
		return
	var show_panic: bool = is_airborne_or_lifted() and not dead and not has_strip_for(&"lifted")
	_panic_label.visible = show_panic
	if show_panic:
		var base_y: float = -236.0 * visual_scale - 44.0
		var bob_y: float = sin(_pose_t * 18.0) * 5.0
		var jiggle_x: float = cos(_pose_t * 26.0) * 3.0
		_panic_label.position = Vector2(20.0 + jiggle_x, base_y + bob_y)
		_panic_label.rotation = sin(_pose_t * 22.0) * 0.22
		var pulse_s: float = 1.0 + sin(_pose_t * 16.0) * 0.12
		_panic_label.scale = Vector2(pulse_s, pulse_s)


func _process(delta: float) -> void:
	if stance == Stance.DOWN:
		_tick_revive(delta)
		_update_panic_indicator()
		_apply_pose(delta)
		return
	super._process(delta)
	if _land_squash > 0.0:
		_land_squash = maxf(_land_squash - delta, 0.0)

	# Reset 3-hit combo chain if idle > 2.0s
	if not _is_attack_playing() and combo_step > 0:
		_combo_idle_t += delta
		if _combo_idle_t >= COMBO_RESET_TIME:
			combo_step = 0
			_combo_idle_t = 0.0

	if dragging:
		var prev_x: float = global_position.x
		global_position = _drag_pos
		var inst_vx: float = (global_position.x - prev_x) / maxf(delta, 0.001)
		_drag_vx = lerpf(_drag_vx, inst_vx, 1.0 - exp(-18.0 * delta))
		_vx = 0.0
		_sync_lifted_visual_layer()
		if _uses_lifted_strip_override() or _using_sprite_sheets or rig_anim == null:
			_play(&"lifted")
		else:
			_play_rig(&"lifted")
		_apply_pose(delta)
		_update_panic_indicator()
		queue_redraw()
		return
	if airborne:
		_vy += CombatRules.DROP_GRAVITY * delta
		global_position.y += _vy * delta
		_vx = 0.0
		_drag_vx = lerpf(_drag_vx, 0.0, 1.0 - exp(-10.0 * delta))
		if global_position.y >= _ground_y:
			global_position.y = _ground_y
			airborne = false
			_vy = 0.0
			_land_squash = 0.22
			if _drop_height > 48.0:
				_spawn_fx("land_dust", Vector2(global_position.x, _ground_y), Color(0.75, 0.86, 0.92), 0.22, 0, 1.0, 0.95)
				var stage: Node = get_tree().get_first_node_in_group("stage")
				if stage and stage.has_method("on_light_hit"):
					stage.on_light_hit()
			_drop_height = 0.0
			_sync_lifted_visual_layer()
			_notify_landed()
			_update_anim()
		else:
			_sync_lifted_visual_layer()
			if _uses_lifted_strip_override() or _using_sprite_sheets or rig_anim == null:
				_play(&"lifted")
			else:
				_play_rig(&"lifted")
		_apply_pose(delta)
		_update_panic_indicator()
		queue_redraw()
		return

	_sync_lifted_visual_layer()

	if rig_anim != null and not _using_sprite_sheets:
		if _rig_attack_active:
			_attack_elapsed += delta
			if not _hit_fired and _attack_elapsed >= RIG_ATTACK_IMPACT_TIME:
				_hit_fired = true
				_apply_attack_hit()
			if _attack_elapsed >= RIG_ATTACK_DURATION:
				_rig_attack_active = false
				_attack_elapsed = 0.0
		else:
			_attack_elapsed = 0.0
		if _rig_hurt_active:
			_hurt_elapsed += delta
			if _hurt_elapsed >= RIG_HURT_DURATION:
				_rig_hurt_active = false
				_hurt_elapsed = 0.0
	else:
		if sprite and _is_sprite_attack_anim(sprite.animation) and sprite.is_playing():
			_attack_elapsed += delta
		else:
			_attack_elapsed = 0.0

	_tick_motion(delta)
	_tick_mp(delta)
	_tick_heal(delta)
	_tick_blink(delta)
	_tick_claw(delta)
	if stance == Stance.FIGHT and _claw_left <= 0:
		var foe: Combatant = _nearest_enemy()
		if foe:
			_try_attack(foe)
		elif _can_attack_gate():
			_try_attack_gate()
	_update_facing()
	_update_anim()
	_apply_pose(delta)
	_update_panic_indicator()
	global_position.y = _ground_y
	queue_redraw()


func _tick_motion(delta: float) -> void:
	if _is_attack_playing() and stance == Stance.FIGHT:
		_vx = 0.0
		return

	var stage: Node = get_tree().get_first_node_in_group("stage")
	var target_x: float = goal_x
	if stance == Stance.RETREAT and stage and stage.has_method("retreat_min_x"):
		target_x = maxf(target_x, float(stage.retreat_min_x()))

	# Enforce non-overlapping melee stop gap against living enemies and the stage gate.
	if stance == Stance.FIGHT:
		var blocking_right: Combatant = _nearest_enemy_on_side(1.0)
		if blocking_right != null:
			var stop_x: float = blocking_right.global_position.x - CombatRules.MELEE_STOP_GAP
			if target_x > stop_x:
				target_x = stop_x
		var blocking_left: Combatant = _nearest_enemy_on_side(-1.0)
		if blocking_left != null and blocking_right == null:
			var stop_left: float = blocking_left.global_position.x + CombatRules.MELEE_STOP_GAP
			if target_x < stop_left:
				target_x = stop_left
		if stage and stage.has_method("gate_stop_x"):
			target_x = minf(target_x, float(stage.gate_stop_x()))

	var speed: float = retreat_speed if stance == Stance.RETREAT else move_speed
	var dx: float = target_x - global_position.x
	var step: float = speed * delta
	if absf(dx) <= maxf(step, 1.0):
		global_position.x = target_x
		_vx = 0.0
	else:
		var direction: float = signf(dx)
		global_position.x += direction * step
		_vx = direction * speed

	if stance == Stance.RETREAT and stage and stage.has_method("retreat_min_x"):
		var min_x: float = float(stage.retreat_min_x())
		if global_position.x < min_x:
			global_position.x = min_x
			_vx = 0.0


func _nearest_enemy_on_side(side: float) -> Combatant:
	var best: Combatant = null
	var best_dist: float = INF
	for node in get_tree().get_nodes_in_group("enemies"):
		var foe: Combatant = node as Combatant
		if foe == null or foe.dead:
			continue
		var delta_x: float = foe.global_position.x - global_position.x
		if side > 0.0 and delta_x < -16.0:
			continue
		if side < 0.0 and delta_x > 16.0:
			continue
		var dist: float = absf(delta_x)
		if dist < best_dist:
			best_dist = dist
			best = foe
	return best


func _can_attack_gate() -> bool:
	var stage: Node = get_tree().get_first_node_in_group("stage")
	if stage == null or not stage.has_method("is_gate_attackable"):
		return false
	if not bool(stage.is_gate_attackable()):
		return false
	var gate_x: float = float(stage.get("GATE_X"))
	return absf(gate_x - global_position.x) <= preferred_range + 36.0


func _advance_combo_step() -> int:
	var hit_index: int = combo_step
	last_combo_hit = hit_index
	combo_step = (combo_step + 1) % 3
	_combo_idle_t = 0.0
	return hit_index


func _try_attack(target: Combatant) -> void:
	if dead or target == null or _attack_cd > 0.0:
		return
	if rig_anim != null and not _using_sprite_sheets:
		if _rig_attack_active:
			return
		facing = -1.0 if target.global_position.x < global_position.x else 1.0
		_advance_combo_step()
		_attack_cd = attack_interval
		_attack_target = target
		_attacking_gate = false
		_hit_fired = false
		_attack_elapsed = 0.0
		_rig_attack_active = true
		_rig_hurt_active = false
		_play_rig(&"attack", true)
		return
	if sprite.sprite_frames == null:
		return
	if _is_sprite_attack_anim(sprite.animation) and sprite.is_playing():
		return
	var hit_index: int = _advance_combo_step() if role == "sword" else 0
	facing = -1.0 if target.global_position.x < global_position.x else 1.0
	if sprite:
		sprite.flip_h = facing < 0.0
	_attack_cd = attack_interval
	_attack_target = target
	_attacking_gate = false
	_hit_fired = false
	_attack_elapsed = 0.0
	var anim_to_play: StringName = _combo_sprite_anim(hit_index) if role == "sword" else &"attack"
	sprite.play(anim_to_play)


func _try_attack_gate() -> void:
	if dead or _attack_cd > 0.0:
		return
	if rig_anim != null and not _using_sprite_sheets:
		if _rig_attack_active:
			return
		facing = 1.0
		_advance_combo_step()
		_attack_cd = attack_interval
		_attack_target = null
		_attacking_gate = true
		_hit_fired = false
		_attack_elapsed = 0.0
		_rig_attack_active = true
		_rig_hurt_active = false
		_play_rig(&"attack", true)
		return
	if sprite.sprite_frames == null:
		return
	if _is_sprite_attack_anim(sprite.animation) and sprite.is_playing():
		return
	var hit_index: int = _advance_combo_step() if role == "sword" else 0
	facing = 1.0
	if sprite:
		sprite.flip_h = false
	_attack_cd = attack_interval
	_attack_target = null
	_attacking_gate = true
	_hit_fired = false
	_attack_elapsed = 0.0
	var anim_to_play: StringName = _combo_sprite_anim(hit_index) if role == "sword" else &"attack"
	sprite.play(anim_to_play)


func _update_facing() -> void:
	if stance == Stance.RETREAT and _vx < -10.0:
		facing = -1.0
	elif stance == Stance.FIGHT:
		var foe: Combatant = _nearest_enemy_in(900.0)
		if foe:
			facing = -1.0 if foe.global_position.x < global_position.x else 1.0
		else:
			facing = 1.0
	else:
		facing = 1.0
	if sprite:
		sprite.flip_h = facing < 0.0


func _tick_mp(delta: float) -> void:
	if stance != Stance.FIGHT:
		return
	var before: int = int(mp)
	mp = minf(mp + mp_regen * delta, float(max_mp))
	if int(mp) != before:
		vitals_changed.emit(self)


func _tick_heal(delta: float) -> void:
	if role != "qin" or stance != Stance.FIGHT:
		return
	if _heal_cd > 0.0:
		_heal_cd -= delta
		return
	if mp < float(heal_cost):
		return
	var ally: HeroUnit = _lowest_injured_ally()
	if ally == null and not (weapon and weapon.aoe_pulse):
		return
	_heal_cd = heal_interval
	mp -= float(heal_cost)
	if ally:
		ally.receive_heal(heal_amount)
		_spawn_fx("heal", ally.global_position + Vector2(0.0, -10.0), Color(0.32, 1.0, 0.65), 0.42, 0, 1.0, 0.9)
	if weapon and weapon.aoe_pulse:
		_shockwave()
	vitals_changed.emit(self)


func _tick_revive(delta: float) -> void:
	revive_left -= delta
	if revive_left <= 0.0:
		var from_x: float = global_position.x - 520.0
		var stage: Node = get_tree().get_first_node_in_group("stage")
		if stage and stage.has_method("revive_spawn_x"):
			from_x = float(stage.revive_spawn_x(slot_index))
		reenter(from_x)
		return
	var shown: int = int(ceili(revive_left))
	if shown != _revive_shown:
		_revive_shown = shown
		revive_second_changed.emit(self, shown)


func _tick_blink(delta: float) -> void:
	if role != "claw" or stance != Stance.FIGHT:
		return
	var foe: Combatant = _lowest_on_screen()
	if foe == null:
		return
	if _blink_cd > 0.0:
		_blink_cd -= delta
		return
	_blink_cd = blink_interval
	var from: Vector2 = global_position
	var behind: float = 115.0 if (foe is EnemyUnit and (foe as EnemyUnit).is_boss) else 64.0
	var dest_x: float = foe.global_position.x + behind
	var stage: Node = get_tree().get_first_node_in_group("stage")
	if stage and stage.has_method("camera_left_x") and stage.has_method("camera_right_x"):
		dest_x = clampf(dest_x, float(stage.camera_left_x()) + 70.0, float(stage.camera_right_x()) - 70.0)
	global_position.x = dest_x
	facing = -1.0 if foe.global_position.x < global_position.x else 1.0
	if sprite:
		sprite.flip_h = facing < 0.0
	use_manual = true
	if stage:
		manual_offset = global_position.x - float(stage.get("march_x"))
	_spawn_fx("puff", from + Vector2(0.0, -62.0), weapon.accent if weapon else Color(0.7, 0.1, 0.15), 0.32, 0, 1.0, 0.9)
	_spawn_fx("puff", global_position + Vector2(0.0, -62.0), weapon.accent if weapon else Color(0.7, 0.1, 0.15), 0.32, 0, 1.0, 0.9)
	_claw_target = foe
	_claw_left = 3
	_claw_timer = 0.04
	_hit_fired = true
	if sprite.sprite_frames:
		sprite.play(&"attack")


func _tick_claw(delta: float) -> void:
	if _claw_left <= 0:
		return
	_claw_timer -= delta
	if _claw_timer > 0.0:
		return
	_claw_strike(_claw_target)
	_claw_left -= 1
	_claw_timer = 0.08
	if _claw_left == 2:
		var stage: Node = get_tree().get_first_node_in_group("stage")
		if stage and stage.has_method("hit_stop"):
			stage.hit_stop(0.035, 0.06)


func _apply_attack_hit() -> void:
	if dragging or airborne or stance != Stance.FIGHT:
		return
	if _attacking_gate:
		_attacking_gate = false
		_strike_gate()
		return
	match role:
		"sword":
			_cleave(false)
		"qin":
			_pluck()
		"claw":
			_claw_strike(_attack_target)
		_:
			super._apply_attack_hit()


func _combo_damage_for(hit_index: int) -> int:
	if hit_index == 2:
		return maxi(int(round(float(attack_damage) * COMBO_FINISHER_MULT)), 1)
	return attack_damage


func _spawn_combo_slash_fx(hit_index: int, origin_offset: Vector2) -> void:
	var accent: Color = weapon.accent if weapon else Color(0.35, 0.9, 1.0)
	match hit_index:
		1:
			# Hit 2: Fast upward reverse slash (brighter cyan-white smear)
			var bright_cyan: Color = Color(0.72, 0.98, 1.0)
			_spawn_fx("arc_up", global_position + origin_offset, bright_cyan, 0.24, 0, facing, 1.25)
		2:
			# Hit 3 Finisher: Heavy wide horizontal Qi-cleave
			var cleave_col: Color = Color(0.45, 0.98, 0.96)
			_spawn_fx("qi_cleave", global_position + origin_offset + Vector2(facing * 12.0, 2.0), cleave_col, 0.30, 0, facing, 1.2)
		_:
			# Hit 1: Crisp downward cyan crescent slash
			_spawn_fx("arc", global_position + origin_offset, accent, 0.26, 0, facing, 1.25)


func _strike_gate() -> void:
	var stage: Node = get_tree().get_first_node_in_group("stage")
	if stage == null or not stage.has_method("damage_gate"):
		return
	var hit_index: int = last_combo_hit
	var dmg: int = _combo_damage_for(hit_index)
	_spawn_combo_slash_fx(hit_index, Vector2(facing * 42.0, -68.0))
	stage.damage_gate(dmg, global_position.x)
	if hit_index == 2:
		_spawn_fx("double_ring", Vector2(float(stage.get("GATE_X")) - 24.0, _ground_y - 78.0), Color(0.45, 0.98, 0.95), 0.28, 0, facing, 1.15)
		if stage.has_method("hit_stop"):
			stage.hit_stop(COMBO_FINISHER_HITSTOP, 0.04)
		if stage.has_method("on_heavy_hit"):
			stage.on_heavy_hit()
	else:
		if stage.has_method("hit_stop"):
			stage.hit_stop(0.045, 0.05)
		_on_melee_connected()


func _cleave(_follow: bool = false) -> void:
	var hit_index: int = last_combo_hit
	var is_finisher: bool = hit_index == 2
	var dmg: int = _combo_damage_for(hit_index)
	var reach: float = preferred_range + (weapon.cleave_reach if weapon else 0.0) + (28.0 if is_finisher else 0.0)
	var hit_any: bool = false
	var first_hit_pos: Vector2 = global_position + Vector2(facing * 92.0, -70.0)
	for node in get_tree().get_nodes_in_group("enemies"):
		var foe: Combatant = node as Combatant
		if foe == null or foe.dead:
			continue
		var ahead: float = (foe.global_position.x - global_position.x) * facing
		if ahead < -24.0 or ahead > reach:
			continue
		if not hit_any:
			first_hit_pos = foe.global_position + Vector2(0.0, -72.0)
		foe.take_damage(dmg, global_position.x, is_finisher)
		if is_finisher and foe is EnemyUnit:
			(foe as EnemyUnit).shove(facing * COMBO_FINISHER_KNOCKBACK)
		hit_any = true

	_spawn_combo_slash_fx(hit_index, Vector2(facing * 38.0, -68.0))

	if hit_any:
		var stage: Node = get_tree().get_first_node_in_group("stage")
		if is_finisher:
			_spawn_fx("double_ring", first_hit_pos, Color(0.45, 0.98, 0.95), 0.28, 0, facing, 1.15)
			if stage and stage.has_method("on_heavy_hit"):
				stage.on_heavy_hit()
			else:
				_on_melee_connected()
			if stage and stage.has_method("hit_stop"):
				stage.hit_stop(COMBO_FINISHER_HITSTOP, 0.04)
		else:
			_on_melee_connected()
			if stage and stage.has_method("hit_stop"):
				stage.hit_stop(0.045, 0.05)
		if weapon and weapon.projects_wave:
			var accent: Color = weapon.accent if weapon else Color(0.35, 0.9, 1.0)
			var wave_damage: int = maxi(int(float(dmg) * weapon.wave_damage_ratio), 1)
			var wave: LaneFx = _spawn_fx("wave", global_position + Vector2(facing * 32.0, -64.0), accent, 0.52, wave_damage, facing, 0.95)
			if wave:
				wave.speed = 540.0
				wave.knockback = 18.0


func _pluck() -> void:
	var foe: Combatant = _nearest_enemy_in(900.0)
	if foe:
		facing = -1.0 if foe.global_position.x < global_position.x else 1.0
		if sprite:
			sprite.flip_h = facing < 0.0
	var tint: Color = weapon.accent if weapon else Color(0.8, 0.65, 1.0)
	var wave: LaneFx = _spawn_fx("wave", global_position + Vector2(facing * 24.0, -68.0), tint, 0.68, attack_damage, facing, 0.9)
	if wave:
		wave.speed = 500.0
		wave.knockback = 24.0
	_on_melee_connected()


func _shockwave() -> void:
	var tint: Color = weapon.accent if weapon else Color(0.8, 0.65, 1.0)
	var shock: LaneFx = _spawn_fx("shock", global_position, tint, 0.34, weapon.pulse_damage if weapon else 16, 1.0, 1.0)
	if shock and weapon:
		shock.radius = weapon.pulse_radius
		shock.knockback = 34.0


func _claw_strike(target: Combatant) -> void:
	if target == null or not is_instance_valid(target) or target.dead:
		target = _nearest_enemy()
	if target == null:
		return
	facing = -1.0 if target.global_position.x < global_position.x else 1.0
	if sprite:
		sprite.flip_h = facing < 0.0
	target.take_damage(attack_damage, global_position.x, false)
	var hit_at: Vector2 = target.global_position + Vector2(0.0, -105.0 * target.visual_scale)
	_spawn_fx("xslash", hit_at, weapon.accent if weapon else Color(0.85, 0.15, 0.2), 0.16, 0, facing, 0.9)
	_on_melee_connected()


func _lowest_on_screen() -> Combatant:
	var camera: Camera2D = get_viewport().get_camera_2d()
	var center_x: float = global_position.x
	if camera:
		center_x = camera.get_screen_center_position().x
	var best: Combatant = null
	var best_ratio: float = 2.0
	for node in get_tree().get_nodes_in_group("enemies"):
		var foe: Combatant = node as Combatant
		if foe == null or foe.dead:
			continue
		if absf(foe.global_position.x - center_x) > 680.0:
			continue
		var ratio: float = float(foe.hp) / float(maxi(foe.max_hp, 1))
		if ratio < best_ratio:
			best_ratio = ratio
			best = foe
	return best


func _nearest_enemy() -> Combatant:
	return _nearest_enemy_in(preferred_range)


func _nearest_enemy_in(max_dist: float) -> Combatant:
	var best: Combatant = null
	var best_d: float = max_dist
	for node in get_tree().get_nodes_in_group("enemies"):
		var foe: Combatant = node as Combatant
		if foe == null or foe.dead:
			continue
		var dist: float = absf(foe.global_position.x - global_position.x)
		if dist <= best_d:
			best_d = dist
			best = foe
	return best


func _lowest_injured_ally() -> HeroUnit:
	var best: HeroUnit = null
	var best_ratio: float = 0.999
	for node in get_tree().get_nodes_in_group("heroes"):
		var hero: HeroUnit = node as HeroUnit
		if hero == null or hero.stance == Stance.DOWN or hero.hp >= hero.max_hp:
			continue
		var ratio: float = float(hero.hp) / float(hero.max_hp)
		if ratio < best_ratio:
			best_ratio = ratio
			best = hero
	return best


func _spawn_fx(fx_kind: String, at: Vector2, color: Color, fx_life: float, fx_damage: int = 0, fx_dir: float = 1.0, scale_mul: float = 1.0) -> LaneFx:
	var parent: Node = get_tree().get_first_node_in_group("bolts")
	if parent == null:
		parent = self
	var fx: LaneFx = LaneFx.new()
	parent.add_child(fx)
	fx.setup(fx_kind, at, color, fx_life, fx_damage, fx_dir, scale_mul)
	return fx


func _cancel_action() -> void:
	_attack_target = null
	_attacking_gate = false
	_attack_elapsed = 0.0
	_hurt_elapsed = 0.0
	_rig_attack_active = false
	_rig_hurt_active = false
	_hit_fired = true
	_claw_left = 0
	_claw_target = null
	if _uses_lifted_strip_override():
		_play(&"lifted")
	elif rig_anim != null and not _using_sprite_sheets:
		_play_rig(&"lifted" if is_airborne_or_lifted() else &"idle")
	elif sprite and sprite.sprite_frames and _is_sprite_attack_anim(sprite.animation):
		sprite.play(&"lifted" if is_airborne_or_lifted() else &"idle")


func _update_anim() -> void:
	if dead:
		return
	if _uses_lifted_strip_override():
		_play(&"lifted")
		return
	if rig_anim != null and not _using_sprite_sheets:
		if is_airborne_or_lifted():
			_play_rig(&"lifted")
			return
		if _rig_attack_active or _rig_hurt_active:
			return
		if absf(_vx) > 12.0:
			_play_rig(&"walk")
		else:
			_play_rig(&"idle")
		return
	if sprite.sprite_frames == null:
		return
	if is_airborne_or_lifted():
		_play(&"lifted")
		return
	if _is_sprite_attack_anim(sprite.animation) and sprite.is_playing():
		return
	super._update_anim()


func _apply_pose(delta: float) -> void:
	_pose_t += delta
	_recoil = lerpf(_recoil, 0.0, 1.0 - exp(-12.0 * delta))

	if rig != null and rig.visible and not _using_sprite_sheets:
		_apply_rig_pose(delta)
		return
	if sprite == null:
		return

	var anim_name: StringName = sprite.animation
	var frame_size: int = int(_anim_frame_sizes.get(anim_name, 256))
	var size_ratio: float = 256.0 / float(maxi(frame_size, 1))
	sprite.offset = Vector2(0.0, -float(frame_size) * 0.5)

	var target_lean: float = 0.0
	var target_lunge: float = _recoil
	var squash: float = 1.0
	var lift: float = 0.0
	var blend_rate: float = 16.0

	if dead:
		target_lean = 0.15 * facing
		squash = 0.96
	elif dragging:
		var vel_sway: float = clampf(_drag_vx * 0.00048, -0.36, 0.36)
		var panic_wiggle: float = sin(_pose_t * 24.0) * (0.04 if has_strip_for(&"lifted") else 0.095)
		target_lean = vel_sway + panic_wiggle
		target_lunge = -sin(target_lean) * (92.0 * visual_scale)
		lift = sin(_pose_t * 14.0) * 4.5
		squash = 1.05 + sin(_pose_t * 14.0) * 0.03
		blend_rate = 22.0
	elif airborne:
		var fall_stretch: float = clampf(_vy / 950.0, 0.0, 0.12)
		target_lean = clampf(_drag_vx * 0.00025, -0.18, 0.18) + sin(_pose_t * 22.0) * 0.05
		target_lunge = 0.0
		squash = 1.06 + fall_stretch
		blend_rate = 18.0
	elif _is_sprite_attack_anim(sprite.animation) and sprite.is_playing():
		if has_strip_for(sprite.animation):
			target_lean = 0.06 * facing if sprite.frame >= impact_frame else -0.05 * facing
			target_lunge = (14.0 if last_combo_hit == 2 else 8.0) * facing if sprite.frame == impact_frame else 0.0
			squash = 1.04 if sprite.frame == impact_frame else 1.0
			blend_rate = 22.0
		else:
			if _attack_elapsed < 0.28:
				var t_coil: float = ease(clampf(_attack_elapsed / 0.28, 0.0, 1.0), 0.55)
				target_lean = lerpf(0.0, -0.32, t_coil) * facing
				target_lunge = lerpf(0.0, -20.0, t_coil) * facing
				squash = lerpf(1.0, 0.85, t_coil)
				lift = lerpf(0.0, -4.0, t_coil)
				blend_rate = 18.0
			elif _attack_elapsed < 0.33:
				target_lean = -0.34 * facing
				target_lunge = -22.0 * facing
				squash = 0.84
				lift = -4.0
				blend_rate = 28.0
			elif _attack_elapsed < 0.45:
				var t_snap: float = clampf((_attack_elapsed - 0.33) / 0.12, 0.0, 1.0)
				var fast: float = 1.0 - pow(1.0 - t_snap, 3.0)
				target_lean = lerpf(-0.34, 0.36, fast) * facing
				target_lunge = lerpf(-22.0, 34.0, fast) * facing
				squash = lerpf(0.84, 1.13, fast)
				lift = -sin(t_snap * PI) * 14.0
				blend_rate = 42.0
			else:
				var t_settle: float = clampf((_attack_elapsed - 0.45) / 0.35, 0.0, 1.0)
				var settle: float = 1.0 - pow(1.0 - t_settle, 2.2)
				target_lean = lerpf(0.36, 0.0, settle) * facing
				target_lunge = lerpf(34.0, 0.0, settle) * facing
				squash = lerpf(1.13, 1.0, settle)
				lift = 0.0
				blend_rate = 14.0
	elif absf(_vx) > 12.0:
		if has_strip_for(&"run"):
			target_lean = 0.04 * signf(_vx)
			lift = -absf(sin(_pose_t * 7.8)) * 3.0
			squash = 1.0
		else:
			var step_phase: float = _pose_t * 7.8
			var hop: float = pow(absf(sin(step_phase)), 0.75) * 12.0
			lift = -hop
			target_lean = 0.13 * signf(_vx) + sin(step_phase) * 0.04
			squash = 1.0 + sin(step_phase * 2.0 - 0.6) * 0.055
	else:
		squash = 1.0 + sin(_pose_t * 2.4) * 0.032

	if _land_squash > 0.0 and not is_airborne_or_lifted():
		var lt: float = clampf(_land_squash / 0.22, 0.0, 1.0)
		var compress: float = sin(lt * PI) * 0.22
		squash *= (1.0 - compress)
		lift = 0.0

	var blend: float = 1.0 - exp(-blend_rate * delta)
	_lean = lerpf(_lean, target_lean, blend)
	_lunge = lerpf(_lunge, target_lunge, blend)
	var base_scale: float = visual_scale * size_ratio
	sprite.position = Vector2(_lunge, lift)
	sprite.rotation = _lean
	sprite.scale = Vector2(base_scale / squash, base_scale * squash)


func _apply_rig_pose(delta: float) -> void:
	var target_lean: float = 0.0
	var target_lunge: float = _recoil
	var squash: float = 1.0
	var lift: float = 0.0
	var blend_rate: float = 18.0

	if dragging:
		# Collar-dangling pendulum sway + rapid panic flail wiggle while held in sky
		var vel_sway: float = clampf(_drag_vx * 0.00048, -0.36, 0.36)
		var panic_flail: float = sin(_pose_t * 24.0) * 0.09 + sin(_pose_t * 5.6) * 0.05
		target_lean = vel_sway + panic_flail
		target_lunge = -sin(target_lean) * 66.0
		lift = sin(_pose_t * 14.0) * 4.0
		squash = 1.03 + sin(_pose_t * 20.0) * 0.025
		blend_rate = 24.0
	elif airborne:
		var fall_stretch: float = clampf(_vy / 1000.0, 0.0, 0.10)
		target_lean = clampf(_drag_vx * 0.00022, -0.16, 0.16) + sin(_pose_t * 22.0) * 0.05
		target_lunge = 0.0
		squash = 1.04 + fall_stretch
		blend_rate = 18.0
	elif _rig_attack_active and last_combo_hit == 2 and _attack_elapsed >= 0.18 and _attack_elapsed <= 0.34:
		# Extra forward weight on Hit 3 Finisher without modifying rig keyframes
		target_lunge = _recoil + facing * 14.0
		squash = 1.06
		blend_rate = 26.0

	if _land_squash > 0.0 and not is_airborne_or_lifted():
		var lt: float = clampf(_land_squash / 0.22, 0.0, 1.0)
		var compress: float = sin(lt * PI) * 0.22
		squash *= (1.0 - compress)
		lift = 0.0

	var blend: float = 1.0 - exp(-blend_rate * delta)
	_lean = lerpf(_lean, target_lean, blend)
	_lunge = lerpf(_lunge, target_lunge, blend)
	var face_sign: float = 1.0 if facing >= 0.0 else -1.0
	rig.position = Vector2(_lunge, lift)
	rig.rotation = _lean
	rig.scale = Vector2((_rig_base_scale / squash) * face_sign, _rig_base_scale * squash)


func _hurt_iframe(heavy: bool) -> float:
	return 0.10 if heavy else 0.14


func _hp_bar_width() -> float:
	return 58.0


func _hp_bar_color() -> Color:
	if max_hp > 0 and float(hp) / float(max_hp) < 0.35:
		return Color(0.96, 0.42, 0.24)
	return Color(0.24, 0.92, 0.56)


func _punch_visual(dir: float) -> void:
	if dir == 0.0:
		dir = -1.0
	_recoil = dir * 16.0


func _on_damaged(_heavy: bool) -> void:
	vitals_changed.emit(self)


func _on_healed() -> void:
	vitals_changed.emit(self)


func _die() -> void:
	if dead:
		return
	dead = true
	dragging = false
	airborne = false
	_rig_attack_active = false
	_rig_hurt_active = false
	combo_step = 0
	_vy = 0.0
	hp = 0
	stance = Stance.DOWN
	revive_left = CombatRules.REVIVE_SECONDS
	_revive_shown = int(ceili(revive_left))
	_cancel_action()
	_sync_lifted_visual_layer()
	if rig_anim != null and not _using_sprite_sheets:
		_play_rig(&"death", true)
	elif sprite.sprite_frames:
		sprite.play(&"death")
	health_changed.emit(hp, max_hp)
	vitals_changed.emit(self)
	stance_changed.emit(self)
	revive_second_changed.emit(self, _revive_shown)
	var stage: Node = get_tree().get_first_node_in_group("stage")
	if stage and stage.has_method("cancel_drag"):
		stage.cancel_drag(self)


func _slot_badge_color() -> Color:
	if stance == Stance.DOWN:
		return Color(0.32, 0.36, 0.44)
	match slot_index:
		0:
			return Color(0.14, 0.78, 0.62)
		1:
			return Color(0.84, 0.20, 0.42)
		_:
			return Color(0.94, 0.74, 0.20)


func _draw() -> void:
	super._draw()
	var ground_dy: float = maxf(_ground_y - global_position.y, 0.0)
	if not dead and max_mp > 0:
		var mp_w: float = 58.0
		var mp_ratio: float = clampf(mp / float(max_mp), 0.0, 1.0)
		draw_rect(Rect2(-mp_w * 0.5, 14.0, mp_w, 2.0), Color(0.06, 0.1, 0.18, 0.85))
		if mp_ratio > 0.0:
			draw_rect(Rect2(-mp_w * 0.5, 14.0, mp_w * mp_ratio, 2.0), Color(0.32, 0.68, 1.0))
	var by: float = -236.0 * visual_scale - 23.0
	var badge_col: Color = _slot_badge_color()
	var diamond: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, by - 12.0),
		Vector2(13.0, by),
		Vector2(0.0, by + 13.0),
		Vector2(-13.0, by),
	])
	draw_colored_polygon(diamond, badge_col)
	draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), Color(0.98, 0.99, 1.0, 0.9), 1.6, true)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-5.0, by + 13.0),
		Vector2(5.0, by + 13.0),
		Vector2(0.0, by + 19.0),
	]), badge_col)
	if stance == Stance.RETREAT and not dead:
		draw_arc(Vector2(0.0, ground_dy), 24.0, 0.0, TAU, 24, Color(0.42, 0.92, 0.65, 0.55), 2.0, true)
	if is_airborne_or_lifted():
		# Pinned landing marker on the road directly beneath the hero at (hero.x, ground_y)
		var pulse: float = 0.45 + 0.25 * sin(_pose_t * 8.0)
		draw_set_transform(Vector2(0.0, ground_dy), 0.0, Vector2(1.0, 0.34))
		draw_arc(Vector2.ZERO, 36.0, 0.0, TAU, 32, Color(0.95, 0.88, 0.45, pulse), 3.0, true)
		draw_arc(Vector2.ZERO, 20.0, 0.0, TAU, 24, Color(1, 1, 1, pulse * 0.55), 1.8, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if ground_dy > 24.0:
			draw_line(Vector2(0.0, 12.0), Vector2(0.0, ground_dy - 8.0), Color(0.95, 0.9, 0.6, 0.22), 1.5, true)
		# Comic sweat-drop + frantic motion lines when no lifted.png strip override is present
		if not has_strip_for(&"lifted") and not dead:
			var drop_bob: float = sin(_pose_t * 16.0) * 3.5
			var sx: float = -26.0 * facing
			var sy: float = -114.0 + drop_bob
			var drop: PackedVector2Array = PackedVector2Array([
				Vector2(sx, sy - 11.0),
				Vector2(sx + 6.5, sy + 2.0),
				Vector2(sx + 4.5, sy + 8.5),
				Vector2(sx, sy + 10.5),
				Vector2(sx - 4.5, sy + 8.5),
				Vector2(sx - 6.5, sy + 2.0),
			])
			draw_colored_polygon(drop, Color(0.48, 0.88, 1.0, 0.95))
			draw_polyline(PackedVector2Array([drop[0], drop[1], drop[2], drop[3], drop[4], drop[5], drop[0]]), Color(0.08, 0.16, 0.28, 0.95), 1.8, true)
			draw_circle(Vector2(sx - 1.8, sy + 2.5), 1.8, Color(1.0, 1.0, 1.0, 0.92))
			# Rapid comic flail accent lines on both sides
			var flail_phase: float = sin(_pose_t * 28.0)
			if flail_phase > 0.0:
				draw_arc(Vector2(-38.0, -68.0), 14.0, 2.3, 3.8, 8, Color(1.0, 0.96, 0.82, 0.65), 2.2, true)
				draw_arc(Vector2(38.0, -68.0), 14.0, -0.7, 0.8, 8, Color(1.0, 0.96, 0.82, 0.65), 2.2, true)
