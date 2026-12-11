extends SceneTree

const HERO_STRIP_SPECS: Array = [
	{"file": "idle.png", "name": &"idle", "loop": true, "speed": 6.0},
	{"file": "walk.png", "name": &"run", "loop": true, "speed": 8.0},
	{"file": "attack.png", "name": &"attack", "loop": false, "speed": 10.0},
	{"file": "lifted.png", "name": &"lifted", "loop": true, "speed": 6.0},
	{"file": "hurt.png", "name": &"hurt", "loop": false, "speed": 12.0},
	{"file": "death.png", "name": &"death", "loop": false, "speed": 7.0},
]


func _init() -> void:
	var jobs: Array = [
		["res://art/placeholders/jade_vanguard.png", "res://art/placeholders/jade_vanguard_frames.tres"],
		["res://art/placeholders/shadow_striker.png", "res://art/placeholders/shadow_striker_frames.tres"],
		["res://art/placeholders/spirit_mystic.png", "res://art/placeholders/spirit_mystic_frames.tres"],
		["res://art/placeholders/skeleton.png", "res://art/placeholders/skeleton_frames.tres"],
		["res://art/placeholders/cultist.png", "res://art/placeholders/cultist_frames.tres"],
		["res://art/placeholders/dragon.png", "res://art/placeholders/dragon_frames.tres"],
	]
	for job in jobs:
		var err := _build(String(job[0]), String(job[1]))
		if err != OK:
			push_error("Failed to save %s (%s)" % [job[1], error_string(err)])
			quit(1)
			return
	var heroes: Array = [
		["res://assets/sprites/heroes/sword_immortal", "res://assets/sprites/heroes/sword_immortal.png", "res://assets/sprites/heroes/sword_immortal_frames.tres"],
		["res://assets/sprites/heroes/ghost_claw_assassin", "res://assets/sprites/heroes/ghost_claw_assassin.png", "res://assets/sprites/heroes/ghost_claw_assassin_frames.tres"],
		["res://assets/sprites/heroes/guqin_cultivator", "res://assets/sprites/heroes/guqin_cultivator.png", "res://assets/sprites/heroes/guqin_cultivator_frames.tres"],
	]
	for job in heroes:
		var hero_err := _build_hero_with_strips(String(job[0]), String(job[1]), String(job[2]))
		if hero_err != OK:
			push_error("Failed to save %s (%s)" % [job[2], error_string(hero_err)])
			quit(1)
			return
	print("FRAMES OK")
	quit(0)


func _load_texture(path: String) -> Texture2D:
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


func _build_hero_with_strips(strip_dir: String, fallback_path: String, out_path: String) -> Error:
	var fallback_tex: Texture2D = _load_texture(fallback_path)
	if fallback_tex == null:
		push_error("Missing hero sprite %s" % fallback_path)
		return ERR_FILE_NOT_FOUND
	var frames: SpriteFrames = SpriteFrames.new()
	if frames.has_animation(&"default"):
		frames.remove_animation(&"default")

	for item in HERO_STRIP_SPECS:
		var spec: Dictionary = item
		var anim_name: StringName = spec["name"]
		var strip_file: String = String(spec["file"])
		var is_loop: bool = bool(spec["loop"])
		var speed: float = float(spec["speed"])
		frames.add_animation(anim_name)
		frames.set_animation_loop(anim_name, is_loop)

		var strip_path: String = "%s/%s" % [strip_dir, strip_file]
		var strip_tex := _load_texture(strip_path)
		if strip_tex != null and strip_tex.get_height() > 0:
			var frame_size := strip_tex.get_height()
			var frame_count := maxi(int(floor(float(strip_tex.get_width()) / float(frame_size))), 1)
			var fps := speed
			if anim_name == &"attack":
				fps = clampf(float(frame_count) / 0.72, 6.0, 16.0)
			frames.set_animation_speed(anim_name, fps)
			for i in frame_count:
				var atlas := AtlasTexture.new()
				atlas.atlas = strip_tex
				atlas.region = Rect2(float(i * frame_size), 0.0, float(frame_size), float(frame_size))
				frames.add_frame(anim_name, atlas, 1.0)
		else:
			frames.set_animation_speed(anim_name, speed)
			var durations: Array[float] = [1.0, 1.0, 1.0, 1.0]
			if anim_name == &"attack":
				durations = [2.8, 0.5, 1.2, 3.5]
			for col in 4:
				var atlas := AtlasTexture.new()
				atlas.atlas = fallback_tex
				atlas.region = Rect2(0.0, 0.0, float(fallback_tex.get_width()), float(fallback_tex.get_height()))
				frames.add_frame(anim_name, atlas, durations[col])

	return ResourceSaver.save(frames, out_path)


func _build(sheet_path: String, out_path: String) -> Error:
	var tex: Texture2D = load(sheet_path)
	if tex == null:
		push_error("Missing sheet %s" % sheet_path)
		return ERR_FILE_NOT_FOUND
	if tex.get_width() != 1024 or tex.get_height() != 1280:
		push_error("Sheet %s is %dx%d, expected 1024x1280" % [sheet_path, tex.get_width(), tex.get_height()])
		return ERR_INVALID_DATA
	var frames := SpriteFrames.new()
	if frames.has_animation(&"default"):
		frames.remove_animation(&"default")
	var specs: Array[Dictionary] = [
		{"name": &"idle", "loop": true, "speed": 6.0},
		{"name": &"run", "loop": true, "speed": 10.0},
		{"name": &"attack", "loop": false, "speed": 12.0},
		{"name": &"hurt", "loop": false, "speed": 14.0},
		{"name": &"death", "loop": false, "speed": 7.0},
	]
	for row in specs.size():
		var spec: Dictionary = specs[row]
		var anim_name: StringName = spec["name"]
		frames.add_animation(anim_name)
		frames.set_animation_loop(anim_name, bool(spec.loop))
		frames.set_animation_speed(anim_name, float(spec.speed))
		for col in 4:
			var atlas := AtlasTexture.new()
			atlas.atlas = tex
			atlas.region = Rect2(col * 256, row * 256, 256, 256)
			frames.add_frame(anim_name, atlas, 1.0)
	return ResourceSaver.save(frames, out_path)
