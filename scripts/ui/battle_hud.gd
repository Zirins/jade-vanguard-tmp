extends CanvasLayer

var stage: HeroesWayStage
var hero_buttons: Array[Button] = []

var _menu_open := false
var _gold: Label
var _banner: Label
var _stage: Label
var _exp_label: Label
var _exp_bar: ProgressBar
var _cards: Array[Dictionary] = []
var _dock: Control
var _dim: Control
var _resume: Button
var _reduce_flash: CheckButton
var _reduce_shake: CheckButton
var _boss_panel: PanelContainer
var _boss_label: Label
var _boss_hp_text: Label
var _boss_bar: ProgressBar
var _boss_ref: EnemyUnit
var _clear_overlay: Control
var _clear_title: Label
var _clear_sub: Label
var _replay_btn: Button
var _menu_btn: Button


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func bind(stage_node: Node2D) -> void:
	stage = stage_node
	stage.gold_changed.connect(_on_gold)
	stage.exp_changed.connect(_on_exp)
	stage.banner_changed.connect(_on_banner)
	stage.boss_changed.connect(_on_boss_changed)
	if stage.has_signal("stage_cleared"):
		stage.stage_cleared.connect(_on_stage_cleared)
	_on_gold(stage.gold)
	_on_exp(stage.level, stage.exp, CombatRules.EXP_PER_LEVEL)
	_on_banner("")

	var active_by_slot: Dictionary = {}
	for hero in stage.heroes:
		active_by_slot[hero.slot_index] = hero
	var bench_by_slot: Dictionary = {}
	for bench in stage.bench_heroes:
		bench_by_slot[bench.slot_index] = bench

	for i in _cards.size():
		if active_by_slot.has(i):
			var hero: HeroUnit = active_by_slot[i]
			hero.vitals_changed.connect(_on_vitals)
			hero.stance_changed.connect(_on_stance)
			hero.revive_second_changed.connect(_on_revive_second)
			_cards[i].panel.modulate = Color.WHITE
			_cards[i].portrait.texture = _portrait(hero)
			_cards[i].swatch.color = hero.body_color
			_cards[i].name_label.text = hero.unit_name
			_cards[i].button.focus_mode = Control.FOCUS_ALL
			_refresh_hero(hero)
		else:
			var benched: HeroUnit = bench_by_slot[i] if bench_by_slot.has(i) else null
			_disable_card(i, benched)

	_wire_focus(_menu_btn)
	if not hero_buttons.is_empty() and not hero_buttons[0].disabled:
		hero_buttons[0].grab_focus()


func is_stage_clear_visible() -> bool:
	return _clear_overlay != null and _clear_overlay.visible


func toggle_menu() -> void:
	_set_menu(not _menu_open)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		toggle_menu()
		get_viewport().set_input_as_handled()
		return
	if _menu_open or not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	match key_event.keycode:
		KEY_1:
			_press_slot(0)
			get_viewport().set_input_as_handled()
		KEY_2:
			_press_slot(1)
			get_viewport().set_input_as_handled()
		KEY_3:
			_press_slot(2)
			get_viewport().set_input_as_handled()


func _hero_for_slot(index: int) -> HeroUnit:
	if stage == null:
		return null
	for hero in stage.heroes:
		if hero.slot_index == index:
			return hero
	return null


func _press_slot(index: int) -> void:
	var hero := _hero_for_slot(index)
	if hero == null:
		return
	hero.toggle_run()


func _disable_card(index: int, benched: HeroUnit) -> void:
	if index < 0 or index >= _cards.size():
		return
	var card: Dictionary = _cards[index]
	card.panel.modulate = Color(0.46, 0.50, 0.56, 0.52)
	if benched != null:
		card.portrait.texture = _portrait(benched)
		card.swatch.color = benched.body_color.darkened(0.45)
		card.name_label.text = benched.unit_name
	else:
		card.portrait.texture = null
		card.swatch.color = Color(0.14, 0.16, 0.2)
		card.name_label.text = "Slot %d" % (index + 1)
	card.hp.max_value = 100
	card.hp.value = 0
	card.mp.max_value = 100
	card.mp.value = 0
	card.hp_text.text = "STANDBY"
	card.mp_text.text = "SOLO MODE"
	var button: Button = card.button
	button.text = "LOCKED\n[%d]" % (index + 1)
	var muted := Color(0.24, 0.27, 0.32)
	button.add_theme_stylebox_override("normal", _button_box(muted, false))
	button.add_theme_stylebox_override("hover", _button_box(muted, false))
	button.add_theme_stylebox_override("pressed", _button_box(muted, false))
	button.add_theme_stylebox_override("disabled", _button_box(muted, false))
	button.add_theme_stylebox_override("focus", _button_box(muted, false))
	button.add_theme_color_override("font_disabled_color", Color(0.68, 0.72, 0.78))
	button.disabled = true
	button.focus_mode = Control.FOCUS_NONE


func _on_gold(total: int) -> void:
	_gold.text = "Gold  %d" % total


func _on_exp(lv: int, current: int, needed: int) -> void:
	_exp_label.text = "Lv.%d EXP %d/%d" % [lv, current, needed]
	_exp_bar.max_value = needed
	_exp_bar.value = current


func _on_banner(text: String) -> void:
	_banner.text = text


func _on_stage_cleared(stage_code: String) -> void:
	if _clear_overlay == null:
		return
	_clear_title.text = "STAGE %s CLEAR" % stage_code
	var g := stage.gold if stage else 0
	var lv := stage.level if stage else 1
	_clear_sub.text = "Shrine Gate Broken  •  Gold %d  •  Lv.%d" % [g, lv]
	_clear_overlay.visible = true


func _on_boss_changed(boss_unit: EnemyUnit) -> void:
	if _boss_ref and is_instance_valid(_boss_ref) and _boss_ref.health_changed.is_connected(_on_boss_hp):
		_boss_ref.health_changed.disconnect(_on_boss_hp)
	_boss_ref = boss_unit
	if _boss_ref == null or not is_instance_valid(_boss_ref):
		_boss_panel.visible = false
		return
	_boss_panel.visible = true
	_boss_label.text = _boss_ref.unit_name.to_upper()
	_on_boss_hp(_boss_ref.hp, _boss_ref.max_hp)
	if not _boss_ref.health_changed.is_connected(_on_boss_hp):
		_boss_ref.health_changed.connect(_on_boss_hp)


func _on_boss_hp(current: int, maximum: int) -> void:
	_boss_bar.max_value = maxi(maximum, 1)
	_boss_bar.value = current
	_boss_hp_text.text = "%d / %d" % [current, maximum]


func _on_vitals(hero: HeroUnit) -> void:
	_refresh_hero(hero)


func _on_stance(hero: HeroUnit) -> void:
	_refresh_hero(hero)


func _on_revive_second(hero: HeroUnit, _seconds_left: int) -> void:
	_refresh_hero(hero)


func _refresh_hero(hero: HeroUnit) -> void:
	var index := hero.slot_index
	if index < 0 or index >= _cards.size():
		return
	var card: Dictionary = _cards[index]
	var hp_bar: ProgressBar = card.hp
	var mp_bar: ProgressBar = card.mp
	hp_bar.max_value = hero.max_hp
	hp_bar.value = hero.hp
	mp_bar.max_value = hero.max_mp
	mp_bar.value = hero.mp
	card.hp_text.text = "HP %d/%d" % [hero.hp, hero.max_hp]
	card.mp_text.text = "MP %d/%d" % [int(hero.mp), hero.max_mp]
	var button: Button = card.button
	button.text = CombatRules.button_caption(int(hero.stance), int(ceili(hero.revive_left)), index + 1)
	var fill := _button_color(hero.stance)
	button.add_theme_stylebox_override("normal", _button_box(fill, false))
	button.add_theme_stylebox_override("hover", _button_box(fill.lightened(0.12), false))
	button.add_theme_stylebox_override("pressed", _button_box(fill.darkened(0.12), false))
	button.add_theme_stylebox_override("disabled", _button_box(fill.darkened(0.2), false))
	button.add_theme_stylebox_override("focus", _button_box(fill, true))
	button.disabled = _menu_open or hero.stance == HeroUnit.Stance.DOWN
	button.add_theme_color_override("font_disabled_color", Color(0.12, 0.08, 0.1))


func _set_menu(open: bool) -> void:
	_menu_open = open
	_dim.visible = open
	get_tree().paused = open
	_dock.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if open else Control.FOCUS_BEHAVIOR_INHERITED
	_dock.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if open else Control.MOUSE_BEHAVIOR_INHERITED
	if open:
		_resume.grab_focus()
	elif not hero_buttons.is_empty() and not hero_buttons[0].disabled:
		hero_buttons[0].grab_focus()
	if stage:
		for hero in stage.heroes:
			_refresh_hero(hero)


func _build() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 16.0
	top.offset_top = 12.0
	top.offset_right = -16.0
	top.offset_bottom = 64.0
	top.add_theme_constant_override("separation", 12)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)

	_gold = _chip_label("Gold  0", HORIZONTAL_ALIGNMENT_LEFT)
	top.add_child(_wrap_chip(_gold, 180))
	_banner = _chip_label("", HORIZONTAL_ALIGNMENT_CENTER)
	var banner_wrap := _wrap_chip(_banner, 280)
	banner_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(banner_wrap)
	_stage = _chip_label("1-1", HORIZONTAL_ALIGNMENT_RIGHT)
	top.add_child(_wrap_chip(_stage, 120))

	_boss_panel = PanelContainer.new()
	_boss_panel.name = "BossBarPanel"
	_boss_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_panel.offset_left = -270.0
	_boss_panel.offset_right = 270.0
	_boss_panel.offset_top = 60.0
	_boss_panel.offset_bottom = 104.0
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.add_theme_stylebox_override("panel", _flat(Color(0.05, 0.06, 0.1, 0.88), 8))
	_boss_panel.visible = false
	root.add_child(_boss_panel)
	var boss_box := VBoxContainer.new()
	boss_box.add_theme_constant_override("separation", 3)
	boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.add_child(boss_box)
	var boss_row := HBoxContainer.new()
	boss_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_box.add_child(boss_row)
	_boss_label = Label.new()
	_boss_label.text = "GLACIER DRAGON"
	_boss_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boss_label.add_theme_font_size_override("font_size", 13)
	_boss_label.add_theme_color_override("font_color", Color(0.98, 0.88, 0.72))
	boss_row.add_child(_boss_label)
	_boss_hp_text = Label.new()
	_boss_hp_text.text = "0 / 0"
	_boss_hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_boss_hp_text.add_theme_font_size_override("font_size", 13)
	_boss_hp_text.add_theme_color_override("font_color", Color(0.95, 0.92, 0.92))
	boss_row.add_child(_boss_hp_text)
	_boss_bar = _make_bar(Color(0.18, 0.06, 0.08), Color(0.92, 0.22, 0.24))
	_boss_bar.custom_minimum_size = Vector2(0, 14)
	boss_box.add_child(_boss_bar)

	var bottom := PanelContainer.new()
	bottom.name = "Dock"
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -158.0
	bottom.add_theme_stylebox_override("panel", _dock_style())
	root.add_child(bottom)
	_dock = bottom

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 10)
	bottom.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(column)

	_exp_label = Label.new()
	_exp_label.text = "Lv.1 EXP 0/100"
	_exp_label.add_theme_font_size_override("font_size", 16)
	_exp_label.add_theme_color_override("font_color", Color(0.93, 0.95, 0.9))
	column.add_child(_exp_label)

	_exp_bar = _make_bar(Color(0.18, 0.22, 0.16), Color(0.78, 0.86, 0.34))
	_exp_bar.custom_minimum_size = Vector2(0, 12)
	_exp_bar.max_value = 100
	_exp_bar.value = 0
	column.add_child(_exp_bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(row)

	for i in 3:
		var card := _make_card(i)
		card.panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(card.panel)
		_cards.append(card)
		hero_buttons.append(card.button)

	var menu := Button.new()
	menu.name = "MenuButton"
	menu.text = "MENU"
	menu.custom_minimum_size = Vector2(96, 72)
	menu.size_flags_vertical = Control.SIZE_SHRINK_END
	menu.add_theme_font_size_override("font_size", 16)
	menu.add_theme_color_override("font_color", Color(0.94, 0.96, 0.95))
	var menu_fill := Color(0.16, 0.22, 0.28)
	menu.add_theme_stylebox_override("normal", _button_box(menu_fill, false))
	menu.add_theme_stylebox_override("hover", _button_box(menu_fill.lightened(0.1), false))
	menu.add_theme_stylebox_override("pressed", _button_box(menu_fill.darkened(0.1), false))
	menu.add_theme_stylebox_override("focus", _button_box(menu_fill, true))
	menu.pressed.connect(toggle_menu)
	row.add_child(menu)
	_menu_btn = menu
	_wire_focus(menu)

	_clear_overlay = _build_clear_overlay(root)
	_clear_overlay.visible = false

	_dim = _build_menu(root)
	_dim.visible = false


func _build_clear_overlay(root: Control) -> Control:
	var wrap := CenterContainer.new()
	wrap.name = "StageClearOverlay"
	wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wrap.offset_bottom = -158.0
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(wrap)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 190)
	var style := _flat(Color(0.05, 0.08, 0.12, 0.94), 12)
	style.border_color = Color(0.36, 0.88, 0.74)
	style.set_border_width_all(2)
	style.content_margin_left = 26
	style.content_margin_right = 26
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", style)
	wrap.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(box)

	_clear_title = Label.new()
	_clear_title.text = "STAGE 1-1 CLEAR"
	_clear_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clear_title.add_theme_font_size_override("font_size", 34)
	_clear_title.add_theme_color_override("font_color", Color(0.95, 0.90, 0.56))
	_clear_title.add_theme_color_override("font_outline_color", Color(0.04, 0.06, 0.08))
	_clear_title.add_theme_constant_override("outline_size", 6)
	box.add_child(_clear_title)

	_clear_sub = Label.new()
	_clear_sub.text = "Shrine Gate Broken"
	_clear_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clear_sub.add_theme_font_size_override("font_size", 17)
	_clear_sub.add_theme_color_override("font_color", Color(0.78, 0.95, 0.90))
	box.add_child(_clear_sub)

	_replay_btn = Button.new()
	_replay_btn.name = "ReplayButton"
	_replay_btn.text = "REPLAY STAGE 1-1"
	_replay_btn.custom_minimum_size = Vector2(220, 44)
	_replay_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_replay_btn.add_theme_font_size_override("font_size", 16)
	_replay_btn.add_theme_color_override("font_color", Color(0.06, 0.10, 0.09))
	var fill := Color(0.32, 0.86, 0.70)
	_replay_btn.add_theme_stylebox_override("normal", _button_box(fill, false))
	_replay_btn.add_theme_stylebox_override("hover", _button_box(fill.lightened(0.12), false))
	_replay_btn.add_theme_stylebox_override("pressed", _button_box(fill.darkened(0.12), false))
	_replay_btn.add_theme_stylebox_override("focus", _button_box(fill, true))
	_replay_btn.pressed.connect(_on_replay)
	box.add_child(_replay_btn)
	return wrap


func _on_replay() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()


func _wire_focus(menu: Button) -> void:
	if menu == null:
		return
	var active: Array[Button] = []
	for button in hero_buttons:
		if not button.disabled:
			active.append(button)
	for i in active.size():
		var button: Button = active[i]
		if i > 0:
			button.focus_neighbor_left = active[i - 1].get_path()
			active[i - 1].focus_neighbor_right = button.get_path()
		button.focus_neighbor_top = button.get_path()
		button.focus_neighbor_bottom = button.get_path()
	if active.is_empty():
		menu.focus_neighbor_left = menu.get_path()
		menu.focus_neighbor_right = menu.get_path()
		return
	var last: Button = active[active.size() - 1]
	last.focus_neighbor_right = menu.get_path()
	menu.focus_neighbor_left = last.get_path()
	menu.focus_neighbor_right = active[0].get_path()
	active[0].focus_neighbor_left = menu.get_path()


func _make_card(index: int) -> Dictionary:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _card_style())
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var swatch := ColorRect.new()
	swatch.custom_minimum_size = Vector2(64, 64)
	swatch.color = Color(0.2, 0.25, 0.3)
	box.add_child(swatch)
	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(64, 64)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.add_child(portrait)
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var slot_chip := PanelContainer.new()
	slot_chip.position = Vector2(2, 2)
	slot_chip.custom_minimum_size = Vector2(18, 18)
	slot_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot_chip.add_theme_stylebox_override("panel", _flat(_slot_badge_color(index), 4))
	swatch.add_child(slot_chip)
	var slot_num := Label.new()
	slot_num.text = str(index + 1)
	slot_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slot_num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	slot_num.add_theme_font_size_override("font_size", 12)
	slot_num.add_theme_color_override("font_color", Color(0.99, 0.99, 1.0))
	slot_num.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.07))
	slot_num.add_theme_constant_override("outline_size", 3)
	slot_chip.add_child(slot_num)

	var stats := VBoxContainer.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_theme_constant_override("separation", 2)
	box.add_child(stats)
	var name_label := Label.new()
	name_label.add_theme_font_size_override("font_size", 16)
	name_label.add_theme_color_override("font_color", Color(0.96, 0.97, 0.95))
	name_label.text = "Hero"
	stats.add_child(name_label)
	var hp_text := Label.new()
	hp_text.add_theme_font_size_override("font_size", 13)
	hp_text.add_theme_color_override("font_color", Color(0.98, 0.86, 0.84))
	hp_text.text = "HP 0/0"
	stats.add_child(hp_text)
	var hp := _make_bar(Color(0.28, 0.12, 0.12), Color(0.86, 0.24, 0.22))
	stats.add_child(hp)
	var mp_text := Label.new()
	mp_text.add_theme_font_size_override("font_size", 13)
	mp_text.add_theme_color_override("font_color", Color(0.82, 0.9, 1.0))
	mp_text.text = "MP 0/0"
	stats.add_child(mp_text)
	var mp := _make_bar(Color(0.1, 0.16, 0.28), Color(0.28, 0.52, 0.92))
	stats.add_child(mp)

	var button := Button.new()
	button.name = "RunButton%d" % (index + 1)
	button.text = CombatRules.button_caption(CombatRules.STANCE_FIGHT, 0, index + 1)
	button.custom_minimum_size = Vector2(168, 76)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color", Color(0.1, 0.08, 0.05))
	button.pressed.connect(_press_slot.bind(index))
	box.add_child(button)
	return {
		"panel": panel,
		"swatch": swatch,
		"portrait": portrait,
		"name_label": name_label,
		"hp_text": hp_text,
		"mp_text": mp_text,
		"hp": hp,
		"mp": mp,
		"button": button,
	}


func _build_menu(root: Control) -> Control:
	var dim := ColorRect.new()
	dim.name = "MenuDim"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.05, 0.07, 0.62)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(320, 220)
	panel.add_theme_stylebox_override("panel", _card_style())
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Menu"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(0.96, 0.97, 0.95))
	box.add_child(title)
	_reduce_flash = CheckButton.new()
	_reduce_flash.text = "Reduce flashing"
	_reduce_flash.add_theme_font_size_override("font_size", 18)
	_reduce_flash.add_theme_color_override("font_color", Color(0.94, 0.95, 0.93))
	_reduce_flash.toggled.connect(_on_reduce_flash)
	box.add_child(_reduce_flash)
	_reduce_shake = CheckButton.new()
	_reduce_shake.text = "Reduce shake"
	_reduce_shake.add_theme_font_size_override("font_size", 18)
	_reduce_shake.add_theme_color_override("font_color", Color(0.94, 0.95, 0.93))
	_reduce_shake.toggled.connect(_on_reduce_shake)
	box.add_child(_reduce_shake)
	_resume = Button.new()
	_resume.text = "Resume"
	_resume.custom_minimum_size = Vector2(0, 48)
	_resume.add_theme_font_size_override("font_size", 20)
	_resume.pressed.connect(_set_menu.bind(false))
	box.add_child(_resume)
	_resume.focus_neighbor_top = _reduce_shake.get_path()
	_reduce_shake.focus_neighbor_bottom = _resume.get_path()
	_reduce_shake.focus_neighbor_top = _reduce_flash.get_path()
	_reduce_flash.focus_neighbor_bottom = _reduce_shake.get_path()
	return dim


func _on_reduce_flash(enabled: bool) -> void:
	if stage:
		stage.reduce_flash = enabled


func _on_reduce_shake(enabled: bool) -> void:
	if stage and stage.has_method("set_shake_strength"):
		stage.set_shake_strength(0.0 if enabled else 1.0)


func _portrait(hero: HeroUnit) -> Texture2D:
	if hero.portrait:
		return hero.portrait
	if hero.sprite.sprite_frames == null or not hero.sprite.sprite_frames.has_animation(&"idle"):
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = hero.sprite.sprite_frames.get_frame_texture(&"idle", 0)
	atlas.region = Rect2(64, 28, 128, 128)
	return atlas


func _chip_label(text: String, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", Color(0.98, 0.97, 0.93))
	return label


func _wrap_chip(label: Label, min_width: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(min_width, 40)
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", _flat(Color(0.06, 0.09, 0.12, 0.82), 8))
	panel.add_child(label)
	return panel


func _make_bar(bg: Color, fill: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 10)
	bar.add_theme_stylebox_override("background", _flat(bg, 3))
	bar.add_theme_stylebox_override("fill", _flat(fill, 3))
	return bar


func _dock_style() -> StyleBoxFlat:
	var style := _flat(Color(0.05, 0.07, 0.1, 0.95), 0)
	style.border_color = Color(0.22, 0.3, 0.34)
	style.border_width_top = 2
	style.content_margin_left = 0
	return style


func _card_style() -> StyleBoxFlat:
	var style := _flat(Color(0.09, 0.12, 0.16, 0.96), 10)
	style.border_color = Color(0.26, 0.35, 0.38)
	style.set_border_width_all(1)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style


func _slot_badge_color(index: int) -> Color:
	match index:
		0:
			return Color(0.14, 0.78, 0.62)
		1:
			return Color(0.84, 0.20, 0.42)
		_:
			return Color(0.94, 0.74, 0.20)


func _button_color(stance: HeroUnit.Stance) -> Color:
	match stance:
		HeroUnit.Stance.RETREAT:
			return Color(0.42, 0.86, 0.62)
		HeroUnit.Stance.DOWN:
			return Color(0.78, 0.62, 0.78)
		_:
			return Color(0.93, 0.74, 0.28)


func _button_box(fill: Color, focused: bool) -> StyleBoxFlat:
	var style := _flat(fill, 8)
	style.set_border_width_all(3 if focused else 0)
	style.border_color = Color(0.98, 0.98, 0.94)
	return style


func _flat(color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	return style
