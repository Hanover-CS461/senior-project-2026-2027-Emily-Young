extends MeshInstance3D

@export var speed: float = 12.0

# Assign the three spell scenes in the Inspector.
@export var magic_fireball: PackedScene
@export var magic_heal: PackedScene
@export var magic_ice: PackedScene

@export_group("Spell tuning")
## Enemies within this distance of the impact point are affected by Fire / Ice.
@export var splash_radius: float = 1.3
## Fire: small hit on impact, then the burn does most of the work.
@export var fire_impact_damage: float = 6.0
## Ice: almost no damage, the point is the slow / freeze.
@export var ice_impact_damage: float = 2.0

const ENEMY_GROUPS: Array[String] = ["enemies", "gate_minions", "boss"]

var target_position: Vector3 = Vector3.ZERO
var spell_name: String = "Fireball"
var visual_instance: Node3D

var already_hit: bool = false

# Power upgrade multiplier received from MageTarget.
var damage_multiplier: float = 1.0

@onready var hit_area: Area3D = $Area3D


func _ready() -> void:
	print("DEBUG: Projectile ready. Spell = ", spell_name)

	if hit_area:
		hit_area.monitoring = true
		hit_area.monitorable = true


func set_target(target: Vector3) -> void:
	target_position = target


func set_damage_multiplier(value: float) -> void:
	damage_multiplier = maxf(value, 1.0)

	print("Projectile damage multiplier: ", damage_multiplier)


func set_spell(spell: String) -> void:
	spell_name = spell.strip_edges()
	print("Projectile spell: ", spell_name)

	var visual_scene: PackedScene = null

	match spell_name.to_lower():
		"fireball", "fire":
			spell_name = "Fireball"
			visual_scene = magic_fireball
			scale = Vector3(1.2, 1.2, 1.2)

		"ice":
			spell_name = "Ice"
			visual_scene = magic_ice
			scale = Vector3.ONE

		"heal", "healing":
			spell_name = "Heal"
			visual_scene = magic_heal
			scale = Vector3.ONE

		_:
			push_warning("Unknown spell: " + spell_name)
			return

	if visual_scene == null:
		push_warning("No visual scene assigned for " + spell_name)
		return

	if is_instance_valid(visual_instance):
		visual_instance.queue_free()

	visual_instance = visual_scene.instantiate() as Node3D

	if visual_instance == null:
		push_warning("The visual for " + spell_name + " must have a Node3D-compatible root.")
		return

	add_child(visual_instance)
	visual_instance.position = Vector3.ZERO
	visible = true

	print("Loaded visual for: ", spell_name)


func _physics_process(delta: float) -> void:
	if already_hit:
		return

	if not is_instance_valid(hit_area):
		return

	var distance := global_position.distance_to(target_position)

	if distance <= 0.05:
		global_position = target_position
		_check_for_hits()

		# Reached the aimed spot. Spells still land here, so a Fireball
		# that explodes next to an enemy still catches it, and Heal
		# always creates its healing zone.
		if not already_hit:
			_land(null)

		return

	var direction := global_position.direction_to(target_position)
	var movement := speed * delta

	if movement >= distance:
		global_position = target_position
	else:
		global_position += direction * movement

	_check_for_hits()


# ============================================================
# DAMAGEABLE TARGET DETECTION
# ============================================================


func _find_damageable_ancestor(body: Node) -> Node:
	var current: Node = body

	while current != null:
		# Never damage either player.
		if current.is_in_group("player1") or current.is_in_group("player2"):
			return null

		# Find the actual node containing take_damage().
		if current.has_method("take_damage"):
			return current

		current = current.get_parent()

	return null


# ============================================================
# HIT DETECTION
# ============================================================


func _check_for_hits() -> void:
	if already_hit or not is_instance_valid(hit_area):
		return

	# --------------------------------------------------------
	# ENEMY AND BOSS BODY DETECTION
	# Heal flies straight through enemies.
	# --------------------------------------------------------

	if spell_name != "Heal":
		for body in hit_area.get_overlapping_bodies():
			if not is_instance_valid(body):
				continue

			var damageable := _find_damageable_ancestor(body)

			if damageable != null:
				print("Mage ", spell_name, " hits ", damageable.name)
				_land(damageable)
				return

	# --------------------------------------------------------
	# PUZZLE TARGET DETECTION
	# --------------------------------------------------------

	for area in hit_area.get_overlapping_areas():
		if not is_instance_valid(area):
			continue

		# FIRE
		if spell_name == "Fireball":
			if area.is_in_group("fire_targets"):
				if area.has_method("receive_spell"):
					area.call("receive_spell", "Fireball")

					print("Mage Fireball hits a puzzle target!")

					_land(null)
					return

		# ICE
		elif spell_name == "Ice":
			var is_ice_target := area.is_in_group("ice_targets")

			var is_ice_shrine := (
				area.name == "IceShrineInteraction"
				or area.has_method("freeze_channel")
				or (
					area.has_method("receive_spell")
					and area.get_script() != null
					and str(area.get_script().resource_path).ends_with("ice_shrine.gd")
				)
			)

			if is_ice_target or is_ice_shrine:
				if area.has_method("receive_spell"):
					print("DEBUG: Mage Ice hit ", area.get_path())

					area.call("receive_spell", "Ice")

					_land(null)
					return
				else:
					print(
						"DEBUG: Ice target detected, but it has no " + "receive_spell() method: ",
						area.get_path()
					)

		# HEAL
		elif spell_name == "Heal":
			if area.is_in_group("heal_targets"):
				if area.has_method("receive_spell"):
					area.call("receive_spell", "Heal")

					print("Mage Heal hits a puzzle target!")

					_land(null)
					return


# ============================================================
# LANDING: WHAT EACH SPELL ACTUALLY DOES
# ============================================================


func _land(primary: Node) -> void:
	if already_hit:
		return

	already_hit = true

	match spell_name:
		"Fireball":
			_land_fire(primary)
			_spawn_flash(Color(1.0, 0.5, 0.1), splash_radius)

		"Ice":
			_land_ice(primary)
			_spawn_flash(Color(0.5, 0.85, 1.0), splash_radius)

		"Heal":
			_land_heal()

	queue_free()


func _land_fire(primary: Node) -> void:
	AudioManager.play_sfx_3d("mage/mage_fireball_impact.wav", global_position, 0.0, -2.0)

	for enemy in _collect_targets(primary):
		var impact: float = (
			fire_impact_damage * damage_multiplier * StatusEffects.get_damage_multiplier(enemy)
		)

		enemy.call("take_damage", impact)

		var status := StatusEffects.get_for(enemy)

		if status != null:
			status.ignite()

		print("Fireball hits ", enemy.name, " for ", impact, " damage!")


func _land_ice(primary: Node) -> void:
	AudioManager.play_sfx_3d("mage/mage_ice_impact.wav", global_position, 0.03, -3.0)

	for enemy in _collect_targets(primary):
		var impact: float = (
			ice_impact_damage * damage_multiplier * StatusEffects.get_damage_multiplier(enemy)
		)

		enemy.call("take_damage", impact)

		var status := StatusEffects.get_for(enemy)

		if status != null:
			status.chill()

		print("Ice hits ", enemy.name, " for ", impact, " damage!")


func _land_heal() -> void:
	var scene := get_tree().current_scene

	if scene == null:
		return

	var zone := HealZone.new()
	scene.add_child(zone)
	zone.activate(global_position)

	print("Healing zone created at ", global_position)


# ============================================================
# TARGET GATHERING
# ============================================================


func _collect_targets(primary: Node) -> Array[Node3D]:
	var targets: Array[Node3D] = _enemies_near(global_position, splash_radius)

	if primary is Node3D and is_instance_valid(primary):
		if not _is_dead(primary) and not targets.has(primary):
			targets.append(primary as Node3D)

	return targets


func _enemies_near(center: Vector3, radius: float) -> Array[Node3D]:
	var found: Array[Node3D] = []

	for group in ENEMY_GROUPS:
		for node in get_tree().get_nodes_in_group(group):
			var enemy := node as Node3D

			if enemy == null or not is_instance_valid(enemy):
				continue

			if found.has(enemy):
				continue

			if not enemy.has_method("take_damage"):
				continue

			if _is_dead(enemy):
				continue

			# Skip enemies that have not woken up yet.
			if "is_awake" in enemy and not bool(enemy.get("is_awake")):
				continue

			var offset := enemy.global_position - center

			if Vector2(offset.x, offset.z).length() > radius:
				continue

			if absf(offset.y) > 2.0:
				continue

			found.append(enemy)

	return found


func _is_dead(node: Node) -> bool:
	if node.get("is_dead") == true:
		return true

	if "health" in node and float(node.get("health")) <= 0.0:
		return true

	return false


# ============================================================
# IMPACT FLASH
# ============================================================


func _spawn_flash(color: Color, radius: float) -> void:
	var scene := get_tree().current_scene

	if scene == null:
		return

	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 1.0
	flash_mesh.height = 2.0
	flash_mesh.radial_segments = 16
	flash_mesh.rings = 8

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = Color(color.r, color.g, color.b, 0.7)

	var flash := MeshInstance3D.new()
	flash.mesh = flash_mesh
	flash.material_override = material

	scene.add_child(flash)
	flash.global_position = global_position
	flash.scale = Vector3.ONE * 0.2

	var tween := flash.create_tween().set_parallel(true)
	tween.tween_property(flash, "scale", Vector3.ONE * radius, 0.35)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.35)
	tween.chain().tween_callback(flash.queue_free)
