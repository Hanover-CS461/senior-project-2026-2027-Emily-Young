class_name ControlsPanel
extends PanelContainer
## Shows what every button does for both heroes, and lets players
## press their own buttons to see the matching row light up.
##
## Keys are read live from the InputMap, so if you rebind an action
## this panel is always correct. Nothing here needs editing for that.
##
## USE IT ANYWHERE (title screen, pause menu, ...):
##     var panel := ControlsPanel.make_centered()
##     some_control.add_child(panel)
##     panel.closed.connect(on_controls_closed)
##     panel.open()
##
## It keeps working while the game is paused.

signal closed
signal testing_changed(is_testing: bool)

const BRONZE := Color("b07a3a")
const BRONZE_DIM := Color("6e4d28")
const GOLD := Color("e8c98a")
const TEXT := Color("ece7da")
const TEXT_DIM := Color("9fa1ad")
const MAGE_COLOR := Color("8fb4ff")
const KNIGHT_COLOR := Color("d9b36c")
const FIRE := Color("ff6a2a")

## Test mode ends by itself after this many seconds with no input,
## so a controller-only player can never get stuck in it.
const IDLE_TIMEOUT: float = 10.0
const STICK_THRESHOLD: float = 0.35
const FLASH_TIME: float = 0.35

# Each row:  id, name, desc, actions (InputMap names), optional:
#   cluster : 4 directional actions shown as one key each
#   any_of  : use only the first action in "actions" that exists
#   keys    : fixed label to show instead of reading the InputMap
#   pad     : what it is on the custom Arduino controller
const MAGE_ROWS: Array = [
	{
		"id": "move",
		"name": "Move",
		"desc": "Walk around the dungeon.",
		"actions": ["move_forward", "move_left", "move_backward", "move_right"],
		"cluster": true,
		"pad": "Joystick"
	},
	{
		"id": "look",
		"name": "Look",
		"desc": "Turn the camera.",
		"actions": [],
		"keys": "Mouse",
		"pad": "Camera stick"
	},
	{
		"id": "jump",
		"name": "Jump",
		"desc": "Hop over gaps and low obstacles.",
		"actions": ["jump"],
		"pad": "Jump button"
	},
	{
		"id": "run",
		"name": "Sprint",
		"desc": "Hold while moving to run.",
		"actions": ["run"],
		"pad": "Sprint button"
	},
	{
		"id": "prev",
		"name": "Previous Spell",
		"desc": "Cycle back through Fireball, Ice and Heal.",
		"actions": ["mage_spell_previous"],
		"pad": "Spell select"
	},
	{
		"id": "next",
		"name": "Next Spell",
		"desc": "Cycle forward through Fireball, Ice and Heal.",
		"actions": ["mage_spell_next"],
		"pad": "Spell select"
	},
	{
		"id": "cast",
		"name": "Cast Spell",
		"desc": "Hold to aim, release to cast.",
		"actions": ["mage_cast_spell"],
		"pad": "Slider"
	},
	{
		"id": "interact",
		"name": "Interact",
		"desc": "Talk to the Quest Master and use objects.",
		"actions": ["p1_interact", "mage_interact", "interact"],
		"any_of": true,
		"pad": "Interact button"
	}
]

const KNIGHT_ROWS: Array = [
	{
		"id": "move",
		"name": "Move",
		"desc": "Walk around the dungeon.",
		"actions": ["p2_forward", "p2_left", "p2_backward", "p2_right"],
		"cluster": true,
		"pad": "Joystick"
	},
	{
		"id": "look",
		"name": "Look",
		"desc": "Turn the camera.",
		"actions": ["p2_look_up", "p2_look_left", "p2_look_down", "p2_look_right"],
		"cluster": true,
		"pad": "Camera stick"
	},
	{
		"id": "jump",
		"name": "Jump",
		"desc": "Hop over gaps and low obstacles.",
		"actions": ["p2_jump"],
		"pad": "Jump button"
	},
	{
		"id": "run",
		"name": "Sprint",
		"desc": "Hold while moving to run.",
		"actions": ["p2_run"],
		"pad": "Sprint button"
	},
	{
		"id": "attack",
		"name": "Attack",
		"desc": "Strike a nearby enemy.",
		"actions": ["p2_attack"],
		"pad": "Attack button"
	},
	{
		"id": "shield",
		"name": "Shield",
		"desc": "Hold to block incoming hits.",
		"actions": ["p2_shield"],
		"pad": "Shield button"
	},
	{
		"id": "dodge",
		"name": "Dodge",
		"desc": "Quick dash to escape danger.",
		"actions": ["p2_dodge"],
		"pad": "Dodge button"
	},
	{
		"id": "interact",
		"name": "Interact",
		"desc": "Operate levers, gears and the healing station.",
		"actions": ["p2_interact"],
		"pad": "Interact button"
	}
]

var _testing: bool = false
var _idle: float = 0.0
var _mouse_motion: float = 0.0
var _last_spell_index: int = -1
var _spell_step: int = 0  # this frame: +1 next, -1 previous, 0 none

# "player:id" -> {"panel": PanelContainer, "flash": float, "lit": bool,
#                 "actions": Array, "name": String, "desc": String, "player": int}
var _rows: Dictionary = {}

var _heading: Label
var _scroll: ScrollContainer
var _caption: Label
var _test_button: Button
var _back_button: Button


static func make_centered(panel_size: Vector2 = Vector2(1040, 600)) -> ControlsPanel:
	var panel := ControlsPanel.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = panel_size
	panel.offset_left = -panel_size.x / 2.0
	panel.offset_right = panel_size.x / 2.0
	panel.offset_top = -panel_size.y / 2.0
	panel.offset_bottom = panel_size.y / 2.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	return panel


func _ready() -> void:
	# Must keep running while the game is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS

	_build()
	visibility_changed.connect(_on_visibility_changed)


# ============================================================
# PUBLIC
# ============================================================


func open() -> void:
	_refresh_key_labels()
	_set_caption_default()
	visible = true
	grab_default_focus()


func close() -> void:
	stop_testing()
	visible = false
	closed.emit()


func is_testing() -> bool:
	return _testing


func grab_default_focus() -> void:
	if is_instance_valid(_test_button) and _test_button.is_visible_in_tree():
		_test_button.grab_focus()


func start_testing() -> void:
	if _testing:
		return

	_testing = true
	_idle = 0.0
	_mouse_motion = 0.0
	_remember_spell_index()
	_clear_controller_flags()

	# Stop Enter / Space / arrows from pressing menu buttons while the
	# player is testing their own buttons.
	_test_button.focus_mode = Control.FOCUS_NONE
	_back_button.focus_mode = Control.FOCUS_NONE

	if is_inside_tree():
		get_viewport().gui_release_focus()

	_test_button.text = "Stop Testing"
	_set_caption("Press any button. Interact or Esc stops testing.", TEXT_DIM)

	testing_changed.emit(true)


func stop_testing() -> void:
	if not _testing:
		return

	_testing = false

	_test_button.focus_mode = Control.FOCUS_ALL
	_back_button.focus_mode = Control.FOCUS_ALL
	_test_button.text = "Test My Buttons"

	for row: Dictionary in _rows.values():
		row["flash"] = 0.0

	_set_caption_default()
	testing_changed.emit(false)

	if is_visible_in_tree():
		_test_button.grab_focus()


# ============================================================
# BUILD
# ============================================================


func _build() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(1000, 560)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	# Header row: title on the left, buttons on the right.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)

	_heading = Label.new()
	_heading.text = "CONTROLS"
	_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heading.add_theme_color_override("font_color", Color(0.69, 0.48, 0.23))
	_heading.add_theme_font_size_override("font_size", 26)
	header.add_child(_heading)

	_test_button = Button.new()
	_test_button.name = "TestButton"
	_test_button.text = "Test My Buttons"
	_test_button.custom_minimum_size = Vector2(190, 40)
	_test_button.pressed.connect(_on_test_pressed)
	header.add_child(_test_button)

	_back_button = Button.new()
	_back_button.name = "Back"
	_back_button.text = "Back"
	_back_button.custom_minimum_size = Vector2(110, 40)
	_back_button.pressed.connect(close)
	header.add_child(_back_button)

	_scroll = ScrollContainer.new()
	_scroll.name = "ScrollContainer"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size = Vector2(0, 340)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_scroll)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 26)
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(columns)

	columns.add_child(_build_column(1, "THE MAGE — PLAYER 1", MAGE_COLOR, MAGE_ROWS))
	columns.add_child(_build_column(2, "THE KNIGHT — PLAYER 2", KNIGHT_COLOR, KNIGHT_ROWS))

	var caption_panel := PanelContainer.new()
	caption_panel.add_theme_stylebox_override(
		"panel", _box(Color(0.05, 0.06, 0.09, 0.9), BRONZE_DIM, 1, 10, 8)
	)
	vbox.add_child(caption_panel)

	_caption = Label.new()
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.custom_minimum_size = Vector2(0, 22)
	_caption.add_theme_font_size_override("font_size", 16)
	caption_panel.add_child(_caption)

	_refresh_key_labels()
	_set_caption_default()


func _build_column(player: int, title: String, color: Color, rows: Array) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)

	var heading := Label.new()
	heading.text = title
	heading.add_theme_color_override("font_color", color)
	heading.add_theme_font_size_override("font_size", 17)
	column.add_child(heading)

	for spec: Dictionary in rows:
		column.add_child(_build_row(player, spec, color))

	return column


func _build_row(player: int, spec: Dictionary, accent: Color) -> PanelContainer:
	var row_panel := PanelContainer.new()
	row_panel.add_theme_stylebox_override("panel", _row_box(false, accent))

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	row_panel.add_child(hbox)

	# Key chip
	var chip := VBoxContainer.new()
	chip.custom_minimum_size = Vector2(118, 0)
	chip.add_theme_constant_override("separation", 0)
	hbox.add_child(chip)

	var key_label := Label.new()
	key_label.name = "Keys"
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_label.add_theme_color_override("font_color", accent)
	key_label.add_theme_font_size_override("font_size", 17)
	chip.add_child(key_label)

	var pad_label := Label.new()
	pad_label.name = "Pad"
	pad_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pad_label.add_theme_color_override("font_color", TEXT_DIM)
	pad_label.add_theme_font_size_override("font_size", 11)
	pad_label.text = ("Pad: " + str(spec["pad"])) if spec.has("pad") else ""
	chip.add_child(pad_label)

	# Name + description
	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.add_theme_constant_override("separation", 0)
	hbox.add_child(text_box)

	var name_label := Label.new()
	name_label.text = str(spec["name"])
	name_label.add_theme_font_size_override("font_size", 16)
	text_box.add_child(name_label)

	var desc_label := Label.new()
	desc_label.text = str(spec["desc"])
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.custom_minimum_size = Vector2(260, 0)
	desc_label.add_theme_color_override("font_color", TEXT_DIM)
	desc_label.add_theme_font_size_override("font_size", 13)
	text_box.add_child(desc_label)

	_rows["%d:%s" % [player, spec["id"]]] = {
		"panel": row_panel,
		"flash": 0.0,
		"lit": false,
		"accent": accent,
		"spec": spec,
		"player": player,
		"keys_label": key_label
	}

	return row_panel


func _box(
	bg: Color, border: Color, border_width: int, margin_h: int, margin_v: int
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(5)
	style.content_margin_left = margin_h
	style.content_margin_right = margin_h
	style.content_margin_top = margin_v
	style.content_margin_bottom = margin_v
	return style


func _row_box(lit: bool, accent: Color) -> StyleBoxFlat:
	if lit:
		return _box(Color(accent.r, accent.g, accent.b, 0.30), GOLD, 2, 10, 3)

	return _box(Color(0.06, 0.07, 0.1, 0.55), Color(0.25, 0.22, 0.18, 0.6), 1, 10, 3)


# ============================================================
# KEY NAMES (read live from the InputMap)
# ============================================================


func _resolved_actions(spec: Dictionary) -> Array:
	var actions: Array = spec["actions"]

	if spec.get("any_of", false):
		for action in actions:
			if InputMap.has_action(action):
				return [action]

		return []

	return actions


func _refresh_key_labels() -> void:
	for row: Dictionary in _rows.values():
		var spec: Dictionary = row["spec"]
		var label := row["keys_label"] as Label

		if is_instance_valid(label):
			label.text = _keys_text(spec)


func _keys_text(spec: Dictionary) -> String:
	if spec.has("keys"):
		return str(spec["keys"])

	var actions: Array = _resolved_actions(spec)
	var parts := PackedStringArray()

	if spec.get("cluster", false):
		for action in actions:
			parts.append(_event_text(action, 0))

		return " ".join(parts)

	for action in actions:
		for i in range(2):
			var text := _event_text(action, i)

			if text != "" and text != "—" and not parts.has(text):
				parts.append(text)

	if parts.is_empty():
		return "—"

	return " / ".join(parts)


func _event_text(action: StringName, index: int) -> String:
	if not InputMap.has_action(action):
		return "—"

	var found := 0

	for event in InputMap.action_get_events(action):
		var text := ""

		if event is InputEventKey:
			var key_event := event as InputEventKey

			if key_event.physical_keycode != KEY_NONE:
				text = key_event.as_text_physical_keycode()
			else:
				text = key_event.as_text_keycode()
		elif event is InputEventMouseButton:
			text = (event as InputEventMouseButton).as_text()
		else:
			continue

		if found == index:
			return _pretty_key(text)

		found += 1

	return "—" if index == 0 else ""


func _pretty_key(text: String) -> String:
	match text:
		"Up":
			return "↑"
		"Down":
			return "↓"
		"Left":
			return "←"
		"Right":
			return "→"
		"Left Mouse Button":
			return "Left Click"
		"Right Mouse Button":
			return "Right Click"

	return text


# ============================================================
# PER FRAME
# ============================================================


func _input(event: InputEvent) -> void:
	if _testing and event is InputEventMouseMotion:
		_mouse_motion += (event as InputEventMouseMotion).relative.length()


func _unhandled_input(event: InputEvent) -> void:
	# First Esc / B ends the test. A second one closes the panel.
	if not (_testing and is_visible_in_tree()):
		return

	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		stop_testing()
		get_viewport().set_input_as_handled()


func _controller_exit_requested() -> bool:
	var input := get_node_or_null("/root/PlayerInput")

	if input == null:
		return false

	return bool(input.call("consume_interaction", 1)) or bool(input.call("consume_interaction", 2))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return

	var any_input := false

	if _testing:
		if _controller_exit_requested():
			stop_testing()
			return

		_update_spell_step()

		for key: String in _rows:
			var row: Dictionary = _rows[key]

			if _poll(int(row["player"]), row["spec"] as Dictionary):
				row["flash"] = FLASH_TIME
				any_input = true
				_show_row_caption(row)

		_mouse_motion = 0.0

		if any_input:
			_idle = 0.0
		else:
			_idle += delta

			var remaining: float = IDLE_TIMEOUT - _idle

			if remaining <= 3.0:
				_set_caption("No input. Ending the test in %d..." % int(ceil(remaining)), TEXT_DIM)

			if _idle >= IDLE_TIMEOUT:
				stop_testing()

	for key: String in _rows:
		var row: Dictionary = _rows[key]
		row["flash"] = maxf(0.0, float(row["flash"]) - delta)

		var should_light: bool = float(row["flash"]) > 0.0

		if should_light != bool(row["lit"]):
			row["lit"] = should_light
			(row["panel"] as PanelContainer).add_theme_stylebox_override(
				"panel", _row_box(should_light, row["accent"])
			)


# ============================================================
# BUTTON DETECTION
# ============================================================


func _poll(player: int, spec: Dictionary) -> bool:
	var id: String = str(spec["id"])
	var actions: Array = _resolved_actions(spec)

	for action in actions:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			return true

	var player_input := get_node_or_null("/root/PlayerInput")
	var pad := get_node_or_null("/root/ArduinoMage" if player == 1 else "/root/ArduinoKnight")

	match id:
		"move":
			if _vector_active(player_input, "get_move", player):
				return true

			if player == 1 and pad != null:
				var stick := Vector2(_num(pad, "joystick_x"), _num(pad, "joystick_y"))
				return stick.length() > STICK_THRESHOLD

		"look":
			if _vector_active(player_input, "get_look", player):
				return true

			if player == 1:
				if _mouse_motion > 4.0:
					return true

				if pad != null:
					var cam := Vector2(_num(pad, "camera_x"), _num(pad, "camera_y"))
					return cam.length() > STICK_THRESHOLD

		"interact":
			if player_input != null and player_input.has_method("consume_interaction"):
				return bool(player_input.call("consume_interaction", player))

		"jump":
			return _take_flag(pad, "jump_pressed")

		"run":
			if player == 1:
				return _flag(pad, "sprint_pressed")

			return _flag(pad, "sprint")

		"attack":
			return _take_flag(pad, "attack_pressed")

		"shield":
			return _flag(pad, "shield")

		"dodge":
			return _take_flag(pad, "dodge_pressed")

		"cast":
			if pad != null and _flag(pad, "has_received_slider"):
				return _num(pad, "slider") < 0.95

		"prev":
			return _spell_step == -1

		"next":
			return _spell_step == 1

	return false


func _vector_active(node: Node, method: String, player: int) -> bool:
	if node == null or not node.has_method(method):
		return false

	var value: Variant = node.call(method, player)

	return value is Vector2 and (value as Vector2).length() > STICK_THRESHOLD


func _num(node: Object, property: String) -> float:
	if node == null:
		return 0.0

	var value: Variant = node.get(property)

	if value is float or value is int:
		return float(value)

	return 0.0


func _flag(node: Object, property: String) -> bool:
	return node != null and node.get(property) == true


# Momentary controller buttons stay true until the game "uses" them.
# We use them up here so they do not fire again in the next frame.
func _take_flag(node: Object, property: String) -> bool:
	if _flag(node, property):
		node.set(property, false)
		return true

	return false


func _clear_controller_flags() -> void:
	for path in ["/root/ArduinoMage", "/root/ArduinoKnight"]:
		var pad := get_node_or_null(path)

		if pad == null:
			continue

		for property in ["jump_pressed", "attack_pressed", "dodge_pressed", "interact_pressed"]:
			if _flag(pad, property):
				pad.set(property, false)


func _remember_spell_index() -> void:
	var pad := get_node_or_null("/root/ArduinoMage")

	if pad != null:
		_last_spell_index = int(_num(pad, "selected_spell"))


func _update_spell_step() -> void:
	_spell_step = 0

	var pad := get_node_or_null("/root/ArduinoMage")

	if pad == null:
		return

	var spells: Variant = pad.get("spells")

	if not spells is Array or (spells as Array).is_empty():
		return

	var count: int = (spells as Array).size()
	var current: int = int(_num(pad, "selected_spell"))

	if _last_spell_index < 0 or current == _last_spell_index:
		_last_spell_index = current
		return

	var step: int = posmod(current - _last_spell_index, count)
	_last_spell_index = current

	# One step forward is "next"; anything else is "previous".
	_spell_step = 1 if step == 1 else -1


# ============================================================
# CAPTION
# ============================================================


func _show_row_caption(row: Dictionary) -> void:
	var spec: Dictionary = row["spec"]
	var who: String = "MAGE" if int(row["player"]) == 1 else "KNIGHT"

	_set_caption(
		"%s  •  %s — %s" % [who, spec["name"], spec["desc"]],
		MAGE_COLOR if int(row["player"]) == 1 else KNIGHT_COLOR
	)


func _set_caption(text: String, color: Color) -> void:
	if not is_instance_valid(_caption):
		return

	_caption.text = text
	_caption.add_theme_color_override("font_color", color)


func _set_caption_default() -> void:
	_set_caption(
		"Press Test My Buttons, then press any key or controller button to see what it does.",
		TEXT_DIM
	)


func _on_test_pressed() -> void:
	if _testing:
		stop_testing()
	else:
		start_testing()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree() and _testing:
		stop_testing()
