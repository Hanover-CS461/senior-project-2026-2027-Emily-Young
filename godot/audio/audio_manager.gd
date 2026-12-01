extends Node
## Central audio playback for music, ambience, world SFX, and UI feedback.

const AUDIO_ROOT := "res://audio/"
const MUSIC_BUS := "Music"
const SFX_BUS := "SFX"

const NON_LOOPING_OGG := {
	"music/music_victory.ogg": true,
	"music/music_game_over.ogg": true,
}

var _enabled: bool = true
var _streams: Dictionary = {}
var _music_player: AudioStreamPlayer
var _ambience_player: AudioStreamPlayer
var _current_music := ""
var _current_ambience := ""
var _last_slider_tick := -1000


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_enabled = DisplayServer.get_name() != "headless"

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.bus = MUSIC_BUS
	add_child(_music_player)

	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.name = "AmbiencePlayer"
	_ambience_player.bus = MUSIC_BUS
	add_child(_ambience_player)

	get_tree().node_added.connect(_attach_node)
	_attach_tree(get_tree().root)


# ============================================================
# MUSIC AND AMBIENCE
# ============================================================


func play_music(track: String, volume_db: float = -6.0) -> void:
	if not _enabled or not is_inside_tree() or _music_player == null:
		return

	if _current_music == track and _music_player.playing:
		return

	var stream := _get_stream(track)

	if stream == null:
		return

	_current_music = track
	_music_player.stream = stream
	_music_player.volume_db = volume_db
	_music_player.play()


func stop_music() -> void:
	_current_music = ""
	_music_player.stop()


func play_ambience(track: String, volume_db: float = -12.0) -> void:
	if not _enabled or not is_inside_tree() or _ambience_player == null:
		return

	if _current_ambience == track and _ambience_player.playing:
		return

	var stream := _get_stream(track)

	if stream == null:
		return

	_current_ambience = track
	_ambience_player.stream = stream
	_ambience_player.volume_db = volume_db
	_ambience_player.play()


func stop_ambience() -> void:
	_current_ambience = ""
	_ambience_player.stop()


# ============================================================
# ONE-SHOT SFX
# ============================================================


func play_sfx(sound: String, pitch_variation: float = 0.04, volume_db: float = -4.0) -> void:
	if not _enabled or not is_inside_tree():
		return

	var stream := _get_stream(sound)

	if stream == null:
		return

	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = SFX_BUS
	player.pitch_scale = randf_range(1.0 - pitch_variation, 1.0 + pitch_variation)
	player.volume_db = volume_db
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


func play_sfx_3d(
	sound: String, position: Vector3, pitch_variation: float = 0.05, volume_db: float = -4.0
) -> void:
	if not _enabled or not is_inside_tree():
		return

	var stream := _get_stream(sound)

	if stream == null:
		return

	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = SFX_BUS
	player.pitch_scale = randf_range(1.0 - pitch_variation, 1.0 + pitch_variation)
	player.volume_db = volume_db
	player.unit_size = 10.0
	player.max_distance = 60.0

	var tree := get_tree()

	if tree == null:
		return

	var host: Node = tree.current_scene

	if host == null:
		host = tree.root

	host.add_child(player)
	player.global_position = position
	player.finished.connect(player.queue_free)
	player.play()


func create_loop_3d(
	sound: String,
	parent: Node3D,
	loop_name: String,
	unit_size: float = 10.0,
	max_distance: float = 40.0
) -> AudioStreamPlayer3D:
	if not is_instance_valid(parent):
		return null

	var stream := _get_stream(sound)

	if stream == null:
		return null

	var player := AudioStreamPlayer3D.new()
	player.name = loop_name
	player.stream = stream
	player.bus = SFX_BUS
	player.unit_size = unit_size
	player.max_distance = max_distance
	parent.add_child(player)
	return player


func create_loop_2d(sound: String, parent: Node, loop_name: String) -> AudioStreamPlayer:
	if not is_instance_valid(parent):
		return null

	var stream := _get_stream(sound)

	if stream == null:
		return null

	var player := AudioStreamPlayer.new()
	player.name = loop_name
	player.stream = stream
	player.bus = SFX_BUS
	parent.add_child(player)
	return player


# ============================================================
# STREAM LOADING
# ============================================================


func _get_stream(sound: String) -> AudioStream:
	if _streams.has(sound):
		return _streams[sound]

	var path := AUDIO_ROOT + sound
	var stream := load(path) as AudioStream

	if stream == null:
		push_warning("AudioManager: could not load " + path)
		return null

	if stream is AudioStreamOggVorbis:
		var ogg := stream as AudioStreamOggVorbis
		ogg.loop = not NON_LOOPING_OGG.has(sound)
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_DISABLED

	_streams[sound] = stream
	return stream


# ============================================================
# AUTOMATIC UI SOUNDS
# ============================================================


func _attach_tree(node: Node) -> void:
	_attach_node(node)

	for child in node.get_children():
		_attach_tree(child)


func _attach_node(node: Node) -> void:
	if node is Button:
		var button := node as Button

		if not button.mouse_entered.is_connected(_on_ui_hover):
			button.mouse_entered.connect(_on_ui_hover.bind(button))

		if not button.focus_entered.is_connected(_on_ui_hover):
			button.focus_entered.connect(_on_ui_hover.bind(button))

		if not button.pressed.is_connected(_on_ui_click):
			button.pressed.connect(_on_ui_click)

		if button is CheckButton:
			var check := button as CheckButton

			if not check.toggled.is_connected(_on_ui_toggle):
				check.toggled.connect(_on_ui_toggle)

	elif node is HSlider:
		var slider := node as HSlider

		if not slider.value_changed.is_connected(_on_ui_slider):
			slider.value_changed.connect(_on_ui_slider)


func _on_ui_hover(button: Button) -> void:
	if not is_instance_valid(button):
		return

	var now := Time.get_ticks_msec()

	if now - int(button.get_meta("_last_hover_ms", -1000)) < 50:
		return

	button.set_meta("_last_hover_ms", now)
	play_sfx("ui/ui_hover.wav", 0.04, -10.0)


func _on_ui_click() -> void:
	play_sfx("ui/ui_click.wav", 0.04, -7.0)


func _on_ui_toggle(enabled: bool) -> void:
	play_sfx("ui/ui_toggle_on.wav" if enabled else "ui/ui_toggle_off.wav", 0.03, -6.0)


func _on_ui_slider(_value: float) -> void:
	var now := Time.get_ticks_msec()

	if now - _last_slider_tick < 40:
		return

	_last_slider_tick = now
	play_sfx("ui/ui_slider_tick.wav", 0.12, -12.0)
