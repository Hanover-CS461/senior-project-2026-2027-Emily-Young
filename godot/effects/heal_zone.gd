class_name HealZone
extends Node3D
## A glowing circle on the ground that heals any living player standing in it.
## Spawned by the Heal spell:
##     var zone := HealZone.new()
##     scene.add_child(zone)
##     zone.activate(target_position)

@export var radius: float = 1
@export var duration: float = 7.0
@export var tick_interval: float = 0.5
@export var heal_per_tick: int = 4  # first tick is instant: 15 ticks x 4 = up to 60 HP per player over 7s
@export var height_tolerance: float = 1.6
@export var color: Color = Color(0.35, 1.0, 0.55)

var _age: float = 0.0
var _tick_timer: float = 0.0
var _active: bool = false

var _visuals: Node3D
var _disc_material: StandardMaterial3D
var _ring_material: StandardMaterial3D
var _light: OmniLight3D
var _motes: CPUParticles3D


func activate(world_position: Vector3) -> void:
	global_position = world_position
	_snap_to_floor()
	_build_visuals()

	_age = 0.0
	_tick_timer = 0.0
	_active = true

	# Pop in.
	_visuals.scale = Vector3(0.2, 1.0, 0.2)
	(
		create_tween()
		. tween_property(_visuals, "scale", Vector3.ONE, 0.35)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)


func _snap_to_floor() -> void:
	var space := get_world_3d().direct_space_state

	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 1.5, global_position + Vector3.DOWN * 2.5
	)

	var excluded: Array[RID] = []

	for group in ["players", "enemies"]:
		for node in get_tree().get_nodes_in_group(group):
			if node is CollisionObject3D:
				excluded.append((node as CollisionObject3D).get_rid())

	query.exclude = excluded

	var hit := space.intersect_ray(query)

	if not hit.is_empty():
		var hit_position: Vector3 = hit["position"]
		global_position.y = hit_position.y + 0.03


func _build_visuals() -> void:
	_visuals = Node3D.new()
	add_child(_visuals)

	# Soft filled disc.
	var disc := MeshInstance3D.new()
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = radius
	disc_mesh.bottom_radius = radius
	disc_mesh.height = 0.02
	disc_mesh.radial_segments = 40
	disc_mesh.rings = 1

	_disc_material = StandardMaterial3D.new()
	_disc_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_disc_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_disc_material.albedo_color = Color(color.r, color.g, color.b, 0.22)

	disc.mesh = disc_mesh
	disc.material_override = _disc_material
	_visuals.add_child(disc)

	# Bright edge ring.
	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = radius - 0.07
	ring_mesh.outer_radius = radius
	ring_mesh.rings = 40
	ring_mesh.ring_segments = 6

	_ring_material = StandardMaterial3D.new()
	_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_material.albedo_color = Color(color.r, color.g, color.b, 0.9)

	ring.mesh = ring_mesh
	ring.material_override = _ring_material
	ring.scale = Vector3(1.0, 0.15, 1.0)
	ring.position = Vector3(0.0, 0.03, 0.0)
	_visuals.add_child(ring)

	# Rising sparkles.
	_motes = CPUParticles3D.new()
	_motes.amount = 36
	_motes.lifetime = 1.4
	_motes.local_coords = false
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_motes.emission_sphere_radius = radius * 0.9
	_motes.direction = Vector3.UP
	_motes.spread = 8.0
	_motes.gravity = Vector3.ZERO
	_motes.initial_velocity_min = 0.4
	_motes.initial_velocity_max = 0.9
	_motes.position = Vector3(0.0, 0.1, 0.0)

	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.8, 1.0, 0.85, 1.0))
	ramp.set_color(1, Color(color.r, color.g, color.b, 0.0))
	_motes.color_ramp = ramp

	var mote_mesh := SphereMesh.new()
	mote_mesh.radius = 0.04
	mote_mesh.height = 0.08
	mote_mesh.radial_segments = 6
	mote_mesh.rings = 3

	var mote_material := StandardMaterial3D.new()
	mote_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mote_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mote_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mote_material.vertex_color_use_as_albedo = true
	mote_mesh.material = mote_material

	_motes.mesh = mote_mesh
	_visuals.add_child(_motes)

	_light = OmniLight3D.new()
	_light.light_color = color
	_light.light_energy = 0.9
	_light.omni_range = radius * 1.6
	_light.position = Vector3(0.0, 0.5, 0.0)
	_visuals.add_child(_light)


func _physics_process(delta: float) -> void:
	if not _active:
		return

	_age += delta
	_tick_timer -= delta

	if _tick_timer <= 0.0:
		_tick_timer += tick_interval
		_heal_players_inside()

	_animate()

	if _age >= duration:
		_finish()


func _animate() -> void:
	var remaining := duration - _age
	var fade := clampf(remaining / 0.8, 0.0, 1.0)

	if is_instance_valid(_disc_material):
		_disc_material.albedo_color.a = 0.22 * fade

	if is_instance_valid(_ring_material):
		var pulse := 0.75 + 0.25 * sin(_age * 5.0)
		_ring_material.albedo_color.a = 0.9 * fade * pulse

	if is_instance_valid(_light):
		_light.light_energy = 0.9 * fade * (0.85 + 0.15 * sin(_age * 5.0))


func _finish() -> void:
	_active = false

	AudioManager.play_sfx_3d("mage/mage_heal_zone_expiry.wav", global_position, 0.0, -5.0)

	if is_instance_valid(_motes):
		_motes.emitting = false

	queue_free()


func _heal_players_inside() -> void:
	for group in ["player1", "player2"]:
		for node in get_tree().get_nodes_in_group(group):
			var player := node as Node3D

			if player == null or not is_instance_valid(player):
				continue

			if player.get("is_dead") == true:
				continue

			var offset := player.global_position - global_position

			if Vector2(offset.x, offset.z).length() > radius:
				continue

			if absf(offset.y) > height_tolerance:
				continue

			_heal(player)


func _heal(player: Node3D) -> void:
	var current: int = int(player.get("health"))
	var maximum: int = int(player.get("max_health"))

	if maximum <= 0 or current >= maximum:
		return

	var healed: int = mini(heal_per_tick, maximum - current)
	player.set("health", current + healed)

	if player.has_method("update_health_bar"):
		player.call("update_health_bar")

	AudioManager.play_sfx_3d("mage/mage_heal_zone_tick.wav", player.global_position, 0.08, -9.0)
	_spawn_heal_number(player.global_position + Vector3.UP * 1.1, healed)


func _spawn_heal_number(world_position: Vector3, amount: int) -> void:
	var scene := get_tree().current_scene

	if scene == null:
		return

	var label := Label3D.new()
	label.text = "+%d" % amount
	label.font_size = 48
	label.pixel_size = 0.005
	label.modulate = Color(0.55, 1.0, 0.65)
	label.outline_modulate = Color(0.0, 0.25, 0.05)
	label.outline_size = 8
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true

	scene.add_child(label)
	label.global_position = world_position

	var tween := label.create_tween().set_parallel(true)
	tween.tween_property(label, "global_position:y", world_position.y + 0.6, 0.8)
	tween.tween_property(label, "modulate:a", 0.0, 0.8)
	tween.chain().tween_callback(label.queue_free)
