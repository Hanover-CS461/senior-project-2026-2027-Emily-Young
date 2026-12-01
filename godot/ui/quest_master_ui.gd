class_name QuestMasterUI
extends CanvasLayer
## Quest Master UI: lobby dialogue, navigation, dungeon launch, and loading screen.

signal opened
signal closed
signal launch_started(dungeon_id: String, difficulty: int)

@export_file("*.tscn") var sealed_sanctum_scene := ""
@export var master_name := "Orrin Vale"
@export var master_title := "Keeper of the Forgotten Paths"
@export var pause_game := true
@export var min_launch_time := 2.4

@export_group("Controller Navigation")
@export var menu_navigation_dead_zone: float = 0.6
@export var menu_navigation_delay: float = 0.22

const DUNGEON_ID := "sealed_sanctum"
const DIFFICULTY_NORMAL := 0

const LORE_TEXT := "Beneath Virelune lies the Sealed Sanctum, a vault abandoned by the old Archivists. Its ancient seal is weakening. Beyond its doors, something waits."

const TIPS := [
	"Watch for the Hollow Magister's summoned minions. They strengthen his Soul Ward.",
	"When the Magister kneels, strike quickly before his ward returns.",
	"Destroy the Soul Phylactery before the reassembly ritual is complete.",
	"Keep moving when you see a marked circle on the ground.",
	"Work together. The Sanctum was not designed to be conquered alone."
]

const COL_DIM := Color(0.008, 0.012, 0.025, 0.96)
const COL_PANEL := Color(0.035, 0.045, 0.065, 0.99)
const COL_BRONZE := Color(0.62, 0.42, 0.18)
const COL_BRONZE_DIM := Color(0.36, 0.25, 0.12)
const COL_GOLD := Color(1.0, 0.82, 0.4)
const COL_CYAN := Color(0.4, 0.8, 1.0)
const COL_TEXT := Color(0.84, 0.9, 0.96)
const COL_MUTED := Color(0.55, 0.62, 0.7)
const COL_GOOD := Color(0.5, 0.9, 0.6)
const COL_BAD := Color(1.0, 0.45, 0.35)

var _open := false
var _launching := false
var _launch_elapsed := 0.0
var _launch_path := ""
var _prev_mouse := Input.MOUSE_MODE_VISIBLE
var _menu_nav_cooldown := 0.0
var _load_status_printed := false

var _root: Control
var _main_panel: PanelContainer
var _loading_layer: Control

var _master_name_label: Label
var _master_title_label: Label
var _dungeon_name_label: Label
var _dungeon_description_label: Label
var _difficulty_label: Label
var _party_label: Label
var _status_label: Label

var _enter_button: Button
var _close_button: Button

var _loading_name: Label
var _loading_difficulty: Label
var _loading_tip: Label
var _loading_bar: ProgressBar


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 80

	print("QUEST MASTER: UI ready. Node path: ", get_path())

	_build_ui()

	get_viewport().size_changed.connect(_update_layout)
	_update_layout()

	visible = false


# ============================================================
# RESPONSIVE LAYOUT
# ============================================================


func _update_layout() -> void:
	if _main_panel == null:
		return

	var viewport_size := get_viewport().get_visible_rect().size

	var panel_width := minf(900.0, viewport_size.x - 48.0)
	var panel_height := minf(590.0, viewport_size.y - 48.0)

	panel_width = maxf(panel_width, 300.0)
	panel_height = maxf(panel_height, 300.0)

	_main_panel.set_anchors_preset(Control.PRESET_CENTER)

	_main_panel.offset_left = -panel_width / 2.0
	_main_panel.offset_right = panel_width / 2.0
	_main_panel.offset_top = -panel_height / 2.0
	_main_panel.offset_bottom = panel_height / 2.0


# ============================================================
# OPEN / CLOSE
# ============================================================


func open() -> void:
	if _open:
		print("QUEST MASTER: Already open.")
		return

	print("QUEST MASTER: Open requested.")

	var dp := _dp()

	if dp == null:
		push_error("QuestMasterUI: DungeonProgress autoload was not found.")
		return

	if sealed_sanctum_scene != "":
		print("QUEST MASTER: Assigning scene: ", sealed_sanctum_scene)
		dp.set_scene_path(DUNGEON_ID, sealed_sanctum_scene)

	_open = true
	_launching = false

	_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if pause_game:
		get_tree().paused = true

	visible = true
	_loading_layer.visible = false
	_main_panel.visible = true

	_status_label.text = ""
	_status_label.remove_theme_color_override("font_color")

	_enter_button.disabled = false
	_close_button.disabled = false

	_update_layout()

	_root.modulate.a = 0.0

	create_tween().tween_property(_root, "modulate:a", 1.0, 0.35)

	_menu_nav_cooldown = menu_navigation_delay
	_enter_button.grab_focus()
	AudioManager.play_sfx("ui/ui_quest_open.wav", 0.0, -4.0)

	opened.emit()


func close() -> void:
	if not _open or _launching:
		return

	print("QUEST MASTER: Closing UI.")

	_open = false
	visible = false

	if pause_game:
		get_tree().paused = false

	Input.mouse_mode = _prev_mouse
	AudioManager.play_sfx("ui/ui_quest_close.wav", 0.0, -4.0)

	closed.emit()


func is_open() -> bool:
	return _open


func _dp() -> Node:
	return get_node_or_null("/root/DungeonProgress")


# ============================================================
# KEYBOARD AND CONTROLLER INPUT
# ============================================================


func _input(event: InputEvent) -> void:
	if not _open or _launching:
		return

	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		close()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventJoypadButton:
		var button_event := event as InputEventJoypadButton

		if (
			button_event.pressed
			and not button_event.echo
			and button_event.button_index == JOY_BUTTON_START
		):
			close()
			get_viewport().set_input_as_handled()
			return

	var direction := 0

	if event.is_action_pressed("ui_up") and not event.is_echo():
		direction = -1
	elif event.is_action_pressed("ui_down") and not event.is_echo():
		direction = 1

	if direction != 0:
		if _menu_nav_cooldown <= 0.0:
			_move_selection(direction)
			_menu_nav_cooldown = menu_navigation_delay

		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _open:
		return

	if _launching:
		_process_loading(delta)
		return

	_menu_nav_cooldown = maxf(0.0, _menu_nav_cooldown - delta)

	var mage_move: Vector2 = PlayerInput.get_move(1)
	var knight_move: Vector2 = PlayerInput.get_move(2)

	var vertical := 0.0

	if mage_move.y < -menu_navigation_dead_zone or knight_move.y < -menu_navigation_dead_zone:
		vertical = -1.0
	elif mage_move.y > menu_navigation_dead_zone or knight_move.y > menu_navigation_dead_zone:
		vertical = 1.0

	if vertical != 0.0 and _menu_nav_cooldown <= 0.0:
		_move_selection(int(vertical))
		_menu_nav_cooldown = menu_navigation_delay

	var mage_interact: bool = PlayerInput.consume_interaction(1)
	var knight_interact: bool = PlayerInput.consume_interaction(2)

	if mage_interact or knight_interact:
		_activate_selection()


func _move_selection(direction: int) -> void:
	var controls: Array[Control] = []

	_collect_focusable_controls(_main_panel, controls)

	if controls.is_empty():
		return

	var focused := get_viewport().gui_get_focus_owner()
	var current_index := controls.find(focused)

	var next_index := 0

	if current_index == -1:
		next_index = 0
	else:
		next_index = posmod(current_index + direction, controls.size())

	controls[next_index].grab_focus()


func _collect_focusable_controls(node: Node, output: Array[Control]) -> void:
	for child in node.get_children():
		if child is Control:
			var control := child as Control

			if (
				control is Button
				and control.is_visible_in_tree()
				and control.focus_mode != Control.FOCUS_NONE
				and not (control as Button).disabled
			):
				output.append(control)

		_collect_focusable_controls(child, output)


func _activate_selection() -> void:
	var focused := get_viewport().gui_get_focus_owner()

	if focused is Button:
		var button := focused as Button

		if button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()


# ============================================================
# DUNGEON LAUNCH
# ============================================================


func _get_dungeon_path() -> String:
	var dp := _dp()

	if dp == null:
		return ""

	if sealed_sanctum_scene != "":
		return sealed_sanctum_scene

	return String(dp.get_scene_path(DUNGEON_ID))


func _on_enter_pressed() -> void:
	print("QUEST MASTER: ENTER BUTTON PRESSED.")
	_begin_launch()


func _begin_launch() -> void:
	print("QUEST MASTER: BEGIN LAUNCH CALLED.")

	if _launching:
		return

	var dp := _dp()

	if dp == null:
		_status_label.text = "Dungeon progression system unavailable."
		push_error("QUEST MASTER: DungeonProgress autoload is missing.")
		return

	var path := _get_dungeon_path()

	print("QUEST MASTER: Attempting to load: ", path)
	print("QUEST MASTER: Exported scene setting: ", sealed_sanctum_scene)

	if path.is_empty():
		_status_label.text = "The Sealed Sanctum scene has not been assigned."
		push_error("QUEST MASTER: Dungeon scene path is empty.")
		return

	if not ResourceLoader.exists(path):
		_status_label.text = "Dungeon scene could not be found."
		push_error("QUEST MASTER: Invalid dungeon scene path: " + path)
		return

	print("QUEST MASTER: Resource exists. Starting threaded load.")

	_enter_button.disabled = true
	_close_button.disabled = true

	_status_label.text = ""

	_launch_path = path
	_launch_elapsed = 0.0
	_launching = true
	_load_status_printed = false

	AudioManager.play_music("ui/ui_loading_loop.ogg", -8.0)

	_loading_name.text = "THE SEALED SANCTUM"
	_loading_difficulty.text = "NORMAL DIFFICULTY"
	_loading_tip.text = TIPS.pick_random()
	_loading_bar.value = 0.0

	_main_panel.visible = false
	_loading_layer.visible = true
	_loading_layer.modulate.a = 0.0

	create_tween().tween_property(_loading_layer, "modulate:a", 1.0, 0.6)

	launch_started.emit(DUNGEON_ID, DIFFICULTY_NORMAL)

	var request_error := ResourceLoader.load_threaded_request(path)

	print("QUEST MASTER: Threaded load request result: ", error_string(request_error))

	if request_error != OK:
		_launch_failed("Could not begin loading the dungeon: " + error_string(request_error))


func _process_loading(delta: float) -> void:
	_launch_elapsed += delta

	var progress: Array = []

	var status := ResourceLoader.load_threaded_get_status(_launch_path, progress)

	var real_progress := 0.0

	if not progress.is_empty():
		real_progress = float(progress[0])

	var minimum_progress := 1.0

	if min_launch_time > 0.0:
		minimum_progress = minf(_launch_elapsed / min_launch_time, 1.0)

	_loading_bar.value = minf(real_progress, minimum_progress)

	if not _load_status_printed:
		print("QUEST MASTER: Loading status: ", status, " | Path: ", _launch_path)
		_load_status_printed = true

	if status == ResourceLoader.THREAD_LOAD_FAILED:
		_launch_failed("The dungeon failed to load.")
		return

	if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_launch_failed("The dungeon scene is invalid.")
		return

	if status == ResourceLoader.THREAD_LOAD_LOADED:
		print("QUEST MASTER: Dungeon resource finished loading.")

		if _launch_elapsed >= min_launch_time:
			_finish_launch()


func _finish_launch() -> void:
	print("QUEST MASTER: FINISH LAUNCH CALLED.")
	print("QUEST MASTER: Final scene path: ", _launch_path)

	var packed := ResourceLoader.load_threaded_get(_launch_path) as PackedScene

	if packed == null:
		_launch_failed("The dungeon scene could not be opened.")
		push_error("QUEST MASTER: Loaded resource was not a PackedScene.")
		return

	print("QUEST MASTER: Loaded scene resource: ", packed.resource_path)

	print(
		"QUEST MASTER: Current scene before transition: ",
		(
			get_tree().current_scene.scene_file_path
			if get_tree().current_scene != null
			else "NO CURRENT SCENE"
		)
	)

	var dp := _dp()

	if dp == null:
		_launch_failed("Dungeon progression system unavailable.")
		return

	print("QUEST MASTER: Starting run. Dungeon: ", DUNGEON_ID)

	dp.begin_run(DUNGEON_ID, DIFFICULTY_NORMAL)

	_launching = false
	_open = false

	if pause_game:
		get_tree().paused = false

	Input.mouse_mode = _prev_mouse
	visible = false

	print("QUEST MASTER: Requesting scene change to: ", packed.resource_path)

	var change_error := get_tree().change_scene_to_packed(packed)

	print("QUEST MASTER: Scene change result: ", error_string(change_error))

	if change_error != OK:
		push_error("QuestMasterUI: Could not change scenes: " + error_string(change_error))
	else:
		print("QUEST MASTER: Scene change accepted by Godot.")


func _launch_failed(message: String) -> void:
	print("QUEST MASTER: LAUNCH FAILED: ", message)
	AudioManager.play_sfx("ui/ui_error.wav", 0.0, -5.0)

	_launching = false

	_loading_layer.visible = false
	_main_panel.visible = true

	_enter_button.disabled = false
	_close_button.disabled = false

	_status_label.text = message
	_status_label.add_theme_color_override("font_color", COL_BAD)

	_loading_bar.value = 0.0
	_enter_button.grab_focus()
	AudioManager.play_music("music/music_title_lobby.ogg")
	AudioManager.play_ambience("ambience/amb_lobby.ogg")


# ============================================================
# UI CONSTRUCTION
# ============================================================


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = COL_DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	_main_panel = PanelContainer.new()
	_main_panel.set_anchors_preset(Control.PRESET_CENTER)

	_main_panel.add_theme_stylebox_override("panel", _box(COL_PANEL, COL_BRONZE, 3, 12, 22))

	_root.add_child(_main_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	_main_panel.add_child(outer)

	outer.add_child(
		_label("✦  THE KEEPER'S SANCTUM  ✦", 13, COL_BRONZE, HORIZONTAL_ALIGNMENT_CENTER)
	)

	_master_name_label = _label(master_name.to_upper(), 25, COL_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	outer.add_child(_master_name_label)

	_master_title_label = _label(master_title, 14, COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	outer.add_child(_master_title_label)

	outer.add_child(_divider())

	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 22)
	outer.add_child(content)

	var portrait_frame := PanelContainer.new()
	portrait_frame.custom_minimum_size = Vector2(190, 280)

	portrait_frame.add_theme_stylebox_override(
		"panel", _box(Color(0.018, 0.025, 0.04), COL_BRONZE, 2, 8, 5)
	)

	content.add_child(portrait_frame)

	var portrait := QuestMasterPortrait.new()
	portrait.custom_minimum_size = Vector2(175, 260)
	portrait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	portrait_frame.add_child(portrait)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 12)
	content.add_child(right)

	right.add_child(
		_label("AN AUDIENCE WITH THE KEEPER", 13, COL_BRONZE, HORIZONTAL_ALIGNMENT_LEFT)
	)

	_dungeon_name_label = _label("THE SEALED SANCTUM", 29, COL_GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	_dungeon_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_dungeon_name_label)

	right.add_child(
		_label("────────────────────────", 13, COL_BRONZE_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	)

	_dungeon_description_label = _label(LORE_TEXT, 16, COL_TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_dungeon_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dungeon_description_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_dungeon_description_label)

	right.add_child(_divider())

	_difficulty_label = _label(
		"✦  SELECTED DIFFICULTY: NORMAL", 16, COL_GOOD, HORIZONTAL_ALIGNMENT_LEFT
	)
	right.add_child(_difficulty_label)

	_party_label = _label(
		"Two adventurers. One forgotten sanctuary.", 14, COL_MUTED, HORIZONTAL_ALIGNMENT_LEFT
	)
	right.add_child(_party_label)

	outer.add_child(_divider())

	_status_label = _label("", 13, COL_BAD, HORIZONTAL_ALIGNMENT_CENTER)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(_status_label)

	_enter_button = _button("ENTER THE DUNGEON", true)
	_enter_button.custom_minimum_size = Vector2(0, 52)
	_enter_button.add_theme_font_size_override("font_size", 20)
	_enter_button.pressed.connect(_on_enter_pressed)
	outer.add_child(_enter_button)

	_close_button = _button("RETURN TO THE LOBBY", false)
	_close_button.custom_minimum_size = Vector2(0, 38)
	_close_button.pressed.connect(close)
	outer.add_child(_close_button)

	_build_loading_screen()


func _build_loading_screen() -> void:
	_loading_layer = Control.new()
	_loading_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_layer.visible = false
	_root.add_child(_loading_layer)

	var background := ColorRect.new()
	background.color = Color(0.008, 0.012, 0.025, 1.0)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_STOP
	_loading_layer.add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_layer.add_child(center)

	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(550, 0)
	vb.add_theme_constant_override("separation", 18)
	center.add_child(vb)

	vb.add_child(_label("✦  THE VEIL OPENS  ✦", 16, COL_BRONZE, HORIZONTAL_ALIGNMENT_CENTER))

	_loading_name = _label("THE SEALED SANCTUM", 36, COL_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_loading_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_loading_name)

	_loading_difficulty = _label("NORMAL DIFFICULTY", 18, COL_GOOD, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_loading_difficulty)

	vb.add_child(_divider())

	_loading_tip = _label("", 16, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_loading_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_loading_tip)

	_loading_bar = ProgressBar.new()
	_loading_bar.min_value = 0.0
	_loading_bar.max_value = 1.0
	_loading_bar.value = 0.0
	_loading_bar.show_percentage = false
	_loading_bar.custom_minimum_size = Vector2(0, 14)

	_loading_bar.add_theme_stylebox_override(
		"background", _box(Color(0.035, 0.045, 0.07), COL_BRONZE_DIM, 2, 4, 0)
	)

	_loading_bar.add_theme_stylebox_override("fill", _box(COL_GOLD, COL_GOLD, 0, 4, 0))

	vb.add_child(_loading_bar)

	vb.add_child(_label("PREPARING YOUR DESCENT...", 12, COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER))


# ============================================================
# UI HELPERS
# ============================================================


func _label(text: String, font_size: int, color: Color, alignment: HorizontalAlignment) -> Label:
	var label := Label.new()

	label.text = text
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)

	label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	return label


func _button(text: String, primary: bool) -> Button:
	var button := Button.new()

	button.text = text
	button.focus_mode = Control.FOCUS_ALL

	button.add_theme_font_size_override("font_size", 17)

	var bg := Color(0.07, 0.09, 0.13)
	var hover := Color(0.12, 0.15, 0.20)
	var border := COL_BRONZE_DIM
	var font := COL_TEXT

	if primary:
		bg = Color(0.12, 0.10, 0.065)
		hover = Color(0.20, 0.16, 0.09)
		border = COL_GOLD
		font = COL_GOLD

	button.add_theme_stylebox_override("normal", _box(bg, border, 2, 6, 8))

	button.add_theme_stylebox_override("hover", _box(hover, COL_GOLD, 2, 6, 8))

	button.add_theme_stylebox_override("focus", _box(hover, COL_CYAN, 2, 6, 8))

	button.add_theme_stylebox_override(
		"pressed", _box(Color(0.08, 0.17, 0.23), Color.WHITE, 2, 6, 8)
	)

	button.add_theme_color_override("font_color", font)
	button.add_theme_color_override("font_hover_color", Color.WHITE)

	button.mouse_entered.connect(button.grab_focus)

	return button


func _divider() -> ColorRect:
	var divider := ColorRect.new()

	divider.color = COL_BRONZE_DIM
	divider.custom_minimum_size = Vector2(0, 2)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE

	return divider


func _box(bg: Color, border: Color, border_width: int, radius: int, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()

	style.bg_color = bg
	style.border_color = border

	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)

	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin

	return style
