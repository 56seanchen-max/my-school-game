extends Control
## 校園探險隊：適合班級網頁的單人 2D 探索小遊戲。
## 所有地圖與角色以 Godot 自繪完成，避免額外載入依賴並保持 Web 版輕量。

const ROUND_TIME := 45.0
const PLAYER_SPEED := 0.30
const PLAYER_RADIUS := 0.032
const TOUCH_RADIUS := 58.0
const TOUCH_STICK_RADIUS := 25.0
const PATROL_VISION_RANGE := 0.17
const PATROL_VISION_HALF_ANGLE := PI * 0.24

const SKY := Color("#eaf7ff")
const SKY_DARK := Color("#ccebf7")
const GRASS := Color("#dff3cf")
const GRASS_DARK := Color("#b9dfa9")
const INK := Color("#17324d")
const MUTED := Color("#5b7288")
const BLUE := Color("#3b82c4")
const BLUE_DARK := Color("#245b8d")
const YELLOW := Color("#f6c85f")
const YELLOW_DARK := Color("#d79832")
const CORAL := Color("#ef806d")
const MINT := Color("#65c7a1")
const WHITE := Color("#ffffff")
const CHEST := Color("#b8793e")
const CHEST_GOLD := Color("#f4c95d")
const CLOAK := Color("#7b61b5")
const CLOAK_LIGHT := Color("#c3a9f0")

var _title_screen: Control
var _title_panel: PanelContainer
var _title_status: Label
var _start_button: Button
var _hud: Control
var _hud_panel: PanelContainer
var _score_label: Label
var _stars_label: Label
var _time_label: Label
var _pause_button: Button
var _bottom_hint: Label
var _toast_label: Label
var _level_button: Button
var _modal_screen: Control
var _modal_panel: PanelContainer
var _modal_title: Label
var _modal_message: Label
var _modal_primary: Button
var _modal_secondary: Button
var _modal_title_button: Button
var _world: Node2D

var _screen := "title"
var _level := 1
var _level_name := "校園廣場"
var _player_uv := Vector2(0.08, 0.82)
var _stars_uv := [
	Vector2(0.08, 0.20), Vector2(0.40, 0.16), Vector2(0.57, 0.20),
	Vector2(0.94, 0.20), Vector2(0.13, 0.50), Vector2(0.39, 0.43),
	Vector2(0.65, 0.47), Vector2(0.86, 0.57), Vector2(0.29, 0.83),
	Vector2(0.61, 0.82), Vector2(0.91, 0.84)
]
var _chests_uv := [Vector2(0.23, 0.34), Vector2(0.77, 0.66)]
var _chest_opened: Array[bool] = []
var _cloak_collected := false
var _collected: Array[bool] = []
var _static_rects := [
	Rect2(0.16, 0.12, 0.22, 0.17),
	Rect2(0.71, 0.11, 0.20, 0.17),
	Rect2(0.44, 0.63, 0.17, 0.15),
	Rect2(0.45, 0.29, 0.12, 0.10)
]
var _obstacles := [
	{"base": Vector2(0.49, 0.52), "axis": Vector2(1.0, 0.0), "amplitude": 0.13, "speed": 1.55, "phase": 0.0, "size": Vector2(0.055, 0.048), "uv": Vector2.ZERO, "facing": Vector2.RIGHT},
	{"base": Vector2(0.73, 0.73), "axis": Vector2(0.0, 1.0), "amplitude": 0.10, "speed": 1.2, "phase": 1.7, "size": Vector2(0.050, 0.046), "uv": Vector2.ZERO, "facing": Vector2.DOWN},
	{"base": Vector2(0.25, 0.56), "axis": Vector2(1.0, 0.0), "amplitude": 0.08, "speed": 1.8, "phase": 3.2, "size": Vector2(0.045, 0.043), "uv": Vector2.ZERO, "facing": Vector2.RIGHT}
]
var _time_left := ROUND_TIME
var _score := 0
var _elapsed := 0.0
var _hit_cooldown := 0.0
var _shield_time := 0.0
var _cloak_time := 0.0
var _toast_time := 0.0
var _touch_id := -1
var _touch_origin := Vector2.ZERO
var _touch_position := Vector2.ZERO
var _touch_vector := Vector2.ZERO
var _touch_active := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_keyboard_controls()
	randomize()
	mouse_filter = Control.MOUSE_FILTER_PASS
	_world = Node2D.new()
	_world.name = "CampusWorld"
	add_child(_world)
	_build_ui()
	_collected.resize(_stars_uv.size())
	_collected.fill(false)
	_chest_opened.resize(_chests_uv.size())
	_chest_opened.fill(false)
	for obstacle: Dictionary in _obstacles:
		obstacle["uv"] = obstacle["base"]
	resized.connect(_layout_ui)
	_layout_ui()
	_show_title()
	queue_redraw()


func _setup_keyboard_controls() -> void:
	# Desktop controls: WASD and arrow keys.
	var bindings := {
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN]
	}
	for action_name: String in bindings:
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		for key_code in bindings[action_name]:
			var already_bound := false
			for existing_event in InputMap.action_get_events(action_name):
				if existing_event is InputEventKey and existing_event.keycode == key_code:
					already_bound = true
					break
			if not already_bound:
				var key_event := InputEventKey.new()
				key_event.keycode = key_code
				InputMap.action_add_event(action_name, key_event)


func _process(delta: float) -> void:
	if _screen == "playing":
		_elapsed += delta
		_time_left = maxf(0.0, _time_left - delta)
		_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
		_toast_time = maxf(0.0, _toast_time - delta)
		_shield_time = maxf(0.0, _shield_time - delta)
		_cloak_time = maxf(0.0, _cloak_time - delta)
		_update_obstacles()
		_update_player(delta)
		_collect_stars()
		_collect_chests()
		_check_patrol_vision()
		if _screen == "playing":
			_check_obstacles()
		if _screen == "playing" and _time_left <= 0.0:
			_finish_round(false, "時間到囉！")
	elif _toast_time <= 0.0 and _toast_label != null:
		_toast_label.visible = false
	if _screen == "playing" or _screen == "paused" or _screen == "result":
		_update_hud()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_clear_touch()
		if _screen == "playing":
			_toggle_pause()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE:
				if _screen == "playing" or _screen == "paused":
					_toggle_pause()
					get_viewport().set_input_as_handled()
			elif event.keycode == KEY_ENTER and _screen == "title":
				_start_new_run()
				get_viewport().set_input_as_handled()
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			if _screen == "playing" and not _is_over_ui(event.position):
				_touch_id = event.index
				_touch_origin = event.position
				_touch_position = event.position
				_touch_vector = Vector2.ZERO
				_touch_active = true
				get_viewport().set_input_as_handled()
		elif event.index == _touch_id:
			_clear_touch()
			get_viewport().set_input_as_handled()
	if event is InputEventScreenDrag and event.index == _touch_id and _touch_active:
		_touch_position = event.position
		var drag: Vector2 = event.position - _touch_origin
		_touch_vector = drag.limit_length(TOUCH_RADIUS) / TOUCH_RADIUS
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	_title_screen = Control.new()
	_title_screen.name = "TitleScreen"
	_title_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title_screen)

	_title_panel = PanelContainer.new()
	_title_panel.name = "TitlePanel"
	_title_panel.add_theme_stylebox_override("panel", _panel_style(Color(1.0, 1.0, 1.0, 0.92), BLUE, 24, 2))
	_title_screen.add_child(_title_panel)
	var title_content := VBoxContainer.new()
	title_content.alignment = BoxContainer.ALIGNMENT_CENTER
	title_content.add_theme_constant_override("separation", 10)
	_title_panel.add_child(title_content)
	var eyebrow := _label("班級網頁小遊戲", 15, BLUE, HORIZONTAL_ALIGNMENT_CENTER)
	title_content.add_child(eyebrow)
	var title := _label("校園探險隊", 46, INK, HORIZONTAL_ALIGNMENT_CENTER)
	title.add_theme_color_override("font_shadow_color", Color(0.16, 0.35, 0.5, 0.18))
	title.add_theme_constant_override("shadow_offset_y", 4)
	title_content.add_child(title)
	var subtitle := _label("找到所有星星，安全完成校園任務！", 20, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_content.add_child(subtitle)
	var instruction := _label("避開巡邏中的校園推車，在倒數結束前收集全部星星。", 16, INK, HORIZONTAL_ALIGNMENT_CENTER)
	instruction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	instruction.custom_minimum_size = Vector2(260.0, 48.0)
	title_content.add_child(instruction)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(1.0, 8.0)
	title_content.add_child(spacer)
	_start_button = _button("開始探險", BLUE, 240.0)
	_start_button.pressed.connect(func() -> void: _start_level(1))
	title_content.add_child(_start_button)
	_level_button = _button("第二站：圖書館", MINT, 240.0)
	_level_button.pressed.connect(func() -> void: _start_level(2))
	title_content.add_child(_level_button)
	var controls := _label("電腦：WASD／方向鍵　　手機：按住畫面拖曳", 14, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.custom_minimum_size = Vector2(260.0, 32.0)
	title_content.add_child(controls)
	_title_status = _label("第一站：校園中心｜45 秒", 14, MINT, HORIZONTAL_ALIGNMENT_CENTER)
	title_content.add_child(_title_status)

	_hud = Control.new()
	_hud.name = "GameHUD"
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)
	_hud_panel = PanelContainer.new()
	_hud_panel.name = "HudPanel"
	_hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_panel.add_theme_stylebox_override("panel", _panel_style(Color(1.0, 1.0, 1.0, 0.88), Color(0.72, 0.84, 0.91), 18, 1))
	_hud.add_child(_hud_panel)
	var hud_row := HBoxContainer.new()
	hud_row.add_theme_constant_override("separation", 12)
	_hud_panel.add_child(hud_row)
	_score_label = _hud_stat("分數  0")
	_stars_label = _hud_stat("星星  0 / %d" % _stars_uv.size())
	_time_label = _hud_stat("時間  45")
	for stat: Label in [_score_label, _stars_label, _time_label]:
		stat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hud_row.add_child(stat)
	_pause_button = _button("暫停", BLUE, 108.0)
	_pause_button.custom_minimum_size.y = 42.0
	_pause_button.pressed.connect(_toggle_pause)
	hud_row.add_child(_pause_button)
	_bottom_hint = _label("收集全部星星就能完成任務", 14, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_bottom_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_bottom_hint)
	_toast_label = _label("", 16, WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_toast_label.add_theme_stylebox_override("normal", _panel_style(Color(0.09, 0.20, 0.29, 0.92), MINT, 16, 2))
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.visible = false
	_hud.add_child(_toast_label)
	_hud.visible = false

	_modal_screen = ColorRect.new()
	_modal_screen.name = "Overlay"
	_modal_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_screen.color = Color(0.06, 0.15, 0.22, 0.48)
	_modal_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal_screen)
	_modal_panel = PanelContainer.new()
	_modal_panel.name = "ModalPanel"
	_modal_panel.add_theme_stylebox_override("panel", _panel_style(Color(1.0, 1.0, 1.0, 0.97), BLUE, 24, 2))
	_modal_screen.add_child(_modal_panel)
	var modal_content := VBoxContainer.new()
	modal_content.alignment = BoxContainer.ALIGNMENT_CENTER
	modal_content.add_theme_constant_override("separation", 12)
	_modal_panel.add_child(modal_content)
	_modal_title = _label("", 34, INK, HORIZONTAL_ALIGNMENT_CENTER)
	modal_content.add_child(_modal_title)
	_modal_message = _label("", 18, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_modal_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_modal_message.custom_minimum_size = Vector2(260.0, 68.0)
	modal_content.add_child(_modal_message)
	_modal_primary = _button("繼續遊玩", BLUE, 250.0)
	_modal_primary.pressed.connect(_on_modal_primary)
	modal_content.add_child(_modal_primary)
	_modal_secondary = _button("重新開始", MINT, 250.0)
	_modal_secondary.pressed.connect(_on_modal_secondary)
	modal_content.add_child(_modal_secondary)
	_modal_title_button = _button("回到標題", Color("#7a90a2"), 250.0)
	_modal_title_button.pressed.connect(_show_title)
	modal_content.add_child(_modal_title_button)
	_modal_screen.visible = false


func _layout_ui() -> void:
	if _title_panel == null:
		return
	var viewport_size := size
	var side_margin := clampf(viewport_size.x * 0.05, 18.0, 54.0)
	var title_width := minf(viewport_size.x - side_margin * 2.0, 600.0)
	_title_panel.size = Vector2(title_width, maxf(360.0, _title_panel.get_combined_minimum_size().y))
	_title_panel.position = Vector2((viewport_size.x - _title_panel.size.x) * 0.5, maxf(24.0, (viewport_size.y - _title_panel.size.y) * 0.5))
	_hud_panel.position = Vector2(side_margin, 18.0)
	_hud_panel.size = Vector2(maxf(120.0, viewport_size.x - side_margin * 2.0), 76.0)
	_bottom_hint.position = Vector2(side_margin, viewport_size.y - 42.0)
	_bottom_hint.size = Vector2(maxf(1.0, viewport_size.x - side_margin * 2.0), 26.0)
	_toast_label.size = Vector2(minf(viewport_size.x - 36.0, 440.0), 46.0)
	_toast_label.position = Vector2((viewport_size.x - _toast_label.size.x) * 0.5, viewport_size.y * 0.16)
	_modal_panel.size = Vector2(minf(viewport_size.x - 36.0, 540.0), minf(viewport_size.y - 36.0, 410.0))
	_modal_panel.position = (viewport_size - _modal_panel.size) * 0.5
	queue_redraw()


func _show_title() -> void:
	_screen = "title"
	_clear_touch()
	_title_screen.visible = true
	_hud.visible = false
	_modal_screen.visible = false
	_world.visible = false
	_title_status.text = "可玩：第一站校園中心／第二站圖書館"
	queue_redraw()


func _start_new_run() -> void:
	_start_level(_level)


func _start_level(level: int) -> void:
	_level = clampi(level, 1, 2)
	_configure_level()
	_screen = "playing"
	_clear_touch()
	_player_uv = Vector2(0.08, 0.82)
	_time_left = ROUND_TIME
	_score = 0
	_elapsed = 0.0
	_hit_cooldown = 0.0
	_shield_time = 0.0
	_cloak_time = 0.0
	_cloak_collected = false
	_collected.fill(false)
	_chest_opened.fill(false)
	for obstacle: Dictionary in _obstacles:
		obstacle["uv"] = obstacle["base"]
	_title_screen.visible = false
	_hud.visible = true
	_modal_screen.visible = false
	_world.visible = true
	_show_toast("第 %d 站：%s｜找到星星並開啟寶箱取得隨機道具" % [_level, _level_name], MINT, 2.8)
	_update_hud()
	queue_redraw()


func _configure_level() -> void:
	if _level == 2:
		_level_name = "圖書館"
		_stars_uv = [
			Vector2(0.07, 0.18), Vector2(0.38, 0.22), Vector2(0.51, 0.16),
			Vector2(0.93, 0.18), Vector2(0.15, 0.47), Vector2(0.38, 0.38),
			Vector2(0.63, 0.43), Vector2(0.88, 0.48), Vector2(0.22, 0.78),
			Vector2(0.53, 0.78), Vector2(0.83, 0.80), Vector2(0.67, 0.66)
		]
		_chests_uv = [Vector2(0.21, 0.34), Vector2(0.76, 0.32), Vector2(0.50, 0.88)]
		_static_rects = [Rect2(0.10, 0.10, 0.25, 0.20), Rect2(0.67, 0.10, 0.22, 0.20), Rect2(0.39, 0.60, 0.22, 0.16), Rect2(0.46, 0.31, 0.13, 0.10)]
		_obstacles = [
			{"base": Vector2(0.50, 0.48), "axis": Vector2(1.0, 0.0), "amplitude": 0.16, "speed": 1.8, "phase": 0.4, "size": Vector2(0.055, 0.048), "uv": Vector2.ZERO, "facing": Vector2.RIGHT},
			{"base": Vector2(0.74, 0.67), "axis": Vector2(0.0, 1.0), "amplitude": 0.13, "speed": 1.35, "phase": 1.7, "size": Vector2(0.050, 0.046), "uv": Vector2.ZERO, "facing": Vector2.DOWN},
			{"base": Vector2(0.27, 0.57), "axis": Vector2(1.0, 0.0), "amplitude": 0.12, "speed": 2.0, "phase": 3.2, "size": Vector2(0.045, 0.043), "uv": Vector2.ZERO, "facing": Vector2.RIGHT},
			{"base": Vector2(0.54, 0.80), "axis": Vector2(1.0, 0.0), "amplitude": 0.08, "speed": 1.45, "phase": 2.2, "size": Vector2(0.042, 0.040), "uv": Vector2.ZERO, "facing": Vector2.RIGHT}
		]
	else:
		_level_name = "校園中心"
		_stars_uv = [
			Vector2(0.08, 0.20), Vector2(0.40, 0.16), Vector2(0.57, 0.20),
			Vector2(0.94, 0.20), Vector2(0.13, 0.50), Vector2(0.39, 0.43),
			Vector2(0.65, 0.47), Vector2(0.86, 0.57), Vector2(0.29, 0.83),
			Vector2(0.61, 0.82), Vector2(0.91, 0.84)
		]
		_chests_uv = [Vector2(0.23, 0.34), Vector2(0.77, 0.66)]
		_static_rects = [Rect2(0.16, 0.12, 0.22, 0.17), Rect2(0.71, 0.11, 0.20, 0.17), Rect2(0.44, 0.63, 0.17, 0.15), Rect2(0.45, 0.29, 0.12, 0.10)]
		_obstacles = [
			{"base": Vector2(0.49, 0.52), "axis": Vector2(1.0, 0.0), "amplitude": 0.13, "speed": 1.55, "phase": 0.0, "size": Vector2(0.055, 0.048), "uv": Vector2.ZERO, "facing": Vector2.RIGHT},
			{"base": Vector2(0.73, 0.73), "axis": Vector2(0.0, 1.0), "amplitude": 0.10, "speed": 1.2, "phase": 1.7, "size": Vector2(0.050, 0.046), "uv": Vector2.ZERO, "facing": Vector2.DOWN},
			{"base": Vector2(0.25, 0.56), "axis": Vector2(1.0, 0.0), "amplitude": 0.08, "speed": 1.8, "phase": 3.2, "size": Vector2(0.045, 0.043), "uv": Vector2.ZERO, "facing": Vector2.RIGHT},
			{"base": Vector2(0.54, 0.84), "axis": Vector2(1.0, 0.0), "amplitude": 0.07, "speed": 1.45, "phase": 2.2, "size": Vector2(0.042, 0.040), "uv": Vector2.ZERO, "facing": Vector2.RIGHT}
		]
	_collected.resize(_stars_uv.size())
	_collected.fill(false)
	_chest_opened.resize(_chests_uv.size())
	_chest_opened.fill(false)
	for obstacle: Dictionary in _obstacles:
		obstacle["uv"] = obstacle["base"]


func _toggle_pause() -> void:
	if _screen == "playing":
		_screen = "paused"
		_clear_touch()
		_modal_title.text = "先休息一下"
		_modal_message.text = "遊戲已暫停，準備好就繼續探索校園。"
		_modal_primary.text = "繼續遊玩"
		_modal_secondary.text = "重新開始"
		_modal_secondary.visible = true
		_modal_title_button.visible = true
		_modal_screen.visible = true
	elif _screen == "paused":
		_screen = "playing"
		_modal_screen.visible = false
		_show_toast("繼續前進！", BLUE, 1.4)
	queue_redraw()


func _finish_round(won: bool, reason: String) -> void:
	if _screen == "result":
		return
	_screen = "result"
	_clear_touch()
	_modal_title.text = "任務完成！" if won else "再接再厲！"
	var found := _collected.count(true)
	var opened := _chest_opened.count(true)
	_modal_message.text = "%s\n第 %d 站：%s\n你找到 %d / %d 顆星星，開啟 %d 個寶箱，得到 %d 分。" % [reason, _level, _level_name, found, _stars_uv.size(), opened, _score]
	_modal_primary.text = "再玩一次"
	_modal_secondary.text = "再挑戰一次"
	_modal_secondary.visible = false
	_modal_title_button.visible = true
	_modal_screen.visible = true
	_update_hud()
	queue_redraw()


func _on_modal_primary() -> void:
	if _screen == "paused":
		_toggle_pause()
	else:
		_start_new_run()


func _on_modal_secondary() -> void:
	_start_new_run()


func _update_player(delta: float) -> void:
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if _touch_active and _touch_vector.length() > 0.05:
		direction = _touch_vector
	if direction.length() <= 0.01:
		return
	direction = direction.normalized()
	var step := direction * PLAYER_SPEED * delta
	var candidate_x := Vector2(_player_uv.x + step.x, _player_uv.y)
	if _can_walk(candidate_x):
		_player_uv.x = candidate_x.x
	var candidate_y := Vector2(_player_uv.x, _player_uv.y + step.y)
	if _can_walk(candidate_y):
		_player_uv.y = candidate_y.y


func _update_obstacles() -> void:
	for index: int in _obstacles.size():
		var obstacle: Dictionary = _obstacles[index]
		var base: Vector2 = obstacle["base"]
		var axis: Vector2 = obstacle["axis"]
		var phase := float(obstacle["phase"])
		var speed := float(obstacle["speed"])
		var amplitude := float(obstacle["amplitude"])
		var motion := axis * cos(_elapsed * speed + phase)
		if motion.length_squared() < 0.001:
			motion = axis
		obstacle["facing"] = motion.normalized()
		obstacle["uv"] = base + axis * sin(_elapsed * speed + phase) * amplitude
		_obstacles[index] = obstacle


func _collect_stars() -> void:
	var radius := PLAYER_RADIUS + 0.026
	for index: int in _stars_uv.size():
		if not _collected[index] and _player_uv.distance_to(_stars_uv[index]) < radius:
			_collected[index] = true
			_score += 10
			_show_toast("找到一顆星星！ +10", YELLOW, 1.2)
			if _collected.count(true) == _stars_uv.size():
				_score += int(maxf(0.0, _time_left) * 2.0)
				_finish_round(true, "你把校園裡的星星都找齊了！")
			return


func _collect_chests() -> void:
	var radius := PLAYER_RADIUS + 0.030
	for index: int in _chests_uv.size():
		if not _chest_opened[index] and _player_uv.distance_to(_chests_uv[index]) < radius:
			_chest_opened[index] = true
			var reward := randi_range(0, 3)
			if reward == 0:
				_score += 30
				_show_toast("寶箱獎勵：額外分數 +30！", CHEST_GOLD, 1.8)
			elif reward == 1:
				_time_left += 8.0
				_show_toast("寶箱獎勵：時間 +8 秒！", MINT, 1.8)
			elif reward == 2:
				_shield_time = 8.0
				_show_toast("寶箱獎勵：護盾啟動 8 秒！", BLUE, 1.8)
			else:
				_cloak_collected = true
				_cloak_time = 7.0
				_show_toast("寶箱獎勵：隱形斗篷！7 秒內不會被巡邏推車抓到", CLOAK, 2.4)
			return


func _check_patrol_vision() -> void:
	if _cloak_time > 0.0:
		return
	for obstacle: Dictionary in _obstacles:
		var pos: Vector2 = obstacle["uv"]
		var to_player := _player_uv - pos
		var distance := to_player.length()
		if distance > PATROL_VISION_RANGE or distance <= 0.001:
			continue
		var facing: Vector2 = obstacle.get("facing", Vector2.RIGHT)
		if facing.dot(to_player / distance) >= cos(PATROL_VISION_HALF_ANGLE):
			_finish_round(false, "被巡邏推車發現了！")
			return


func _check_obstacles() -> void:
	if _cloak_time > 0.0:
		return
	if _hit_cooldown > 0.0:
		return
	for obstacle: Dictionary in _obstacles:
		var pos: Vector2 = obstacle["uv"]
		var obstacle_rect := Rect2(pos - obstacle["size"] * 0.5, obstacle["size"])
		if obstacle_rect.grow(PLAYER_RADIUS * 0.72).has_point(_player_uv):
			_hit_cooldown = 1.0
			if _shield_time > 0.0:
				_show_toast("護盾擋住巡邏推車！", BLUE, 1.3)
				return
			_time_left = maxf(0.0, _time_left - 5.0)
			_player_uv = (pos + Vector2(-0.09, 0.10)).clamp(Vector2(0.06, 0.06), Vector2(0.94, 0.94))
			_show_toast("小心巡邏推車！時間 -5 秒", CORAL, 1.6)
			return


func _can_walk(uv: Vector2) -> bool:
	var safe := PLAYER_RADIUS * 0.78
	if uv.x < 0.045 + safe or uv.x > 0.955 - safe or uv.y < 0.055 + safe or uv.y > 0.945 - safe:
		return false
	for rect: Rect2 in _static_rects:
		if rect.grow(safe).has_point(uv):
			return false
	return true


func _update_hud() -> void:
	if _score_label == null:
		return
	_score_label.text = "分數  %d" % _score
	_stars_label.text = "星星  %d / %d" % [_collected.count(true), _stars_uv.size()]
	_time_label.text = "時間  %02d" % int(ceilf(_time_left))
	_time_label.modulate = CORAL if _time_left <= 10.0 else INK
	_bottom_hint.text = "第 %d 站：%s｜寶箱 %d / %d" % [_level, _level_name, _chest_opened.count(true), _chests_uv.size()]
	if _shield_time > 0.0:
		_bottom_hint.text += "｜護盾 %.1f 秒" % _shield_time
	if _cloak_time > 0.0:
		_bottom_hint.text += "｜隱身 %.1f 秒" % _cloak_time


func _show_toast(message: String, color: Color, duration: float) -> void:
	if _toast_label == null:
		return
	_toast_label.text = message
	_toast_label.add_theme_color_override("font_color", WHITE)
	_toast_label.add_theme_stylebox_override("normal", _panel_style(Color(color, 0.93), color.lightened(0.18), 16, 2))
	_toast_label.visible = true
	_toast_time = duration


func _is_over_ui(point: Vector2) -> bool:
	return _hud_panel != null and _hud_panel.get_global_rect().has_point(point)


func _clear_touch() -> void:
	_touch_id = -1
	_touch_origin = Vector2.ZERO
	_touch_position = Vector2.ZERO
	_touch_vector = Vector2.ZERO
	_touch_active = false


func _map_rect() -> Rect2:
	var top := 112.0 if size.x >= size.y else 142.0
	var bottom := 54.0 if size.x >= size.y else 118.0
	return Rect2(Vector2(20.0, top), Vector2(maxf(120.0, size.x - 40.0), maxf(230.0, size.y - top - bottom)))


func _uv_to_world(uv: Vector2) -> Vector2:
	var rect := _map_rect()
	return rect.position + uv * rect.size


func _world_rect(rect_uv: Rect2) -> Rect2:
	var rect := _map_rect()
	return Rect2(rect.position + rect_uv.position * rect.size, rect_uv.size * rect.size)


func _player_radius_px() -> float:
	return clampf(minf(_map_rect().size.x, _map_rect().size.y) * PLAYER_RADIUS, 14.0, 25.0)


func _draw() -> void:
	_draw_background()
	if _screen != "title":
		_draw_map()
		_draw_touch_joystick()


func _draw_background() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), SKY)
	if _screen == "title":
		# 柔和的天空、雲朵與校園剪影，讓標題頁在沒有圖片資產時仍有完整視覺。
		draw_circle(Vector2(size.x * 0.82, size.y * 0.18), 68.0, Color("#ffe7a5"))
		for cloud: Vector2 in [Vector2(size.x * 0.12, size.y * 0.20), Vector2(size.x * 0.50, size.y * 0.12), Vector2(size.x * 0.72, size.y * 0.34)]:
			draw_circle(cloud, 28.0, WHITE)
			draw_circle(cloud + Vector2(28.0, 8.0), 21.0, WHITE)
			draw_circle(cloud + Vector2(-26.0, 10.0), 18.0, WHITE)
		var horizon := size.y * 0.73
		draw_rect(Rect2(0.0, horizon, size.x, size.y - horizon), GRASS)
		draw_rect(Rect2(0.0, horizon + 34.0, size.x, size.y - horizon - 34.0), GRASS_DARK)
		var school := Rect2(size.x * 0.66, horizon - 138.0, minf(290.0, size.x * 0.25), 138.0)
		draw_rect(school, Color("#f9c99b"))
		draw_colored_polygon(PackedVector2Array([school.position + Vector2(-18, 0), school.position + Vector2(school.size.x * 0.5, -48), school.position + Vector2(school.size.x + 18, 0)]), Color("#ef806d"))
		for column: int in 4:
			draw_rect(Rect2(school.position + Vector2(24.0 + column * 58.0, 38.0), Vector2(32.0, 28.0)), Color("#c7e8f2"))
		draw_circle(Vector2(size.x * 0.14, horizon + 4.0), 36.0, Color("#82c88d"))
		draw_circle(Vector2(size.x * 0.19, horizon + 2.0), 43.0, Color("#6fb97d"))
		draw_circle(Vector2(size.x * 0.26, horizon + 8.0), 30.0, Color("#82c88d"))


func _draw_map() -> void:
	var map := _map_rect()
	draw_rect(Rect2(Vector2.ZERO, size), Color("#f4fbff"))
	draw_rect(map, Color("#e7f0d8") if _level == 2 else GRASS)
	# 道路網與草地小徑。
	var horizontal := Rect2(map.position + Vector2(0.0, map.size.y * 0.46), Vector2(map.size.x, map.size.y * 0.12))
	var vertical := Rect2(map.position + Vector2(map.size.x * 0.52, 0.0), Vector2(map.size.x * 0.11, map.size.y))
	draw_rect(horizontal, Color("#eadfc8") if _level == 2 else Color("#f8e5bf"))
	draw_rect(vertical, Color("#eadfc8") if _level == 2 else Color("#f8e5bf"))
	for dash: int in 14:
		var x := map.position.x + 24.0 + dash * map.size.x / 14.0
		draw_rect(Rect2(x, horizontal.position.y + horizontal.size.y * 0.48, 24.0, 4.0), Color("#e5bd7c"))
	# 校園建築、池塘與花園邊界。
	_draw_building(_world_rect(_static_rects[0]), Color("#f7c59f"), Color("#ef806d"), "圖書館")
	_draw_building(_world_rect(_static_rects[1]), Color("#b9dff0"), Color("#5c9fc8"), "活動中心")
	_draw_garden(_world_rect(_static_rects[2]))
	var pond := _world_rect(_static_rects[3])
	_draw_ellipse(pond, Color("#8ed5dd"))
	for ripple: int in 3:
		draw_arc(pond.get_center() + Vector2(0.0, ripple * 5.0 - 5.0), 25.0 + ripple * 8.0, 0.1, PI - 0.1, 20, Color(1.0, 1.0, 1.0, 0.42), 2.0)
	# 樹木與花朵裝飾。
	for tree_uv: Vector2 in [Vector2(0.08, 0.18), Vector2(0.91, 0.37), Vector2(0.12, 0.76), Vector2(0.78, 0.89), Vector2(0.35, 0.58)]:
		_draw_tree(_uv_to_world(tree_uv), minf(map.size.x, map.size.y) * 0.035)
	# 收集星星。
	for index: int in _stars_uv.size():
		if not _collected[index]:
			_draw_star(_uv_to_world(_stars_uv[index]), minf(map.size.x, map.size.y) * 0.030)
	# 隨機獎勵寶箱。
	for index: int in _chests_uv.size():
		if not _chest_opened[index]:
			_draw_chest(_uv_to_world(_chests_uv[index]), minf(map.size.x, map.size.y) * 0.038)
	# 巡邏推車。
	for obstacle: Dictionary in _obstacles:
		_draw_patrol_vision(_uv_to_world(obstacle["uv"]), obstacle, map)
		_draw_cart(_uv_to_world(obstacle["uv"]), obstacle["size"] * map.size)
	# 玩家與集合點。
	_draw_exit_marker(_uv_to_world(Vector2(0.08, 0.82)))
	if _cloak_time > 0.0:
		draw_circle(_uv_to_world(_player_uv), _player_radius_px() * 1.7, Color(CLOAK_LIGHT, 0.24))
	_draw_player(_uv_to_world(_player_uv))
	draw_rect(map, Color("#89b99c"), false, 3.0)


func _draw_building(rect: Rect2, body: Color, roof: Color, _label_text: String) -> void:
	draw_rect(rect.grow(4.0), Color(0.18, 0.35, 0.40, 0.12))
	draw_rect(rect, body)
	draw_colored_polygon(PackedVector2Array([rect.position + Vector2(-8, 0), rect.position + Vector2(rect.size.x * 0.5, -26), rect.position + Vector2(rect.size.x + 8, 0)]), roof)
	for row: int in 2:
		for column: int in 4:
			var window_rect := Rect2(rect.position + Vector2(18.0 + column * (rect.size.x - 48.0) / 3.0, 24.0 + row * 36.0), Vector2(24.0, 20.0))
			draw_rect(window_rect, Color("#d7f2f4"))
			draw_line(window_rect.position + Vector2(window_rect.size.x * 0.5, 0), window_rect.position + Vector2(window_rect.size.x * 0.5, window_rect.size.y), Color(1.0, 1.0, 1.0, 0.6), 2.0)


func _draw_garden(rect: Rect2) -> void:
	draw_rect(rect, Color("#a8d68e"))
	draw_rect(rect.grow(-8.0), Color("#c8e8a7"), false, 3.0)
	for index: int in 12:
		var flower := rect.position + Vector2(16.0 + (index * 23) % int(maxf(24.0, rect.size.x - 24.0)), 18.0 + (index * 31) % int(maxf(24.0, rect.size.y - 24.0)))
		draw_circle(flower, 4.0, Color("#f29bb0") if index % 2 == 0 else Color("#fff0a7"))
		draw_line(flower + Vector2(0, 4), flower + Vector2(0, 12), Color("#72ad6b"), 2.0)


func _draw_tree(center: Vector2, radius: float) -> void:
	draw_circle(center + Vector2(0, radius * 0.9), radius * 0.72, Color("#6fa96f"))
	draw_circle(center + Vector2(-radius * 0.6, 0), radius * 0.75, Color("#80bd7a"))
	draw_circle(center + Vector2(radius * 0.55, -radius * 0.1), radius * 0.68, Color("#74b873"))
	draw_circle(center + Vector2(0, -radius * 0.55), radius * 0.78, Color("#95cc80"))
	draw_rect(Rect2(center + Vector2(-radius * 0.13, radius * 0.55), Vector2(radius * 0.26, radius * 0.8)), Color("#976b4d"))


func _draw_star(center: Vector2, radius: float) -> void:
	draw_circle(center, radius * 1.65, Color(1.0, 0.83, 0.30, 0.22))
	var points := PackedVector2Array()
	for index: int in 10:
		var angle := -PI * 0.5 + index * PI / 5.0
		var current_radius := radius if index % 2 == 0 else radius * 0.43
		points.append(center + Vector2(cos(angle), sin(angle)) * current_radius)
	draw_colored_polygon(points, YELLOW)
	draw_polyline(points + PackedVector2Array([points[0]]), YELLOW_DARK, 2.0)


func _draw_chest(center: Vector2, radius: float) -> void:
	var body := Rect2(center + Vector2(-radius, -radius * 0.10), Vector2(radius * 2.0, radius * 1.15))
	draw_circle(center, radius * 1.45, Color(0.95, 0.72, 0.28, 0.18))
	draw_rect(body, CHEST)
	draw_arc(Rect2(center + Vector2(-radius, -radius * 0.55), Vector2(radius * 2.0, radius * 0.9)).get_center(), radius, PI, TAU, 16, CHEST_GOLD, 3.0)
	draw_line(center + Vector2(0, -radius * 0.1), center + Vector2(0, radius * 0.9), CHEST_GOLD, 3.0)
	draw_rect(Rect2(center + Vector2(-radius * 0.16, radius * 0.10), Vector2(radius * 0.32, radius * 0.28)), CHEST_GOLD)


func _draw_cloak(center: Vector2, radius: float) -> void:
	draw_circle(center, radius * 1.55, Color(CLOAK_LIGHT, 0.20))
	var hood := PackedVector2Array([
		center + Vector2(0.0, -radius * 1.15),
		center + Vector2(radius * 0.78, -radius * 0.35),
		center + Vector2(radius * 0.92, radius * 0.95),
		center + Vector2(-radius * 0.92, radius * 0.95),
		center + Vector2(-radius * 0.78, -radius * 0.35)
	])
	draw_colored_polygon(hood, CLOAK)
	draw_arc(center + Vector2(0.0, -radius * 0.32), radius * 0.42, PI, TAU, 16, CLOAK_LIGHT, 3.0)
	draw_circle(center + Vector2(0.0, -radius * 0.34), radius * 0.15, CLOAK_LIGHT)


func _draw_patrol_vision(center: Vector2, obstacle: Dictionary, map: Rect2) -> void:
	var facing: Vector2 = obstacle.get("facing", Vector2.RIGHT)
	var forward := Vector2(facing.x * map.size.x, facing.y * map.size.y).normalized()
	var angle := forward.angle()
	var radius := PATROL_VISION_RANGE * minf(map.size.x, map.size.y)
	var points := PackedVector2Array([center])
	for index: int in 13:
		var current_angle := angle - PATROL_VISION_HALF_ANGLE + (PATROL_VISION_HALF_ANGLE * 2.0) * float(index) / 12.0
		points.append(center + Vector2.from_angle(current_angle) * radius)
	draw_colored_polygon(points, Color(CORAL, 0.13))
	draw_polyline(points, Color(CORAL, 0.34), 2.0)


func _draw_cart(center: Vector2, size_uv: Vector2) -> void:
	var width := clampf(size_uv.x, 34.0, 72.0)
	var height := clampf(size_uv.y, 30.0, 58.0)
	var body := Rect2(center - Vector2(width, height) * 0.5, Vector2(width, height))
	draw_rect(body.grow(5.0), Color(0.15, 0.25, 0.30, 0.10))
	draw_rect(body, CORAL)
	draw_rect(Rect2(body.position + Vector2(6, 5), body.size - Vector2(12, 10)), Color("#ffd1a8"))
	draw_circle(center + Vector2(-width * 0.23, height * 0.56), 5.0, BLUE_DARK)
	draw_circle(center + Vector2(width * 0.23, height * 0.56), 5.0, BLUE_DARK)
	draw_line(body.position + Vector2(width * 0.35, 0), body.position + Vector2(width * 0.55, -13), BLUE_DARK, 4.0)


func _draw_player(center: Vector2) -> void:
	var radius := _player_radius_px()
	# 背包與身體。
	draw_rect(Rect2(center + Vector2(-radius * 0.95, -radius * 0.05), Vector2(radius * 0.72, radius * 1.28)), Color("#5f9ed2"))
	draw_circle(center + Vector2(0, radius * 0.38), radius * 0.68, BLUE)
	draw_circle(center + Vector2(0, -radius * 0.42), radius * 0.70, Color("#ffd0a3"))
	draw_arc(center + Vector2(0, -radius * 0.48), radius * 0.70, PI + 0.15, TAU - 0.15, 16, Color("#6d4c41"), radius * 0.22)
	draw_circle(center + Vector2(-radius * 0.23, -radius * 0.37), radius * 0.075, INK)
	draw_circle(center + Vector2(radius * 0.23, -radius * 0.37), radius * 0.075, INK)
	draw_arc(center + Vector2(0, -radius * 0.20), radius * 0.20, 0.25, PI - 0.25, 12, CORAL, 2.0)
	draw_circle(center + Vector2(-radius * 0.48, radius * 0.28), radius * 0.12, YELLOW)


func _draw_exit_marker(center: Vector2) -> void:
	var radius := _player_radius_px() * 1.4
	draw_arc(center, radius, 0.0, TAU, 24, Color(MINT, 0.48), 3.0)
	draw_line(center + Vector2(-radius * 0.55, 0), center + Vector2(radius * 0.55, 0), MINT, 2.0)


func _draw_touch_joystick() -> void:
	if not _touch_active:
		return
	var origin := _touch_origin.clamp(Vector2(TOUCH_RADIUS + 12.0, TOUCH_RADIUS + 12.0), size - Vector2(TOUCH_RADIUS + 12.0, TOUCH_RADIUS + 12.0))
	draw_circle(origin, TOUCH_RADIUS, Color(0.10, 0.24, 0.33, 0.24))
	draw_arc(origin, TOUCH_RADIUS, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.7), 2.0)
	draw_circle(origin + _touch_vector * (TOUCH_RADIUS - TOUCH_STICK_RADIUS - 5.0), TOUCH_STICK_RADIUS, Color(0.23, 0.52, 0.77, 0.88))


func _label(text: String, font_size: int, color: Color, alignment: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.05, 0.15, 0.22, 0.12))
	label.add_theme_constant_override("shadow_offset_y", 2)
	return label


func _hud_stat(text: String) -> Label:
	var label := _label(text, 18, INK, HORIZONTAL_ALIGNMENT_CENTER)
	label.add_theme_stylebox_override("normal", _panel_style(Color(0.92, 0.97, 0.98, 0.82), Color(0.80, 0.89, 0.93), 12, 1))
	return label


func _button(text: String, color: Color, width: float) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width, 48.0)
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color", WHITE)
	button.add_theme_color_override("font_hover_color", WHITE)
	button.add_theme_color_override("font_pressed_color", WHITE)
	button.add_theme_color_override("font_focus_color", WHITE)
	button.add_theme_stylebox_override("normal", _panel_style(color, color.darkened(0.14), 14, 2))
	button.add_theme_stylebox_override("hover", _panel_style(color.lightened(0.08), color, 14, 2))
	button.add_theme_stylebox_override("pressed", _panel_style(color.darkened(0.10), color.darkened(0.2), 14, 2))
	button.add_theme_stylebox_override("focus", _panel_style(color.lightened(0.08), WHITE, 14, 2))
	return button


func _panel_style(fill: Color, border: Color, radius: int, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 20.0
	style.content_margin_right = 20.0
	style.content_margin_top = 14.0
	style.content_margin_bottom = 14.0
	return style


func _draw_ellipse(rect: Rect2, color: Color) -> void:
	var center := rect.get_center()
	var radius := rect.size * 0.5
	var points := PackedVector2Array()
	for index: int in 32:
		var angle := TAU * float(index) / 32.0
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	draw_colored_polygon(points, color)
