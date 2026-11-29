
class_name VictoryScreen
extends CanvasLayer
## "Dungeon cleared" screen.
## Automatically finds the boss in the "boss" group and listens for defeat.
##
## Setup:
## 1. Instance victory_screen.tscn in your level.
## 2. Set lobby_scene in the Inspector.
##
## Manual use:
## $VictoryScreen.show_screen("Any extra line of text")

signal lobby_requested
signal stay_requested

@export_file("*.tscn") var lobby_scene := ""
@export var title_text := "DUNGEON CLEARED"
@export var subtitle_text := "The Hollow Magister is unmade.\nThe Sealed Sanctum falls silent."
@export var prompt_text := "Return to the lobby?"
@export var delay_after_defeat := 4.8
@export var pause_game := true
@export var clear_checkpoint_on_leave := true
@export var auto_connect_boss := true
@export var boss_group: StringName = &"boss"
@export var fade_time := 1.4

@export_group("Shared Controller Navigation")
@export var menu_navigation_dead_zone: float = 0.6
@export var menu_navigation_delay: float = 0.22

const COL_DIM := Color(0.02, 0.03, 0.05, 0.86)
const COL_PANEL := Color(0.045, 0.055, 0.085, 0.96)
const COL_BRONZE := Color(0.62, 0.42, 0.18)
const COL_BRONZE_DIM := Color(0.36, 0.25, 0.12)
const COL_GOLD := Color(1.0, 0.82, 0.4)
const COL_CYAN := Color(0.4, 0.8, 1.0)
const COL_TEXT := Color(0.84, 0.9, 0.96)
const COL_MUTED := Color(0.55, 0.62, 0.7)

var _root: Control
var _panel: PanelContainer
var _title: Label
var _subtitle: Label
var _stats: Label
var _prompt: Label
var _btn_lobby: Button
var _btn_stay: Button

var _prev_mouse_mode := Input.MOUSE_MODE_VISIBLE
var _showing := false
var _defeat_pending := false

var _fight_start_ms := 0
var _resurrections := 0

var _menu_nav_cooldown: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 90

	_build_ui()
	visible = false

	if auto_connect_boss:
		call_deferred("_connect_boss")


func _process(delta: float) -> void:
	if not _showing:
		return

	_menu_nav_cooldown = maxf(
		0.0,
		_menu_nav_cooldown - delta
	)

	# Either player's movement stick can navigate the shared menu.
	var mage_move: Vector2 = PlayerInput.get_move(1)
	var knight_move: Vector2 = PlayerInput.get_move(2)

	var vertical := 0.0

	if (
		mage_move.y < -menu_navigation_dead_zone
		or knight_move.y < -menu_navigation_dead_zone
	):
		vertical = -1.0
	elif (
		mage_move.y > menu_navigation_dead_zone
		or knight_move.y > menu_navigation_dead_zone
	):
		vertical = 1.0

	if vertical != 0.0 and _menu_nav_cooldown <= 0.0:
		_move_selection(int(vertical))
		_menu_nav_cooldown = menu_navigation_delay

	# Either player can activate the currently highlighted button.
	var mage_interact: bool = PlayerInput.consume_interaction(1)
	var knight_interact: bool = PlayerInput.consume_interaction(2)

	if mage_interact or knight_interact:
		_activate_selection()


func _input(event: InputEvent) -> void:
	if not _showing:
		return

	var direction := 0

	if event.is_action_pressed("ui_up") and not event.is_echo():
		direction = -1
	elif event.is_action_pressed("ui_down") and not event.is_echo():
		direction = 1

	if direction == 0:
		return

	if _menu_nav_cooldown <= 0.0:
		_move_selection(direction)
		_menu_nav_cooldown = menu_navigation_delay

	get_viewport().set_input_as_handled()


# ================================================================
# BOSS CONNECTION
# ================================================================

func _connect_boss() -> void:
	await get_tree().process_frame

	if not is_inside_tree():
		return

	var boss := get_tree().get_first_node_in_group(boss_group)

	if boss == null:
		push_warning(
			"VictoryScreen: No boss found in group '%s'. "
			% boss_group
			+ "Check that the boss joins this group."
		)
		return

	if boss.has_signal("fight_started"):
		var fight_callback := Callable(self, "_on_fight_started")

		if not boss.is_connected("fight_started", fight_callback):
			boss.connect("fight_started", fight_callback)

	if boss.has_signal("defeated"):
		var defeated_callback := Callable(self, "_on_boss_defeated")

		if not boss.is_connected("defeated", defeated_callback):
			boss.connect("defeated", defeated_callback)
	else:
		push_warning(
			"VictoryScreen: The boss was found, but it has no 'defeated' signal."
		)


func _on_fight_started() -> void:
	_fight_start_ms = Time.get_ticks_msec()
	_resurrections = 0
	_defeat_pending = false


func _on_boss_defeated() -> void:
	if _defeat_pending or _showing:
		return

	_defeat_pending = true

	await get_tree().create_timer(
		maxf(0.0, delay_after_defeat),
		true
	).timeout

	if not is_inside_tree():
		return

	show_screen()


# ================================================================
# PUBLIC API
# ================================================================

func show_screen(extra_text: String = "") -> void:
	if _showing:
		return

	_showing = true
	_defeat_pending = false

	var lines: Array[String] = []

	if _fight_start_ms > 0:
		var elapsed_seconds := int(
			(Time.get_ticks_msec() - _fight_start_ms) / 1000.0
		)

		lines.append(
			"Boss fight time   %d:%02d"
			% [elapsed_seconds / 60, elapsed_seconds % 60]
		)

		lines.append(
			"Resurrections endured   %d"
			% _resurrections
		)

	if not extra_text.is_empty():
		lines.append(extra_text)

	_stats.text = "\n".join(lines)
	_stats.visible = not lines.is_empty()

	_prev_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if pause_game:
		get_tree().paused = true

	visible = true

	_btn_lobby.disabled = true
	_btn_stay.disabled = true

	_root.modulate.a = 0.0
	_panel.scale = Vector2(0.92, 0.92)

	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_parallel(true)

	tween.tween_property(
		_root,
		"modulate:a",
		1.0,
		fade_time
	)

	tween.tween_property(
		_panel,
		"scale",
		Vector2.ONE,
		fade_time
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	tween.chain().tween_interval(0.5)
	tween.tween_callback(_on_ready_for_input)


func hide_screen() -> void:
	_showing = false
	visible = false

	if pause_game:
		get_tree().paused = false

	Input.mouse_mode = _prev_mouse_mode


# ================================================================
# SHARED MENU NAVIGATION
# ================================================================

func _move_selection(direction: int) -> void:
	var focused := get_viewport().gui_get_focus_owner()

	if focused == _btn_lobby:
		_btn_stay.grab_focus()
	else:
		_btn_lobby.grab_focus()


func _activate_selection() -> void:
	var focused := get_viewport().gui_get_focus_owner()

	if focused == _btn_stay:
		if not _btn_stay.disabled:
			_btn_stay.pressed.emit()
	else:
		if not _btn_lobby.disabled:
			_btn_lobby.pressed.emit()


# ================================================================
# BUTTONS
# ================================================================

func _on_ready_for_input() -> void:
	if not is_inside_tree() or not _showing:
		return

	_btn_lobby.disabled = false
	_btn_stay.disabled = false

	_menu_nav_cooldown = menu_navigation_delay
	_btn_lobby.grab_focus()


func _on_lobby() -> void:
	if not _showing:
		return

	lobby_requested.emit()

	if lobby_scene.is_empty():
		push_warning(
			"VictoryScreen: Set lobby_scene in the Inspector "
			+ "before using the Return to Lobby button."
		)
		hide_screen()
		return

	if clear_checkpoint_on_leave:
		var checkpoint_manager := get_node_or_null(
			"/root/CheckpointManager"
		)

		if checkpoint_manager != null:
			if checkpoint_manager.has_method("clear"):
				checkpoint_manager.clear()

	get_tree().paused = false
	Input.mouse_mode = _prev_mouse_mode

	var error := get_tree().change_scene_to_file(lobby_scene)

	if error != OK:
		push_error(
			"VictoryScreen: Failed to load lobby scene. Error: %s"
			% error
		)


func _on_stay() -> void:
	if not _showing:
		return

	stay_requested.emit()
	hide_screen()


# ================================================================
# UI CONSTRUCTION
# ================================================================

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = COL_DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override(
		"panel",
		_box(COL_PANEL, COL_GOLD.darkened(0.25), 3, 6, 44)
	)
	center.add_child(_panel)

	_panel.resized.connect(
		func():
			_panel.pivot_offset = _panel.size * 0.5
	)

	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(500, 0)
	vb.add_theme_constant_override("separation", 14)
	_panel.add_child(vb)

	_title = _label(title_text, 58, COL_GOLD)
	_title.add_theme_color_override(
		"font_shadow_color",
		Color(0, 0, 0, 0.7)
	)
	_title.add_theme_constant_override("shadow_offset_y", 3)
	vb.add_child(_title)

	vb.add_child(_divider())

	_subtitle = _label(subtitle_text, 18, COL_MUTED)
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_subtitle)

	_stats = _label("", 16, COL_TEXT)
	vb.add_child(_stats)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	vb.add_child(gap)

	_prompt = _label(prompt_text, 24, COL_CYAN)
	vb.add_child(_prompt)

	_btn_lobby = _make_button("Return to Lobby")
	_btn_lobby.pressed.connect(_on_lobby)
	_btn_lobby.mouse_entered.connect(_btn_lobby.grab_focus)
	vb.add_child(_btn_lobby)

	_btn_stay = _make_button("Keep Exploring")
	_btn_stay.pressed.connect(_on_stay)
	_btn_stay.mouse_entered.connect(_btn_stay.grab_focus)
	vb.add_child(_btn_stay)


# ================================================================
# UI HELPERS
# ================================================================

func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()

	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	label.add_theme_font_size_override(
		"font_size",
		size
	)

	label.add_theme_color_override(
		"font_color",
		color
	)

	return label


func _divider() -> ColorRect:
	var divider := ColorRect.new()

	divider.color = COL_GOLD.darkened(0.3)
	divider.custom_minimum_size = Vector2(0, 2)

	return divider


func _make_button(text: String) -> Button:
	var button := Button.new()

	button.text = text

	# Both choices use identical dimensions and font sizes.
	button.custom_minimum_size = Vector2(0, 52)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_ALL

	button.add_theme_font_size_override(
		"font_size",
		20
	)

	var normal_bg := Color(0.07, 0.09, 0.13)
	var hover_bg := Color(0.1, 0.14, 0.2)

	button.add_theme_stylebox_override(
		"normal",
		_box(normal_bg, COL_BRONZE_DIM, 2, 4, 10)
	)

	button.add_theme_stylebox_override(
		"hover",
		_box(hover_bg, COL_GOLD, 3, 4, 10)
	)

	button.add_theme_stylebox_override(
		"focus",
		_box(hover_bg, COL_CYAN, 3, 4, 10)
	)

	button.add_theme_stylebox_override(
		"pressed",
		_box(
			Color(0.16, 0.14, 0.08),
			COL_GOLD,
			3,
			4,
			10
		)
	)

	button.add_theme_stylebox_override(
		"disabled",
		_box(
			Color(0.05, 0.06, 0.09),
			Color(0.2, 0.17, 0.12),
			2,
			4,
			10
		)
	)

	button.add_theme_color_override(
		"font_color",
		COL_TEXT
	)

	button.add_theme_color_override(
		"font_hover_color",
		Color.WHITE
	)

	button.add_theme_color_override(
		"font_focus_color",
		Color.WHITE
	)

	button.add_theme_color_override(
		"font_pressed_color",
		Color.WHITE
	)

	button.add_theme_color_override(
		"font_disabled_color",
		Color(0.35, 0.38, 0.42)
	)

	return button


func _box(
	bg: Color,
	border: Color,
	border_w: int,
	radius: int,
	margin: int
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()

	style.bg_color = bg
	style.border_color = border

	style.set_border_width_all(border_w)
	style.set_corner_radius_all(radius)

	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin

	return style
