extends Node3D
## Ossuarch Veyl, the Hollow Magister: final boss AI, ward and phase combat,
## summons, downed/phylactery flow, resurrections, and room presentation.

const BossBarScript := preload("res://enemies/boss_bar.gd")
const PhylacteryScript := preload("res://enemies/soul_phylactery.gd")

signal fight_started
signal phase_changed(phase: int)
signal ward_broken
signal downed(resurrections_left: int)
signal resurrected(resurrections_left: int)
signal defeated
signal died(boss: Node3D)

enum State { DORMANT, INTRO, FIGHTING, TRANSITION, DOWNED, DEAD }
enum Kind { MINION, WARRIOR, ROGUE }

const ASPECT_COLORS := [Color(1.0, 0.72, 0.3), Color(1.0, 0.36, 0.1), Color(0.45, 0.82, 1.0)]

const ASPECT_PYLONS := ["Pylon_Seal", "Pylon_Fire", "Pylon_Ice"]

const ASPECT_TITLES := ["ASPECT OF THE SEAL", "ASPECT OF CINDERS", "ASPECT OF FROST"]

const PHASE_BANNERS := ["", "THE RITE OF BONE", "THE DEAD ANSWER"]

# ============================================================
# SCENES
# ============================================================

@export_group("Wired scenes")
@export var minion_scene: PackedScene
@export var warrior_scene: PackedScene
@export var rogue_scene: PackedScene
@export var bolt_scene: PackedScene
@export var use_bolt_scene := false

# ============================================================
# IDENTITY
# ============================================================

@export_group("Identity")
@export var boss_name := "OSSUARCH VEYL"
@export var boss_epithet := "The Hollow Magister"

# ============================================================
# HEALTH AND WARD
# ============================================================

@export_group("Health & Ward")
@export var max_health := 500.0
@export var ward_max := 160.0
@export_range(0.0, 1.0) var ward_leak := 0.15
@export var phase_thresholds: Array[float] = [0.66, 0.33]
@export var vulnerable_time := 6.0
@export var vulnerable_multiplier := 1.5
@export_range(0.0, 1.0) var ward_return_fraction := 0.6
@export var ward_regen_delay := 3.0
@export var ward_regen_base := 3.0
@export var ward_regen_per_add := 7.0

# ============================================================
# RESURRECTION
# ============================================================

@export_group("Resurrection")
@export var resurrections := 2
@export_range(0.1, 1.0) var revive_health_fraction := 0.6
@export var reassemble_time := 28.0
@export var phylactery_health := 90.0
@export var phylactery_pulse_interval := 7.0
@export var downed_summon_interval := 8.0

# ============================================================
# ATTACKS
# ============================================================

@export_group("Attacks")
@export var bolt_damage := 8.0
@export var bolt_speed := 4.5
@export var volley_count := 3
@export var volley_spread_deg := 14.0
@export var nova_bolts := 14
@export var rain_count := 4
@export var rain_radius := 0.9
@export var rain_delay := 1.2
@export var rain_damage := 14.0
@export var attack_gap_min := 1.4
@export var attack_gap_max := 2.6
@export var intro_time := 3.0

# ============================================================
# ADDS
# ============================================================

@export_group("Adds")
@export var max_adds := 7
@export var summon_interval := 14.0
@export var minion_scale := 1.0
@export var warrior_scale := 0.416
@export var rogue_scale := 0.4
@export var adds_fight_radius := 6.0

# ============================================================
# MOVEMENT
# ============================================================

@export_group("Movement")
@export var move_speed := 1.3
@export var preferred_distance := 3.0
@export var hover_bob := 0.05

# ============================================================
# ANIMATIONS
# ============================================================

@export_group("Animations")
@export var animation_player_path: NodePath = ^"AnimationPlayer"

@export var anim_idle := "Idle"
@export var anim_idle_combat := "Idle_Combat"
@export var anim_walk := "Walking_A"
@export var anim_walk_back := "Walking_Backwards"

@export var anim_summon := "Spellcast_Summon"
@export var anim_cast := "Spellcast_Shoot"

@export var anim_hit := "Hit_A"
@export var anim_death := "Death_A"
@export var anim_death_pose := "Death_A_Pose"

@export var anim_spawn := "Spawn_Ground_Skeletons"

@export
var anim_awaken_options: Array[String] = ["Skeletons_Awaken_Floor_Long", "Spawn_Ground_Skeletons"]

@export var use_combat_idle := true
@export var animation_blend_time := 0.15
@export var hit_seek_time := 0.05

var animation_player: AnimationPlayer
var current_animation := ""
var resolved_animations: Dictionary = {}
var _is_hit_animating := false
var _awakening_animating := false

var _death_sequence_running := false
var _boss_original_scale := Vector3.ONE
var _boss_original_rotation := Vector3.ZERO

# ============================================================
# SANCTUM ROOM
# ============================================================

@export_group("Sanctum room")
@export var boss_room_path: NodePath = ^"../Virelune_BossRoom_SealedSanctum2"
@export var close_portcullis_on_start := true
@export var aggro_range := 6.0

# ============================================================
# COMPATIBILITY
# ============================================================

@export_group("Compatibility")
@export var player_groups: Array[StringName] = [&"player1", &"player2"]

@export var player_damage_methods: Array[StringName] = [
	&"take_damage", &"damage", &"apply_damage", &"hurt", &"hit", &"receive_damage"
]

@export var facing_offset_degrees := 180.0
@export var reset_on_checkpoint_respawn := true

# ============================================================
# RUNTIME STATE
# ============================================================

var health := 0.0
var ward := 0.0

var hp: float:
	get:
		return health
	set(value):
		health = value

var max_hp: float:
	get:
		return max_health
	set(value):
		max_health = value

var _state := State.DORMANT
var is_dead: bool:
	get:
		return _state == State.DEAD
var _phase := 1
var _lives_left := 0
var _lives_used := 0

var _loop_token := 0
var _spawn_generation := 0

var _since_hit := 99.0
var _vulnerable_t := 0.0
var _summon_cd := 6.0

var _strafe_sign := 1.0
var _strafe_t := 3.0

var _reassemble_t := 0.0
var _pulse_t := 0.0
var _downed_summon_t := 3.0

var _pending_spawns := 0
var _blinking := false
var _warned_damage_api := false

var _start_xform := Transform3D.IDENTITY
var _base_y := 0.0
var _arena_center := Vector3.ZERO
var _arena_radius := 5.0

var _bar = null
var _phylactery = null
var _bone_pile: Node3D = null

var _aura: OmniLight3D
var _rune_ring: MeshInstance3D

var _adds: Array = []
var _fx_nodes: Array = []

var _collision_backup: Dictionary = {}
var _method_cache := {}

# ============================================================
# ROOM NODES
# ============================================================

var _room: Node3D
var _core_mesh: MeshInstance3D
var _core_mat: BaseMaterial3D
var _core_light: OmniLight3D

var _core_base := 1.2
var _core_light_base := 1.0
var _core_target := 1.2
var _core_cur := 1.2

var _rings: Array[Node3D] = []
var _ring_speed := 0.4

var _portcullis: Node3D
var _portcullis_open_y := 5.4
var _portcullis_closed_y := 0.0

var _boss_marker: Node3D
var _add_markers: Array[Node3D] = []
var _pylons := {}

# ==================================================================================
# SETUP
# ==================================================================================


func _ready() -> void:
	_start_xform = global_transform
	_boss_original_scale = scale
	_boss_original_rotation = rotation
	_base_y = global_position.y

	_lives_left = resurrections
	health = max_health
	ward = ward_max

	add_to_group("boss")

	_find_animation_player()
	_resolve_animations()

	if animation_player != null:
		if not animation_player.animation_finished.is_connected(_animation_finished):
			animation_player.animation_finished.connect(_animation_finished)

	_find_room()
	_build_aura()

	var area := get_node_or_null("FightArea") as Area3D

	if area:
		if not area.body_entered.is_connected(_on_fight_area_body_entered):
			area.body_entered.connect(_on_fight_area_body_entered)

	var cm := get_node_or_null("/root/CheckpointManager")

	if cm and cm.has_signal("player_respawned"):
		if not cm.player_respawned.is_connected(_on_player_respawned):
			cm.player_respawned.connect(_on_player_respawned)

	_room_idle()
	_play_idle()

	print("Ossuarch Veyl initialized.")
	print("AnimationPlayer: ", animation_player)


func _exit_tree() -> void:
	_cleanup_fx()

	if _bar != null and is_instance_valid(_bar):
		_bar.queue_free()


# ==================================================================================
# ANIMATION SYSTEM
# ==================================================================================


func _find_animation_player() -> void:
	animation_player = get_node_or_null(animation_player_path) as AnimationPlayer

	if animation_player == null:
		animation_player = find_child("AnimationPlayer", true, false) as AnimationPlayer

	if animation_player == null:
		push_warning("Ossuarch Veyl: AnimationPlayer not found. Check the animation_player_path.")
	else:
		print("Veyl AnimationPlayer found: ", animation_player.get_path())


func _normalize_animation_name(animation_name: String) -> String:
	var result := animation_name.to_lower()
	result = result.replace("_", "")
	result = result.replace("-", "")
	result = result.replace(" ", "")
	return result


func _resolve_animation_name(requested_name: String) -> String:
	if animation_player == null:
		return ""

	if requested_name == "":
		return ""

	if resolved_animations.has(requested_name):
		return str(resolved_animations[requested_name])

	var animations := animation_player.get_animation_list()
	var wanted := _normalize_animation_name(requested_name)

	for available in animations:
		if available == requested_name:
			resolved_animations[requested_name] = available
			return available

	for available in animations:
		var short_name := String(available)

		if short_name.contains("/"):
			short_name = short_name.get_slice("/", short_name.get_slice_count("/") - 1)

		if _normalize_animation_name(short_name) == wanted:
			resolved_animations[requested_name] = available
			return available

	for available in animations:
		var short_name := String(available)

		if short_name.ends_with(requested_name):
			resolved_animations[requested_name] = available
			return available

	resolved_animations[requested_name] = ""
	return ""


func _has_animation(animation_name: String) -> bool:
	return _resolve_animation_name(animation_name) != ""


func _play_animation(animation_name: String, force: bool = false) -> void:
	if animation_player == null:
		return

	var resolved := _resolve_animation_name(animation_name)

	if resolved == "":
		return

	if not force and current_animation == resolved and animation_player.is_playing():
		return

	animation_player.play(resolved, animation_blend_time)
	current_animation = resolved


func _play_idle() -> void:
	if use_combat_idle and _has_animation(anim_idle_combat):
		_play_animation(anim_idle_combat)
	else:
		_play_animation(anim_idle)


func _play_walk() -> void:
	_play_animation(anim_walk)


func _play_walk_back() -> void:
	if _has_animation(anim_walk_back):
		_play_animation(anim_walk_back)
	else:
		_play_animation(anim_walk)


func _play_cast() -> void:
	if _has_animation(anim_cast):
		_play_animation(anim_cast)
	else:
		_play_idle()


func _play_summon() -> void:
	if _has_animation(anim_summon):
		_play_animation(anim_summon)
	else:
		_play_cast()


func _play_hit() -> void:
	if not _has_animation(anim_hit):
		return

	_is_hit_animating = true
	_play_animation(anim_hit, true)
	animation_player.seek(hit_seek_time, true)


func _play_death() -> void:
	if _has_animation(anim_death):
		_play_animation(anim_death, true)
	else:
		_play_animation(anim_death_pose, true)


func _play_boss_death_sequence() -> void:
	_is_hit_animating = false
	_awakening_animating = false

	var death_animation := ""

	if _has_animation(anim_death):
		death_animation = anim_death
	elif _has_animation(anim_death_pose):
		death_animation = anim_death_pose

	if death_animation != "":
		print("Veyl: Playing death animation: ", death_animation)

		_play_animation(death_animation, true)

		var duration := _animation_length(death_animation)

		if duration > 0.05:
			await _wait(duration)
		else:
			await _wait(1.0)

		return

	print("Veyl: No death animation found. Using scripted collapse.")

	var target_rotation := rotation + Vector3(0.0, 0.0, deg_to_rad(78.0))
	var target_scale := Vector3(scale.x, maxf(0.08, scale.y * 0.12), scale.z)

	var collapse_tween := create_tween()
	collapse_tween.set_parallel(true)

	(
		collapse_tween
		. tween_property(self, "rotation", target_rotation, 1.1)
		. set_trans(Tween.TRANS_SINE)
		. set_ease(Tween.EASE_IN)
	)

	(
		collapse_tween
		. tween_property(self, "scale", target_scale, 1.1)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_IN)
	)

	await collapse_tween.finished


func _restore_boss_visual_pose() -> void:
	scale = _boss_original_scale
	rotation = _boss_original_rotation

	_is_hit_animating = false
	_awakening_animating = false
	_death_sequence_running = false

	if animation_player == null:
		return

	animation_player.stop()
	current_animation = ""

	if use_combat_idle and _has_animation(anim_idle_combat):
		_play_animation(anim_idle_combat, true)
	elif _has_animation(anim_idle):
		_play_animation(anim_idle, true)

	if animation_player.is_playing():
		animation_player.seek(0.0, true)


func _play_awaken() -> void:
	if animation_player == null:
		return

	for candidate in anim_awaken_options:
		if _has_animation(candidate):
			_awakening_animating = true
			_play_animation(candidate, true)
			return

	_awakening_animating = false
	_play_idle()


func _animation_finished(_finished_animation: StringName = &"") -> void:
	if animation_player == null:
		return

	var finished := animation_player.current_animation

	if finished == current_animation:
		if _is_hit_animating:
			_is_hit_animating = false
			_play_idle()

		if _awakening_animating:
			_awakening_animating = false
			_play_idle()


func _resolve_animations() -> void:
	if animation_player == null:
		return

	var wanted := [
		anim_idle,
		anim_idle_combat,
		anim_walk,
		anim_walk_back,
		anim_summon,
		anim_cast,
		anim_hit,
		anim_death,
		anim_death_pose,
		anim_spawn
	]

	wanted.append_array(anim_awaken_options)

	for anim in wanted:
		var resolved := _resolve_animation_name(anim)

		if resolved == "":
			print("Missing animation: ", anim)
		else:
			print("Found animation: ", anim, " -> ", resolved)

	print("Available animation clips:")

	for available in animation_player.get_animation_list():
		print("  ", available)

	print("=====================================")


func _animation_length(animation_name: String) -> float:
	if animation_player == null:
		return 0.0

	var resolved := _resolve_animation_name(animation_name)

	if resolved == "":
		return 0.0

	return animation_player.get_animation(resolved).length


# ==================================================================================
# ROOM SETUP
# ==================================================================================


func _find_room() -> void:
	_room = get_node_or_null(boss_room_path) as Node3D

	if _room == null and get_parent():
		for c in get_parent().get_children():
			if c is Node3D and String(c.name).begins_with("Virelune_BossRoom"):
				_room = c
				break

	if _room == null:
		_arena_center = global_position
		_arena_radius = 5.0
		return

	_arena_center = _room.global_position

	var s := _room.global_transform.basis.get_scale().x
	var playable := 14.2

	if _room.has_meta("extras"):
		var ex = _room.get_meta("extras")

		if ex is Dictionary and ex.has("playable_radius"):
			playable = float(ex["playable_radius"])

	_arena_radius = playable * s * 0.85

	_core_mesh = _room.find_child("Boss_Core", true, false) as MeshInstance3D

	if _core_mesh:
		var src := _core_mesh.get_active_material(0) as BaseMaterial3D

		if src:
			_core_mat = src.duplicate() as BaseMaterial3D
			_core_mesh.material_override = _core_mat
			_core_base = _core_mat.emission_energy_multiplier
			_core_target = _core_base
			_core_cur = _core_base

	_core_light = _room.find_child("Boss_Core_Light", true, false) as OmniLight3D

	if _core_light:
		_core_light_base = _core_light.light_energy

	for n in ["Boss_Ring_Outer", "Boss_Ring_Middle", "Boss_Ring_Inner"]:
		var r := _room.find_child(n, true, false) as Node3D

		if r:
			_rings.append(r)

	_portcullis = _room.find_child("Entrance_Portcullis", true, false) as Node3D

	if _portcullis and _portcullis.has_meta("extras"):
		var pe = _portcullis.get_meta("extras")

		if pe is Dictionary:
			_portcullis_open_y = float(pe.get("open_y", 5.4))
			_portcullis_closed_y = float(pe.get("closed_y", 0.0))

	_boss_marker = _room.find_child("Boss_Spawn", true, false) as Node3D

	for i in range(1, 7):
		var m := _room.find_child("Add_Spawn_%d" % i, true, false) as Node3D

		if m:
			_add_markers.append(m)

	for pn in ASPECT_PYLONS:
		var crystal := _room.find_child(pn + "_Crystal", true, false) as MeshInstance3D
		var light := _room.find_child(pn + "_Light", true, false) as OmniLight3D

		var entry := {"mat": null, "base": 1.0, "light": light, "lbase": 1.0}

		if crystal:
			var cs := crystal.get_active_material(0) as BaseMaterial3D

			if cs:
				var dup := cs.duplicate() as BaseMaterial3D
				crystal.material_override = dup
				entry["mat"] = dup
				entry["base"] = dup.emission_energy_multiplier

		if light:
			entry["lbase"] = light.light_energy

		_pylons[pn] = entry


func _build_aura() -> void:
	_aura = OmniLight3D.new()
	_aura.light_color = ASPECT_COLORS[0]
	_aura.light_energy = 0.0
	_aura.omni_range = 4.0
	_aura.position = Vector3(0, 0.8, 0)
	add_child(_aura)

	_rune_ring = MeshInstance3D.new()

	var cm := CylinderMesh.new()
	cm.top_radius = 0.9
	cm.bottom_radius = 0.9
	cm.height = 0.02
	cm.radial_segments = 6
	cm.rings = 1

	_rune_ring.mesh = cm
	_rune_ring.material_override = _glow_mat(ASPECT_COLORS[0], 2.0, 0.0)
	_rune_ring.position = Vector3(0, 0.03, 0)
	add_child(_rune_ring)


# ==================================================================================
# DAMAGE API
# ==================================================================================


func take_damage(amount: float = 1.0) -> void:
	var dmg := amount

	if dmg <= 0.0:
		return

	if _state == State.DORMANT:
		begin_fight()
		return

	if _state != State.FIGHTING:
		return

	_since_hit = 0.0

	if _vulnerable_t > 0.0:
		health -= dmg * vulnerable_multiplier
	elif ward > 0.0:
		ward -= dmg
		health -= dmg * ward_leak

		if ward <= 0.0:
			_break_ward()
	else:
		health -= dmg

	if health <= 0.0:
		_on_health_depleted()
		return

	_play_hit()

	var p := _phase_from_health()

	if p > _phase:
		_enter_phase(p)


# Burn ticks. Same ward / vulnerability math as take_damage, but it does
# not wake a dormant boss and does not replay the hit animation every tick.
func take_dot_damage(amount: float) -> void:
	if amount <= 0.0 or _state != State.FIGHTING:
		return

	_since_hit = 0.0

	if _vulnerable_t > 0.0:
		health -= amount * vulnerable_multiplier
	elif ward > 0.0:
		ward -= amount
		health -= amount * ward_leak

		if ward <= 0.0:
			_break_ward()
	else:
		health -= amount

	if health <= 0.0:
		_on_health_depleted()
		return

	var p := _phase_from_health()

	if p > _phase:
		_enter_phase(p)


func apply_damage(amount: float = 1.0) -> void:
	take_damage(amount)


func damage(amount: float = 1.0) -> void:
	take_damage(amount)


func hurt(amount: float = 1.0) -> void:
	take_damage(amount)


func hit(amount: float = 1.0) -> void:
	take_damage(amount)


func receive_damage(amount: float = 1.0) -> void:
	take_damage(amount)


func _phase_from_health() -> int:
	var f := health / max_health
	var p := 1

	for t in phase_thresholds:
		if f <= t:
			p += 1

	return p


# ==================================================================================
# FIGHT FLOW
# ==================================================================================


func _on_fight_area_body_entered(body: Node3D) -> void:
	if _state == State.DORMANT and _is_player(body):
		begin_fight()


func begin_fight() -> void:
	if _state != State.DORMANT:
		return

	_state = State.INTRO

	AudioManager.play_music("music/music_boss_phase1.ogg")
	AudioManager.play_ambience("ambience/amb_boss_room.ogg")
	AudioManager.play_sfx("boss/boss_entrance_roar.wav", 0.0, -2.0)

	_create_bar()

	_bar.show_bar()
	_bar.banner("%s\n%s" % [boss_name, boss_epithet], ASPECT_COLORS[0], 3.2)

	_apply_aspect()
	_room_fight_start()
	_play_awaken()

	fight_started.emit()

	var t := _loop_token

	await _wait(intro_time)

	if t != _loop_token or _state != State.INTRO:
		return

	_awakening_animating = false
	_state = State.FIGHTING

	_play_idle()

	_summon_wave([Kind.MINION, Kind.MINION, Kind.MINION])
	_start_loop()


func _start_loop() -> void:
	_loop_token += 1
	_combat_loop(_loop_token)


func _can_act(token: int) -> bool:
	return token == _loop_token and _state == State.FIGHTING and is_inside_tree()


func _combat_loop(token: int) -> void:
	await _wait(0.8)

	while _can_act(token):
		await _wait(randf_range(attack_gap_min, attack_gap_max) * _tempo())

		if not _can_act(token):
			return

		if _vulnerable_t > 0.0:
			continue

		match _pick_attack():
			"volley":
				await _attack_volley(token)
			"nova":
				await _attack_nova(token)
			"rain":
				await _attack_rain(token)
			"blink":
				await _attack_blink(token)
			"summon":
				await _attack_summon(token)


func _pick_attack() -> String:
	if _summon_cd <= 0.0 and (_alive_add_count() + _pending_spawns) < max_adds - 1:
		return "summon"

	var pool: Array = ["volley", "volley", "volley"]

	if _phase >= 2 or _aspect_idx() == 2:
		pool.append_array(["nova", "nova"])

	if _phase >= 2 or _aspect_idx() == 1:
		pool.append_array(["rain", "rain"])

	var np := _nearest_player()

	if np and np.global_position.distance_to(global_position) < 1.4:
		pool.append_array(["blink", "blink", "blink"])
	elif randf() < 0.15:
		pool.append("blink")

	return pool.pick_random()


func _tempo() -> float:
	return clampf(1.0 - 0.1 * float(_lives_used) - 0.06 * float(_phase - 1), 0.5, 1.0)


# ==================================================================================
# ATTACKS
# ==================================================================================


func _attack_volley(token: int) -> void:
	if _nearest_player() == null:
		return

	AudioManager.play_sfx_3d("boss/boss_cast_telegraph.wav", global_position, 0.0, -4.0)

	_play_cast()
	_cast_flash(0.55)

	await _wait(0.55)

	if not _can_act(token):
		return

	var waves := 2 if _phase >= 3 else 1

	for w in range(waves):
		var tgt := _nearest_player()

		if tgt == null:
			return

		var origin := global_position + Vector3.UP * 0.9
		var aim := (tgt.global_position + Vector3.UP * 0.35) - origin

		var count := volley_count + (_phase - 1) + (2 if _aspect_idx() == 1 else 0)
		var spread := deg_to_rad(volley_spread_deg)

		AudioManager.play_sfx_3d("boss/boss_bolt_cast.wav", origin, 0.05, -6.0)

		for i in range(count):
			var f := 0.5 if count == 1 else float(i) / float(count - 1)
			var d := aim.rotated(Vector3.UP, lerpf(-spread, spread, f)).normalized()
			_fire_bolt(origin, d, bolt_speed, bolt_damage, _color(), true)

		if w + 1 < waves:
			await _wait(0.5)

			if not _can_act(token):
				return

	_play_idle()
	await _wait(0.3)


func _attack_nova(token: int) -> void:
	AudioManager.play_sfx_3d("boss/boss_nova_cast.wav", global_position, 0.0, -4.0)

	_play_cast()
	_cast_flash(0.8)

	await _wait(0.8)

	if not _can_act(token):
		return

	var n := nova_bolts + (_phase - 1) * 2
	var rings := 2 if _aspect_idx() == 2 else 1

	AudioManager.play_sfx_3d("boss/boss_nova_impact.wav", global_position, 0.0, -4.0)

	for r in range(rings):
		var offset := randf() * TAU + (PI / float(n) if r == 1 else 0.0)
		var y := _bolt_y()

		for i in range(n):
			var a := offset + TAU * float(i) / float(n)

			_fire_bolt(
				Vector3(global_position.x, y, global_position.z),
				Vector3(sin(a), 0, cos(a)),
				bolt_speed * 0.85,
				bolt_damage,
				_color(),
				false
			)

		if r + 1 < rings:
			await _wait(0.7)

			if not _can_act(token):
				return

	_play_idle()
	await _wait(0.4)


func _attack_rain(token: int) -> void:
	AudioManager.play_sfx_3d("boss/boss_rain_telegraph.wav", global_position, 0.0, -4.0)

	_play_cast()
	_cast_flash(0.6)

	await _wait(0.6)

	if not _can_act(token):
		return

	var count := rain_count + (_phase - 1) + (2 if _aspect_idx() == 1 else 0)
	var players := _players()

	for i in range(count):
		var p: Vector3

		if i % 2 == 0 and not players.is_empty():
			var player_index := floori(float(i) / 2.0)
			p = players[player_index % players.size()].global_position
			p += Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4))
		else:
			var a := randf() * TAU
			var r := sqrt(randf()) * _arena_radius
			p = _arena_center + Vector3(sin(a) * r, 0, cos(a) * r)
			p.y = _floor_y()

		_rain_strike(p)

		await _wait(0.25)

		if not _can_act(token):
			return

	_play_idle()
	await _wait(rain_delay + 0.3)


func _attack_blink(token: int) -> void:
	AudioManager.play_sfx_3d("boss/boss_blink.wav", global_position, 0.05, -5.0)

	_blinking = true

	_ground_disc(global_position, 0.8, _color(), 0.5, 0.5, true)
	_set_boss_visible(false)

	await _wait(0.55)

	if not _can_act(token):
		_blinking = false
		_set_boss_visible(_state != State.DOWNED and _state != State.DEAD)
		return

	var dest := _random_arena_point(2.2)
	global_position = Vector3(dest.x, _base_y, dest.z)

	_ground_disc(global_position, 0.8, _color(), 0.5, 0.5, true)

	_set_boss_visible(true)
	_blinking = false

	_play_cast()

	await _wait(0.3)

	if _can_act(token):
		await _attack_volley(token)


func _attack_summon(token: int) -> void:
	_summon_cd = summon_interval

	AudioManager.play_sfx_3d("boss/boss_summon.wav", global_position, 0.0, -4.0)

	_play_summon()
	_cast_flash(0.9)

	await _wait(0.9)

	if not _can_act(token):
		return

	match _phase:
		1:
			_summon_wave([Kind.MINION, Kind.MINION])
		2:
			_summon_wave([Kind.MINION, Kind.MINION, Kind.WARRIOR])
		_:
			_summon_wave([Kind.MINION, Kind.WARRIOR, Kind.ROGUE])

	_play_idle()
	await _wait(1.2)


# ==================================================================================
# RAIN / BOLTS
# ==================================================================================


func _rain_strike(pos: Vector3) -> void:
	var disc := _ground_disc(
		Vector3(pos.x, _floor_y(), pos.z), rain_radius, _color(), 0.35, rain_delay, false, 0.3
	)

	disc.set_meta("strike_pos", pos)

	var tw := disc.create_tween()
	tw.tween_interval(rain_delay)
	tw.tween_callback(Callable(self, "_on_rain_land").bind(disc, pos))


func _on_rain_land(disc: Node3D, pos: Vector3) -> void:
	if _state == State.DEAD:
		return

	AudioManager.play_sfx_3d("boss/boss_rain_impact.wav", pos, 0.12, -6.0)

	for p in _players():
		var d := Vector2(p.global_position.x - pos.x, p.global_position.z - pos.z).length()

		if d <= rain_radius:
			_hurt_player(p, rain_damage)

	if is_instance_valid(disc):
		var tw := disc.create_tween().set_parallel(true)

		tw.tween_property(disc, "scale", Vector3(rain_radius * 1.4, 1, rain_radius * 1.4), 0.25)

		var m := (disc as MeshInstance3D).material_override as StandardMaterial3D

		if m:
			tw.tween_property(m, "albedo_color:a", 0.0, 0.25)

		tw.chain().tween_callback(disc.queue_free)


class Bolt:
	extends Node3D
	var dir := Vector3.FORWARD
	var speed := 4.5
	var damage := 8.0
	var radius := 0.35
	var life := 6.0
	var center := Vector3.ZERO
	var max_range := 8.0
	var color := Color.WHITE
	var glow := true
	var hit_fn: Callable
	var players_fn: Callable

	func _ready() -> void:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()

		sm.radius = 0.12
		sm.height = 0.24
		sm.radial_segments = 12
		sm.rings = 6

		mi.mesh = sm

		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = color
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 3.0

		mi.material_override = m
		add_child(mi)

		if glow:
			var l := OmniLight3D.new()
			l.light_color = color
			l.light_energy = 0.8
			l.omni_range = 1.6
			add_child(l)

	func _physics_process(delta: float) -> void:
		global_position += dir * speed * delta
		life -= delta

		if life <= 0.0 or global_position.distance_to(center) > max_range:
			queue_free()
			return

		for p in players_fn.call():
			var target: Vector3 = (p as Node3D).global_position + Vector3(0, 0.35, 0)

			if target.distance_to(global_position) <= radius:
				hit_fn.call(p, damage)
				queue_free()
				return


func _fire_bolt(
	pos: Vector3, dir: Vector3, speed: float, dmg: float, color: Color, glow: bool
) -> void:
	if use_bolt_scene and bolt_scene != null:
		var b := bolt_scene.instantiate()
		get_tree().current_scene.add_child(b)

		if b is Node3D:
			var b3 := b as Node3D
			b3.global_position = pos

			if absf(dir.normalized().dot(Vector3.UP)) < 0.99:
				b3.look_at(pos + dir, Vector3.UP)

		var props := {"direction": dir, "velocity": dir * speed, "speed": speed, "damage": dmg}

		for k in props:
			if k in b:
				b.set(k, props[k])

		return

	var bolt := Bolt.new()
	bolt.dir = dir.normalized()
	bolt.speed = speed
	bolt.damage = dmg
	bolt.color = color
	bolt.glow = glow
	bolt.center = _arena_center
	bolt.max_range = _arena_radius * 1.25 + 1.0
	bolt.hit_fn = Callable(self, "_hurt_player")
	bolt.players_fn = Callable(self, "_players")

	get_tree().current_scene.add_child(bolt)
	bolt.global_position = pos


# ==================================================================================
# WARD / PHASES
# ==================================================================================


func _break_ward() -> void:
	ward = 0.0
	_vulnerable_t = vulnerable_time

	AudioManager.play_sfx_3d("boss/boss_ward_shatter.wav", global_position, 0.0, -2.0)

	_bar.set_vulnerable(true)
	_bar.banner("WARD SHATTERED", Color(1.0, 0.88, 0.4), 1.6)

	_core_cur = _core_base * 6.0
	ward_broken.emit()


func _end_vulnerable() -> void:
	_bar.set_vulnerable(false)
	ward = ward_max * ward_return_fraction
	_summon_cd = minf(_summon_cd, 1.5)


func _enter_phase(p: int) -> void:
	_phase = p
	_state = State.TRANSITION

	AudioManager.play_music("music/music_boss_phase%d.ogg" % clampi(p, 1, 3))
	AudioManager.play_sfx("boss/boss_phase_change.wav", 0.0, -3.0)

	_loop_token += 1
	var t := _loop_token

	_vulnerable_t = 0.0
	_bar.set_vulnerable(false)
	_bar.set_phase(p, phase_thresholds.size() + 1)

	_bar.banner(PHASE_BANNERS[clampi(p - 1, 0, 2)], _color(), 2.4)

	ward = ward_max
	_core_cur = _core_base * 5.0

	phase_changed.emit(p)
	_play_summon()

	await _wait(1.4)

	if t != _loop_token:
		return

	match p:
		2:
			_summon_wave([Kind.MINION, Kind.MINION, Kind.WARRIOR])
		_:
			_summon_wave([Kind.MINION, Kind.WARRIOR, Kind.ROGUE, Kind.ROGUE])

	await _wait(1.6)

	if t != _loop_token:
		return

	_state = State.FIGHTING
	_play_idle()
	_start_loop()


# ==================================================================================
# RESURRECTION AND DEATH
# ==================================================================================


func _on_health_depleted() -> void:
	health = 0.0

	_loop_token += 1
	_vulnerable_t = 0.0

	_bar.set_vulnerable(false)

	if _lives_left > 0:
		_enter_downed()
	else:
		_final_death()


func _enter_downed() -> void:
	_state = State.DOWNED

	AudioManager.play_sfx("boss/boss_downed.wav", 0.0, -2.0)

	_reassemble_t = 0.0
	_pulse_t = 0.0
	_downed_summon_t = 3.0

	_death_sequence_running = true

	var death_position := global_position

	_loop_token += 1
	_vulnerable_t = 0.0
	_is_hit_animating = false
	_awakening_animating = false

	print("Veyl: Beginning downed death sequence.")

	await _play_boss_death_sequence()

	if not is_inside_tree():
		return

	print("Veyl: Death animation finished. Creating bone pile.")

	_bone_pile = _make_bone_pile(death_position)

	if _bone_pile == null:
		push_error("Veyl: _make_bone_pile returned null!")
	else:
		print("Veyl: Bone pile reference assigned: ", _bone_pile.get_path())

	_set_boss_visible(false)

	_death_sequence_running = false

	_spawn_phylactery()

	_bar.set_reassembly(true, 0.0, reassemble_time)
	_bar.banner("THE MAGISTER FALLS...\nBUT HIS SOUL REMAINS", Color(0.8, 0.92, 1.0), 3.0)

	_core_target = _core_base * 0.15

	for pn in _pylons:
		_pylon_set(pn, false)

	downed.emit(_lives_left)

	print("Veyl: Bone pile created. Phylactery active.")


func _spawn_phylactery() -> void:
	var pos := (
		(_boss_marker.global_position if _boss_marker else global_position) + Vector3(0, 0.55, 0)
	)

	var hp_total := phylactery_health * (1.0 + 0.35 * float(_lives_used))

	_phylactery = PhylacteryScript.new()
	_phylactery.setup(hp_total, _color(), 1.0)

	get_tree().current_scene.add_child(_phylactery)
	_phylactery.global_position = pos
	_phylactery.damaged.connect(_on_phylactery_damaged)
	_phylactery.destroyed.connect(_on_phylactery_destroyed)

	_bar.set_phylactery(hp_total, hp_total)


func _on_phylactery_damaged(cur: float, mx: float) -> void:
	if _bar != null and is_instance_valid(_bar):
		_bar.set_phylactery(cur, mx)


func _on_phylactery_destroyed() -> void:
	if _state != State.DOWNED:
		return

	_final_death()


func _phylactery_pulse() -> void:
	if _phylactery == null or not is_instance_valid(_phylactery):
		return

	_phylactery.pulse()

	var origin: Vector3 = _phylactery.global_position
	var n := 10
	var off := randf() * TAU

	for i in range(n):
		var a := off + TAU * float(i) / float(n)

		_fire_bolt(
			Vector3(origin.x, _bolt_y(), origin.z),
			Vector3(sin(a), 0, cos(a)),
			bolt_speed * 0.7,
			bolt_damage * 0.7,
			Color(1.0, 0.62, 0.2),
			false
		)


func _resurrect() -> void:
	_state = State.TRANSITION

	AudioManager.play_sfx("boss/boss_resurrection.wav", 0.0, -2.0)

	_loop_token += 1
	var t := _loop_token

	if _phylactery != null and is_instance_valid(_phylactery):
		_phylactery.fizzle()
		_phylactery = null

	_lives_left -= 1
	_lives_used += 1

	var frac := clampf(revive_health_fraction - 0.08 * float(_lives_used - 1), 0.25, 1.0)

	health = max_health * frac
	ward = ward_max
	_phase = _phase_from_health()

	AudioManager.play_music("music/music_boss_phase%d.ogg" % clampi(_phase, 1, 3))

	if _bone_pile != null and is_instance_valid(_bone_pile):
		_ground_disc(_bone_pile.global_position, 1.4, _color(), 0.6, 0.6, true)
		_bone_pile.queue_free()

	_bone_pile = null

	_restore_boss_visual_pose()
	_set_boss_visible(true)

	_apply_aspect()

	_bar.set_reassembly(false)
	_bar.set_lives(_lives_left, resurrections)
	_bar.set_phase(_phase, phase_thresholds.size() + 1)

	_bar.banner("THE MAGISTER RISES AGAIN\n%s" % ASPECT_TITLES[_aspect_idx()], _color(), 3.2)

	_core_cur = _core_base * 7.0
	_play_awaken()

	resurrected.emit(_lives_left)

	await _wait(1.8)

	if t != _loop_token:
		return

	_summon_wave([Kind.WARRIOR, Kind.ROGUE, Kind.MINION, Kind.MINION])

	_state = State.FIGHTING
	_awakening_animating = false

	_play_idle()
	_start_loop()


func _final_death() -> void:
	if _state == State.DEAD:
		return

	_state = State.DEAD

	AudioManager.play_sfx("boss/boss_final_death.wav", 0.0, -1.0)

	_loop_token += 1
	health = 0.0
	ward = 0.0

	_death_sequence_running = true

	for e in _adds:
		if is_instance_valid(e):
			_kill_enemy(e)

	_adds.clear()

	if _phylactery != null and is_instance_valid(_phylactery):
		_phylactery.fizzle()
		_phylactery = null

	if _bone_pile != null and is_instance_valid(_bone_pile):
		print("Veyl: Existing bone pile found. Keeping it.")
		_set_boss_visible(false)
	else:
		_set_boss_visible(true)

		var death_position := global_position

		print("Veyl: Beginning final death sequence.")

		await _play_boss_death_sequence()

		if not is_inside_tree():
			return

		print("Veyl: Final death animation finished. Creating bone pile.")

		_bone_pile = _make_bone_pile(death_position)

		if _bone_pile == null:
			push_error("Veyl: Final bone pile creation failed!")
		else:
			print("Veyl: Final bone pile reference: ", _bone_pile.get_path())

		_set_boss_visible(false)

	_death_sequence_running = false

	_bar.set_reassembly(false)
	_bar.set_health(0.0, max_health)
	_bar.banner("THE MAGISTER IS UNMADE", Color(0.9, 0.95, 1.0), 4.0)

	_core_target = 0.0
	_room_portcullis(false)

	defeated.emit()
	died.emit(self)

	var death_length := _animation_length(anim_death)
	await _wait(maxf(4.0, death_length))

	if _bar != null and is_instance_valid(_bar):
		_bar.hide_bar(true)

	await _wait(1.2)
	queue_free()


func reset_fight() -> void:
	_loop_token += 1
	_spawn_generation += 1
	_pending_spawns = 0

	for e in _adds:
		if is_instance_valid(e):
			e.queue_free()

	_adds.clear()
	_cleanup_fx()

	if _phylactery != null and is_instance_valid(_phylactery):
		_phylactery.queue_free()

	_phylactery = null

	if _bar != null and is_instance_valid(_bar):
		_bar.hide_bar(false)
		_bar.queue_free()

	_bar = null
	global_transform = _start_xform

	_boss_original_scale = _start_xform.basis.get_scale()
	_boss_original_rotation = _start_xform.basis.get_euler()

	_restore_boss_visual_pose()
	_set_boss_visible(true)
	_blinking = false
	_death_sequence_running = false

	health = max_health
	ward = ward_max

	_phase = 1
	_lives_left = resurrections
	_lives_used = 0

	_vulnerable_t = 0.0
	_summon_cd = 6.0
	_since_hit = 99.0

	_state = State.DORMANT

	_is_hit_animating = false
	_awakening_animating = false

	_aura.light_energy = 0.0

	_room_portcullis(false)
	_room_idle()
	_play_idle()


func _on_player_respawned(_player: Variant) -> void:
	if reset_on_checkpoint_respawn and _state != State.DORMANT and _state != State.DEAD:
		reset_fight()


# ==================================================================================
# ADDS
# ==================================================================================


func _summon_wave(kinds: Array) -> void:
	var points := _spawn_points()
	points.shuffle()

	var i := 0
	var generation := _spawn_generation

	for k in kinds:
		if _alive_add_count() + _pending_spawns >= max_adds:
			break

		var p: Vector3 = points[i % points.size()]
		i += 1

		_pending_spawns += 1
		_ground_disc(p, 0.55, _color(), 0.5, 1.0, true)
		_delayed_spawn(k, p, 0.9 + 0.2 * float(i), generation)


func _delayed_spawn(kind: int, pos: Vector3, delay: float, generation: int) -> void:
	await _wait(delay)

	_pending_spawns = maxi(0, _pending_spawns - 1)

	if generation != _spawn_generation:
		return

	if _state == State.DEAD or _state == State.DORMANT or not is_inside_tree():
		return

	var scenes: Array[PackedScene] = [minion_scene, warrior_scene, rogue_scene]
	var scales: Array[float] = [minion_scale, warrior_scale, rogue_scale]

	if kind < 0 or kind >= scenes.size():
		push_warning("Veyl: invalid summoned enemy kind: %d" % kind)
		return

	var scene: PackedScene = scenes[kind]

	if scene == null:
		push_warning("Veyl: no PackedScene assigned for summoned enemy kind %d." % kind)
		return

	var e := scene.instantiate()
	var sc: float = scales[kind]

	if e is Node3D:
		(e as Node3D).scale = Vector3.ONE * sc

	get_tree().current_scene.add_child(e)

	if e is Node3D:
		var enemy_root := e as Node3D
		enemy_root.global_position = pos
		enemy_root.rotation.y = randf() * TAU

	e.add_to_group("enemies")
	e.add_to_group("boss_adds")

	_attach_fight_area(e)
	_adds.append(e)

	_activate_summoned_enemy(e)


func _activate_summoned_enemy(enemy_root: Node) -> void:
	if not is_instance_valid(enemy_root):
		return

	var activation_methods: Array[StringName] = [
		&"activate", &"wake_up", &"activate_from_boss", &"start_fight", &"begin_fight"
	]

	var nodes_to_check: Array[Node] = [enemy_root]
	nodes_to_check.append_array(enemy_root.find_children("*", "", true, false))

	for candidate in nodes_to_check:
		if not is_instance_valid(candidate):
			continue

		for method_name in activation_methods:
			if candidate.has_method(method_name):
				print(
					"Veyl: Activating summoned enemy through ",
					candidate.get_path(),
					" -> ",
					method_name
				)

				candidate.call(method_name)
				return

	push_warning(
		(
			"Veyl: Summoned enemy has no recognized activation method. "
			+ "Check that its script has activate() or wake_up(): "
			+ str(enemy_root.get_path())
		)
	)


func _attach_fight_area(e: Node) -> void:
	if not (e is Node3D):
		return

	var n3 := e as Node3D

	var targets: Array[Node] = [n3]
	targets.append_array(n3.find_children("*", "CharacterBody3D", true, false))

	for target in targets:
		if target.has_node("FightArea"):
			continue

		if not (target is Node3D):
			continue

		var target_3d := target as Node3D
		var s := target_3d.global_transform.basis.get_scale()

		if s.x < 0.01 or s.y < 0.01 or s.z < 0.01:
			continue

		var area := Area3D.new()
		area.name = "FightArea"

		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()

		box.size = Vector3(adds_fight_radius * 2.0 / s.x, 4.0 / s.y, adds_fight_radius * 2.0 / s.z)

		cs.shape = box
		cs.position = Vector3(0, 1.5 / s.y, 0)

		area.add_child(cs)
		target.add_child(area)


func _alive_add_count() -> int:
	_adds = _adds.filter(
		func(e): return is_instance_valid(e) and e.is_inside_tree() and not _is_dead(e)
	)

	return _adds.size()


func _is_dead(e: Object) -> bool:
	return "health" in e and float(e.get("health")) <= 0.0


func _kill_enemy(e: Node) -> void:
	if _call_damage(e, 99999.0):
		return

	e.queue_free()


func _spawn_points() -> Array[Vector3]:
	var out: Array[Vector3] = []

	for m in _add_markers:
		out.append(Vector3(m.global_position.x, _floor_y(), m.global_position.z))

	if out.is_empty():
		for i in range(6):
			var a := TAU * float(i) / 6.0
			out.append(_arena_center + Vector3(sin(a), 0, cos(a)) * _arena_radius * 0.7)

	return out


# ==================================================================================
# PER-FRAME
# ==================================================================================


func _physics_process(delta: float) -> void:
	_since_hit += delta
	_summon_cd -= delta

	if animation_player != null:
		if _is_hit_animating and not animation_player.is_playing():
			_is_hit_animating = false
			_play_idle()

		if _awakening_animating and not animation_player.is_playing():
			_awakening_animating = false
			_play_idle()

	match _state:
		State.DORMANT:
			if get_node_or_null("FightArea") == null:
				var np := _nearest_player()

				if np and np.global_position.distance_to(global_position) < aggro_range:
					begin_fight()

		State.INTRO:
			pass

		State.FIGHTING:
			_move_and_face(delta)

		State.TRANSITION:
			_move_and_face(delta)

		State.DOWNED:
			_tick_downed(delta)

	if _state == State.FIGHTING:
		if _vulnerable_t > 0.0:
			_vulnerable_t -= delta

			if _vulnerable_t <= 0.0:
				_end_vulnerable()

		elif _since_hit > ward_regen_delay and ward < ward_max:
			ward = minf(
				ward_max,
				ward + (ward_regen_base + ward_regen_per_add * float(_alive_add_count())) * delta
			)

	if _bar != null and is_instance_valid(_bar) and _state != State.DEAD:
		_bar.set_health(health, max_health)
		_bar.set_ward(ward, ward_max)

	_tick_room(delta)
	_tick_aura(delta)


func _move_and_face(delta: float) -> void:
	if _blinking:
		return

	var tgt := _nearest_player()
	var pos := global_position

	var moving := false
	var moving_backward := false

	if tgt:
		var to := tgt.global_position - pos
		to.y = 0.0

		var d := to.length()
		var dir := Vector3.ZERO

		if _state == State.FIGHTING and _vulnerable_t <= 0.0:
			_strafe_t -= delta

			if _strafe_t <= 0.0:
				_strafe_t = randf_range(2.5, 5.0)
				_strafe_sign = -_strafe_sign

			var n := to.normalized() if d > 0.01 else Vector3.FORWARD

			if d < preferred_distance - 0.6:
				dir = -n
				moving = true
				moving_backward = true
			elif d > preferred_distance + 0.8:
				dir = n
				moving = true
			else:
				dir = n.cross(Vector3.UP) * _strafe_sign
				moving = true

		pos += dir * move_speed * delta

		var flat := Vector3(pos.x - _arena_center.x, 0, pos.z - _arena_center.z)

		if flat.length() > _arena_radius:
			flat = flat.normalized() * _arena_radius
			pos = Vector3(_arena_center.x + flat.x, pos.y, _arena_center.z + flat.z)

		var yaw := atan2(-to.x, -to.z) + deg_to_rad(facing_offset_degrees)

		rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, 6.0 * delta))

	if not _is_hit_animating and not _awakening_animating:
		if moving_backward:
			_play_walk_back()
		elif moving:
			_play_walk()
		else:
			_play_idle()

	var t := Time.get_ticks_msec() / 1000.0
	pos.y = _base_y + hover_bob * sin(t * 2.0)
	global_position = pos


func _tick_downed(delta: float) -> void:
	if _death_sequence_running:
		return

	_reassemble_t += delta

	if _bar != null and is_instance_valid(_bar):
		_bar.set_reassembly(
			true, _reassemble_t / reassemble_time, maxf(0.0, reassemble_time - _reassemble_t)
		)

	_pulse_t += delta

	if _pulse_t >= phylactery_pulse_interval:
		_pulse_t = 0.0
		_phylactery_pulse()

	_downed_summon_t -= delta

	if _downed_summon_t <= 0.0:
		_downed_summon_t = downed_summon_interval
		_summon_wave([Kind.MINION, Kind.MINION])

	if _reassemble_t >= reassemble_time and _state == State.DOWNED:
		_resurrect()


func _tick_aura(delta: float) -> void:
	var on := _state == State.FIGHTING or _state == State.INTRO or _state == State.TRANSITION

	var target := 0.0

	if on:
		target = (
			1.4 + (1.2 if _vulnerable_t > 0.0 else 0.0) + 0.2 * sin(Time.get_ticks_msec() / 200.0)
		)

	_aura.light_energy = lerpf(_aura.light_energy, target, minf(1.0, 4.0 * delta))

	_aura.light_color = _color()
	_rune_ring.rotation.y += delta * (0.8 if _vulnerable_t <= 0.0 else 2.4)

	_rune_ring.visible = on and not _blinking

	var m := _rune_ring.material_override as StandardMaterial3D

	if m:
		m.albedo_color = _color()
		m.emission = _color()


# ==================================================================================
# SANCTUM ROOM FX
# ==================================================================================


func _room_idle() -> void:
	_core_target = _core_base
	_ring_speed = 0.4

	for pn in _pylons:
		_pylon_set(pn, false, true)


func _room_fight_start() -> void:
	_core_target = _core_base * 2.5
	_ring_speed = 1.4
	_core_cur = _core_base * 6.0

	if close_portcullis_on_start:
		_room_portcullis(true)


func _room_portcullis(close: bool) -> void:
	if _portcullis == null:
		return

	var y := _portcullis_closed_y if close else _portcullis_open_y

	create_tween().tween_property(_portcullis, "position:y", y, 1.3).set_trans(Tween.TRANS_SINE)


func _apply_aspect() -> void:
	var idx := _aspect_idx()
	var c: Color = ASPECT_COLORS[idx]

	if _bar != null and is_instance_valid(_bar):
		_bar.set_aspect(c)

	if _core_mat:
		_core_mat.emission = c

	if _core_light:
		_core_light.light_color = c

	_core_target = _core_base * 2.5

	for i in range(ASPECT_PYLONS.size()):
		_pylon_set(ASPECT_PYLONS[i], i == idx)


func _pylon_set(pylon: String, lit: bool, rest: bool = false) -> void:
	if not _pylons.has(pylon):
		return

	var e: Dictionary = _pylons[pylon]
	var mult := 1.0 if rest else (3.2 if lit else 0.2)

	if e["mat"]:
		(e["mat"] as BaseMaterial3D).emission_energy_multiplier = float(e["base"]) * mult

	if e["light"]:
		(e["light"] as OmniLight3D).light_energy = float(e["lbase"]) * mult


func _tick_room(delta: float) -> void:
	_core_cur = lerpf(_core_cur, _core_target, minf(1.0, 3.0 * delta))

	if _core_mat:
		_core_mat.emission_energy_multiplier = _core_cur

	if _core_light:
		_core_light.light_energy = (_core_light_base * (_core_cur / maxf(_core_base, 0.01)))

	var dirs := [1.0, -1.3, 1.9]

	for i in range(_rings.size()):
		_rings[i].rotate_object_local(Vector3.UP, delta * _ring_speed * float(dirs[i % 3]))


# ==================================================================================
# GENERAL HELPERS
# ==================================================================================


func _wait(t: float) -> void:
	await get_tree().create_timer(t, false).timeout


func _create_bar() -> void:
	if _bar != null and is_instance_valid(_bar):
		return

	_bar = BossBarScript.new()
	get_tree().current_scene.add_child(_bar)

	_bar.setup(boss_name, boss_epithet, resurrections)
	_bar.set_notches(phase_thresholds)
	_bar.set_phase(1, phase_thresholds.size() + 1)
	_bar.set_aspect(ASPECT_COLORS[0])


func _aspect_idx() -> int:
	return _lives_used % ASPECT_COLORS.size()


func _color() -> Color:
	return ASPECT_COLORS[_aspect_idx()]


func _cast_flash(_seconds: float) -> void:
	_aura.light_energy = 4.0
	_core_cur = maxf(_core_cur, _core_base * 3.0)


# ==================================================================================
# BOSS VISIBILITY AND COLLISION
# ==================================================================================


func _set_boss_visible(should_be_visible: bool) -> void:
	visible = should_be_visible

	if not should_be_visible:
		_disable_child_collisions()
	else:
		_restore_child_collisions()


func _disable_child_collisions() -> void:
	_collision_backup.clear()
	_collect_and_disable_collisions(self)


func _collect_and_disable_collisions(parent_node: Node) -> void:
	for child in parent_node.get_children():
		if child is CollisionObject3D:
			var collision_node := child as CollisionObject3D
			var instance_id := collision_node.get_instance_id()

			if not _collision_backup.has(instance_id):
				_collision_backup[instance_id] = [
					collision_node.collision_layer, collision_node.collision_mask
				]

			collision_node.collision_layer = 0
			collision_node.collision_mask = 0

		_collect_and_disable_collisions(child)


func _restore_child_collisions() -> void:
	for instance_id in _collision_backup:
		var collision_node := instance_from_id(instance_id) as CollisionObject3D

		if collision_node == null or not is_instance_valid(collision_node):
			continue

		var saved_settings: Array = _collision_backup[instance_id]
		collision_node.collision_layer = int(saved_settings[0])
		collision_node.collision_mask = int(saved_settings[1])

	_collision_backup.clear()


# ==================================================================================
# VISUAL FX HELPERS
# ==================================================================================


func _floor_y() -> float:
	var np := _nearest_player()
	return np.global_position.y if np else _arena_center.y


func _bolt_y() -> float:
	return _floor_y() + 0.35


func _random_arena_point(min_from_players: float) -> Vector3:
	var best := _arena_center

	for i in range(8):
		var a := randf() * TAU
		var r := sqrt(randf()) * _arena_radius * 0.9
		var p := _arena_center + Vector3(sin(a) * r, 0, cos(a) * r)

		var ok := true

		for pl in _players():
			if (
				Vector2(pl.global_position.x - p.x, pl.global_position.z - p.z).length()
				< min_from_players
			):
				ok = false

		best = p

		if ok:
			break

	return best


func _glow_mat(color: Color, energy: float, _alpha_unused: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _ground_disc(
	pos: Vector3,
	radius: float,
	color: Color,
	alpha: float,
	life: float,
	fade: bool,
	start_scale: float = 1.0
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()

	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 0.03
	cm.radial_segments = 28
	cm.rings = 1

	mi.mesh = cm

	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 1.5

	mi.material_override = m

	get_tree().current_scene.add_child(mi)
	mi.global_position = Vector3(pos.x, pos.y + 0.03, pos.z)
	mi.scale = Vector3(radius * start_scale, 1.0, radius * start_scale)

	if _fx_nodes.size() > 60:
		_fx_nodes = _fx_nodes.filter(func(n): return is_instance_valid(n))

	_fx_nodes.append(mi)

	var tw := mi.create_tween().set_parallel(true)

	if start_scale != 1.0:
		tw.tween_property(mi, "scale", Vector3(radius, 1.0, radius), life)

	if fade:
		tw.tween_property(m, "albedo_color:a", 0.0, life)
		tw.chain().tween_callback(mi.queue_free)

	return mi


func _make_bone_pile(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "Veyl_Bone_Pile"

	get_tree().current_scene.add_child(root)

	# Use the position where Veyl actually died.
	# Do not use the player position to determine the pile's height.
	root.global_position = Vector3(pos.x, pos.y, pos.z)

	var bone_mat := StandardMaterial3D.new()
	bone_mat.albedo_color = Color(0.82, 0.78, 0.66)
	bone_mat.roughness = 0.9

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.035, 0.025, 0.02)
	dark_mat.roughness = 1.0

	# Pelvis.
	var pelvis := MeshInstance3D.new()
	var pelvis_mesh := BoxMesh.new()
	pelvis_mesh.size = Vector3(0.48, 0.13, 0.28)
	pelvis.mesh = pelvis_mesh
	pelvis.material_override = bone_mat
	pelvis.position = Vector3(0, 0.12, 0)
	root.add_child(pelvis)

	# Rib-like bones.
	for i in range(5):
		var rib := MeshInstance3D.new()
		var rib_mesh := CapsuleMesh.new()

		rib_mesh.radius = 0.035
		rib_mesh.height = 0.48

		rib.mesh = rib_mesh
		rib.material_override = bone_mat

		rib.position = Vector3(
			randf_range(-0.12, 0.12), 0.14 + float(i) * 0.035, randf_range(-0.18, 0.18)
		)

		rib.rotation = Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-1.0, 1.0))

		root.add_child(rib)

	# Scattered long bones.
	for i in range(12):
		var bone := MeshInstance3D.new()
		var bone_mesh := CapsuleMesh.new()

		bone_mesh.radius = 0.035
		bone_mesh.height = randf_range(0.28, 0.55)

		bone.mesh = bone_mesh
		bone.material_override = bone_mat

		bone.position = Vector3(
			randf_range(-0.48, 0.48), randf_range(0.04, 0.17), randf_range(-0.42, 0.42)
		)

		bone.rotation = Vector3(randf_range(-0.5, 0.5), randf() * TAU, randf_range(-1.4, 1.4))

		root.add_child(bone)

	# Skull.
	var skull := MeshInstance3D.new()
	var skull_mesh := SphereMesh.new()

	skull_mesh.radius = 0.19
	skull_mesh.height = 0.38

	skull.mesh = skull_mesh
	skull.material_override = bone_mat
	skull.position = Vector3(0.08, 0.23, 0.12)
	skull.scale = Vector3(1.0, 0.85, 1.0)

	root.add_child(skull)

	# Dark eye sockets.
	for i in range(2):
		var eye := MeshInstance3D.new()
		var eye_mesh := SphereMesh.new()

		eye_mesh.radius = 0.045
		eye_mesh.height = 0.09

		eye.mesh = eye_mesh
		eye.material_override = dark_mat
		eye.position = Vector3(-0.065 + float(i) * 0.13, 0.25, 0.29)

		root.add_child(eye)

	# Magical light.
	var light := OmniLight3D.new()
	light.light_color = _color()
	light.light_energy = 1.4
	light.omni_range = 3.0
	light.position = Vector3(0, 0.45, 0)
	root.add_child(light)

	# Subtle magical glow.
	var glow := MeshInstance3D.new()
	var glow_mesh := SphereMesh.new()

	glow_mesh.radius = 0.35
	glow_mesh.height = 0.7

	glow.mesh = glow_mesh
	glow.material_override = _glow_mat(_color(), 1.5, 0.0)
	glow.position = Vector3(0, 0.45, 0)
	glow.scale = Vector3(1.0, 0.65, 1.0)

	root.add_child(glow)

	_fx_nodes.append(root)
	return root


func _cleanup_fx() -> void:
	for n in _fx_nodes:
		if is_instance_valid(n):
			n.queue_free()

	_fx_nodes.clear()

	if _bone_pile != null and is_instance_valid(_bone_pile):
		_bone_pile.queue_free()

	_bone_pile = null


# ==================================================================================
# PLAYERS
# ==================================================================================


func _is_player(n: Node) -> bool:
	for g in player_groups:
		if n.is_in_group(g):
			return true
	return false


func _players() -> Array[Node3D]:
	var out: Array[Node3D] = []

	for g in player_groups:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D and is_instance_valid(n) and _player_alive(n):
				out.append(n as Node3D)

	return out


func _player_alive(p: Object) -> bool:
	for prop in ["health", "hp"]:
		if prop in p:
			return float(p.get(prop)) > 0.0
	return true


func _nearest_player() -> Node3D:
	var best: Node3D = null
	var bd := INF

	for p in _players():
		var d := p.global_position.distance_squared_to(global_position)

		if d < bd:
			bd = d
			best = p

	return best


func _hurt_player(p: Variant, amount: float) -> void:
	if not is_instance_valid(p):
		return

	if _call_damage(p, amount):
		return

	for prop in ["health", "hp"]:
		if prop in p:
			p.set(prop, float(p.get(prop)) - amount)
			return

	if not _warned_damage_api:
		_warned_damage_api = true
		push_warning(
			"Veyl: couldn't damage '%s'. Add its damage method name to player_damage_methods." % p
		)


func _call_damage(obj: Object, amount: float) -> bool:
	for m in player_damage_methods:
		if obj.has_method(m) and _required_args(obj, m) <= 1:
			_call_with_optional(obj, m, amount)
			return true

	return false


func _call_with_optional(obj: Object, method_name: StringName, amount: float) -> void:
	if _required_args(obj, method_name) >= 1:
		obj.call(method_name, amount)
	else:
		obj.call(method_name)


func _required_args(obj: Object, method: StringName) -> int:
	var key := "%s|%s" % [str(obj.get_script()), method]

	if _method_cache.has(key):
		return _method_cache[key]

	var req := 99

	for info in obj.get_method_list():
		if info["name"] == method:
			req = info["args"].size() - info["default_args"].size()
			break

	_method_cache[key] = req
	return req
