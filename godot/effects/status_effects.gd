class_name StatusEffects
extends Node
## Burn / slow / freeze for enemies.
##
## Nothing needs to be added to enemy scenes. Spells create it on demand:
##     StatusEffects.get_for(enemy).ignite()
##     StatusEffects.get_for(enemy).chill()
##
## RULES
##   Fire  : ignites (damage over time). Re-hitting refreshes the burn, it does not stack.
##   Ice   : first hit slows. A second hit while slowed freezes solid for a moment.
##           Freezing has a short immunity afterwards so nothing can be perma-frozen.
##           Bosses can be slowed but never frozen.
##   Combo : Fire and Ice cancel each other (set elements_cancel = false to disable).
##           Burning enemies take extra melee damage, frozen enemies take even more.

const NODE_NAME := "StatusEffects"

# ---------------- TUNING ----------------
const BURN_DURATION := 4.0
const BURN_TICK := 0.5
const BURN_DAMAGE_PER_TICK := 3.0  # 8 ticks x 3 = 24 total over a full burn

const SLOW_DURATION := 4.0
const SLOW_SPEED_MULT := 0.45  # moves at 45% speed while slowed

const FREEZE_DURATION := 2.5
const FREEZE_IMMUNITY := 4.0  # extra seconds after thawing before it can freeze again

const BURNING_DAMAGE_MULT := 1.25  # melee / spell damage multiplier vs burning
const FROZEN_DAMAGE_MULT := 1.5  # ...and vs frozen (shatter)

## Ice douses flames and fire melts frost.
static var elements_cancel: bool = true

var enemy: Node3D

var burn_time: float = 0.0
var slow_time: float = 0.0
var freeze_time: float = 0.0

var _burn_tick_timer: float = 0.0
var _freeze_immunity: float = 0.0
var _frozen_applied: bool = false

var _base_speeds: Dictionary = {}
var _orig_anim_scale: float = 1.0
var _animation_player: AnimationPlayer
var _visual_root: Node3D

var _tinted: Array[MeshInstance3D] = []
var _overlay: StandardMaterial3D

var _fx_root: Node3D
var _fire_particles: CPUParticles3D
var _fire_light: OmniLight3D
var _frost_particles: CPUParticles3D
var _ice_block: MeshInstance3D
var _burn_loop: AudioStreamPlayer3D
var _chill_loop: AudioStreamPlayer3D

var _bounds_ready: bool = false
var _size: Vector3 = Vector3(0.8, 1.8, 0.8)
var _center_y: float = 0.9
var _time: float = 0.0

# ============================================================
# STATIC API
# ============================================================


static func get_for(target: Node) -> StatusEffects:
	if target == null or not is_instance_valid(target):
		return null

	if not target is Node3D:
		return null

	var existing: Node = target.get_node_or_null(NODE_NAME)

	if existing is StatusEffects:
		return existing as StatusEffects

	var created := StatusEffects.new()
	created.name = NODE_NAME
	target.add_child(created)
	return created


static func get_damage_multiplier(target: Node) -> float:
	if target == null or not is_instance_valid(target):
		return 1.0

	var existing := target.get_node_or_null(NODE_NAME) as StatusEffects

	if existing == null:
		return 1.0

	return existing.damage_multiplier()


# ============================================================
# SETUP
# ============================================================


func _ready() -> void:
	enemy = get_parent() as Node3D

	if enemy == null:
		queue_free()
		return

	_visual_root = _find_visual_root()
	_animation_player = _find_animation_player()

	_burn_loop = AudioManager.create_loop_3d(
		"status/status_burn_loop.ogg", enemy, "BurnLoop", 8.0, 30.0
	)

	_chill_loop = AudioManager.create_loop_3d(
		"status/status_chill_loop.ogg", enemy, "ChillLoop", 8.0, 30.0
	)

	if _burn_loop != null:
		_burn_loop.volume_db = -13.0

	if _chill_loop != null:
		_chill_loop.volume_db = -14.0

	if _animation_player != null:
		_orig_anim_scale = _animation_player.speed_scale

	# Remember the enemy's normal speed so we can restore it.
	for prop in ["speed", "move_speed"]:
		if prop in enemy:
			var value: Variant = enemy.get(prop)

			if value is float or value is int:
				_base_speeds[prop] = float(value)

	if enemy.has_signal("died"):
		enemy.connect("died", _on_enemy_died)


func _find_visual_root() -> Node3D:
	# Skeleton Warrior style enemies expose their model as "visual_model".
	var model: Variant = enemy.get("visual_model")

	if model is Node3D and is_instance_valid(model):
		return model as Node3D

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(enemy, meshes)

	if not meshes.is_empty():
		return enemy

	if enemy.owner is Node3D:
		return enemy.owner as Node3D

	return enemy


func _find_animation_player() -> AnimationPlayer:
	var ap: Variant = enemy.get("animation_player")

	if ap is AnimationPlayer and is_instance_valid(ap):
		return ap as AnimationPlayer

	if _visual_root != null:
		var found := _visual_root.find_child("AnimationPlayer", true, false) as AnimationPlayer

		if found != null:
			return found

	return enemy.find_child("AnimationPlayer", true, false) as AnimationPlayer


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	# Skip our own effect nodes.
	if node == self:
		return

	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)

	for child in node.get_children():
		_collect_meshes(child, out)


func _ensure_bounds() -> void:
	if _bounds_ready:
		return

	_bounds_ready = true

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(_visual_root, meshes)

	var merged := AABB()
	var first := true

	for mesh_instance in meshes:
		if mesh_instance.mesh == null:
			continue

		var box: AABB = mesh_instance.global_transform * mesh_instance.get_aabb()

		if first:
			merged = box
			first = false
		else:
			merged = merged.merge(box)

	if first:
		return

	_size = Vector3(
		clampf(merged.size.x, 0.4, 3.0),
		clampf(merged.size.y, 0.6, 4.0),
		clampf(merged.size.z, 0.4, 3.0)
	)

	_center_y = clampf(merged.get_center().y - _visual_root.global_position.y, 0.2, 2.5)


# ============================================================
# QUERIES
# ============================================================


func _set_loop_playing(player: AudioStreamPlayer3D, should_play: bool) -> void:
	if not is_instance_valid(player):
		return

	if should_play and not player.playing:
		player.play()
	elif not should_play and player.playing:
		player.stop()


func is_burning() -> bool:
	return burn_time > 0.0


func is_slowed() -> bool:
	return slow_time > 0.0


func is_frozen() -> bool:
	return freeze_time > 0.0


func damage_multiplier() -> float:
	if is_frozen():
		return FROZEN_DAMAGE_MULT

	if is_burning():
		return BURNING_DAMAGE_MULT

	return 1.0


func _dead() -> bool:
	if not is_instance_valid(enemy):
		return true

	if enemy.get("is_dead") == true:
		return true

	if "health" in enemy and float(enemy.get("health")) <= 0.0:
		return true

	return false


# ============================================================
# APPLYING EFFECTS
# ============================================================


func ignite(duration: float = BURN_DURATION) -> void:
	if _dead():
		return

	# Fire melts ice.
	if is_frozen():
		_thaw()

	if elements_cancel and slow_time > 0.0:
		slow_time = 0.0

	if burn_time <= 0.0:
		_burn_tick_timer = BURN_TICK

	burn_time = maxf(burn_time, duration)
	_refresh()


func chill(duration: float = SLOW_DURATION) -> void:
	if _dead():
		return

	# Already frozen solid, nothing more to do.
	if is_frozen():
		return

	# Ice douses flames.
	if elements_cancel and burn_time > 0.0:
		burn_time = 0.0

	var can_freeze: bool = not enemy.is_in_group("boss") and _freeze_immunity <= 0.0

	if slow_time > 0.0 and can_freeze:
		_freeze()
	else:
		slow_time = maxf(slow_time, duration)

	_refresh()


func _freeze() -> void:
	freeze_time = FREEZE_DURATION
	_freeze_immunity = FREEZE_DURATION + FREEZE_IMMUNITY
	slow_time = 0.0
	_frozen_applied = true

	# Stops the enemy's AI, movement and attack timers completely.
	enemy.set_physics_process(false)

	if is_instance_valid(enemy) and enemy.is_inside_tree():
		AudioManager.play_sfx_3d("status/status_freeze_crack.wav", enemy.global_position, 0.0, -6.0)


func _thaw() -> void:
	freeze_time = 0.0

	if _frozen_applied:
		_frozen_applied = false

		if is_instance_valid(enemy):
			enemy.set_physics_process(true)

			if enemy.is_inside_tree():
				AudioManager.play_sfx_3d(
					"status/status_frozen_shatter.wav", enemy.global_position, 0.0, -7.0
				)

		_shatter_block()

	_refresh()


func _burn_tick() -> void:
	if enemy.has_method("take_dot_damage"):
		enemy.call("take_dot_damage", BURN_DAMAGE_PER_TICK)
	elif enemy.has_method("take_damage"):
		enemy.call("take_damage", BURN_DAMAGE_PER_TICK)


func _on_enemy_died(_who: Variant = null) -> void:
	_clear_all()


func _clear_all() -> void:
	burn_time = 0.0
	slow_time = 0.0

	_set_loop_playing(_burn_loop, false)
	_set_loop_playing(_chill_loop, false)

	if _frozen_applied:
		_thaw()
	elif not _tinted.is_empty() or _fx_root != null:
		_refresh()

	freeze_time = 0.0


# ============================================================
# PER FRAME
# ============================================================


func _process(delta: float) -> void:
	if not is_instance_valid(enemy):
		return

	if _dead():
		_clear_all()
		return

	if burn_time <= 0.0 and slow_time <= 0.0 and freeze_time <= 0.0 and _freeze_immunity <= 0.0:
		return

	_time += delta

	if _freeze_immunity > 0.0:
		_freeze_immunity -= delta

	var needs_refresh := false

	if freeze_time > 0.0:
		freeze_time -= delta

		if freeze_time <= 0.0:
			_thaw()

	if slow_time > 0.0:
		slow_time -= delta

		if slow_time <= 0.0:
			slow_time = 0.0
			needs_refresh = true

	if burn_time > 0.0:
		burn_time -= delta
		_burn_tick_timer -= delta

		if _burn_tick_timer <= 0.0:
			_burn_tick_timer += BURN_TICK
			_burn_tick()

		if burn_time <= 0.0:
			burn_time = 0.0
			needs_refresh = true

	if needs_refresh:
		_refresh()

	_follow_fx()
	_update_overlay_color()

	if is_instance_valid(_fire_light):
		_fire_light.light_energy = (1.1 + 0.35 * sin(_time * 18.0) + randf() * 0.15)


# ============================================================
# STATE -> SPEED + VISUALS
# ============================================================


func _refresh() -> void:
	_apply_speed()
	_apply_visuals()


func _apply_speed() -> void:
	var mult := 1.0

	if freeze_time > 0.0:
		mult = 0.0
	elif slow_time > 0.0:
		mult = SLOW_SPEED_MULT

	if is_instance_valid(enemy):
		for prop in _base_speeds:
			enemy.set(prop, float(_base_speeds[prop]) * mult)

	# speed_scale of 0 keeps the pose frozen even if the enemy
	# calls play() on a hit animation.
	if is_instance_valid(_animation_player):
		_animation_player.speed_scale = _orig_anim_scale * mult


func _apply_visuals() -> void:
	var any_effect: bool = burn_time > 0.0 or slow_time > 0.0 or freeze_time > 0.0

	if not any_effect:
		_clear_visuals()
		return

	if not is_instance_valid(_visual_root):
		return

	_set_loop_playing(_burn_loop, burn_time > 0.0)
	_set_loop_playing(_chill_loop, slow_time > 0.0 or freeze_time > 0.0)

	_ensure_bounds()
	_ensure_fx_root()
	_apply_overlay()

	_set_fire_fx(burn_time > 0.0)
	_set_frost_fx(slow_time > 0.0 or freeze_time > 0.0)
	_set_ice_block(freeze_time > 0.0)

	_follow_fx()
	_update_overlay_color()


func _clear_visuals() -> void:
	_set_loop_playing(_burn_loop, false)
	_set_loop_playing(_chill_loop, false)

	for mesh_instance in _tinted:
		if is_instance_valid(mesh_instance):
			mesh_instance.material_overlay = null

	_tinted.clear()

	_shatter_block()

	if is_instance_valid(_fx_root):
		_fx_root.queue_free()

	_fx_root = null
	_fire_particles = null
	_fire_light = null
	_frost_particles = null


# ---------------- tint overlay ----------------


func _apply_overlay() -> void:
	if _overlay == null:
		_overlay = StandardMaterial3D.new()
		_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_overlay.albedo_color = Color(1, 1, 1, 0)

	if _tinted.is_empty():
		_collect_meshes(_visual_root, _tinted)

	for mesh_instance in _tinted:
		if is_instance_valid(mesh_instance):
			mesh_instance.material_overlay = _overlay


func _update_overlay_color() -> void:
	if _overlay == null:
		return

	if freeze_time > 0.0:
		_overlay.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		_overlay.albedo_color = Color(0.55, 0.85, 1.0, 0.55)
	elif burn_time > 0.0:
		_overlay.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var pulse := 0.28 + 0.12 * sin(_time * 12.0)
		_overlay.albedo_color = Color(1.0, 0.38, 0.05, pulse)
	else:
		_overlay.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		_overlay.albedo_color = Color(0.5, 0.8, 1.0, 0.28)


# ---------------- fx root ----------------


func _ensure_fx_root() -> void:
	if is_instance_valid(_fx_root):
		return

	_fx_root = Node3D.new()
	_fx_root.top_level = true
	add_child(_fx_root)


func _follow_fx() -> void:
	if not is_instance_valid(_fx_root) or not is_instance_valid(_visual_root):
		return

	_fx_root.global_position = (_visual_root.global_position + Vector3(0.0, _center_y, 0.0))


func _retire_particles(particles: Node) -> void:
	if not is_instance_valid(particles):
		return

	if particles is CPUParticles3D:
		(particles as CPUParticles3D).emitting = false

	var timer := get_tree().create_timer(1.2)

	timer.timeout.connect(
		func() -> void:
			if is_instance_valid(particles):
				particles.queue_free()
	)


# ---------------- fire ----------------


func _set_fire_fx(on: bool) -> void:
	if on:
		if _fire_particles != null and is_instance_valid(_fire_particles):
			return

		var particles := CPUParticles3D.new()
		particles.amount = 32
		particles.lifetime = 0.9
		particles.local_coords = false
		particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		particles.emission_sphere_radius = maxf(_size.x, _size.z) * 0.35
		particles.direction = Vector3.UP
		particles.spread = 20.0
		particles.gravity = Vector3(0.0, 2.0, 0.0)
		particles.initial_velocity_min = 0.2
		particles.initial_velocity_max = 0.7
		particles.scale_amount_min = 0.7
		particles.scale_amount_max = 1.4
		particles.position = Vector3(0.0, -_size.y * 0.3, 0.0)

		var ramp := Gradient.new()
		ramp.set_color(0, Color(1.0, 0.9, 0.3, 1.0))
		ramp.set_color(1, Color(1.0, 0.2, 0.0, 0.0))
		particles.color_ramp = ramp

		var mesh := SphereMesh.new()
		mesh.radius = 0.07
		mesh.height = 0.14
		mesh.radial_segments = 6
		mesh.rings = 3

		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.vertex_color_use_as_albedo = true
		mesh.material = mat

		particles.mesh = mesh
		_fx_root.add_child(particles)
		_fire_particles = particles

		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.5, 0.15)
		light.light_energy = 1.2
		light.omni_range = 2.5
		light.position = Vector3(0.0, 0.2, 0.0)
		_fx_root.add_child(light)
		_fire_light = light
	else:
		if _fire_particles != null:
			_retire_particles(_fire_particles)
			_fire_particles = null

		if _fire_light != null and is_instance_valid(_fire_light):
			_fire_light.queue_free()

		_fire_light = null


# ---------------- frost ----------------


func _set_frost_fx(on: bool) -> void:
	if on:
		if _frost_particles != null and is_instance_valid(_frost_particles):
			return

		var particles := CPUParticles3D.new()
		particles.amount = 18
		particles.lifetime = 1.2
		particles.local_coords = false
		particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		particles.emission_sphere_radius = maxf(_size.x, _size.z) * 0.45
		particles.direction = Vector3.UP
		particles.spread = 180.0
		particles.gravity = Vector3(0.0, -0.3, 0.0)
		particles.initial_velocity_min = 0.1
		particles.initial_velocity_max = 0.3

		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.85, 0.97, 1.0, 1.0))
		ramp.set_color(1, Color(0.5, 0.8, 1.0, 0.0))
		particles.color_ramp = ramp

		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.05, 0.05, 0.05)

		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		mesh.material = mat

		particles.mesh = mesh
		_fx_root.add_child(particles)
		_frost_particles = particles
	else:
		if _frost_particles != null:
			_retire_particles(_frost_particles)
			_frost_particles = null


func _set_ice_block(on: bool) -> void:
	if on:
		if _ice_block != null and is_instance_valid(_ice_block):
			return

		var width := clampf(maxf(_size.x, _size.z), 0.5, 2.0)

		var box := BoxMesh.new()
		box.size = Vector3(width * 1.2, _size.y * 1.08, width * 1.2)

		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.6, 0.9, 1.0, 0.35)
		mat.roughness = 0.1
		mat.emission_enabled = true
		mat.emission = Color(0.3, 0.6, 1.0)
		mat.emission_energy_multiplier = 0.4

		var block := MeshInstance3D.new()
		block.mesh = box
		block.material_override = mat
		block.scale = Vector3.ONE * 0.6

		_fx_root.add_child(block)
		_ice_block = block

		(
			block
			. create_tween()
			. tween_property(block, "scale", Vector3.ONE, 0.15)
			. set_trans(Tween.TRANS_BACK)
			. set_ease(Tween.EASE_OUT)
		)
	else:
		_shatter_block()


func _shatter_block() -> void:
	if _ice_block == null:
		return

	var block := _ice_block
	_ice_block = null

	if not is_instance_valid(block):
		return

	var scene := get_tree().current_scene

	if scene == null:
		block.queue_free()
		return

	# Move it out of the effect root so it can finish the animation
	# even after the root is cleaned up.
	block.reparent(scene, true)

	var mat := block.material_override as StandardMaterial3D
	var tween := block.create_tween().set_parallel(true)

	tween.tween_property(block, "scale", Vector3.ONE * 1.35, 0.25)

	if mat != null:
		tween.tween_property(mat, "albedo_color:a", 0.0, 0.25)

	tween.chain().tween_callback(block.queue_free)
