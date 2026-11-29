class_name QuestMasterUI
extends CanvasLayer
## The Quest Master's board - five pages:
##   1 Dialogue  ->  2 Dungeon Board  ->  3 Quest Details  ->  4 Party Confirmation  ->  5 Launch
## Built entirely in code (same look as the game over / victory screens).
## Needs the "DungeonProgress" autoload (dungeon_progress.gd).
##
## Open it from your lobby:   $QuestMasterUI.open()
## (or use quest_master_npc.gd, which opens it when a player walks up and interacts)

signal opened
signal closed
signal launch_started(dungeon_id: String, difficulty: int)

enum Page { DIALOGUE, BOARD, DETAILS, PARTY, LAUNCH }

@export_file("*.tscn") var sealed_sanctum_scene := ""   ## your dungeon scene (the one we've been building)
@export var master_name := "Orrin Vale"
@export var master_title := "Quest Master"
@export var pause_game := true
@export var countdown_seconds := 3
@export var min_launch_time := 2.4
@export_group("Optional ready-up keys")
## Input Map action names that toggle each player's ready state (leave empty to use the buttons).
@export var ready_action_p1: StringName = &""
@export var ready_action_p2: StringName = &""

const STEP_NAMES := ["Dialogue", "Dungeon Board", "Quest Details", "Party", "Launch"]
const LORE_TEXT := "Beneath Virelune lies the Sealed Sanctum - a vault the old Archivists locked with four pylons: Seal, Fire, Ice and Heal. They meant to keep something in. Mind the Ancient Seal before you force any doors."
const BOSS_TEXT := "Ossuarch Veyl, the Hollow Magister. He does not stay dead - not unless you shatter the Soul Phylactery he leaves behind. Thin out the dead he summons to break his ward, and strike while he kneels. Every time he falls, he returns in a new aspect."
const TIPS := [
	"Veyl's Soul Ward feeds on the dead he summons. Kill the adds first.",
	"A shattered ward leaves him kneeling - spend that window.",
	"When Veyl falls, smash the Soul Phylactery before the reassembly bar fills.",
	"Ground circles mean impact in about a second. Keep moving.",
]

const COL_DIM := Color(0.02, 0.03, 0.05, 0.9)
const COL_PANEL := Color(0.045, 0.055, 0.085, 0.97)
const COL_BRONZE := Color(0.62, 0.42, 0.18)
const COL_BRONZE_DIM := Color(0.36, 0.25, 0.12)
const COL_GOLD := Color(1.0, 0.82, 0.4)
const COL_CYAN := Color(0.4, 0.8, 1.0)
const COL_TEXT := Color(0.84, 0.9, 0.96)
const COL_MUTED := Color(0.55, 0.62, 0.7)
const COL_GOOD := Color(0.5, 0.9, 0.6)
const COL_BAD := Color(1.0, 0.45, 0.35)

# ------------------------------------------------------------------ state
var _open := false
var _page := Page.DIALOGUE
var _prev_mouse := Input.MOUSE_MODE_VISIBLE
var _sel_dungeon := ""
var _sel_diff := 0
var _ready_state := [false, false]
var _countdown_token := 0
var _typing := false
var _pending_choices: Array = []
var _type_tween: Tween
var _launching := false
var _launch_t := 0.0
var _launch_path := ""

# ui nodes
var _root: Control
var _frame: PanelContainer
var _page_holder: Control
var _pages: Array[Control] = []
var _stepper: Array[Label] = []
var _launch_layer: Control
var _launch_name: Label
var _launch_diff: Label
var _launch_tip: Label
var _launch_bar: ProgressBar
# dialogue
var _dlg_name: Label
var _dlg_text: Label
var _dlg_choices: VBoxContainer
# board
var _board_cards: HBoxContainer
var _board_msg: Label
# details
var _det_title: Label
var _det_sub: Label
var _det_story: Label
var _det_objectives: VBoxContainer
var _diff_group := ButtonGroup.new()
var _diff_buttons: Array[Button] = []
var _diff_blurb: Label
var _scale_grid: GridContainer
var _reward_box: VBoxContainer
var _record_label: Label
var _btn_accept: Button
# party
var _party_title: Label
var _party_sub: Label
var _ready_btns: Array[Button] = []
var _ready_lbls: Array[Label] = []
var _party_count: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 80
	_build_ui()
	visible = false


# ==================================================================================
#  OPEN / CLOSE
# ==================================================================================
func open() -> void:
	if _open:
		return
	var dp = _dp()
	if dp == null:
		push_error("QuestMasterUI: add dungeon_progress.gd as an autoload named 'DungeonProgress'.")
		return
	if sealed_sanctum_scene != "":
		dp.set_scene_path("sealed_sanctum", sealed_sanctum_scene)
	_open = true
	_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if pause_game:
		get_tree().paused = true
	_sel_dungeon = ""
	_ready_state = [false, false]
	_launch_layer.visible = false
	visible = true
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.3)
	_show_page(Page.DIALOGUE, true)
	_start_dialogue()
	opened.emit()


func close() -> void:
	if not _open:
		return
	_open = false
	_launching = false
	_countdown_token += 1
	visible = false
	if pause_game:
		get_tree().paused = false
	Input.mouse_mode = _prev_mouse
	closed.emit()


func is_open() -> bool:
	return _open


func _dp() -> Node:
	return get_node_or_null("/root/DungeonProgress")


# ==================================================================================
#  PAGE NAVIGATION
# ==================================================================================
func _show_page(p: int, instant: bool = false) -> void:
	_page = p
	for i in range(_pages.size()):
		_pages[i].visible = (i == p)
	var pg := _pages[p]
	if instant:
		pg.modulate.a = 1.0
	else:
		pg.modulate.a = 0.0
		create_tween().tween_property(pg, "modulate:a", 1.0, 0.22)
	match p:
		Page.BOARD: _refresh_board()
		Page.DETAILS: _refresh_details()
		Page.PARTY: _refresh_party()
	_update_stepper()
	_focus_page.call_deferred()


func _focus_page() -> void:
	match _page:
		Page.DIALOGUE:
			if _dlg_choices.get_child_count() > 0:
				(_dlg_choices.get_child(0) as Control).grab_focus()
		Page.BOARD:
			if _board_cards.get_child_count() > 0:
				(_board_cards.get_child(0) as Control).grab_focus()
		Page.DETAILS:
			_btn_accept.grab_focus()
		Page.PARTY:
			_ready_btns[0].grab_focus()


func _back() -> void:
	match _page:
		Page.DIALOGUE:
			close()
		Page.BOARD:
			_show_page(Page.DIALOGUE)
			_start_dialogue()
		Page.DETAILS:
			_show_page(Page.BOARD)
		Page.PARTY:
			_countdown_token += 1
			_ready_state = [false, false]
			_show_page(Page.DETAILS)


func _update_stepper() -> void:
	for i in range(_stepper.size()):
		var c := COL_MUTED
		if i < _page:
			c = COL_GOLD.darkened(0.3)
		elif i == _page:
			c = COL_CYAN
		_stepper[i].add_theme_color_override("font_color", c)


func _input(event: InputEvent) -> void:
	if not _open or _launching:
		return
	if event.is_action_pressed("ui_cancel"):
		_back()
		get_viewport().set_input_as_handled()
		return
	if _page == Page.DIALOGUE and _typing:
		if event.is_action_pressed("ui_accept") or (event is InputEventMouseButton and event.pressed):
			_skip_typing()
			get_viewport().set_input_as_handled()
		return
	if _page == Page.PARTY:
		var actions := [ready_action_p1, ready_action_p2]
		for i in range(2):
			var a: StringName = actions[i]
			if a != &"" and InputMap.has_action(a) and event.is_action_pressed(a):
				_toggle_ready(i)
				get_viewport().set_input_as_handled()
				return


# ==================================================================================
#  PAGE 1 - DIALOGUE
# ==================================================================================
func _start_dialogue() -> void:
	_dlg_name.text = "%s  -  %s" % [master_name, master_title]
	_say(_greeting(), _base_choices())


func _greeting() -> String:
	var dp = _dp()
	var best: int = dp.highest_cleared("sealed_sanctum")
	if best < 0:
		return "Ah - delvers, at last. The Sealed Sanctum has stirred, and the board has not been this restless in an age. Tell me, what is it you came for?"
	if best == 0:
		return "You walked out of the Sanctum alive, and Veyl's bones lie still... for now. Word travels. Will you test yourselves against something harder?"
	return "Back again, and the Hollow Magister trembles at your names. The board is yours, delvers. What will it be?"


func _base_choices() -> Array:
	return [
		{"text": "Show me the Dungeon Board", "fn": Callable(self, "_go_board")},
		{"text": "Tell me about the Sealed Sanctum", "fn": Callable(self, "_ask_lore")},
		{"text": "Who waits at the bottom?", "fn": Callable(self, "_ask_boss")},
		{"text": "Not today", "fn": Callable(self, "close")},
	]


func _go_board() -> void:
	_show_page(Page.BOARD)


func _ask_lore() -> void:
	_say(LORE_TEXT, [
		{"text": "Show me the Dungeon Board", "fn": Callable(self, "_go_board")},
		{"text": "Who waits at the bottom?", "fn": Callable(self, "_ask_boss")},
		{"text": "Let's talk about something else", "fn": Callable(self, "_start_dialogue")},
	])


func _ask_boss() -> void:
	_say(BOSS_TEXT, [
		{"text": "Show me the Dungeon Board", "fn": Callable(self, "_go_board")},
		{"text": "Tell me about the Sanctum", "fn": Callable(self, "_ask_lore")},
		{"text": "Let's talk about something else", "fn": Callable(self, "_start_dialogue")},
	])


func _say(text: String, choices: Array) -> void:
	_dlg_text.text = text
	_dlg_text.visible_ratio = 0.0
	_clear_children(_dlg_choices)
	_pending_choices = choices
	_typing = true
	if _type_tween and _type_tween.is_valid():
		_type_tween.kill()
	_type_tween = create_tween()
	_type_tween.tween_property(_dlg_text, "visible_ratio", 1.0, maxf(0.5, text.length() * 0.016))
	_type_tween.tween_callback(_show_choices)


func _skip_typing() -> void:
	if _type_tween and _type_tween.is_valid():
		_type_tween.kill()
	_dlg_text.visible_ratio = 1.0
	_show_choices()


func _show_choices() -> void:
	_typing = false
	_clear_children(_dlg_choices)
	for c in _pending_choices:
		var b := _button(String(c["text"]), "normal")
		b.pressed.connect(c["fn"])
		_dlg_choices.add_child(b)
	if _page == Page.DIALOGUE:
		_focus_page.call_deferred()


# ==================================================================================
#  PAGE 2 - DUNGEON BOARD
# ==================================================================================
func _refresh_board() -> void:
	var dp = _dp()
	_clear_children(_board_cards)
	_board_msg.text = ""
	for d in dp.get_dungeons():
		_board_cards.add_child(_make_card(d))


func _make_card(d: Dictionary) -> Button:
	var dp = _dp()
	var id := String(d["id"])
	var unlocked: bool = dp.is_dungeon_unlocked(id)
	var edge := COL_GOLD.darkened(0.2) if unlocked else Color(0.25, 0.27, 0.32)
	var bg := Color(0.07, 0.08, 0.12) if unlocked else Color(0.05, 0.055, 0.075)
	var hover_edge := COL_GOLD if unlocked else Color(0.42, 0.44, 0.5)

	var b := Button.new()
	b.custom_minimum_size = Vector2(270, 320)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_stylebox_override("normal", _box(bg, edge, 2, 6, 0))
	b.add_theme_stylebox_override("hover", _box(bg.lightened(0.06), hover_edge, 3, 6, 0))
	b.add_theme_stylebox_override("focus", _box(bg.lightened(0.06), hover_edge, 3, 6, 0))
	b.add_theme_stylebox_override("pressed", _box(bg.lightened(0.12), Color.WHITE, 3, 6, 0))
	b.pressed.connect(_on_card_pressed.bind(id))

	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 16)
	b.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)

	var em := Emblem.new()
	em.locked = not unlocked
	em.custom_minimum_size = Vector2(0, 96)
	em.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(em)

	var nm := _label(String(d["name"]), 22, COL_GOLD if unlocked else COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(nm)
	var sub := _label(String(d["subtitle"]), 14, COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(sub)

	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(grow)

	if unlocked:
		v.add_child(_pips(id))
		var top: int = dp.highest_cleared(id)
		var status := "Not yet cleared"
		var sc := COL_MUTED
		if top >= 0:
			status = "Cleared on %s" % dp.get_difficulties()[top]["name"]
			sc = dp.get_difficulties()[top]["color"]
		v.add_child(_label(status, 15, sc, HORIZONTAL_ALIGNMENT_CENTER))
	else:
		v.add_child(_label("LOCKED", 16, COL_BAD, HORIZONTAL_ALIGNMENT_CENTER))
		var why := _label(dp.lock_reason(id), 13, COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(why)
	return b


## Three diamonds, one per difficulty - lit when that difficulty has been cleared.
func _pips(id: String) -> HBoxContainer:
	var dp = _dp()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(0, 22)
	var diffs: Array = dp.get_difficulties()
	for i in range(diffs.size()):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(14, 14)
		pip.pivot_offset = Vector2(7, 7)
		pip.rotation = PI / 4.0
		pip.color = diffs[i]["color"] if dp.is_cleared(id, i) else Color(0.16, 0.18, 0.24)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(pip)
	return row


func _on_card_pressed(id: String) -> void:
	var dp = _dp()
	if not dp.is_dungeon_unlocked(id):
		_board_msg.text = "Locked - " + String(dp.lock_reason(id))
		return
	_sel_dungeon = id
	_show_page(Page.DETAILS)


# ==================================================================================
#  PAGE 3 - QUEST DETAILS
# ==================================================================================
func _refresh_details() -> void:
	var dp = _dp()
	var d: Dictionary = dp.get_dungeon(_sel_dungeon)
	_det_title.text = String(d["name"])
	_det_sub.text = String(d["subtitle"])
	_det_story.text = String(d["story"])
	_clear_children(_det_objectives)
	for o in d["objectives"]:
		var l := _label("•  " + String(o), 16, COL_TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_det_objectives.add_child(l)
	# default to the first difficulty you haven't cleared (or the top one if you've cleared all)
	_sel_diff = 0
	var diffs: Array = dp.get_difficulties()
	for i in range(diffs.size()):
		if dp.is_difficulty_unlocked(_sel_dungeon, i):
			_sel_diff = i
			if not dp.is_cleared(_sel_dungeon, i):
				break
	_refresh_diff_buttons()
	_refresh_diff_panel()


func _refresh_diff_buttons() -> void:
	var dp = _dp()
	var diffs: Array = dp.get_difficulties()
	for i in range(diffs.size()):
		var b := _diff_buttons[i]
		var unlocked: bool = dp.is_difficulty_unlocked(_sel_dungeon, i)
		var cleared: bool = dp.is_cleared(_sel_dungeon, i)
		var status := "LOCKED"
		var col := Color(0.4, 0.42, 0.48)
		if unlocked:
			status = "CLEARED" if cleared else "NOT CLEARED"
			col = COL_GOOD if cleared else COL_TEXT
		b.text = "%s\n%s" % [diffs[i]["name"], status]
		b.disabled = not unlocked
		b.tooltip_text = "" if unlocked else String(dp.difficulty_lock_reason(i))
		b.add_theme_color_override("font_color", col)
		b.add_theme_color_override("font_disabled_color", col)
		b.set_pressed_no_signal(i == _sel_diff)


func _on_diff_pressed(i: int) -> void:
	_sel_diff = i
	_refresh_diff_panel()


func _refresh_diff_panel() -> void:
	var dp = _dp()
	var df: Dictionary = dp.get_difficulties()[_sel_diff]
	var col: Color = df["color"]
	for i in range(_diff_buttons.size()):
		_diff_buttons[i].set_pressed_no_signal(i == _sel_diff)
	_diff_blurb.text = String(df["blurb"])
	_diff_blurb.add_theme_color_override("font_color", col.lerp(Color.WHITE, 0.25))

	_clear_children(_scale_grid)
	_grid_row("Enemy health", _fmt_mult(df["enemy_health"]), float(df["enemy_health"]) > 1.0)
	_grid_row("Enemy damage", _fmt_mult(df["enemy_damage"]), float(df["enemy_damage"]) > 1.0)
	_grid_row("Boss health", _fmt_mult(df["boss_health"]), float(df["boss_health"]) > 1.0)
	var extra_lives := int(df["boss_resurrections"])
	_grid_row("Boss resurrections", "+%d" % extra_lives if extra_lives > 0 else "-", extra_lives > 0)
	_grid_row("Rewards", _fmt_mult(df["reward"]), false, true)

	_clear_children(_reward_box)
	for line in dp.reward_lines(_sel_dungeon, _sel_diff):
		var bonus := String(line).begins_with("First clear")
		_reward_box.add_child(_label(("★ " if false else "•  ") + String(line), 16, COL_GOLD if bonus else COL_TEXT, HORIZONTAL_ALIGNMENT_LEFT))

	var n: int = dp.clears(_sel_dungeon, _sel_diff)
	if n > 0:
		_record_label.text = "Best time %s   -   Cleared %d time%s" % [dp.format_time(dp.best_time(_sel_dungeon, _sel_diff)), n, "" if n == 1 else "s"]
		_record_label.add_theme_color_override("font_color", COL_GOOD)
	else:
		_record_label.text = "Not yet cleared on %s" % df["name"]
		_record_label.add_theme_color_override("font_color", COL_MUTED)
	_btn_accept.text = "Accept Quest  (%s)" % df["name"]


func _grid_row(label: String, value: String, harsh: bool, good: bool = false) -> void:
	var l := _label(label, 16, COL_MUTED, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scale_grid.add_child(l)
	var c := COL_TEXT
	if harsh:
		c = COL_BAD
	elif good:
		c = COL_GOLD
	_scale_grid.add_child(_label(value, 16, c, HORIZONTAL_ALIGNMENT_RIGHT))


func _fmt_mult(v: Variant) -> String:
	var f := float(v)
	return "x%.2f" % f if absf(f - roundf(f)) > 0.001 else "x%d" % int(f)


# ==================================================================================
#  PAGE 4 - PARTY CONFIRMATION
# ==================================================================================
func _refresh_party() -> void:
	var dp = _dp()
	var d: Dictionary = dp.get_dungeon(_sel_dungeon)
	var df: Dictionary = dp.get_difficulties()[_sel_diff]
	_party_title.text = String(d["name"])
	_party_sub.text = "%s difficulty" % df["name"]
	_party_sub.add_theme_color_override("font_color", df["color"])
	_ready_state = [false, false]
	_party_count.text = ""
	_update_ready_visuals()


func _toggle_ready(i: int) -> void:
	if _launching:
		return
	_ready_state[i] = not _ready_state[i]
	_update_ready_visuals()
	_countdown_token += 1
	if _ready_state[0] and _ready_state[1]:
		_run_countdown(_countdown_token)
	else:
		_party_count.text = "Waiting for both players to ready up..." if (_ready_state[0] or _ready_state[1]) else ""


func _update_ready_visuals() -> void:
	for i in range(2):
		var r: bool = _ready_state[i]
		_ready_lbls[i].text = "READY" if r else "WAITING"
		_ready_lbls[i].add_theme_color_override("font_color", COL_GOOD if r else COL_MUTED)
		_ready_btns[i].text = "Cancel Ready" if r else "Ready Up"


func _run_countdown(token: int) -> void:
	for n in range(countdown_seconds, 0, -1):
		_party_count.text = "Descending in %d..." % n
		await get_tree().create_timer(1.0, true).timeout       # true = keeps running while paused
		if token != _countdown_token or not _open:
			return
	_begin_launch()


# ==================================================================================
#  PAGE 5 - DUNGEON LAUNCH
# ==================================================================================
func _scene_for(id: String) -> String:
	var dp = _dp()
	if id == "sealed_sanctum" and sealed_sanctum_scene != "":
		return sealed_sanctum_scene
	return String(dp.get_scene_path(id))


func _begin_launch() -> void:
	var dp = _dp()
	var path := _scene_for(_sel_dungeon)
	if path == "" or not ResourceLoader.exists(path):
		_party_count.text = "Dungeon scene not set - assign it on the QuestMasterUI node."
		_ready_state = [false, false]
		_update_ready_visuals()
		return
	_page = Page.LAUNCH
	_update_stepper()
	_launching = true
	_launch_t = 0.0
	_launch_path = path
	var d: Dictionary = dp.get_dungeon(_sel_dungeon)
	var df: Dictionary = dp.get_difficulties()[_sel_diff]
	_launch_name.text = String(d["name"])
	_launch_diff.text = "%s difficulty" % df["name"]
	_launch_diff.add_theme_color_override("font_color", df["color"])
	_launch_tip.text = String(TIPS.pick_random())
	_launch_bar.value = 0.0
	dp.begin_run(_sel_dungeon, _sel_diff)
	launch_started.emit(_sel_dungeon, _sel_diff)
	_launch_layer.visible = true
	_launch_layer.modulate.a = 0.0
	create_tween().tween_property(_launch_layer, "modulate:a", 1.0, 0.7)
	ResourceLoader.load_threaded_request(path)


func _process(delta: float) -> void:
	if not _launching:
		return
	_launch_t += delta
	var progress: Array = []
	var status := ResourceLoader.load_threaded_get_status(_launch_path, progress)
	var real := float(progress[0]) if progress.size() > 0 else 0.0
	_launch_bar.value = minf(maxf(real, 0.05), _launch_t / min_launch_time)
	if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_launching = false
		_launch_layer.visible = false
		_party_count.text = "Failed to load the dungeon scene."
		_page = Page.PARTY
		_update_stepper()
		_ready_state = [false, false]
		_update_ready_visuals()
		return
	if status == ResourceLoader.THREAD_LOAD_LOADED and _launch_t >= min_launch_time:
		_launching = false
		var packed := ResourceLoader.load_threaded_get(_launch_path) as PackedScene
		_open = false
		if pause_game:
			get_tree().paused = false
		Input.mouse_mode = _prev_mouse
		get_tree().change_scene_to_packed(packed)


# ==================================================================================
#  UI CONSTRUCTION
# ==================================================================================
func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = COL_DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	_frame = PanelContainer.new()
	_frame.anchor_left = 0.07
	_frame.anchor_right = 0.93
	_frame.anchor_top = 0.06
	_frame.anchor_bottom = 0.94
	_frame.offset_left = 0
	_frame.offset_right = 0
	_frame.offset_top = 0
	_frame.offset_bottom = 0
	_frame.add_theme_stylebox_override("panel", _box(COL_PANEL, COL_BRONZE, 3, 8, 26))
	_root.add_child(_frame)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	_frame.add_child(outer)

	# stepper
	var step_row := HBoxContainer.new()
	step_row.alignment = BoxContainer.ALIGNMENT_CENTER
	step_row.add_theme_constant_override("separation", 10)
	outer.add_child(step_row)
	for i in range(STEP_NAMES.size()):
		if i > 0:
			step_row.add_child(_label("-", 15, COL_BRONZE_DIM, HORIZONTAL_ALIGNMENT_CENTER))
		var l := _label("%d  %s" % [i + 1, STEP_NAMES[i]], 15, COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		step_row.add_child(l)
		_stepper.append(l)
	outer.add_child(_divider())

	_page_holder = Control.new()
	_page_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(_page_holder)
	_pages = [_build_dialogue(), _build_board(), _build_details(), _build_party(), _new_page()]
	for p in _pages:
		_page_holder.add_child(p)

	outer.add_child(_divider())
	outer.add_child(_label("Arrows / Stick: Navigate     Enter / A: Select     Esc / B: Back", 13, COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER))

	_build_launch_layer()


func _new_page() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.visible = false
	return c


# ---- page 1
func _build_dialogue() -> Control:
	var page := _new_page()
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.add_theme_constant_override("separation", 30)
	page.add_child(hb)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _box(Color(0.03, 0.04, 0.07), COL_BRONZE, 2, 6, 6))
	hb.add_child(frame)
	var portrait := Portrait.new()
	portrait.custom_minimum_size = Vector2(230, 300)
	frame.add_child(portrait)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 12)
	hb.add_child(right)
	_dlg_name = _label("", 26, COL_GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	right.add_child(_dlg_name)
	right.add_child(_divider())
	_dlg_text = _label("", 21, COL_TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_dlg_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dlg_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_dlg_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_dlg_text)
	_dlg_choices = VBoxContainer.new()
	_dlg_choices.add_theme_constant_override("separation", 8)
	right.add_child(_dlg_choices)
	return page


# ---- page 2
func _build_board() -> Control:
	var page := _new_page()
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 10)
	page.add_child(vb)
	vb.add_child(_label("DUNGEON BOARD", 30, COL_GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label("Choose a dungeon. Sealed doors open as your legend grows.", 16, COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	_board_cards = HBoxContainer.new()
	_board_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	_board_cards.add_theme_constant_override("separation", 24)
	_board_cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_board_cards)
	_board_msg = _label("", 16, COL_CYAN, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_board_msg)
	var back := _button("Back", "ghost")
	back.custom_minimum_size = Vector2(180, 44)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_back)
	vb.add_child(back)
	return page


# ---- page 3
func _build_details() -> Control:
	var page := _new_page()
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 8)
	page.add_child(vb)
	_det_title = _label("", 32, COL_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_det_title)
	_det_sub = _label("", 16, COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_det_sub)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	var cols := HBoxContainer.new()
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 40)
	scroll.add_child(cols)

	# left: story + objectives
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	cols.add_child(left)
	left.add_child(_section("THE TALE"))
	_det_story = _label("", 17, COL_TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_det_story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_det_story)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 8)
	left.add_child(sp)
	left.add_child(_section("OBJECTIVES"))
	_det_objectives = VBoxContainer.new()
	_det_objectives.add_theme_constant_override("separation", 5)
	left.add_child(_det_objectives)

	# right: difficulty, scaling, rewards
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	cols.add_child(right)
	right.add_child(_section("DIFFICULTY"))
	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 8)
	right.add_child(drow)
	var diffs: Array = _dp().get_difficulties() if _dp() else []
	for i in range(3):
		var b := _button("", "normal")
		b.toggle_mode = true
		b.button_group = _diff_group
		b.custom_minimum_size = Vector2(0, 60)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_on_diff_pressed.bind(i))
		drow.add_child(b)
		_diff_buttons.append(b)
	_diff_blurb = _label("", 15, COL_MUTED, HORIZONTAL_ALIGNMENT_LEFT)
	_diff_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_diff_blurb)
	right.add_child(_section("SCALING"))
	_scale_grid = GridContainer.new()
	_scale_grid.columns = 2
	_scale_grid.add_theme_constant_override("h_separation", 20)
	_scale_grid.add_theme_constant_override("v_separation", 4)
	right.add_child(_scale_grid)
	right.add_child(_section("REWARDS"))
	_reward_box = VBoxContainer.new()
	_reward_box.add_theme_constant_override("separation", 3)
	right.add_child(_reward_box)
	_record_label = _label("", 15, COL_MUTED, HORIZONTAL_ALIGNMENT_LEFT)
	right.add_child(_record_label)

	# bottom buttons
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	vb.add_child(row)
	var back := _button("Back", "ghost")
	back.custom_minimum_size = Vector2(180, 52)
	back.pressed.connect(_back)
	row.add_child(back)
	var grow := Control.new()
	grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(grow)
	_btn_accept = _button("Accept Quest", "primary")
	_btn_accept.custom_minimum_size = Vector2(320, 52)
	_btn_accept.pressed.connect(func(): _show_page(Page.PARTY))
	row.add_child(_btn_accept)
	return page


# ---- page 4
func _build_party() -> Control:
	var page := _new_page()
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 12)
	page.add_child(vb)
	vb.add_child(_label("PARTY CONFIRMATION", 30, COL_GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	_party_title = _label("", 24, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_party_title)
	_party_sub = _label("", 18, COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_party_sub)

	var cards := HBoxContainer.new()
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 40)
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(cards)
	for i in range(2):
		var pc := PanelContainer.new()
		pc.custom_minimum_size = Vector2(300, 0)
		pc.add_theme_stylebox_override("panel", _box(Color(0.07, 0.08, 0.12), COL_BRONZE_DIM, 2, 6, 20))
		cards.add_child(pc)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 14)
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		pc.add_child(cv)
		cv.add_child(_label("PLAYER %d" % (i + 1), 24, COL_GOLD, HORIZONTAL_ALIGNMENT_CENTER))
		var st := _label("WAITING", 34, COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		cv.add_child(st)
		_ready_lbls.append(st)
		var b := _button("Ready Up", "primary")
		b.custom_minimum_size = Vector2(0, 54)
		b.pressed.connect(_toggle_ready.bind(i))
		cv.add_child(b)
		_ready_btns.append(b)

	_party_count = _label("", 22, COL_CYAN, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_party_count)
	var back := _button("Back", "ghost")
	back.custom_minimum_size = Vector2(180, 44)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_back)
	vb.add_child(back)
	return page


# ---- page 5 (full-screen overlay)
func _build_launch_layer() -> void:
	_launch_layer = Control.new()
	_launch_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_launch_layer.visible = false
	_root.add_child(_launch_layer)
	var black := ColorRect.new()
	black.color = Color(0.01, 0.015, 0.025, 1.0)
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_STOP
	_launch_layer.add_child(black)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_launch_layer.add_child(center)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(620, 0)
	vb.add_theme_constant_override("separation", 14)
	center.add_child(vb)
	vb.add_child(_label("ENTERING", 18, COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	_launch_name = _label("", 52, COL_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_launch_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_launch_name)
	_launch_diff = _label("", 24, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_launch_diff)
	vb.add_child(_divider())
	_launch_tip = _label("", 17, COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_launch_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_launch_tip)
	_launch_bar = ProgressBar.new()
	_launch_bar.show_percentage = false
	_launch_bar.min_value = 0.0
	_launch_bar.max_value = 1.0
	_launch_bar.step = 0.001
	_launch_bar.custom_minimum_size = Vector2(0, 10)
	_launch_bar.add_theme_stylebox_override("background", _box(Color(0.04, 0.05, 0.08), COL_BRONZE_DIM, 2, 3, 0))
	_launch_bar.add_theme_stylebox_override("fill", _box(COL_GOLD, Color(0, 0, 0, 0), 0, 2, 0))
	vb.add_child(_launch_bar)


# ------------------------------------------------------------------ small helpers
func _label(text: String, size: int, color: Color, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _section(text: String) -> Label:
	return _label(text, 15, COL_BRONZE.lightened(0.25), HORIZONTAL_ALIGNMENT_LEFT)


func _divider() -> ColorRect:
	var d := ColorRect.new()
	d.color = COL_BRONZE_DIM
	d.custom_minimum_size = Vector2(0, 2)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return d


func _clear_children(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


func _button(text: String, kind: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 46)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", 19)
	var bg := Color(0.07, 0.09, 0.13)
	var bg_h := Color(0.1, 0.14, 0.2)
	var edge := COL_BRONZE_DIM
	var edge_h := COL_CYAN
	var font := COL_TEXT
	if kind == "primary":
		bg = Color(0.09, 0.08, 0.06)
		bg_h = Color(0.16, 0.13, 0.07)
		edge = COL_GOLD.darkened(0.2)
		edge_h = COL_GOLD
		font = COL_GOLD
	elif kind == "ghost":
		bg = Color(0.05, 0.06, 0.09)
		edge = Color(0.25, 0.22, 0.16)
		font = COL_MUTED
	b.add_theme_stylebox_override("normal", _box(bg, edge, 2, 4, 10))
	b.add_theme_stylebox_override("hover", _box(bg_h, edge_h, 2, 4, 10))
	b.add_theme_stylebox_override("focus", _box(bg_h, edge_h, 2, 4, 10))
	b.add_theme_stylebox_override("pressed", _box(Color(0.05, 0.2, 0.3), Color.WHITE, 2, 4, 10))
	b.add_theme_stylebox_override("disabled", _box(Color(0.05, 0.06, 0.09), Color(0.2, 0.17, 0.12), 2, 4, 10))
	b.add_theme_color_override("font_color", font)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.4, 0.42, 0.48))
	return b


func _box(bg: Color, border: Color, border_w: int, radius: int, margin: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin
	s.content_margin_bottom = margin
	return s


# ==================================================================================
#  DRAWN WIDGETS (no art assets needed)
# ==================================================================================
class Portrait extends Control:
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var s := size
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.03, 0.04, 0.07))
		draw_circle(Vector2(s.x * 0.5, s.y * 0.46), s.x * 0.42, Color(0.1, 0.2, 0.3, 0.25))
		draw_colored_polygon(PackedVector2Array([
			Vector2(s.x * 0.12, s.y), Vector2(s.x * 0.3, s.y * 0.55),
			Vector2(s.x * 0.7, s.y * 0.55), Vector2(s.x * 0.88, s.y)]), Color(0.07, 0.09, 0.14))
		draw_colored_polygon(PackedVector2Array([
			Vector2(s.x * 0.27, s.y * 0.64), Vector2(s.x * 0.5, s.y * 0.12),
			Vector2(s.x * 0.73, s.y * 0.64)]), Color(0.09, 0.11, 0.17))
		draw_circle(Vector2(s.x * 0.5, s.y * 0.4), s.x * 0.13, Color(0.01, 0.01, 0.02))
		var glow := 0.65 + 0.35 * sin(_t * 2.0)
		var eye := Color(1.0, 0.82, 0.4, glow)
		draw_circle(Vector2(s.x * 0.455, s.y * 0.4), 4.0, eye)
		draw_circle(Vector2(s.x * 0.545, s.y * 0.4), 4.0, eye)
		draw_line(Vector2(s.x * 0.5, s.y * 0.62), Vector2(s.x * 0.5, s.y), Color(0.62, 0.42, 0.18), 3.0)
		draw_line(Vector2(s.x * 0.86, s.y * 0.3), Vector2(s.x * 0.86, s.y * 0.95), Color(0.62, 0.42, 0.18), 4.0)
		draw_circle(Vector2(s.x * 0.86, s.y * 0.27), 9.0, Color(0.4, 0.8, 1.0, glow))


class Emblem extends Control:
	var locked := false

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.42
		if locked:
			var col := Color(0.35, 0.37, 0.42)
			draw_arc(c, r, 0.0, TAU, 6, col, 3.0)
			draw_rect(Rect2(c + Vector2(-16, -2), Vector2(32, 26)), col)
			draw_arc(c + Vector2(0, -2), 11.0, PI, TAU, 14, col, 4.0)
			draw_circle(c + Vector2(0, 10), 3.5, Color(0.05, 0.055, 0.075))
		else:
			var col := Color(1.0, 0.82, 0.4)
			draw_arc(c, r, 0.0, TAU, 6, col.darkened(0.2), 3.0)
			draw_arc(c, r * 0.72, 0.0, TAU, 6, col.darkened(0.5), 2.0)
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, -r * 0.5), c + Vector2(r * 0.5, 0),
				c + Vector2(0, r * 0.5), c + Vector2(-r * 0.5, 0)]), col)
			draw_circle(c, r * 0.14, Color(0.07, 0.08, 0.12))
